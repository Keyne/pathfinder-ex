defmodule Pathfinder.LLM.PromptTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.Prompt

  test "the advisor prompt asks for profile skips and always asks for an order" do
    steps = [
      %{skill_id: 21, name: "HTML"},
      %{skill_id: 22, name: "CSS"},
      %{skill_id: 9, name: "React.js"}
    ]

    prompt =
      Prompt.suggest(steps, %{
        name: "Ada",
        goal: "Become a React developer",
        held: [%{name: "JavaScript", level: 2, years: 3}]
      })

    assert prompt =~ "Learner: Ada"
    assert prompt =~ "Become a React developer"
    assert prompt =~ "JavaScript, working, 3 years"
    assert prompt =~ "HTML (json id 21)"
    assert prompt =~ "Never write a numeric skill id"
    assert prompt =~ "confidence"
    assert prompt =~ "order_reason"
    assert prompt =~ "three years of JavaScript usually covers HTML and CSS"
    assert prompt =~ "even when you agree with the current order"
    assert prompt =~ "cites that edge"
    assert prompt =~ "Prompt-Version: suggest.v1"
    refute prompt =~ "Return empty arrays"
  end

  test "each prompt carries its version id" do
    assert Prompt.version(:resolve_goal) == "resolve_goal.v1"
    assert Prompt.resolve_goal("Learn React") =~ "Prompt-Version: resolve_goal.v1"
    assert Prompt.explain([%{skill_id: 9, name: "React.js"}]) =~ "Prompt-Version: explain.v1"

    assert Prompt.deepen(%{
             skill: "HTML",
             breadcrumb: "HTML",
             summary: "docs",
             depth: 2,
             ancestors: [],
             siblings: []
           }) =~ "Prompt-Version: deepen.v1"

    assert Prompt.book_outline("Learn jazz piano") =~ "Prompt-Version: book_outline.v1"

    expand = Prompt.book_expand(%{level: 3, title: "ii-V-I", summary: "shells"})
    assert expand =~ "Prompt-Version: book_expand.v4"
    assert expand =~ "Never invent archival details"
    assert expand =~ "still preserved"
    assert expand =~ "must not contradict"
    assert expand =~ "Do not repeat a word twice in a row"
    assert expand =~ "Verify concrete facts before writing"
    assert expand =~ "G7 is G–B–D–F"
    assert expand =~ "stays bound"
    assert expand =~ "Never repeat Level 2's check question"
    assert expand =~ "Nuances appear once the basic skeleton is in place"
  end

  test "a path with no held skills still asks for a full order" do
    prompt = Prompt.suggest([%{skill_id: 9, name: "React.js"}])

    assert prompt =~ "Skills already held: none."
    assert prompt =~ "Always return your preferred order"
  end
end
