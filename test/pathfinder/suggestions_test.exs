defmodule Pathfinder.SuggestionsTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Graph
  alias Pathfinder.Path
  alias Pathfinder.Profile
  alias Pathfinder.Suggestions

  setup do
    graph = Graph.default()
    {:ok, profile} = Profile.put_target(%Profile{}, 9)
    path = Path.build(profile, graph)
    ids = Enum.map(path.steps, & &1.skill_id)
    {:ok, graph: graph, profile: profile, ids: ids}
  end

  test "a skip marks the skill known and drops it from the closure", %{
    graph: graph,
    profile: profile,
    ids: ids
  } do
    assert 21 in ids
    review = Suggestions.review_skip(profile, ids, 21)
    assert review.status == :ok

    assert {:ok, updated} = Suggestions.apply_skip(profile, ids, 21)
    assert updated.skills[21].level == 2

    remaining = Path.build(updated, graph).steps |> Enum.map(& &1.skill_id)
    refute 21 in remaining
    assert 9 in remaining
    assert 22 in remaining
  end

  test "a skip of a skill that is already known or off the path is rejected", %{
    profile: profile,
    ids: ids
  } do
    off = Suggestions.review_skip(profile, ids, 14)
    assert off.status == :reject
    assert off.reason =~ "not on this path"

    {:ok, known} = Profile.put_skill(profile, 7, 2, 1)
    already = Suggestions.review_skip(known, ids, 7)
    assert already.status == :reject
    assert already.reason =~ "already at a working level"
    assert {:error, reason} = Suggestions.apply_skip(known, ids, 7)
    assert reason =~ "JavaScript"
  end

  test "a reorder that breaks a prerequisite edge is rejected and cites the edge", %{
    graph: graph,
    ids: ids
  } do
    illegal = [9 | Enum.reject(ids, &(&1 == 9))]
    assert {:error, reason} = Suggestions.review_order(graph, ids, illegal)
    assert reason =~ "React.js cannot come before JavaScript"
    assert reason =~ "React.js requires JavaScript"

    review = Suggestions.order_review(graph, ids, illegal)
    assert review.status == :reject
    assert review.reason == reason
  end

  test "an order of independent skills is accepted", %{graph: graph, ids: ids} do
    swapped = swap(ids, 22, 7)
    assert swapped != ids
    assert {:ok, ^swapped} = Suggestions.review_order(graph, ids, swapped)

    review = Suggestions.order_review(graph, ids, swapped)
    assert review.status == :ok
  end

  test "an order that drops or repeats a step is rejected", %{graph: graph, ids: ids} do
    assert {:error, message} = Suggestions.review_order(graph, ids, tl(ids))
    assert message =~ "Missing"
    assert message =~ "HTML"

    assert {:error, "The order lists a skill more than once."} =
             Suggestions.review_order(graph, ids, [21 | ids])
  end

  test "the current order and an empty proposal are not rejections", %{graph: graph, ids: ids} do
    assert {:ok, :none} = Suggestions.review_order(graph, ids, [])
    assert %{status: :unchanged} = Suggestions.order_review(graph, ids, ids)
  end

  defp swap(ids, left, right) do
    Enum.map(ids, fn
      ^left -> right
      ^right -> left
      other -> other
    end)
  end
end
