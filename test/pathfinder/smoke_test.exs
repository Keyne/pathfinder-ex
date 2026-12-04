defmodule Pathfinder.SmokeTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Smoke

  test "a missing key prints instructions and does not invent a completion" do
    assert {:error, :missing_key, message} = Smoke.run(api_key: nil)
    assert message =~ "XAI_API_KEY"
    assert message =~ "does not invent"
    refute message =~ "Catalog check: passed"
  end

  test "a stubbed Grok response is validated and the key is not printed" do
    key = "test-key-should-not-appear"
    calls = :counters.new(1, [])

    http = fn req ->
      :counters.add(calls, 1, 1)

      assert req.headers
             |> Enum.any?(fn {name, value} -> name == "authorization" and value =~ key end)

      body =
        if :counters.get(calls, 1) == 1 do
          ~s({"skill_ids": ["9"], "note": "react"})
        else
          ~s({"skip": ["21"], "order": [], "note": "skip html"})
        end

      {:ok, %{status: 200, body: openai(body)}}
    end

    assert {:ok, message} = Smoke.run(api_key: key, http: http, timeout_ms: 1_000)
    assert message =~ "React.js (9)"
    assert message =~ "Catalog check: passed"
    assert message =~ "HTML (21)"
    refute message =~ key
  end

  test "unknown skill ids fail the smoke check" do
    http = fn _req ->
      {:ok, %{status: 200, body: openai(~s({"skill_ids": [999999], "note": "nope"}))}}
    end

    assert {:error, {:unknown_skills, [999_999]}, message} =
             Smoke.run(api_key: "test-key", http: http, timeout_ms: 1_000)

    assert message =~ "Unknown skill ids"
    refute message =~ "Catalog check: passed"
  end

  defp openai(content) do
    %{"choices" => [%{"message" => %{"content" => content}}]}
  end
end
