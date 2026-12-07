defmodule Pathfinder.TopicsTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Graph
  alias Pathfinder.Path
  alias Pathfinder.Profile
  alias Pathfinder.Suggestions
  alias Pathfinder.Topics
  alias Pathfinder.Topics.Node

  test "every skill's subtopics sum to its hours" do
    assert :ok = Topics.audit()

    graph = Graph.default()

    Enum.each(graph.hours, fn {id, hours} ->
      nodes = Topics.tree(id)
      assert length(nodes) in 3..16
      assert Enum.sum(Enum.map(nodes, & &1.hours)) == hours
      assert is_binary(Topics.skill_summary(id))
      assert Enum.all?(nodes, &valid_topic?/1)
    end)
  end

  test "every node links to English Wikipedia, broad article first" do
    graph = Graph.default()

    Enum.each(graph.hours, fn {id, _hours} ->
      assert_wiki(Topics.skill_links(id))
      Enum.each(Topics.tree(id), &assert_node_wiki/1)
    end)
  end

  test "subtopic summaries are specific, not a shared template" do
    banned = [
      "the terms, one small example",
      "memorizing the term",
      "on this path is learned in parts",
      "Work one example by hand"
    ]

    graph = Graph.default()

    Enum.each(graph.hours, fn {id, _hours} ->
      assert_specific(Topics.skill_summary(id), banned)
      assert_specific(Topics.skill_detail(id), banned)
      Enum.each(Topics.tree(id), &assert_node_copy(&1, banned))
    end)

    css = Topics.tree(22)
    selectors = hd(css)
    assert selectors.name == "Selectors and the cascade"
    assert selectors.summary =~ "Specificity"
    refute selectors.summary =~ "the terms"
  end

  test "the demo path skills follow a book-sized outline" do
    for id <- [21, 22, 7, 9, 57] do
      nodes = Topics.tree(id)
      assert length(nodes) in 8..15
      assert Enum.all?(nodes, &(length(&1.topics) in 2..6))
      assert Topics.skill_sources(id) != []
      assert Enum.all?(Topics.skill_sources(id), &(&1.kind in ["book", "docs", "spec", "course"]))
    end

    assert Graph.default().hours[21] == 24
    assert Graph.default().hours[22] == 24
  end

  test "the demo skills include a third level with summaries" do
    for id <- [21, 22, 9, 75, 92, 57] do
      nodes = Topics.tree(id)

      assert Enum.all?(nodes, fn node ->
               node.topics != [] and Enum.all?(node.topics, &valid_topic?/1)
             end)

      first = hd(hd(nodes).topics)
      assert first.summary =~ "."
      assert is_nil(first.hours)
    end
  end

  test "path indexes follow position and renumber when a skill leaves" do
    graph = Graph.default()
    path = Path.build(target!(9), graph)
    html = hd(path.steps)

    assert html.index == "1"
    assert html.name == "HTML"
    assert hd(html.topics).index == "1.1"
    assert hd(html.topics).name == "Document structure and metadata"
    assert Enum.at(html.topics, 1).name == "Text and semantics"
    assert length(html.topics) >= 8
    assert Enum.sum(Enum.map(html.topics, & &1.hours)) == html.hours

    css = Enum.find(path.steps, &(&1.skill_id == 22))
    assert css.index == "2"
    assert hd(css.topics).index == "2.1"
    assert hd(css.topics).name == "Selectors and the cascade"

    {:ok, skipped} = Suggestions.apply_skip(target!(9), Enum.map(path.steps, & &1.skill_id), 21)
    again = Path.build(skipped, graph)
    css = Enum.find(again.steps, &(&1.skill_id == 22))
    assert css.index == "1"
    assert hd(css.topics).index == "1.1"
  end

  test "scaled topic hours still sum to the adjusted skill" do
    graph = Graph.default()
    {:ok, beginner} = Profile.put_skill(target!(9), 7, 1, 0)
    path = Path.build(beginner, graph)
    js = Enum.find(path.steps, &(&1.skill_id == 7))

    assert js.hours == 20
    assert Enum.sum(Enum.map(js.topics, & &1.hours)) == 20
  end

  test "indexes and keys stay recursive at depth 3" do
    nodes = [
      %Node{
        slug: "a",
        name: "A",
        hours: 4,
        topics: [
          %Node{
            slug: "a1",
            name: "A1",
            hours: 3,
            topics: [
              %Node{slug: "a1a", name: "A1a", hours: 1, topics: []},
              %Node{slug: "a1b", name: "A1b", hours: 2, topics: []}
            ]
          },
          %Node{slug: "a2", name: "A2", hours: 1, topics: []}
        ]
      }
    ]

    keyed = with_keys(nodes, "")
    [root] = Topics.index(keyed, "1")

    assert root.index == "1.1"
    assert hd(root.topics).index == "1.1.1"
    assert Enum.at(root.topics, 1).index == "1.1.2"
    assert Topics.leaf_keys(keyed) == ["a/a1/a1a", "a/a1/a1b", "a/a2"]

    [scaled] = Topics.scale(keyed, 5)
    assert scaled.hours == 5
    assert Enum.sum(Enum.map(scaled.topics, & &1.hours)) == 5
    assert Enum.sum(leaf_hours(scaled)) == 5
  end

  defp assert_node_wiki(node) do
    assert_wiki(node.links)
    Enum.each(node.topics, &assert_node_wiki/1)
  end

  defp assert_wiki(links) do
    assert length(links) in 2..4

    Enum.each(links, fn link ->
      assert is_binary(link.title) and link.title != ""
      assert link.url =~ ~r/^https:\/\/en\.wikipedia\.org\/wiki\/[^#?\s]+$/
    end)
  end

  defp assert_node_copy(node, banned) do
    assert_specific(node.summary, banned)
    assert_specific(node.detail, banned)
    Enum.each(node.topics, &assert_node_copy(&1, banned))
  end

  defp assert_specific(text, banned) do
    assert is_binary(text) and text != ""

    Enum.each(banned, fn phrase ->
      refute text =~ phrase
    end)
  end

  defp valid_topic?(node) do
    is_binary(node.summary) and node.summary != "" and is_binary(node.name) and node.name != ""
  end

  defp with_keys(nodes, prefix) do
    Enum.map(nodes, fn node ->
      key = if prefix == "", do: node.slug, else: prefix <> "/" <> node.slug
      %{node | key: key, topics: with_keys(node.topics, key)}
    end)
  end

  defp leaf_hours(%Node{topics: []}), do: []

  defp leaf_hours(%Node{topics: topics}) do
    Enum.flat_map(topics, fn
      %Node{topics: []} = leaf -> [leaf.hours]
      child -> leaf_hours(child)
    end)
  end

  defp target!(id) do
    {:ok, profile} = Profile.put_target(%Profile{}, id)
    profile
  end
end
