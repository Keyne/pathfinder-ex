defmodule Pathfinder.PathTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Graph
  alias Pathfinder.Path
  alias Pathfinder.Profile

  setup do
    {:ok, graph: Graph.default()}
  end

  test "prerequisites come first and the total is the sum of base hours", %{graph: graph} do
    path = Path.build(target!(9), graph)
    assert Enum.map(path.steps, & &1.skill_id) == [21, 22, 7, 9]
    assert Enum.map(path.steps, & &1.name) == ["HTML", "CSS", "JavaScript", "React.js"]
    assert path.total_hours == 24 + 24 + 40 + 30
    assert path.weeks_at_ten_hours == 12
  end

  test "a beginner level cuts the hours, and experience cuts them further", %{graph: graph} do
    {:ok, beginner} = Profile.put_skill(target!(9), 7, 1, 0)
    path = Path.build(beginner, graph)
    js = Enum.find(path.steps, &(&1.skill_id == 7))
    assert js.hours == 20
    assert path.total_hours == 24 + 24 + 20 + 30

    {:ok, experienced} = Profile.put_skill(target!(9), 7, 1, 2)
    path = Path.build(experienced, graph)
    js = Enum.find(path.steps, &(&1.skill_id == 7))
    assert js.hours == 16
  end

  test "a working skill is left off the path", %{graph: graph} do
    {:ok, profile} = Profile.put_skill(target!(9), 7, 2, 3)
    path = Path.build(profile, graph)

    assert Enum.map(path.steps, & &1.skill_id) == [21, 22, 9]
    assert path.total_hours == 24 + 24 + 30
  end

  test "a valid custom order replaces the default tie break", %{graph: graph} do
    path = Path.build(target!(9), graph, order: [21, 7, 22, 9])
    assert Enum.map(path.steps, & &1.skill_id) == [21, 7, 22, 9]

    illegal = Path.build(target!(9), graph, order: [9, 21, 22, 7])
    assert Enum.map(illegal.steps, & &1.skill_id) == [21, 22, 7, 9]
  end

  test "an empty target list is an empty path", %{graph: graph} do
    path = Path.build(%Profile{}, graph)
    assert path.steps == []
    assert path.total_hours == 0
    assert path.weeks_at_ten_hours == 0
  end

  defp target!(id) do
    {:ok, profile} = Profile.put_target(%Profile{}, id)
    profile
  end
end
