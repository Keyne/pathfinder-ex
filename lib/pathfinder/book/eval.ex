defmodule Pathfinder.Book.Eval do
  @moduledoc """
  Pedagogical eval for book expansions.

  Fallback text is always scored so the suite stays offline. When
  `XAI_API_KEY` is set, the same cases also run against Grok.
  """

  alias Pathfinder.Book.Fallback
  alias Pathfinder.Book.Score
  alias Pathfinder.LLM.Grok
  alias Pathfinder.LLM.Prompt
  alias Pathfinder.LLM.Router
  alias Pathfinder.LLM.Usage
  alias Pathfinder.LLM.Validator

  @dataset_name "priv/eval_book.json"
  @default_out "tmp/pathfinder-eval-book.json"

  @spec dataset_path() :: String.t()
  def dataset_path do
    app_path = Application.app_dir(:pathfinder, @dataset_name)
    cwd_path = Elixir.Path.expand(@dataset_name)

    cond do
      File.exists?(app_path) -> app_path
      File.exists?(cwd_path) -> cwd_path
      File.exists?(@dataset_name) -> Elixir.Path.expand(@dataset_name)
      true -> app_path
    end
  end

  @spec default_out() :: String.t()
  def default_out, do: @default_out

  @spec load(String.t() | nil) :: {:ok, [map()]} | {:error, term()}
  def load(path \\ nil) do
    path = path || dataset_path()

    with {:ok, raw} <- File.read(path),
         {:ok, %{"cases" => cases}} <- Jason.decode(raw) do
      {:ok, Enum.map(cases, &normalize_case/1)}
    else
      _ -> {:error, :malformed_dataset}
    end
  end

  @spec run(keyword()) :: {:ok, map()} | {:error, term()}
  def run(opts \\ []) do
    case load(Keyword.get(opts, :dataset) || dataset_path()) do
      {:ok, cases} ->
        provider = Keyword.get(opts, :provider, default_provider())
        results = Enum.map(cases, &eval_case(&1, provider, opts))
        report = report(results, provider)
        write_results(Keyword.get(opts, :out, @default_out), report)
        {:ok, report}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @spec score_fallback(map()) :: map()
  def score_fallback(row) do
    node = node_from(row)
    l2 = Fallback.expand(node, 2)
    l3 = Fallback.expand(node, 3)
    score_pair(row, l2, l3, :fallback, nil)
  end

  defp default_provider do
    if grok_key(), do: :grok, else: :fallback
  end

  defp eval_case(row, :fallback, _opts), do: score_fallback(row)

  defp eval_case(row, :grok, opts) do
    node = node_from(row)

    with {:ok, l2, usage2} <- complete_level(row, node, 2, "", opts),
         {:ok, l3, usage3} <- complete_level(row, node, 3, l2.body, opts) do
      score_pair(row, stringify(l2), stringify(l3), :grok, merge_usage(usage2, usage3))
    else
      {:error, reason} ->
        failed(row, reason)
    end
  end

  defp eval_case(row, :router, opts) do
    node = node_from(row)
    request = expand_request(row, node, 2, "")

    case Router.complete(request, opts) do
      {:ok, %{data: l2, provider: provider, usage: usage}} ->
        prior = l2.body
        request3 = expand_request(row, node, 3, prior)

        case Router.complete(request3, opts) do
          {:ok, %{data: l3}} -> score_pair(row, stringify(l2), stringify(l3), provider, usage)
          {:error, reason} -> failed(row, reason)
        end

      {:error, reason} ->
        failed(row, reason)
    end
  end

  defp complete_level(row, node, level, prior, opts) do
    request = expand_request(row, node, level, prior)
    grok_opts = grok_opts(opts)

    case Grok.complete(request, grok_opts) do
      {:ok, payload, usage} -> validate_level(request, payload, usage)
      {:ok, payload} -> validate_level(request, payload, Usage.empty())
      {:error, reason} -> {:error, reason}
    end
  end

  defp validate_level(request, payload, usage) do
    case Validator.validate(request, payload) do
      {:ok, data} -> {:ok, data, usage}
      {:error, reason} -> {:error, reason}
    end
  end

  defp expand_request(row, node, level, prior) do
    parent = if level == 3 and prior != "", do: prior, else: row.summary

    %{
      purpose: :book_expand,
      prompt:
        Prompt.book_expand(%{
          level: level,
          book: row.goal,
          goal: row.goal,
          breadcrumb: row.title,
          title: row.title,
          summary: row.summary,
          ancestors: row.summary,
          prior: prior
        }),
      level: level,
      parent: parent,
      goal: row.goal,
      node: node,
      max_tokens: 2_048,
      timeout_ms: 45_000
    }
  end

  defp score_pair(row, l2, l3, provider, usage) do
    s2 = Score.score(Map.merge(l2, %{parent: row.summary, level: 2}))
    s3 = Score.score(Map.merge(l3, %{parent: l2["body"] || l2[:body], level: 3}))
    pass = s2.pass and s3.pass

    %{
      id: row.id,
      goal: row.goal,
      title: row.title,
      provider: provider,
      level2: s2,
      level3: s3,
      text2: l2,
      text3: l3,
      pass: pass,
      usage: usage,
      error: nil
    }
  end

  defp failed(row, reason) do
    %{
      id: row.id,
      goal: row.goal,
      title: row.title,
      provider: :grok,
      pass: false,
      error: inspect(reason),
      level2: nil,
      level3: nil,
      text2: nil,
      text3: nil,
      usage: nil
    }
  end

  defp report(results, provider) do
    %{
      prompt_version: Prompt.version(:book_expand),
      prompt_versions: Prompt.versions(),
      provider: provider,
      generated_at: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601(),
      passed: Enum.count(results, & &1.pass),
      failed: Enum.count(results, &(not &1.pass)),
      cases: results
    }
  end

  defp write_results(path, report) do
    path |> Elixir.Path.dirname() |> File.mkdir_p!()
    File.write(path, Jason.encode!(json_ready(report), pretty: true) <> "\n")
  end

  defp json_ready(report) do
    cases =
      Enum.map(report.cases, fn row ->
        %{
          "id" => row.id,
          "goal" => row.goal,
          "title" => row.title,
          "provider" => to_string(row.provider),
          "pass" => row.pass,
          "error" => row.error,
          "level2" => row.level2,
          "level3" => row.level3,
          "text2" => row.text2,
          "text3" => row.text3
        }
      end)

    %{
      "prompt_version" => report.prompt_version,
      "provider" => to_string(report.provider),
      "generated_at" => report.generated_at,
      "passed" => report.passed,
      "failed" => report.failed,
      "cases" => cases
    }
  end

  defp stringify(map) when is_map(map) do
    Map.new(map, fn {key, value} -> {to_string(key), value} end)
  end

  defp node_from(row) do
    %{
      title: row.title,
      summary: row.summary,
      subject: row.subject,
      goal: row.goal,
      path: row.path,
      skill_id: row[:skill_id]
    }
  end

  defp normalize_case(row) do
    %{
      id: row["id"],
      goal: row["goal"],
      subject: row["subject"],
      title: row["title"],
      summary: row["summary"],
      path: row["path"],
      skill_id: row["skill_id"]
    }
  end

  defp grok_opts(opts) do
    [api_key: grok_key()]
    |> maybe_put(:http, Keyword.get(opts, :http))
    |> maybe_put(:timeout_ms, Keyword.get(opts, :timeout_ms, 45_000))
    |> maybe_put(:max_tokens, Keyword.get(opts, :max_tokens, 2_048))
    |> Keyword.put(:retry_delay_ms, 0)
  end

  defp maybe_put(opts, _key, nil), do: opts
  defp maybe_put(opts, key, value), do: Keyword.put(opts, key, value)

  defp grok_key do
    case System.get_env("XAI_API_KEY") do
      key when is_binary(key) and key != "" -> key
      _ -> nil
    end
  end

  defp merge_usage(nil, other), do: other
  defp merge_usage(other, nil), do: other

  defp merge_usage(left, right) do
    %{
      prompt_tokens: add(left.prompt_tokens, right.prompt_tokens),
      completion_tokens: add(left.completion_tokens, right.completion_tokens),
      total_tokens: add(left.total_tokens, right.total_tokens)
    }
  end

  defp add(nil, n), do: n
  defp add(n, nil), do: n
  defp add(a, b), do: a + b
end
