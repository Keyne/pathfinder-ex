defmodule Pathfinder.LLM.RetryTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.Retry

  test "retries a timeout once and returns the second result" do
    calls = :counters.new(1, [])

    fun = fn ->
      :counters.add(calls, 1, 1)
      if :counters.get(calls, 1) == 1, do: {:error, :timeout}, else: {:ok, :up}
    end

    assert {:ok, :up} = Retry.call(fun, retry_delay_ms: 0)
    assert :counters.get(calls, 1) == 2
  end

  test "retries a 5xx once and returns the second error" do
    calls = :counters.new(1, [])

    fun = fn ->
      :counters.add(calls, 1, 1)
      {:error, {:http_status, 503}}
    end

    assert {:error, {:http_status, 503}} = Retry.call(fun, retry_delay_ms: 0)
    assert :counters.get(calls, 1) == 2
  end

  test "does not retry a 4xx" do
    calls = :counters.new(1, [])

    fun = fn ->
      :counters.add(calls, 1, 1)
      {:error, {:http_status, 400}}
    end

    assert {:error, {:http_status, 400}} = Retry.call(fun, retry_delay_ms: 0)
    assert :counters.get(calls, 1) == 1
  end
end
