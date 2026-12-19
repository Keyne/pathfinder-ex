defmodule Pathfinder.LLM.Ollama do
  @moduledoc """
  Local Ollama chat API.

  The call is skipped unless `OLLAMA_URL` is set, so a missing local
  server does not add a timeout on the way to the fallback.
  `num_predict` is the token cap.
  """

  @behaviour Pathfinder.LLM

  alias Pathfinder.LLM.HTTP
  alias Pathfinder.LLM.Retry
  alias Pathfinder.LLM.Usage

  @default_model "llama3.2"
  @default_timeout 60_000
  @default_max_tokens 1_024

  @impl true
  def configured?(opts) do
    case base_url(opts) do
      url when is_binary(url) and url != "" -> true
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
    timeout =
      request[:timeout_ms] ||
        Keyword.get(opts, :timeout_ms, setting(:timeout_ms, @default_timeout))

    max_tokens =
      request[:max_tokens] ||
        Keyword.get(opts, :max_tokens, setting(:max_tokens, @default_max_tokens))

    http = Keyword.get(opts, :http, &HTTP.post/1)

    req = %{
      url: chat_url(base_url(opts)),
      headers: [{"content-type", "application/json"}],
      body: %{
        model: Keyword.get(opts, :model, setting(:model, @default_model)),
        messages: HTTP.messages(request),
        stream: false,
        format: "json",
        options: %{num_predict: max_tokens}
      },
      timeout: timeout
    }

    Retry.call(fn -> once(http, req, timeout, request.purpose) end, opts)
  end

  defp once(http, req, timeout, purpose) do
    case HTTP.request(http, req, timeout) do
      {:ok, %{status: status, body: body}} when status in 200..299 ->
        decode_ollama(body, purpose)

      {:ok, %{status: status}} ->
        {:error, {:http_status, status}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp decode_ollama(%{"message" => %{"content" => content}} = body, purpose) do
    usage = Usage.from_ollama(body)
    Usage.log(:ollama, purpose, usage)

    case HTTP.decode_content(content) do
      {:ok, payload} -> {:ok, payload, usage}
      error -> error
    end
  end

  defp decode_ollama(body, purpose) do
    usage = Usage.from_ollama(body)
    Usage.log(:ollama, purpose, usage)
    {:error, :malformed_json}
  end

  defp chat_url(base) do
    base
    |> String.trim_trailing("/")
    |> Kernel.<>("/api/chat")
  end

  defp base_url(opts), do: Keyword.get(opts, :url, setting(:url, nil))

  defp setting(key, default) do
    :pathfinder
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(key, default)
  end
end
