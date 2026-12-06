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
    refute prompt =~ "Return empty arrays"
  end

  test "a path with no held skills still asks for a full order" do
    prompt = Prompt.suggest([%{skill_id: 9, name: "React.js"}])

    assert prompt =~ "Skills already held: none."
    assert prompt =~ "Always return your preferred order"
  end
end
