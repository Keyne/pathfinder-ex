defmodule Pathfinder.LLM.CircuitBreaker do
  @moduledoc """
  Per-provider circuit breaker.

  `failure_threshold` transport failures open the circuit. It stays
  open for `reset_ms`, then allows one probe. A schema rejection is
  not a failure: the caller simply does not record it.
  """

  use GenServer

  defstruct threshold: 3, reset_ms: 30_000, circuits: %{}

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @spec allow?(atom()) :: boolean()
  def allow?(provider) when is_atom(provider), do: allow?(__MODULE__, provider)

  @spec allow?(GenServer.server(), atom()) :: boolean()
  def allow?(server, provider), do: GenServer.call(server, {:allow?, provider})

  @spec record_success(atom()) :: :ok
  def record_success(provider) when is_atom(provider), do: record_success(__MODULE__, provider)

  @spec record_success(GenServer.server(), atom()) :: :ok
  def record_success(server, provider), do: GenServer.call(server, {:success, provider})

  @spec record_failure(atom()) :: :ok
  def record_failure(provider) when is_atom(provider), do: record_failure(__MODULE__, provider)

  @spec record_failure(GenServer.server(), atom()) :: :ok
  def record_failure(server, provider), do: GenServer.call(server, {:failure, provider})

  @impl true
  def init(opts) do
    env = Application.get_env(:pathfinder, __MODULE__, [])

    {:ok,
     %__MODULE__{
       threshold: Keyword.get(opts, :failure_threshold, Keyword.get(env, :failure_threshold, 3)),
       reset_ms: Keyword.get(opts, :reset_ms, Keyword.get(env, :reset_ms, 30_000))
     }}
  end

  @impl true
  def handle_call({:allow?, provider}, _from, state) do
    circuit = Map.get(state.circuits, provider, fresh())
    {allowed, circuit} = decide(circuit, state.reset_ms)
    {:reply, allowed, put(state, provider, circuit)}
  end

  def handle_call({:success, provider}, _from, state) do
    {:reply, :ok, put(state, provider, fresh())}
  end

  def handle_call({:failure, provider}, _from, state) do
    circuit = Map.get(state.circuits, provider, fresh())
    failures = circuit.failures + 1

    circuit =
      if failures >= state.threshold do
        %{circuit | failures: failures, status: :open, opened_at: now(), probe: false}
      else
        %{circuit | failures: failures}
      end

    {:reply, :ok, put(state, provider, circuit)}
  end

  defp decide(%{status: :open, opened_at: opened_at} = circuit, reset_ms) do
    if now() - opened_at >= reset_ms do
      {true, %{circuit | status: :half_open, probe: true}}
    else
      {false, circuit}
    end
  end

  defp decide(%{status: :half_open, probe: true} = circuit, _reset_ms) do
    {false, circuit}
  end

  defp decide(circuit, _reset_ms), do: {true, circuit}

  defp fresh, do: %{failures: 0, status: :closed, opened_at: nil, probe: false}

  defp now, do: System.monotonic_time(:millisecond)

  defp put(state, provider, circuit) do
    %{state | circuits: Map.put(state.circuits, provider, circuit)}
  end
end
