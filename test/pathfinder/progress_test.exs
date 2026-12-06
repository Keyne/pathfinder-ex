defmodule Pathfinder.ProgressTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Graph
  alias Pathfinder.Path
  alias Pathfinder.Profile
  alias Pathfinder.Progress

  setup do
    graph = Graph.default()
    react = Path.build(target!(9), graph)
    {:ok, graph: graph, react: react}
  end

  test "marking a step done reveals the next one", %{react: react} do
    progress = react |> Progress.from_path([]) |> Progress.mark(21)

    assert progress.completed == 1
    assert progress.total == 4
    assert progress.next.skill_id == 22
    assert progress.next.name == "CSS"

    done = progress |> Progress.mark(22) |> Progress.mark(7) |> Progress.mark(9)
    assert done.next == nil
    assert done.completed == 4

    assert Progress.mark(done, 999_999).completed == 4
    assert Progress.unmark(done, 9).next.skill_id == 9
  end

  test "changing the goal replans and keeps finished skills that remain", %{
    graph: graph,
    react: react
  } do
    previous = Enum.map(react.steps, & &1.skill_id)
    {:ok, profile} = Profile.put_target(%Profile{}, 22)
    css_path = Path.build(profile, graph)

    {progress, diff} = Progress.replan(previous, css_path, [21])

    assert Enum.map(progress.steps, & &1.skill_id) == [21, 22]
    assert progress.next.skill_id == 22
    assert MapSet.member?(progress.done, 21)
    assert diff.removed == [7, 9]
    assert diff.added == []
    refute diff.order_changed
    refute diff.unchanged
  end

  test "a different goal adds and removes steps", %{graph: graph, react: react} do
    previous = Enum.map(react.steps, & &1.skill_id)
    django = Path.build(target!(57), graph)
    {_progress, diff} = Progress.replan(previous, django, [])

    assert Enum.map(django.steps, & &1.skill_id) == [75, 92, 57]
    assert diff.added == [75, 92, 57]
    assert diff.removed == [21, 22, 7, 9]
  end

  test "a single subtopic is the next step and only its hours drop", %{react: react} do
    progress = Progress.from_path(react, [])
    html = hd(progress.steps)
    first = hd(html.topics)

    assert progress.next_topic.index == "1.1"
    assert progress.next_topic.name == "Document structure & semantic elements"

    marked = Progress.mark_topic(progress, 21, first.key)
    refute MapSet.member?(marked.done, 21)
    assert marked.next_topic.index == "1.2"
    assert Progress.remaining_hours(marked) == react.total_hours - first.hours

    finished = Progress.mark(marked, 21)
    assert MapSet.member?(finished.done, 21)
    assert finished.next.skill_id == 22
    assert finished.next_topic.index == "2.1"
    assert finished.next_topic.name == "CSS selectors & cascade"

    reopened = Progress.unmark_topic(finished, 21, first.key)
    refute MapSet.member?(reopened.done, 21)
    assert reopened.next_topic.key == first.key
  end

  test "diff notices a shared order change and an unchanged plan" do
    changed = Progress.diff([1, 2, 3], [1, 3, 2])
    assert changed.order_changed
    assert changed.added == []
    assert changed.removed == []
    refute changed.unchanged

    same = Progress.diff([21, 22, 7], [21, 22, 7])
    assert same.unchanged
  end

  defp target!(id) do
    {:ok, profile} = Profile.put_target(%Profile{}, id)
    profile
  end
end
