defmodule Pathfinder.LLM.Grok do
  @moduledoc """
  xAI Grok through the OpenAI-compatible chat completions API.

  The call is skipped unless `XAI_API_KEY` is set. `max_tokens` caps the
  completion. The HTTP call has its own timeout.
  """

  @behaviour Pathfinder.LLM

  alias Pathfinder.LLM.HTTP

  @default_url "https://api.x.ai/v1/chat/completions"
  @default_model "grok-4"
  @default_timeout 20_000
  @default_max_tokens 1_024

  @impl true
  def configured?(opts) do
    case api_key(opts) do
      key when is_binary(key) and key != "" -> true
      _ -> false
    end
  end

  @impl true
  def complete(request, opts) do
    if configured?(opts) do
      call(request, opts)
    else
      {:error, :not_configured}
    end
  end

  defp call(request, opts) do
    timeout = Keyword.get(opts, :timeout_ms, setting(:timeout_ms, @default_timeout))
    max_tokens = Keyword.get(opts, :max_tokens, setting(:max_tokens, @default_max_tokens))
    http = Keyword.get(opts, :http, &HTTP.post/1)

    req = %{
      url: Keyword.get(opts, :url, setting(:url, @default_url)),
      headers: [
        {"authorization", "Bearer " <> api_key(opts)},
        {"content-type", "application/json"}
      ],
      body: %{
        model: Keyword.get(opts, :model, setting(:model, @default_model)),
        messages: HTTP.messages(request),
        max_tokens: max_tokens,
        temperature: 0,
        response_format: %{type: "json_object"}
      },
      timeout: timeout
    }

    case HTTP.request(http, req, timeout) do
      {:ok, %{status: status, body: body}} when status in 200..299 ->
        decode_openai(body)

      {:ok, %{status: status}} ->
        {:error, {:http_status, status}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp decode_openai(%{"choices" => [%{"message" => %{"content" => content}} | _]}) do
    HTTP.decode_content(content)
  end

  defp decode_openai(_body), do: {:error, :malformed_json}

  defp api_key(opts), do: Keyword.get(opts, :api_key, setting(:api_key, nil))

  defp setting(key, default) do
    :pathfinder
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(key, default)
  end
end
