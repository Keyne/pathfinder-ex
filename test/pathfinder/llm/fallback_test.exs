defmodule Pathfinder.LLM.FallbackTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.Fallback

  test "a react goal selects the web skills and not their whole taxonomy" do
    assert {:ok, payload} =
             Fallback.complete(
               %{purpose: :resolve_goal, goal: "Become a React developer", prompt: "x"},
               []
             )

    assert 9 in payload["skill_ids"]
    assert 7 in payload["skill_ids"]
    assert 21 in payload["skill_ids"]
    assert 22 in payload["skill_ids"]
  end

  test "javascript does not also select java" do
    assert {:ok, %{"skill_ids" => ids}} =
             Fallback.complete(
               %{purpose: :resolve_goal, goal: "Learn JavaScript", prompt: "x"},
               []
             )

    assert 7 in ids
    refute 56 in ids
  end

  test "a catalog name is enough, and an unknown goal falls back to git" do
    assert {:ok, %{"skill_ids" => ids}} =
             Fallback.complete(
               %{purpose: :resolve_goal, goal: "I want PostgreSQL", prompt: "x"},
               []
             )

    assert ids == [14]

    assert {:ok, %{"skill_ids" => [233], "note" => note}} =
             Fallback.complete(
               %{purpose: :resolve_goal, goal: "zzzz-no-such-skill", prompt: "x"},
               []
             )

    assert note =~ "Git"
  end

  test "explanations name a dependent skill and suggestions do not reorder" do
    assert {:ok, %{"steps" => steps}} =
             Fallback.complete(
               %{purpose: :explain_steps, skill_ids: [21, 9], prompt: "why"},
               []
             )

    html = Enum.find(steps, &(&1["skill_id"] == 21))
    assert html["why"] =~ "React.js"

    assert {:ok, %{"skip" => [21], "order" => [9, 21]}} =
             Fallback.complete(%{purpose: :suggest, skill_ids: [21, 9], prompt: "suggest"}, [])
  end
end
