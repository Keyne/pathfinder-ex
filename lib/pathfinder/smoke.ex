defmodule Pathfinder.Smoke do
  @moduledoc """
  One real Grok call for a goal, and one for advisor suggestions.

  The API key comes from `XAI_API_KEY` or the `:api_key` option. A missing
  key is an error with instructions. This module never invents a completion.
  """

  alias Pathfinder.Catalog
  alias Pathfinder.Graph
  alias Pathfinder.LLM.Grok
  alias Pathfinder.LLM.Prompt
  alias Pathfinder.LLM.Validator
  alias Pathfinder.Path
  alias Pathfinder.Profile
  alias Pathfinder.Suggestions

  @goal "Become a React developer"

  @spec run(keyword()) :: {:ok, String.t()} | {:error, term(), String.t()}
  def run(opts \\ []) do
    case api_key(opts) do
      nil -> {:error, :missing_key, instructions()}
      key -> execute(key, opts)
    end
  end

  @spec instructions() :: String.t()
  def instructions do
    """
    mix pathfinder.smoke calls xAI Grok. It did not run, because XAI_API_KEY is not set.

    Run it locally:

      export XAI_API_KEY=your-key
      mix pathfinder.smoke

    The key is read from the environment only. Do not commit it, and do not
    commit .env. This task does not invent a model result when the key is missing.
    """
  end

  defp api_key(opts) do
    case Keyword.get(opts, :api_key, System.get_env("XAI_API_KEY")) do
      key when is_binary(key) and key != "" -> key
      _other -> nil
    end
  end

  defp execute(key, opts) do
    grok_opts = grok_opts(key, opts)

    with {:ok, resolved} <- resolve(grok_opts),
         {:ok, suggested} <- suggest(grok_opts, resolved.steps) do
      {:ok, redact(report(resolved, suggested), key)}
    else
      {:error, reason} -> {:error, reason, redact(format_error(reason), key)}
    end
  end

  defp grok_opts(key, opts) do
    [api_key: key]
    |> maybe_put(:http, Keyword.get(opts, :http))
    |> maybe_put(:timeout_ms, Keyword.get(opts, :timeout_ms))
  end

  defp maybe_put(opts, _key, nil), do: opts
  defp maybe_put(opts, key, value), do: Keyword.put(opts, key, value)

  defp resolve(opts) do
    request = %{purpose: :resolve_goal, prompt: Prompt.resolve_goal(@goal), goal: @goal}

    with {:ok, payload} <- payload(Grok.complete(request, opts)),
         {:ok, data} <- Validator.validate(request, payload) do
      path = Path.build(targets_profile(data.skill_ids), Graph.default())
      {:ok, %{ids: data.skill_ids, note: data.note, steps: path.steps}}
    end
  end

  defp suggest(opts, steps) do
    ids = Enum.map(steps, & &1.skill_id)
    request = %{purpose: :suggest, prompt: Prompt.suggest(steps), skill_ids: ids}

    case payload(Grok.complete(request, opts)) do
      {:ok, payload} -> review_suggestion(ids, request, payload)
      error -> error
    end
  end

  defp payload({:ok, payload, _usage}), do: {:ok, payload}
  defp payload(other), do: other

  defp review_suggestion(ids, request, payload) do
    case Validator.validate(request, payload) do
      {:ok, data} ->
        review = Suggestions.order_review(Graph.default(), ids, data.order)
        {:ok, %{data: data, review: review}}

      error ->
        error
    end
  end

  defp targets_profile(ids) do
    Enum.reduce(ids, %Profile{}, fn id, profile ->
      {:ok, profile} = Profile.put_target(profile, id)
      profile
    end)
  end

  defp report(resolved, suggested) do
    """
    Goal: #{@goal}
    Grok skills: #{names(resolved.ids)}
    Note: #{resolved.note || "(none)"}
    Path after prerequisites: #{names(Enum.map(resolved.steps, & &1.skill_id))}
    Suggested skips: #{names(suggested.data.skip)}
    Suggested order: #{names(suggested.data.order)}
    Order check: #{suggested.review.status} — #{suggested.review.reason}
    Catalog check: passed.
    """
  end

  defp names([]), do: "(none)"

  defp names(ids) do
    Enum.map_join(ids, ", ", fn id ->
      case Catalog.name(id) do
        nil -> Integer.to_string(id)
        name -> "#{name} (#{id})"
      end
    end)
  end

  defp format_error(:malformed_json), do: "The response was not usable JSON."
  defp format_error(:empty_skills), do: "The model returned no skills."
  defp format_error({:unknown_skills, ids}), do: "Unknown skill ids: #{inspect(ids)}"
  defp format_error({:skills_not_on_path, ids}), do: "Skill ids not on the path: #{inspect(ids)}"
  defp format_error({:http_status, status}), do: "HTTP #{status}"
  defp format_error(:timeout), do: "The call timed out."
  defp format_error({:request, message}), do: "Request failed: #{message}"
  defp format_error(other), do: "Grok call failed: #{inspect(other)}"

  defp redact(text, key) do
    text
    |> String.replace(key, "[redacted]")
    |> String.replace(~r/Bearer\s+\S+/, "Bearer [redacted]")
  end
end
