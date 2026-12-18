defmodule Pathfinder.LLM.Router do
  @moduledoc """
  Tries Grok, then Ollama, then the deterministic fallback.

  A provider is skipped when it is not configured or its circuit is open.
  Timeouts and HTTP failures open the circuit. Malformed JSON and unknown
  skill ids fall through without opening it, so one bad completion does
  not disable the provider.
  """

  alias Pathfinder.LLM.CircuitBreaker
  alias Pathfinder.LLM.Fallback
  alias Pathfinder.LLM.Usage
  alias Pathfinder.LLM.Validator

  @type reason ::
          :outage
          | :timeout
          | :http
          | :rate_limit
          | :invalid
          | :open_circuit
          | :unconfigured
          | nil

  @type response :: %{
          provider: :grok | :ollama | :fallback,
          data: map(),
          reason: reason(),
          usage: Usage.t() | nil
        }

  @spec complete(Pathfinder.LLM.request(), keyword()) :: {:ok, response()} | {:error, term()}
  def complete(request, opts \\ []) do
    providers = Keyword.get(opts, :providers, default_providers())
    breaker = Keyword.get(opts, :breaker, CircuitBreaker)
    provider_opts = Keyword.get(opts, :provider_opts, %{})
    initial = Keyword.get(opts, :fallback_reason, :unconfigured)

    case walk(providers, request, provider_opts, breaker, initial) do
      {:ok, response} -> {:ok, response}
      {:fallback, reason} -> fallback(request, opts, reason)
    end
  end

  defp default_providers do
    [
      {:grok, Pathfinder.LLM.Grok},
      {:ollama, Pathfinder.LLM.Ollama}
    ]
  end

  defp walk([], _request, _provider_opts, _breaker, reason), do: {:fallback, reason}

  defp walk([{name, module} | rest], request, provider_opts, breaker, reason) do
    opts = Map.get(provider_opts, name, [])

    case classify(name, module, request, opts, breaker) do
      {:ok, data, usage} ->
        {:ok, %{provider: name, data: data, reason: nil, usage: usage}}

      {:skip, next} ->
        walk(rest, request, provider_opts, breaker, stronger(reason, next))
    end
  end

  defp classify(name, module, request, opts, breaker) do
    cond do
      not module.configured?(opts) -> {:skip, :unconfigured}
      not allow?(breaker, name) -> {:skip, :open_circuit}
      true -> call_provider(name, module, request, opts, breaker)
    end
  end

  defp call_provider(name, module, request, opts, breaker) do
    case module.complete(request, opts) do
      {:ok, payload, usage} -> accept_payload(name, request, payload, usage, breaker)
      {:ok, payload} -> accept_payload(name, request, payload, nil, breaker)
      {:error, :not_configured} -> {:skip, :unconfigured}
      {:error, :timeout} -> fail(breaker, name, :timeout)
      {:error, :malformed_json} -> {:skip, :invalid}
      {:error, {:http_status, 429}} -> {:skip, :rate_limit}
      {:error, {:http_status, status}} when status >= 500 -> fail(breaker, name, :http)
      {:error, _reason} -> fail(breaker, name, :http)
    end
  end

  defp accept_payload(name, request, payload, usage, breaker) do
    case Validator.validate(request, payload) do
      {:ok, data} ->
        record(breaker, :record_success, name)
        {:ok, data, usage}

      {:error, _reason} ->
        {:skip, :invalid}
    end
  end

  defp fail(breaker, name, reason) do
    record(breaker, :record_failure, name)
    {:skip, reason}
  end

  defp stronger(current, next) do
    if rank(next) >= rank(current), do: next, else: current
  end

  defp rank(:outage), do: 7
  defp rank(:timeout), do: 6
  defp rank(:http), do: 5
  defp rank(:rate_limit), do: 4
  defp rank(:invalid), do: 3
  defp rank(:open_circuit), do: 2
  defp rank(:unconfigured), do: 1
  defp rank(_other), do: 0

  defp fallback(request, opts, reason) do
    module = Keyword.get(opts, :fallback, Fallback)

    case module.complete(request, []) do
      {:ok, payload} ->
        case Validator.validate(request, payload) do
          {:ok, data} ->
            {:ok, %{provider: :fallback, data: data, reason: reason, usage: nil}}

          {:error, error} ->
            {:error, error}
        end

      {:error, error} ->
        {:error, error}
    end
  end

  defp allow?(breaker, name) do
    CircuitBreaker.allow?(breaker, name)
  catch
    :exit, _reason -> true
  end

  defp record(breaker, :record_success, name) do
    CircuitBreaker.record_success(breaker, name)
    :ok
  catch
    :exit, _reason -> :ok
  end

  defp record(breaker, :record_failure, name) do
    CircuitBreaker.record_failure(breaker, name)
    :ok
  catch
    :exit, _reason -> :ok
  end
end
