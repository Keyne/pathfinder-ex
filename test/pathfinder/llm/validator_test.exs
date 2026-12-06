defmodule Pathfinder.LLM.ValidatorTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Graph
  alias Pathfinder.LLM.Validator
  alias Pathfinder.Suggestions

  test "resolve_goal accepts known ids and rejects invented ones" do
    request = %{purpose: :resolve_goal, prompt: "react"}

    assert {:ok, %{skill_ids: [9], note: "react"}} =
             Validator.validate(request, %{"skill_ids" => [9], "note" => "react"})

    assert {:error, {:unknown_skills, [999_999]}} =
             Validator.validate(request, %{"skill_ids" => [9, 999_999]})

    assert {:ok, %{skill_ids: [9]}} =
             Validator.validate(request, %{"skill_ids" => ["9", 9.0]})

    assert {:error, :malformed_json} =
             Validator.validate(request, %{"skill_ids" => ["9abc"]})

    assert {:error, :empty_skills} = Validator.validate(request, %{"skill_ids" => []})
  end

  test "explain_steps stays on the path" do
    request = %{purpose: :explain_steps, prompt: "why", skill_ids: [21, 9]}

    assert {:ok, %{reasons: %{21 => "First."}}} =
             Validator.validate(request, %{
               "steps" => [%{"skill_id" => 21, "why" => " First. "}]
             })

    assert {:error, {:unknown_skills, [999_999]}} =
             Validator.validate(request, %{
               "steps" => [%{"skill_id" => 999_999, "why" => "nope"}]
             })

    assert {:error, {:skills_not_on_path, [7]}} =
             Validator.validate(request, %{
               "steps" => [%{"skill_id" => 7, "why" => "off the path"}]
             })
  end

  test "suggest rejects ids that are not on the path" do
    request = %{purpose: :suggest, prompt: "skip", skill_ids: [21, 9]}

    assert {:ok, %{skip: [21], order: [], note: nil}} =
             Validator.validate(request, %{"skip" => [21], "order" => []})

    assert {:error, {:unknown_skills, [999_999]}} =
             Validator.validate(request, %{"skip" => [999_999], "order" => []})

    assert {:ok, %{skip: [21], dropped: [999_999], order: [21]}} =
             Validator.validate(request, %{"skip" => [21, "999999"], "order" => [21, 999_999]})
  end

  test "suggest objects keep confidence and reason, and a bad order is still refused" do
    request = %{purpose: :suggest, prompt: "skip", skill_ids: [21, 22, 9]}

    assert {:ok, data} =
             Validator.validate(request, %{
               "skip" => [
                 %{
                   "skill_id" => 21,
                   "confidence" => " High ",
                   "reason" => " Three years of JavaScript covers HTML. "
                 },
                 %{
                   "skill_id" => "22",
                   "confidence" => "medium",
                   "reason" => "CSS comes with that."
                 }
               ],
               "order" => [9, 21, 22],
               "order_reason" => " React first. ",
               "note" => "Skip the basics."
             })

    assert data.skip == [21, 22]

    assert data.skip_reasons[21] == %{
             confidence: "high",
             reason: "Three years of JavaScript covers HTML."
           }

    assert data.skip_reasons[22].confidence == "medium"
    assert data.order == [9, 21, 22]
    assert data.order_reason == "React first."
    assert data.note == "Skip the basics."

    review = Suggestions.order_review(Graph.default(), [21, 22, 9], data.order)
    assert review.status == :reject
    assert review.reason =~ "React.js cannot come before"
    assert review.reason =~ "requires"
  end

  test "suggestion prose uses skill names instead of raw ids" do
    request = %{purpose: :suggest, prompt: "skip", skill_ids: [21, 22, 9]}

    assert {:ok, data} =
             Validator.validate(request, %{
               "skip" => [
                 %{"skill_id" => 21, "confidence" => "high", "reason" => "Skip 21"}
               ],
               "order" => [21, 22, 9],
               "order_reason" => "Keep 22 before 9",
               "note" => "Skips for 21 and 22 based on JS profile. Still 3 years and 10 hours."
             })

    assert data.note ==
             "Skips for HTML and CSS based on JS profile. Still 3 years and 10 hours."

    assert data.order_reason == "Keep CSS before React.js"
    assert data.skip_reasons[21].reason == "Skip HTML"
    assert data.order == [21, 22, 9]
    assert data.skip == [21]
  end

  test "a skip object without a skill id is rejected" do
    request = %{purpose: :suggest, prompt: "skip", skill_ids: [21]}

    assert {:error, :malformed_json} =
             Validator.validate(request, %{"skip" => [%{"reason" => "no id"}], "order" => []})
  end
end
