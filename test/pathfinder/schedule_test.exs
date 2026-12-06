defmodule Pathfinder.ScheduleTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Graph
  alias Pathfinder.Path
  alias Pathfinder.Path.Step
  alias Pathfinder.Profile
  alias Pathfinder.Schedule
  alias Pathfinder.Topics.Node

  setup do
    {:ok, graph: Graph.default()}
  end

  test "demo path links subtopics and skips a known prerequisite", %{graph: graph} do
    {:ok, profile} = Profile.put_skill(target!(9), 7, 2, 3)
    path = Path.build(profile, graph)
    sheet = Schedule.build(path, graph)

    assert sheet.total_hours == 56
    assert sheet.total_weeks == 6
    assert Enum.map(sheet.rows, & &1.wbs) == ["1", "2", "3"]

    html = hd(sheet.rows)
    assert html.summary?
    assert html.predecessors == []
    assert html.start_week == 1
    assert html.finish_week == 1
    assert Enum.map(html.children, & &1.wbs) == ["1.1", "1.2", "1.3", "1.4"]
    assert Enum.map(html.children, & &1.predecessors) == [[], ["1.1"], ["1.2"], ["1.3"]]
    assert hd(html.children).start_hour == 0
    assert List.last(html.children).finish_hour == 10

    css = Enum.at(sheet.rows, 1)
    assert hd(css.children).predecessors == ["1.4"]
    assert hd(css.children).start_week == 2
    assert List.last(css.children).finish_hour == 26
    assert css.finish_week == 3

    react = Enum.at(sheet.rows, 2)
    assert hd(react.children).predecessors == ["1.4", "2.4"]
    assert react.start_hour == 26
    assert react.finish_week == 6
    refute Enum.any?(sheet.rows, &(&1.skill_id == 7))
  end

  test "a nested topic follows the previous leaf, and an off-path prerequisite is omitted", %{
    graph: graph
  } do
    path = %Path{
      steps: [nested_html(), css_only()],
      total_hours: 10,
      weeks_at_ten_hours: 1
    }

    sheet = Schedule.build(path, graph)
    html = hd(sheet.rows)
    group = hd(html.children)
    assert group.summary?
    assert group.wbs == "1.1"

    assert Enum.map(group.children, &{&1.wbs, &1.predecessors}) == [
             {"1.1.1", []},
             {"1.1.2", ["1.1.1"]}
           ]

    assert group.start_hour == 0
    assert group.finish_hour == 4

    css = Enum.at(sheet.rows, 1)
    assert hd(css.children).predecessors == ["1.2"]
    assert hd(css.children).start_hour == 6
  end

  test "bars sit on the week span", %{graph: graph} do
    path = Path.build(target!(21), graph)
    sheet = Schedule.build(path, graph)
    html = hd(sheet.rows)
    bar = Schedule.bar(hd(html.children), sheet)

    assert bar.left == 0.0
    assert bar.width > 0
    assert bar.width < 100
  end

  defp nested_html do
    %Step{
      skill_id: 21,
      name: "HTML",
      hours: 6,
      index: "1",
      topics: [
        %Node{
          slug: "a",
          name: "Group",
          hours: 4,
          key: "a",
          index: "1.1",
          topics: [
            %Node{slug: "a1", name: "A1", hours: 2, key: "a/a1", index: "1.1.1", topics: []},
            %Node{slug: "a2", name: "A2", hours: 2, key: "a/a2", index: "1.1.2", topics: []}
          ]
        },
        %Node{slug: "b", name: "Tail", hours: 2, key: "b", index: "1.2", topics: []}
      ]
    }
  end

  defp css_only do
    %Step{
      skill_id: 22,
      name: "CSS",
      hours: 4,
      index: "2",
      topics: [
        %Node{slug: "c", name: "Selectors", hours: 4, key: "c", index: "2.1", topics: []}
      ]
    }
  end

  defp target!(id) do
    {:ok, profile} = Profile.put_target(%Profile{}, id)
    profile
  end
end
