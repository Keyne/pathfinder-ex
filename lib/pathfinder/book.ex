defmodule Pathfinder.Book do
  @moduledoc """
  Builds a book tree from a catalog path or a subject outline.

  Chapters follow the deterministic path when the goal matched catalog
  skills. A general subject uses the outline chapters instead. Summaries
  start at Level 1. Expansion writes a longer article on the same node.
  """

  alias Pathfinder.Book.Fallback
  alias Pathfinder.Catalog
  alias Pathfinder.Topics
  alias Pathfinder.Topics.Deepen

  @type node_seed :: %{
          path: String.t(),
          parent_path: String.t(),
          position: non_neg_integer(),
          kind: String.t(),
          title: String.t(),
          summary: String.t(),
          skill_id: integer() | nil,
          sources: [map()]
        }

  @spec slug(String.t()) :: String.t()
  def slug(name), do: Deepen.slug(name)

  @spec fingerprint(String.t(), [integer()], String.t()) :: String.t()
  def fingerprint(goal, skill_ids, subject) do
    ids = Enum.map_join(skill_ids, ",", &to_string/1)
    :crypto.hash(:sha256, "#{goal}|#{ids}|#{subject}") |> Base.encode16(case: :lower)
  end

  @spec catalog_path?(map(), map()) :: boolean()
  def catalog_path?(learner, path) do
    ids = Enum.map(path.steps, & &1.skill_id)
    note = learner.goal_note || ""
    unmatched? = ids == [233] and String.contains?(note, "No catalog skill matched")
    ids != [] and not unmatched?
  end

  @spec from_path(String.t(), map()) :: %{title: String.t(), nodes: [node_seed()]}
  def from_path(goal, path) do
    title = book_title(goal, path)
    nodes = Enum.flat_map(Enum.with_index(path.steps, 1), &chapter_from_step/1)
    %{title: title, nodes: nodes}
  end

  @spec from_outline(String.t(), [map()]) :: %{title: String.t(), nodes: [node_seed()]}
  def from_outline(goal, chapters) when is_list(chapters) do
    nodes =
      chapters
      |> Enum.with_index(1)
      |> Enum.flat_map(fn {chapter, index} -> outline_chapter(chapter, index) end)

    %{title: book_title(goal, %{steps: []}), nodes: nodes}
  end

  @spec fallback_outline(String.t()) :: [map()]
  def fallback_outline(goal), do: Fallback.outline(goal)

  @spec flatten([map()]) :: [map()]
  def flatten(nodes) when is_list(nodes) do
    nodes
    |> Enum.sort_by(&{&1.parent_path, &1.position, &1.path})
    |> then(&walk_tree(&1, "", []))
  end

  @spec progress([map()]) :: %{
          read: non_neg_integer(),
          total: non_neg_integer(),
          percent: integer()
        }
  def progress(nodes) when is_list(nodes) do
    total = length(nodes)
    read = Enum.count(nodes, &truthy?(&1, :read))
    percent = if total == 0, do: 0, else: round(read * 100 / total)
    %{read: read, total: total, percent: percent}
  end

  @spec chapter_progress(map(), [map()]) :: %{read: non_neg_integer(), total: non_neg_integer()}
  def chapter_progress(chapter, nodes) do
    members =
      Enum.filter(nodes, fn node ->
        node.path == chapter.path or String.starts_with?(node.path, chapter.path <> "/")
      end)

    %{read: Enum.count(members, &truthy?(&1, :read)), total: length(members)}
  end

  @spec neighbors([map()], String.t()) :: {map() | nil, map() | nil}
  def neighbors(flat, path) do
    index = Enum.find_index(flat, &(&1.path == path))

    case index do
      nil -> {nil, nil}
      0 -> {nil, Enum.at(flat, 1)}
      i -> {Enum.at(flat, i - 1), Enum.at(flat, i + 1)}
    end
  end

  @spec filter_nodes([map()], String.t()) :: [map()]
  def filter_nodes(nodes, "bookmarked"), do: Enum.filter(nodes, &truthy?(&1, :bookmarked))
  def filter_nodes(nodes, "unread"), do: Enum.reject(nodes, &truthy?(&1, :read))
  def filter_nodes(nodes, _all), do: nodes

  @spec markdown(map(), [map()], map(), String.t()) :: String.t()
  def markdown(book, nodes, articles, filter \\ "all") do
    selected = filter_nodes(flatten(nodes), export_filter(filter))
    header = ["# #{book.title}", "", book.goal, ""]

    body =
      Enum.flat_map(selected, fn node ->
        node_markdown(node, Map.get(articles, node.path, %{}))
      end)

    Enum.join(header ++ body, "\n")
  end

  defp export_filter("bookmarked"), do: "bookmarked"
  defp export_filter("curated"), do: "bookmarked"
  defp export_filter(_filter), do: "all"

  defp node_markdown(node, articles) do
    depth = node.expansion_depth || 1
    article2 = Map.get(articles, 2) || Map.get(articles, "2")
    article3 = Map.get(articles, 3) || Map.get(articles, "3")

    lines = [
      heading(node),
      "",
      curated_or_summary(node),
      ""
    ]

    lines = if depth >= 2 and article2, do: lines ++ article_markdown(article2, 2), else: lines
    lines = if depth >= 3 and article3, do: lines ++ article_markdown(article3, 3), else: lines
    lines = notes_markdown(lines, node)
    lines ++ [""]
  end

  defp heading(%{kind: "chapter", title: title}), do: "## #{title}"
  defp heading(%{title: title}), do: "### #{title}"

  defp curated_or_summary(node) do
    case String.trim(node.curated_text || "") do
      "" -> node.summary || ""
      text -> text
    end
  end

  defp article_markdown(article, level) do
    label = if level == 3, do: "Deep dive", else: "Article"
    mark = if level == 3, do: "#####", else: "####"

    [
      "#{mark} #{label}",
      "",
      article.body || "",
      "",
      example_block(article),
      pitfalls_block(article),
      practice_block(article),
      check_block(article),
      references_block(article)
    ]
    |> List.flatten()
    |> Enum.reject(&(&1 == :skip))
  end

  defp example_block(%{example: text}) when is_binary(text) and text != "" do
    ["**Worked example**", "", text, ""]
  end

  defp example_block(_article), do: []

  defp pitfalls_block(%{pitfalls: pitfalls}) when is_list(pitfalls) and pitfalls != [] do
    ["**Pitfalls**", ""] ++ Enum.map(pitfalls, &"- #{&1}") ++ [""]
  end

  defp pitfalls_block(_article), do: []

  defp practice_block(%{practice: text}) when is_binary(text) and text != "" do
    ["**Practice**", "", text, ""]
  end

  defp practice_block(_article), do: []

  defp check_block(%{check_question: text}) when is_binary(text) and text != "" do
    ["**Self-check**", "", text, ""]
  end

  defp check_block(_article), do: []

  defp references_block(%{references: refs}) when is_list(refs) and refs != [] do
    ["**References**", ""] ++ Enum.map(refs, &"- #{ref_line(&1)}") ++ [""]
  end

  defp references_block(_article), do: []

  defp ref_line(%{"title" => title, "url" => url}), do: "[#{title}](#{url})"
  defp ref_line(%{title: title, url: url}), do: "[#{title}](#{url})"
  defp ref_line(title) when is_binary(title), do: title
  defp ref_line(_other), do: ""

  defp notes_markdown(lines, node) do
    case String.trim(node.notes || "") do
      "" -> lines
      notes -> lines ++ ["**Notes**", "", notes, ""]
    end
  end

  defp chapter_from_step({step, index}) do
    path = slug(step.name)
    skill_id = step.skill_id

    chapter = %{
      path: path,
      parent_path: "",
      position: index,
      kind: "chapter",
      title: step.name,
      summary: Topics.skill_summary(skill_id) || "#{step.name} is on this path.",
      skill_id: skill_id,
      sources: Topics.skill_links(skill_id)
    }

    [chapter | section_nodes(Topics.tree(skill_id), path, skill_id)]
  end

  defp section_nodes(topics, parent, skill_id) do
    topics
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {topic, index} ->
      path = parent <> "/" <> topic.slug

      node = %{
        path: path,
        parent_path: parent,
        position: index,
        kind: "section",
        title: topic.name,
        summary: topic.summary || topic.name,
        skill_id: skill_id,
        sources: topic.links || []
      }

      [node | section_nodes(topic.topics || [], path, skill_id)]
    end)
  end

  defp outline_chapter(chapter, index) do
    title = chapter_title(chapter)
    path = slug(title)
    summary = chapter_summary(chapter, title)

    node = %{
      path: path,
      parent_path: "",
      position: index,
      kind: "chapter",
      title: title,
      summary: summary,
      skill_id: nil,
      sources: []
    }

    [node | outline_sections(chapter_sections(chapter), path)]
  end

  defp outline_sections(sections, parent) do
    sections
    |> Enum.with_index(1)
    |> Enum.map(fn {section, index} ->
      title = chapter_title(section)

      %{
        path: parent <> "/" <> slug(title),
        parent_path: parent,
        position: index,
        kind: "section",
        title: title,
        summary: chapter_summary(section, title),
        skill_id: nil,
        sources: []
      }
    end)
  end

  defp chapter_title(%{"title" => title}) when is_binary(title), do: String.trim(title)
  defp chapter_title(%{title: title}) when is_binary(title), do: String.trim(title)
  defp chapter_title(%{"name" => name}) when is_binary(name), do: String.trim(name)
  defp chapter_title(%{name: name}) when is_binary(name), do: String.trim(name)
  defp chapter_title(_chapter), do: "Chapter"

  defp chapter_summary(chapter, title) do
    summary =
      Map.get(chapter, "summary") || Map.get(chapter, :summary) || Map.get(chapter, "detail") ||
        Map.get(chapter, :detail)

    case summary do
      text when is_binary(text) and text != "" -> String.trim(text)
      _other -> title
    end
  end

  defp chapter_sections(chapter) do
    Map.get(chapter, "sections") || Map.get(chapter, :sections) || Map.get(chapter, "children") ||
      Map.get(chapter, :children) || []
  end

  defp book_title(goal, path) do
    trimmed = String.trim(goal || "")

    cond do
      trimmed != "" -> trimmed
      match?([%{name: _} | _], path.steps) -> hd(path.steps).name
      true -> "Learning book"
    end
  end

  defp walk_tree(nodes, parent, acc) do
    children =
      nodes
      |> Enum.filter(&(&1.parent_path == parent))
      |> Enum.sort_by(& &1.position)

    Enum.reduce(children, acc, fn child, acc ->
      walk_tree(nodes, child.path, acc ++ [child])
    end)
  end

  defp truthy?(map, key) do
    Map.get(map, key) in [true, 1, "true"]
  end

  @spec subject_from_goal(String.t()) :: String.t()
  def subject_from_goal(goal) when is_binary(goal) do
    trimmed = String.trim(goal)

    case Catalog.match_name(trimmed) do
      %{name: name} -> name
      nil -> trimmed
    end
  end

  def subject_from_goal(_goal), do: ""
end
