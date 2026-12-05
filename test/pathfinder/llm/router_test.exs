defmodule Pathfinder.LLM.RouterTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.CircuitBreaker
  alias Pathfinder.LLM.Router
  alias Pathfinder.LLM.Scripted

  @request %{purpose: :resolve_goal, prompt: "react", goal: "Become a React developer"}

  test "uses the first provider when its JSON names real skills" do
    assert {:ok, %{provider: :grok, data: %{skill_ids: [9]}}} =
             Router.complete(
               @request,
               router_opts(grok: {:ok, %{"skill_ids" => [9], "note" => "ok"}})
             )
  end

  test "a timeout falls through to the next provider" do
    opts =
      router_opts(
        grok: {:error, :timeout},
        ollama: {:ok, %{"skill_ids" => [14], "note" => "db"}}
      )

    assert {:ok, %{provider: :ollama, data: %{skill_ids: [14]}}} = Router.complete(@request, opts)
  end

  test "http 500 and malformed JSON land on the deterministic fallback" do
    opts =
      router_opts(
        grok: {:error, {:http_status, 500}},
        ollama: {:error, :malformed_json}
      )

    assert {:ok, %{provider: :fallback, data: %{skill_ids: ids}}} =
             Router.complete(@request, opts)

    assert 9 in ids
  end

  test "an invented skill id is rejected and does not open the circuit" do
    name = breaker!(10)
    calls = counter()

    opts =
      router_opts(
        grok: fn ->
          bump(calls)
          {:ok, %{"skill_ids" => [999_999]}}
        end,
        breaker: name
      )

    assert {:ok, %{provider: :fallback}} = Router.complete(@request, opts)
    assert {:ok, %{provider: :fallback}} = Router.complete(@request, opts)
    assert Agent.get(calls, & &1) == 2
    assert CircuitBreaker.allow?(name, :grok)
  end

  test "repeated timeouts open the circuit and the next call skips that provider" do
    name = breaker!(2)
    calls = counter()

    opts =
      router_opts(
        grok: fn ->
          bump(calls)
          {:error, :timeout}
        end,
        breaker: name
      )

    assert {:ok, %{provider: :fallback}} = Router.complete(@request, opts)
    assert {:ok, %{provider: :fallback}} = Router.complete(@request, opts)
    assert {:ok, %{provider: :fallback}} = Router.complete(@request, opts)
    assert Agent.get(calls, & &1) == 2
    refute CircuitBreaker.allow?(name, :grok)
  end

  test "a timeout is named when the fallback answers" do
    opts = router_opts(grok: {:error, :timeout}, ollama: [configured: false])

    assert {:ok, %{provider: :fallback, reason: :timeout}} = Router.complete(@request, opts)
  end

  test "http 500 is named and malformed JSON does not open the circuit" do
    name = breaker!(3)

    opts =
      router_opts(
        grok: {:error, {:http_status, 500}},
        ollama: {:error, :malformed_json},
        breaker: name
      )

    assert {:ok, %{provider: :fallback, reason: :http}} = Router.complete(@request, opts)
    assert CircuitBreaker.allow?(name, :ollama)
  end

  test "an open circuit accepts the provider again after the cooldown" do
    name = breaker!(2, 30)
    calls = counter()

    fail = fn ->
      bump(calls)
      {:error, :timeout}
    end

    succeed = fn ->
      bump(calls)
      {:ok, %{"skill_ids" => [9], "note" => "back"}}
    end

    assert {:ok, %{provider: :fallback, reason: :timeout}} =
             Router.complete(@request, router_opts(grok: fail, breaker: name))

    assert {:ok, %{provider: :fallback, reason: :timeout}} =
             Router.complete(@request, router_opts(grok: fail, breaker: name))

    assert {:ok, %{provider: :fallback, reason: :open_circuit}} =
             Router.complete(@request, router_opts(grok: fail, breaker: name))

    assert Agent.get(calls, & &1) == 2

    Process.sleep(40)

    assert {:ok, %{provider: :grok, data: %{skill_ids: [9]}}} =
             Router.complete(@request, router_opts(grok: succeed, breaker: name))
  end

  test "an unconfigured provider is skipped" do
    opts = [
      providers: [{:grok, Scripted}, {:ollama, Scripted}],
      provider_opts: %{
        grok: [configured: false],
        ollama: [configured: false]
      },
      breaker: breaker!(3)
    ]

    assert {:ok, %{provider: :fallback, data: %{skill_ids: ids}}} =
             Router.complete(@request, opts)

    assert 9 in ids
  end

  defp router_opts(settings) do
    grok = Keyword.get(settings, :grok, {:error, :not_configured})
    ollama = Keyword.get(settings, :ollama, configured: false)
    breaker = Keyword.get(settings, :breaker) || breaker!(3)

    [
      providers: [{:grok, Scripted}, {:ollama, Scripted}],
      provider_opts: %{
        grok: provider_opts(grok),
        ollama: provider_opts(ollama)
      },
      breaker: breaker
    ]
  end

  defp provider_opts(configured: false), do: [configured: false]

  defp provider_opts(fun) when is_function(fun, 0), do: [respond: fun]

  defp provider_opts(result), do: [respond: fn -> result end]

  defp breaker!(threshold, reset_ms \\ 60_000) do
    name = :"router_breaker_#{System.unique_integer([:positive])}"

    spec =
      Supervisor.child_spec(
        {CircuitBreaker, name: name, failure_threshold: threshold, reset_ms: reset_ms},
        id: name
      )

    start_supervised!(spec)
    name
  end

  defp counter do
    start_supervised!({Agent, fn -> 0 end})
  end

  defp bump(agent), do: Agent.update(agent, &(&1 + 1))
end
