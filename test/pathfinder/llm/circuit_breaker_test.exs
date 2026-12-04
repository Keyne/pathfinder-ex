defmodule Pathfinder.LLM.CircuitBreakerTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.CircuitBreaker

  test "opens after repeated failures and probes once the reset has passed" do
    name = breaker!()

    assert CircuitBreaker.allow?(name, :grok)
    assert :ok = CircuitBreaker.record_failure(name, :grok)
    assert CircuitBreaker.allow?(name, :grok)

    assert :ok = CircuitBreaker.record_failure(name, :grok)
    refute CircuitBreaker.allow?(name, :grok)

    Process.sleep(40)
    assert CircuitBreaker.allow?(name, :grok)
    refute CircuitBreaker.allow?(name, :grok)

    assert :ok = CircuitBreaker.record_success(name, :grok)
    assert CircuitBreaker.allow?(name, :grok)
  end

  defp breaker! do
    name = :"breaker_#{System.unique_integer([:positive])}"

    start_supervised!(
      Supervisor.child_spec(
        {CircuitBreaker, name: name, failure_threshold: 2, reset_ms: 30},
        id: name
      )
    )

    name
  end
end
