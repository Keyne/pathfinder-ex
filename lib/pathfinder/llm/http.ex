defmodule Pathfinder.LLM.HTTP do
  @moduledoc """
  Shared HTTP call with a hard timeout and a token-capped JSON body.

  The timeout task is not linked to the caller, so a slow provider
  cannot take down the LiveView that asked for a plan.
  """

  @spec request((map() -> {:ok, map()} | {:error, term()}), map(), pos_integer()) ::
          {:ok, map()} | {:error, term()}
  def request(http, req, timeout) when is_function(http, 1) do
    task = Task.Supervisor.async_nolink(Pathfinder.LLM.TaskSupervisor, fn -> http.(req) end)

    case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      {:exit, reason} -> {:error, {:exit, reason}}
      nil -> {:error, :timeout}
    end
  end

  @spec post(map()) :: {:ok, %{status: integer(), body: term()}} | {:error, term()}
  def post(%{url: url, headers: headers, body: body, timeout: timeout}) do
    case Req.request(
           method: :post,
           url: url,
           headers: headers,
           json: body,
           receive_timeout: timeout,
           retry: false
         ) do
      {:ok, %Req.Response{status: status, body: resp}} ->
        {:ok, %{status: status, body: resp}}

      {:error, exception} ->
        {:error, {:request, Exception.message(exception)}}
    end
  end

  @spec decode_content(term()) :: {:ok, map()} | {:error, :malformed_json}
  def decode_content(content) when is_map(content), do: {:ok, content}

  def decode_content(content) when is_binary(content) do
    content
    |> strip_fence()
    |> Jason.decode()
    |> case do
      {:ok, map} when is_map(map) -> {:ok, map}
      _ -> {:error, :malformed_json}
    end
  end

  def decode_content(_content), do: {:error, :malformed_json}

  @spec messages(Pathfinder.LLM.request()) :: [%{role: String.t(), content: String.t()}]
  def messages(%{prompt: prompt}) do
    [
      %{role: "system", content: "Reply with one JSON object and no other text."},
      %{role: "user", content: prompt}
    ]
  end

  defp strip_fence(text) do
    text
    |> String.trim()
    |> String.replace_prefix("```json", "")
    |> String.replace_prefix("```", "")
    |> String.replace_suffix("```", "")
    |> String.trim()
  end
end
