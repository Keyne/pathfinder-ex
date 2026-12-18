defmodule Pathfinder.LLM.CircuitRetryTest do
  use ExUnit.Case, async: false

  alias Pathfinder.LLM.CircuitBreaker
  alias Pathfinder.LLM.Grok
  alias Pathfinder.LLM.Router

  @request %{purpose: :resolve_goal, prompt: "react", goal: "Become a React developer"}

  test "a 500 that succeeds on retry does not record a circuit failure" do
    name = breaker!(1)
    calls = counter()

    http = fn _req ->
      n = bump(calls)

      if n == 1 do
        {:ok, %{status: 500, body: %{}}}
      else
        {:ok, openai_ok()}
      end
    end

    assert {:ok, %{provider: :grok, data: %{skill_ids: [9]}}} =
             Router.complete(@request, grok_opts(http, name))

    assert CircuitBreaker.allow?(name, :grok)
    assert Agent.get(calls, & &1) == 2
  end

  test "a 500 that fails on retry records one circuit failure and falls over" do
    name = breaker!(2)
    calls = counter()

    http = fn _req ->
      bump(calls)
      {:ok, %{status: 500, body: %{}}}
    end

    assert {:ok, %{provider: :fallback, reason: :http}} =
             Router.complete(@request, grok_opts(http, name))

    assert Agent.get(calls, & &1) == 2
    assert CircuitBreaker.allow?(name, :grok)

    assert {:ok, %{provider: :fallback, reason: :http}} =
             Router.complete(@request, grok_opts(http, name))

    refute CircuitBreaker.allow?(name, :grok)
    assert Agent.get(calls, & &1) == 4
  end

  test "a 400 fails immediately without a retry" do
    name = breaker!(3)
    calls = counter()

    http = fn _req ->
      bump(calls)
      {:ok, %{status: 400, body: %{}}}
    end

    assert {:ok, %{provider: :fallback, reason: :http}} =
             Router.complete(@request, grok_opts(http, name))

    assert Agent.get(calls, & &1) == 1
  end

  defp grok_opts(http, breaker) do
    [
      providers: [{:grok, Grok}],
      provider_opts: %{
        grok: [
          api_key: "test-key",
          http: http,
          timeout_ms: 1_000,
          retry_delay_ms: 0
        ]
      },
      breaker: breaker
    ]
  end

  defp openai_ok do
    %{
      status: 200,
      body: %{"choices" => [%{"message" => %{"content" => ~s({"skill_ids":[9],"note":"ok"})}}]}
    }
  end

  defp breaker!(threshold) do
    name = :"retry_breaker_#{System.unique_integer([:positive])}"

    start_supervised!(
      Supervisor.child_spec(
        {CircuitBreaker, name: name, failure_threshold: threshold, reset_ms: 60_000},
        id: name
      )
    )

    name
  end

  defp counter, do: start_supervised!({Agent, fn -> 0 end})

  defp bump(agent) do
    Agent.get_and_update(agent, fn n -> {n + 1, n + 1} end)
  end
end
