defmodule Pathfinder.LLM.Retry do
  @moduledoc """
  One retry for a transient provider failure.

  Timeouts and HTTP 5xx wait `delay_ms` and try once more. A 4xx,
  bad JSON, or any other error returns immediately. The caller
  records a circuit failure only after this function returns.
  """

  @default_delay 200

  @spec call((-> {:ok, term()} | {:error, term()}), keyword()) ::
          {:ok, term()} | {:error, term()}
  def call(fun, opts \\ []) when is_function(fun, 0) do
    case fun.() do
      {:error, reason} = error ->
        if retryable?(reason) do
          pause(opts)
          fun.()
        else
          error
        end

      other ->
        other
    end
  end

  @spec retryable?(term()) :: boolean()
  def retryable?(:timeout), do: true
  def retryable?({:http_status, status}) when is_integer(status) and status >= 500, do: true
  def retryable?(_reason), do: false

  defp pause(opts) do
    delay = Keyword.get(opts, :retry_delay_ms, setting(:delay_ms, @default_delay))

    if is_integer(delay) and delay > 0 do
      Process.sleep(delay)
    end
  end

  defp setting(key, default) do
    :pathfinder
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(key, default)
  end
end
