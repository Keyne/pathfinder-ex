defmodule Pathfinder.LearnersTest do
  use Pathfinder.DataCase, async: false

  alias Pathfinder.Learners
  alias Pathfinder.Progress

  test "stores the profile, gap edits, progress, and plan diff" do
    learner = Learners.current!()
    assert learner.goal_text == ""

    assert {:ok, learner} = Learners.update_learner(learner, %{name: "Ada", goal_text: "React"})
    assert {:ok, learner} = Learners.upsert_skill(learner, 7, 1, 2)
    assert {:ok, learner} = Learners.upsert_skill(learner, 7, 2, 3)
    assert {:ok, learner} = Learners.put_target(learner, 9)

    profile = Learners.to_profile(learner)
    assert profile.name == "Ada"
    assert profile.goal_text == "React"
    assert profile.skills[7] == %{level: 2, years: 3}
    assert MapSet.member?(profile.targets, 9)

    assert {:ok, learner} = Learners.exclude_skill(learner, 21)
    assert MapSet.member?(Learners.to_profile(learner).removed, 21)

    assert {:ok, learner} = Learners.include_skill(learner, 21)
    profile = Learners.to_profile(learner)
    assert MapSet.member?(profile.added, 21)
    refute MapSet.member?(profile.removed, 21)

    assert {:ok, learner} = Learners.mark_done(learner, 22)
    assert Learners.done_ids(learner) == [22]
    assert {:ok, learner} = Learners.unmark_topic(learner, 22, "css-selectors-and-cascade")
    refute 22 in Learners.done_ids(learner)
    keys = Learners.progress_keys(learner)
    refute {22, ""} in keys
    refute {22, "css-selectors-and-cascade"} in keys
    assert {22, "box-model-and-display"} in keys
    assert {:ok, learner} = Learners.unmark(learner, 22)
    assert Learners.done_ids(learner) == []
    assert Learners.progress_keys(learner) == []

    diff = Progress.diff([], [21, 22, 7, 9])
    assert {:ok, learner} = Learners.save_plan(learner, [21, 22, 7, 9], diff)
    assert learner.path_snapshot == [21, 22, 7, 9]
    assert learner.last_diff["added"] == [21, 22, 7, 9]
    assert learner.last_diff["unchanged"] == false

    assert {:ok, learner} = Learners.set_goal_provider(learner, :fallback, "matched React")
    assert learner.goal_provider == "fallback"

    assert {:ok, learner} =
             Learners.replace_explanations(learner, %{21 => "HTML comes first."}, :fallback)

    assert Learners.explanations_map(learner) == %{21 => "HTML comes first."}
    assert learner.explanation_provider == "fallback"

    assert {:ok, learner} = Learners.replace_targets(learner, [14])
    profile = Learners.to_profile(learner)
    assert profile.targets == MapSet.new([14])
    assert profile.added == MapSet.new()
    assert profile.removed == MapSet.new()
    assert Learners.explanations_map(learner) == %{}

    assert {:error, changeset} = Learners.upsert_skill(learner, 7, 9, 0)
    assert "must be less than or equal to 4" in errors_on(changeset).level
    assert {:error, changeset} = Learners.upsert_skill(learner, 999_999, 1, 0)
    assert "is not in the catalog" in errors_on(changeset).skill_id

    assert {:ok, learner} = Learners.delete_skill(learner, 7)
    refute Map.has_key?(Learners.to_profile(learner).skills, 7)
  end

  test "current! returns the same learner" do
    first = Learners.current!()
    second = Learners.current!()
    assert first.id == second.id
  end
end
