defmodule Pathfinder.Eval do
  @moduledoc """
  Fixed goal set scored against catalog skill ids.

  `mix pathfinder.eval` calls Grok for each goal when `XAI_API_KEY` is
  set and writes `tmp/pathfinder-eval.json`. Tests inject HTTP and never
  need a key. A missing key is an error with instructions.
  """

  alias Pathfinder.Catalog
  alias Pathfinder.Graph
  alias Pathfinder.LLM.Grok
  alias Pathfinder.LLM.Prompt
  alias Pathfinder.LLM.Usage
  alias Pathfinder.LLM.Validator
  alias Pathfinder.Path
  alias Pathfinder.Profile

  @dataset_path Elixir.Path.expand("../../priv/eval_goals.json", __DIR__)
  @external_resource @dataset_path
  @default_out "tmp/pathfinder-eval.json"
  @min_cases 5
  @max_cases 10

  @type case_row :: %{
          id: String.t(),
          goal: String.t(),
          expected_skill_ids: [pos_integer()]
        }

  @spec dataset_path() :: String.t()
  def dataset_path, do: @dataset_path

  @spec default_out() :: String.t()
  def default_out, do: @default_out

  @spec load(String.t()) :: {:ok, [case_row()]} | {:error, term()}
  def load(path \\ @dataset_path) do
    with {:ok, raw} <- read_json(path) do
      parse_dataset(raw)
    end
  end

  @spec load!() :: [case_row()]
  def load! do
    case load() do
      {:ok, cases} -> cases
      {:error, reason} -> raise ArgumentError, "invalid eval dataset: #{inspect(reason)}"
    end
  end

  @spec score(case_row(), [integer()]) :: map()
  def score(%{expected_skill_ids: expected} = row, skill_ids) when is_list(skill_ids) do
    unknown = Enum.reject(skill_ids, &Catalog.known?/1) |> Enum.uniq()
    missing = expected -- skill_ids
    path_ids = path_ids(skill_ids -- unknown)
    missing_prereqs = missing_prereqs(skill_ids -- unknown, path_ids)

    pass? = unknown == [] and missing == [] and missing_prereqs == [] and skill_ids != []

    %{
      id: row.id,
      goal: row.goal,
      expected_skill_ids: expected,
      skill_ids: skill_ids,
      path_ids: path_ids,
      missing_expected: missing,
      unknown_skill_ids: unknown,
      missing_prereqs: missing_prereqs,
      pass: pass?
    }
  end

  @spec run(keyword()) :: {:ok, map()} | {:error, term(), String.t()}
  def run(opts \\ []) do
    case api_key(opts) do
      nil -> {:error, :missing_key, instructions()}
      key -> execute(key, opts)
    end
  end

  @spec instructions() :: String.t()
  def instructions do
    """
    mix pathfinder.eval calls xAI Grok for the goals in priv/eval_goals.json.
    It did not run, because XAI_API_KEY is not set.

    Run it locally:

      export XAI_API_KEY=your-key
      mix pathfinder.eval

    Results are written to tmp/pathfinder-eval.json. The key is read from
    the environment only. Do not commit it. This task does not invent a
    model result when the key is missing.
    """
  end

  defp execute(key, opts) do
    out = Keyword.get(opts, :out, @default_out)

    with {:ok, cases} <- load(Keyword.get(opts, :dataset, @dataset_path)),
         {:ok, results} <- run_cases(cases, key, opts),
         :ok <- write_results(out, results) do
      {:ok, results}
    else
      {:error, reason} -> {:error, reason, format_error(reason)}
    end
  end

  defp run_cases(cases, key, opts) do
    grok_opts = grok_opts(key, opts)

    results =
      Enum.map(cases, fn row ->
        eval_case(row, grok_opts)
      end)

    report = %{
      prompt_version: Prompt.version(:resolve_goal),
      prompt_versions: Prompt.versions(),
      generated_at: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601(),
      passed: Enum.count(results, & &1.pass),
      failed: Enum.count(results, &(not &1.pass)),
      cases: results
    }

    {:ok, report}
  end

  defp eval_case(row, grok_opts) do
    request = %{
      purpose: :resolve_goal,
      prompt: Prompt.resolve_goal(row.goal),
      goal: row.goal
    }

    case Grok.complete(request, grok_opts) do
      {:ok, payload, usage} ->
        scored_payload(row, payload, usage)

      {:ok, payload} ->
        scored_payload(row, payload, Usage.empty())

      {:error, reason} ->
        failed_case(row, reason, Usage.empty())
    end
  end

  defp scored_payload(row, payload, usage) do
    request = %{purpose: :resolve_goal, prompt: "", goal: row.goal}

    case Validator.validate(request, payload) do
      {:ok, data} ->
        row
        |> score(data.skill_ids)
        |> Map.put(:usage, usage)
        |> Map.put(:error, nil)

      {:error, reason} ->
        failed_case(row, reason, usage)
    end
  end

  defp failed_case(row, reason, usage) do
    row
    |> score([])
    |> Map.put(:pass, false)
    |> Map.put(:usage, usage)
    |> Map.put(:error, error_text(reason))
  end

  defp path_ids([]), do: []

  defp path_ids(ids) do
    profile =
      Enum.reduce(ids, %Profile{}, fn id, profile ->
        {:ok, profile} = Profile.put_target(profile, id)
        profile
      end)

    Path.build(profile, Graph.default()).steps |> Enum.map(& &1.skill_id)
  end

  defp missing_prereqs([], _path_ids), do: []

  defp missing_prereqs(ids, path_ids) do
    needed = Graph.closure(Graph.default(), ids)
    path = MapSet.new(path_ids)
    needed |> MapSet.difference(path) |> MapSet.to_list() |> Enum.sort()
  end

  defp write_results(path, report) do
    path |> Elixir.Path.dirname() |> File.mkdir_p!()
    File.write(path, Jason.encode!(json_ready(report), pretty: true) <> "\n")
  end

  defp json_ready(report) do
    cases =
      Enum.map(report.cases, fn row ->
        usage = row.usage || Usage.empty()

        row
        |> Map.drop([:usage])
        |> Map.put("usage", %{
          "prompt_tokens" => usage.prompt_tokens,
          "completion_tokens" => usage.completion_tokens,
          "total_tokens" => usage.total_tokens
        })
        |> stringify_keys()
      end)

    %{
      "prompt_version" => report.prompt_version,
      "prompt_versions" => stringify_keys(report.prompt_versions),
      "generated_at" => report.generated_at,
      "passed" => report.passed,
      "failed" => report.failed,
      "cases" => cases
    }
  end

  defp stringify_keys(map) when is_map(map) do
    Map.new(map, fn {key, value} -> {to_string(key), value} end)
  end

  defp grok_opts(key, opts) do
    [api_key: key]
    |> maybe_put(:http, Keyword.get(opts, :http))
    |> maybe_put(:timeout_ms, Keyword.get(opts, :timeout_ms))
    |> maybe_put(:retry_delay_ms, Keyword.get(opts, :retry_delay_ms, 0))
  end

  defp maybe_put(opts, _key, nil), do: opts
  defp maybe_put(opts, key, value), do: Keyword.put(opts, key, value)

  defp api_key(opts) do
    case Keyword.get(opts, :api_key, System.get_env("XAI_API_KEY")) do
      key when is_binary(key) and key != "" -> key
      _other -> nil
    end
  end

  defp read_json(path) do
    case File.read(path) do
      {:ok, text} ->
        case Jason.decode(text) do
          {:ok, data} -> {:ok, data}
          {:error, _} -> {:error, :malformed_json}
        end

      {:error, reason} ->
        {:error, {:read, reason}}
    end
  end

  defp parse_dataset(%{"cases" => cases}) when is_list(cases) do
    if length(cases) < @min_cases or length(cases) > @max_cases do
      {:error, :case_count}
    else
      parse_cases(cases, MapSet.new(), [])
    end
  end

  defp parse_dataset(_raw), do: {:error, :malformed_dataset}

  defp parse_cases([], _seen, acc), do: {:ok, Enum.reverse(acc)}

  defp parse_cases([raw | rest], seen, acc) do
    case parse_case(raw, seen) do
      {:ok, row} -> parse_cases(rest, MapSet.put(seen, row.id), [row | acc])
      error -> error
    end
  end

  defp parse_case(%{"id" => id, "goal" => goal, "expected_skill_ids" => ids}, seen)
       when is_binary(id) and is_binary(goal) and is_list(ids) do
    id = String.trim(id)
    goal = String.trim(goal)
    validate_case(id, goal, ids, seen)
  end

  defp parse_case(_raw, _seen), do: {:error, :malformed_case}

  defp validate_case(id, goal, ids, seen) do
    with :ok <- nonempty_case(id, goal),
         :ok <- unique_case(id, seen) do
      case expected_ids(id, ids) do
        :ok -> {:ok, %{id: id, goal: goal, expected_skill_ids: Enum.uniq(ids)}}
        error -> error
      end
    end
  end

  defp nonempty_case("", _goal), do: {:error, :blank_case}
  defp nonempty_case(_id, ""), do: {:error, :blank_case}
  defp nonempty_case(_id, _goal), do: :ok

  defp unique_case(id, seen) do
    if MapSet.member?(seen, id), do: {:error, {:duplicate_id, id}}, else: :ok
  end

  defp expected_ids(id, []), do: {:error, {:empty_expected, id}}

  defp expected_ids(id, ids) do
    cond do
      not Enum.all?(ids, &is_integer/1) -> {:error, {:bad_ids, id}}
      Enum.any?(ids, &(not Catalog.known?(&1))) -> {:error, {:unknown_expected, id}}
      true -> :ok
    end
  end

  defp format_error(:malformed_json), do: "The eval dataset was not usable JSON."
  defp format_error(:case_count), do: "The eval dataset must contain 5 to 10 goals."
  defp format_error(reason), do: "Eval failed: #{inspect(reason)}"

  defp error_text(:malformed_json), do: "malformed_json"
  defp error_text(:empty_skills), do: "empty_skills"
  defp error_text({:unknown_skills, ids}), do: "unknown_skills:#{Enum.join(ids, ",")}"
  defp error_text({:http_status, status}), do: "http_status:#{status}"
  defp error_text(:timeout), do: "timeout"
  defp error_text(other), do: inspect(other)
end
