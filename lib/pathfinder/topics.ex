defmodule Pathfinder.Topics do
  @moduledoc """
  Curated subtopics for each catalog skill.

  The tree is loaded from `priv/topics.json`, keyed by skill id. A topic
  may contain further topics. Major skills carry a book-sized first level.
  Direct subtopic hours sum to the skill's hours in `priv/prereqs.json`.
  Deeper nodes are notes and have no hours.
  """

  defmodule Node do
    @moduledoc "One node in a skill's topic tree."

    defstruct [:slug, :name, :hours, :summary, :detail, :key, :index, topics: [], links: []]

    @type link :: %{title: String.t(), url: String.t()}

    @type t :: %__MODULE__{
            slug: String.t(),
            name: String.t(),
            hours: non_neg_integer() | nil,
            summary: String.t() | nil,
            detail: String.t() | nil,
            key: String.t() | nil,
            index: String.t() | nil,
            topics: [t()],
            links: [link()]
          }
  end

  alias Pathfinder.Topics.Table

  @type node_t :: Node.t()

  @spec tree(pos_integer()) :: [node_t()]
  def tree(skill_id) when is_integer(skill_id) do
    Map.get(Table.trees(), skill_id, [])
  end

  @spec skill_summary(pos_integer()) :: String.t() | nil
  def skill_summary(skill_id) when is_integer(skill_id) do
    Table.metas() |> Map.get(skill_id, %{}) |> Map.get(:summary)
  end

  @spec skill_detail(pos_integer()) :: String.t() | nil
  def skill_detail(skill_id) when is_integer(skill_id) do
    Table.metas() |> Map.get(skill_id, %{}) |> Map.get(:detail)
  end

  @doc "Wikipedia articles for the skill itself, broad article first."
  @spec skill_links(pos_integer()) :: [Node.link()]
  def skill_links(skill_id) when is_integer(skill_id) do
    Table.metas() |> Map.get(skill_id, %{}) |> Map.get(:links, [])
  end

  @doc "Books, specs, and docs the skill outline was drawn from."
  @spec skill_sources(pos_integer()) :: [map()]
  def skill_sources(skill_id) when is_integer(skill_id) do
    Table.metas() |> Map.get(skill_id, %{}) |> Map.get(:sources, [])
  end

  @doc "Keys of the schedulable subtopics, the direct children of a skill."
  @spec task_keys(pos_integer()) :: [String.t()]
  def task_keys(skill_id) when is_integer(skill_id) do
    Enum.map(tree(skill_id), & &1.key)
  end

  @spec scale([node_t()], non_neg_integer()) :: [node_t()]
  def scale(nodes, target) when is_list(nodes) and is_integer(target) and target >= 0 do
    nodes
    |> distribute(target)
    |> Enum.map(&scale_children/1)
  end

  @spec index([node_t()], String.t()) :: [node_t()]
  def index(nodes, prefix) when is_list(nodes) and is_binary(prefix) do
    nodes
    |> Enum.with_index(1)
    |> Enum.map(fn {node, number} ->
      label = "#{prefix}.#{number}"
      %{node | index: label, topics: index(node.topics, label)}
    end)
  end

  @spec leaf_keys([node_t()]) :: [String.t()]
  def leaf_keys(nodes) when is_list(nodes) do
    Enum.flat_map(nodes, &leaf_keys_for/1)
  end

  @doc """
  Checks the loaded tree against prerequisite hours.

  Every catalog skill in the graph has between three and sixteen direct
  subtopics, and those hours sum to the skill.
  """
  @spec audit() :: :ok
  def audit do
    Table.audit!()
    :ok
  end

  @doc false
  @spec parse_map(map(), %{pos_integer() => pos_integer()}) :: %{
          trees: %{pos_integer() => [node_t()]},
          metas: %{pos_integer() => map()}
        }
  def parse_map(raw, hours_by_id) when is_map(raw) and is_map(hours_by_id) do
    parsed = Map.new(raw, fn {id, entry} -> {parse_id(id), parse_skill(entry)} end)
    trees = Map.new(parsed, fn {id, {_meta, nodes}} -> {id, nodes} end)
    metas = Map.new(parsed, fn {id, {meta, _nodes}} -> {id, meta} end)
    :ok = validate_trees(trees, metas, hours_by_id)
    %{trees: trees, metas: metas}
  end

  defp parse_skill(nodes) when is_list(nodes) do
    {%{summary: nil, detail: nil, links: [], sources: []}, parse_nodes(nodes, "")}
  end

  defp parse_skill(%{"topics" => topics} = raw) when is_list(topics) do
    {%{
       summary: blank_text(raw["summary"]),
       detail: blank_text(raw["detail"]),
       links: parse_links(raw["links"]),
       sources: parse_sources(raw["sources"])
     }, parse_nodes(topics, "")}
  end

  defp scale_children(%Node{topics: []} = node), do: node

  defp scale_children(%Node{topics: topics} = node) do
    if Enum.all?(topics, &is_nil(&1.hours)) do
      node
    else
      %{node | topics: scale(topics, node.hours)}
    end
  end

  defp distribute([], _target), do: []

  defp distribute(nodes, 0) do
    Enum.map(nodes, &%{&1 | hours: 0})
  end

  defp distribute(nodes, target) do
    base = Enum.sum(Enum.map(nodes, & &1.hours))
    floors = Enum.map(nodes, &div(&1.hours * target, base))
    leftover = target - Enum.sum(floors)
    extras = extra_indexes(nodes, target, base, leftover)

    nodes
    |> Enum.with_index()
    |> Enum.map(fn {node, index} ->
      bonus = if MapSet.member?(extras, index), do: 1, else: 0
      %{node | hours: Enum.at(floors, index) + bonus}
    end)
  end

  defp extra_indexes(nodes, target, base, leftover) do
    nodes
    |> Enum.with_index()
    |> Enum.sort_by(fn {node, index} -> {-rem(node.hours * target, base), index} end)
    |> Enum.take(leftover)
    |> MapSet.new(fn {_node, index} -> index end)
  end

  defp leaf_keys_for(%Node{topics: [], key: key}), do: [key]

  defp leaf_keys_for(%Node{topics: topics}) do
    Enum.flat_map(topics, &leaf_keys_for/1)
  end

  defp parse_nodes(nodes, prefix) when is_list(nodes) do
    Enum.map(nodes, &parse_node(&1, prefix))
  end

  defp parse_node(raw, prefix) when is_map(raw) do
    slug = raw["slug"]
    name = raw["name"]
    hours = raw["hours"]
    key = join_key(prefix, slug)

    %Node{
      slug: slug,
      name: name,
      hours: blank_hours(hours),
      summary: blank_text(raw["summary"]),
      detail: blank_text(raw["detail"]),
      key: key,
      links: parse_links(raw["links"]),
      topics: parse_nodes(raw["topics"] || [], key)
    }
  end

  defp blank_hours(hours) when is_integer(hours) and hours > 0, do: hours
  defp blank_hours(_hours), do: nil

  defp blank_text(text) when is_binary(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp blank_text(_text), do: nil

  defp parse_links(list) when is_list(list) do
    Enum.flat_map(list, fn
      %{"title" => title, "url" => url} when is_binary(title) and is_binary(url) ->
        case {String.trim(title), String.trim(url)} do
          {"", _} -> []
          {_, ""} -> []
          {title, url} -> [%{title: title, url: url}]
        end

      _other ->
        []
    end)
  end

  defp parse_links(_list), do: []

  defp parse_sources(list) when is_list(list) do
    Enum.flat_map(list, fn
      %{"title" => title, "kind" => kind} = raw
      when is_binary(title) and kind in ["book", "docs", "spec", "course"] ->
        case String.trim(title) do
          "" ->
            []

          title ->
            [
              %{
                title: title,
                kind: kind,
                url: http_url(raw["url"]),
                isbn: blank_text(raw["isbn"])
              }
            ]
        end

      _other ->
        []
    end)
  end

  defp parse_sources(_list), do: []

  defp http_url(url) when is_binary(url) do
    trimmed = String.trim(url)

    if String.starts_with?(trimmed, "https://") or String.starts_with?(trimmed, "http://") do
      trimmed
    end
  end

  defp http_url(_url), do: nil

  defp join_key("", slug), do: slug
  defp join_key(prefix, slug), do: prefix <> "/" <> slug

  defp parse_id(id) when is_integer(id), do: id

  defp parse_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {number, ""} -> number
      _ -> raise ArgumentError, "topic skill id #{inspect(id)} is not an integer"
    end
  end

  defp validate_trees(trees, metas, hours_by_id) do
    with :ok <- same_ids(trees, hours_by_id),
         :ok <- each_skill(trees, metas, hours_by_id) do
      :ok
    else
      {:error, reason} ->
        raise ArgumentError, "invalid topic tree: #{inspect(reason)}"
    end
  end

  defp same_ids(trees, hours_by_id) do
    topic_ids = MapSet.new(Map.keys(trees))
    skill_ids = MapSet.new(Map.keys(hours_by_id))

    if topic_ids == skill_ids do
      :ok
    else
      {:error, {:skill_mismatch, MapSet.difference(skill_ids, topic_ids)}}
    end
  end

  defp each_skill(trees, metas, hours_by_id) do
    Enum.reduce_while(trees, :ok, fn {id, nodes}, :ok ->
      case skill_errors(nodes, Map.fetch!(metas, id), Map.fetch!(hours_by_id, id)) do
        [] -> {:cont, :ok}
        errors -> {:halt, {:error, {id, errors}}}
      end
    end)
  end

  defp skill_errors(nodes, meta, skill_hours) do
    []
    |> count_error(nodes)
    |> sum_error(nodes, skill_hours)
    |> meta_error(meta)
    |> Enum.reduce(node_errors(nodes), fn error, acc -> [error | acc] end)
  end

  defp meta_error(errors, %{summary: summary}) when is_binary(summary) and summary != "" do
    errors
  end

  defp meta_error(errors, _meta), do: [:skill_summary | errors]

  defp count_error(errors, nodes) when length(nodes) in 3..16, do: errors
  defp count_error(errors, _nodes), do: [:count | errors]

  defp sum_error(errors, nodes, skill_hours) do
    if Enum.sum(Enum.map(nodes, & &1.hours)) == skill_hours do
      errors
    else
      [:sum | errors]
    end
  end

  defp node_errors(nodes) do
    nodes
    |> Enum.flat_map(&node_error/1)
    |> Enum.uniq()
  end

  defp node_error(%Node{slug: slug, name: name, hours: hours, summary: summary, topics: topics}) do
    errors =
      []
      |> maybe(:slug, not (is_binary(slug) and slug != ""))
      |> maybe(:name, not (is_binary(name) and name != ""))
      |> maybe(:summary, not (is_binary(summary) and summary != ""))
      |> maybe(:hours, not valid_hours?(hours, topics))

    errors ++ child_sum(hours, topics) ++ node_errors(topics)
  end

  defp valid_hours?(hours, _topics) when is_integer(hours) and hours > 0, do: true
  defp valid_hours?(nil, _topics), do: true
  defp valid_hours?(_hours, _topics), do: false

  defp child_sum(hours, topics) do
    if topics != [] and Enum.all?(topics, &is_integer(&1.hours)) and
         Enum.sum(Enum.map(topics, & &1.hours)) != hours do
      [:child_sum]
    else
      []
    end
  end

  defp maybe(errors, _tag, false), do: errors
  defp maybe(errors, tag, true), do: [tag | errors]
end

defmodule Pathfinder.Topics.Table do
  @moduledoc false

  @topics_path Path.expand("../../priv/topics.json", __DIR__)
  @prereqs_path Path.expand("../../priv/prereqs.json", __DIR__)
  @external_resource @topics_path
  @external_resource @prereqs_path

  @hours @prereqs_path
         |> File.read!()
         |> Jason.decode!()
         |> Map.fetch!("skills")
         |> Map.new(fn entry -> {entry["id"], entry["hours"]} end)

  @parsed @topics_path
          |> File.read!()
          |> Jason.decode!()
          |> Pathfinder.Topics.parse_map(@hours)

  @spec trees() :: %{pos_integer() => [Pathfinder.Topics.node_t()]}
  def trees, do: @parsed.trees

  @spec metas() :: %{pos_integer() => map()}
  def metas, do: @parsed.metas

  @spec audit!() :: :ok
  def audit! do
    raw = @topics_path |> File.read!() |> Jason.decode!()
    _parsed = Pathfinder.Topics.parse_map(raw, @hours)
    :ok
  end
end
