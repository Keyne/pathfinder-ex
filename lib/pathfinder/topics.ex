defmodule Pathfinder.Topics do
  @moduledoc """
  Curated subtopics for each catalog skill.

  The tree is loaded from `priv/topics.json`, keyed by skill id. A topic
  may contain further topics, so a third level can be added without a new
  shape. The file that ships is two levels deep: skill, then subtopic.
  Direct subtopic hours sum to the skill's hours in `priv/prereqs.json`.
  """

  defmodule Node do
    @moduledoc "One node in a skill's topic tree."

    defstruct [:slug, :name, :hours, :key, :index, topics: []]

    @type t :: %__MODULE__{
            slug: String.t(),
            name: String.t(),
            hours: non_neg_integer(),
            key: String.t() | nil,
            index: String.t() | nil,
            topics: [t()]
          }
  end

  alias Pathfinder.Topics.Table

  @type node_t :: Node.t()

  @spec tree(pos_integer()) :: [node_t()]
  def tree(skill_id) when is_integer(skill_id) do
    Map.get(Table.get(), skill_id, [])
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

  Every catalog skill in the graph has three to six direct subtopics,
  and those hours sum to the skill.
  """
  @spec audit() :: :ok
  def audit do
    Table.audit!()
    :ok
  end

  @doc false
  @spec parse_map(map(), %{pos_integer() => pos_integer()}) :: %{pos_integer() => [node_t()]}
  def parse_map(raw, hours_by_id) when is_map(raw) and is_map(hours_by_id) do
    trees = Map.new(raw, fn {id, nodes} -> {parse_id(id), parse_nodes(nodes, "")} end)
    :ok = validate_trees(trees, hours_by_id)
    trees
  end

  defp scale_children(%Node{topics: []} = node), do: node

  defp scale_children(%Node{topics: topics, hours: hours} = node) do
    %{node | topics: scale(topics, hours)}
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
      hours: hours,
      key: key,
      topics: parse_nodes(raw["topics"] || [], key)
    }
  end

  defp join_key("", slug), do: slug
  defp join_key(prefix, slug), do: prefix <> "/" <> slug

  defp parse_id(id) when is_integer(id), do: id

  defp parse_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {number, ""} -> number
      _ -> raise ArgumentError, "topic skill id #{inspect(id)} is not an integer"
    end
  end

  defp validate_trees(trees, hours_by_id) do
    with :ok <- same_ids(trees, hours_by_id),
         :ok <- each_skill(trees, hours_by_id) do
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

  defp each_skill(trees, hours_by_id) do
    Enum.reduce_while(trees, :ok, fn {id, nodes}, :ok ->
      case skill_errors(id, nodes, Map.fetch!(hours_by_id, id)) do
        [] -> {:cont, :ok}
        errors -> {:halt, {:error, {id, errors}}}
      end
    end)
  end

  defp skill_errors(id, nodes, skill_hours) do
    []
    |> count_error(id, nodes)
    |> sum_error(nodes, skill_hours)
    |> Enum.reduce(node_errors(nodes), fn error, acc -> [error | acc] end)
  end

  defp count_error(errors, _id, nodes) when length(nodes) in 3..6, do: errors
  defp count_error(errors, _id, _nodes), do: [:count | errors]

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

  defp node_error(%Node{slug: slug, name: name, hours: hours, topics: topics}) do
    errors =
      []
      |> maybe(:slug, not (is_binary(slug) and slug != ""))
      |> maybe(:name, not (is_binary(name) and name != ""))
      |> maybe(:hours, not (is_integer(hours) and hours > 0))

    child_sum =
      if topics != [] and Enum.sum(Enum.map(topics, & &1.hours)) != hours do
        [:child_sum]
      else
        []
      end

    errors ++ child_sum ++ node_errors(topics)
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

  @trees @topics_path
         |> File.read!()
         |> Jason.decode!()
         |> Pathfinder.Topics.parse_map(@hours)

  @spec get() :: %{pos_integer() => [Pathfinder.Topics.node_t()]}
  def get, do: @trees

  @spec audit!() :: :ok
  def audit! do
    raw = @topics_path |> File.read!() |> Jason.decode!()
    _trees = Pathfinder.Topics.parse_map(raw, @hours)
    :ok
  end
end
