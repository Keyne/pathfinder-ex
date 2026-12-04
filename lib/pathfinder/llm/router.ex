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
  alias Pathfinder.LLM.Validator

  @type response :: %{provider: :grok | :ollama | :fallback, data: map()}

  @spec complete(Pathfinder.LLM.request(), keyword()) :: {:ok, response()} | {:error, term()}
  def complete(request, opts \\ []) do
    providers = Keyword.get(opts, :providers, default_providers())
    breaker = Keyword.get(opts, :breaker, CircuitBreaker)
    provider_opts = Keyword.get(opts, :provider_opts, %{})

    result =
      Enum.reduce_while(providers, :miss, fn {name, module}, _acc ->
        attempt(name, module, request, Map.get(provider_opts, name, []), breaker)
      end)

    case result do
      {:ok, _response} = ok -> ok
      _other -> fallback(request, opts)
    end
  end

  defp default_providers do
    [
      {:grok, Pathfinder.LLM.Grok},
      {:ollama, Pathfinder.LLM.Ollama}
    ]
  end

  defp attempt(name, module, request, opts, breaker) do
    cond do
      not module.configured?(opts) ->
        {:cont, :miss}

      not allow?(breaker, name) ->
        {:cont, :miss}

      true ->
        handle_result(name, module.complete(request, opts), request, breaker)
    end
  end

  defp handle_result(name, {:ok, payload}, request, breaker) do
    case Validator.validate(request, payload) do
      {:ok, data} ->
        record(breaker, :record_success, name)
        {:halt, {:ok, %{provider: name, data: data}}}

      {:error, _reason} ->
        {:cont, :invalid}
    end
  end

  defp handle_result(_name, {:error, :not_configured}, _request, _breaker) do
    {:cont, :miss}
  end

  defp handle_result(name, {:error, _reason}, _request, breaker) do
    record(breaker, :record_failure, name)
    {:cont, :failed}
  end

  defp fallback(request, opts) do
    module = Keyword.get(opts, :fallback, Fallback)

    case module.complete(request, []) do
      {:ok, payload} ->
        case Validator.validate(request, payload) do
          {:ok, data} -> {:ok, %{provider: :fallback, data: data}}
          {:error, reason} -> {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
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
