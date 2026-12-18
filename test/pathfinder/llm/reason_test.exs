defmodule Pathfinder.LLM.ReasonTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.Reason

  test "fallback sentences stay plain" do
    assert Reason.text(:fallback, :timeout) =~ "timed out"
    assert Reason.text(:fallback, :rate_limit) =~ "rate-limited"
    assert Reason.text(:grok, nil) == nil
  end

  test "go deeper failures never include raw terms" do
    reasons = [
      :timeout,
      :open_circuit,
      :http,
      :rate_limit,
      :invalid,
      :malformed_json,
      :outage,
      :unconfigured,
      {:http_status, 500},
      {:http_status, 429},
      {:http_status, 400},
      {:exit, {:timeout, {Task, :await, 1}}},
      {:unknown_skills, [999]},
      %{unexpected: true}
    ]

    Enum.each(reasons, fn reason ->
      text = Reason.deepen(reason)
      assert String.starts_with?(text, "Couldn't go deeper because ")
      refute text =~ inspect(reason)
      refute text =~ "%{"
      refute text =~ "{:"
    end)
  end
end
