defmodule Pathfinder.LLM.ValidatorTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.Validator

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
end
