defmodule Pathfinder.GraphTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Catalog
  alias Pathfinder.Graph

  test "the shipped graph covers the catalog and is acyclic" do
    graph = Graph.default()
    assert MapSet.new(Map.keys(graph.requires)) == Catalog.ids()

    assert {:ok, order} = Graph.topo_sort(graph, Catalog.ids())
    assert length(order) == 100
    assert Graph.hours(graph, 9) == 30
  end

  test "parent_id is not copied in as a prerequisite" do
    rabbit = Catalog.fetch!(238)
    assert rabbit.name == "RabbitMQ"
    assert rabbit.parent_id == 177
    assert Graph.requires(Graph.default(), 238) == [204]
  end

  test "closure of React.js includes its learning prerequisites" do
    assert Graph.closure(Graph.default(), [9]) == MapSet.new([9, 7, 21, 22])
  end

  test "topological order puts prerequisites first and breaks ties by name" do
    assert {:ok, [21, 22, 7, 9]} = Graph.topo_sort(Graph.default(), [9, 7, 22, 21])
  end

  test "rejects a cycle" do
    raw = %{
      "skills" => [
        %{"id" => 7, "requires" => [9], "hours" => 1},
        %{"id" => 9, "requires" => [7], "hours" => 1}
      ]
    }

    assert {:error, :cycle} = build(raw, [7, 9])
  end

  test "rejects an unknown skill id" do
    raw = %{"skills" => [%{"id" => 999_999, "requires" => [], "hours" => 1}]}

    assert {:error, {:unknown_skills, [999_999]}} =
             Graph.build(raw, require_total: false, known_ids: Catalog.ids())
  end

  test "rejects a requirement that is not in the graph" do
    raw = %{"skills" => [%{"id" => 7, "requires" => [9], "hours" => 1}]}
    assert {:error, {:unknown_requirements, [{7, 9}]}} = build(raw, [7, 9])
  end

  test "rejects a partial graph when the catalog must be covered" do
    raw = %{"skills" => [%{"id" => 21, "requires" => [], "hours" => 8}]}

    assert {:error, {:missing_skills, [22]}} =
             Graph.build(raw, known_ids: MapSet.new([21, 22]), require_total: true)
  end

  test "rejects non positive hours, duplicates, and a bad shape" do
    assert {:error, {:invalid_hours, 21}} =
             build(%{"skills" => [%{"id" => 21, "requires" => [], "hours" => 0}]}, [21])

    duplicated = %{
      "skills" => [
        %{"id" => 21, "requires" => [], "hours" => 1},
        %{"id" => 21, "requires" => [], "hours" => 2}
      ]
    }

    assert {:error, {:duplicate_skills, [21]}} = build(duplicated, [21])
    assert {:error, :invalid_shape} = build(%{"skills" => [%{"id" => 21}]}, [21])
  end

  defp build(raw, ids) do
    Graph.build(raw, require_total: false, known_ids: MapSet.new(ids))
  end
end
