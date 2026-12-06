defmodule Pathfinder.Progress do
  @moduledoc """
  Done steps, the next step, and the diff when a plan is replaced.

  Marking a step done does not reorder the path. A new goal, a new
  skill level, or a gap edit produces a new path. `diff/2` lists skills
  that were added, skills that were removed, and whether the shared
  steps changed order.
  """

  alias Pathfinder.Path
  alias Pathfinder.Path.Step
  alias Pathfinder.Topics
  alias Pathfinder.Topics.Node

  defstruct steps: [],
            done: MapSet.new(),
            done_topics: MapSet.new(),
            next: nil,
            next_topic: nil,
            completed: 0,
            total: 0

  @type diff :: %{
          added: [integer()],
          removed: [integer()],
          order_changed: boolean(),
          unchanged: boolean()
        }

  @type t :: %__MODULE__{
          steps: [Step.t()],
          done: MapSet.t(integer()),
          done_topics: MapSet.t({integer(), String.t()}),
          next: Step.t() | nil,
          next_topic: Node.t() | nil,
          completed: non_neg_integer(),
          total: non_neg_integer()
        }

  @spec from_path(Path.t(), Enumerable.t()) :: t()
  def from_path(%Path{} = path, done) do
    from_topics(path.steps, expand_done(path.steps, done))
  end

  @spec mark(t(), integer()) :: t()
  def mark(%__MODULE__{} = progress, skill_id) do
    case topic_pairs(progress.steps, skill_id) do
      [] -> progress
      pairs -> from_topics(progress.steps, MapSet.union(progress.done_topics, MapSet.new(pairs)))
    end
  end

  @spec mark_topic(t(), integer(), String.t()) :: t()
  def mark_topic(%__MODULE__{} = progress, skill_id, key) when is_binary(key) do
    if {skill_id, key} in topic_pairs(progress.steps, skill_id) do
      from_topics(progress.steps, MapSet.put(progress.done_topics, {skill_id, key}))
    else
      progress
    end
  end

  @spec unmark(t(), integer()) :: t()
  def unmark(%__MODULE__{} = progress, skill_id) do
    remaining = Enum.reject(progress.done_topics, fn {id, _key} -> id == skill_id end)
    from_topics(progress.steps, MapSet.new(remaining))
  end

  @spec unmark_topic(t(), integer(), String.t()) :: t()
  def unmark_topic(%__MODULE__{} = progress, skill_id, key) when is_binary(key) do
    from_topics(progress.steps, MapSet.delete(progress.done_topics, {skill_id, key}))
  end

  @spec remaining_hours(t()) :: non_neg_integer()
  def remaining_hours(%__MODULE__{} = progress) do
    Enum.reduce(progress.steps, 0, fn step, total ->
      total + open_hours(step, progress.done_topics)
    end)
  end

  @spec diff([integer()], [integer()]) :: diff()
  def diff(previous_ids, next_ids) when is_list(previous_ids) and is_list(next_ids) do
    previous_set = MapSet.new(previous_ids)
    next_set = MapSet.new(next_ids)
    added = Enum.filter(next_ids, &(not MapSet.member?(previous_set, &1)))
    removed = Enum.filter(previous_ids, &(not MapSet.member?(next_set, &1)))
    shared_previous = Enum.filter(previous_ids, &MapSet.member?(next_set, &1))
    shared_next = Enum.filter(next_ids, &MapSet.member?(previous_set, &1))
    order_changed = shared_previous != shared_next

    %{
      added: added,
      removed: removed,
      order_changed: order_changed,
      unchanged: added == [] and removed == [] and not order_changed
    }
  end

  @spec replan([integer()], Path.t(), Enumerable.t()) :: {t(), diff()}
  def replan(previous_ids, %Path{} = path, done_ids) do
    progress = from_path(path, done_ids)
    {progress, diff(previous_ids, Enum.map(path.steps, & &1.skill_id))}
  end

  defp from_topics(steps, done_topics) do
    done =
      steps
      |> Enum.filter(&skill_done?(&1, done_topics))
      |> MapSet.new(& &1.skill_id)

    %__MODULE__{
      steps: steps,
      done: done,
      done_topics: done_topics,
      next: Enum.find(steps, &(not MapSet.member?(done, &1.skill_id))),
      next_topic: first_open(steps, done_topics),
      completed: MapSet.size(done),
      total: length(steps)
    }
  end

  defp expand_done(steps, done) do
    Enum.reduce(done, MapSet.new(), fn item, acc -> add_done(steps, item, acc) end)
  end

  defp add_done(steps, {skill_id, topic_id}, acc) when topic_id in [nil, ""] do
    MapSet.union(acc, MapSet.new(topic_pairs(steps, skill_id)))
  end

  defp add_done(_steps, {skill_id, key}, acc) when is_integer(skill_id) and is_binary(key) do
    MapSet.put(acc, {skill_id, key})
  end

  defp add_done(steps, skill_id, acc) when is_integer(skill_id) do
    MapSet.union(acc, MapSet.new(topic_pairs(steps, skill_id)))
  end

  defp add_done(_steps, _other, acc), do: acc

  defp topic_pairs(steps, skill_id) do
    case Enum.find(steps, &(&1.skill_id == skill_id)) do
      nil -> []
      step -> Enum.map(Topics.leaf_keys(step.topics), &{skill_id, &1})
    end
  end

  defp skill_done?(step, done_topics) do
    keys = Topics.leaf_keys(step.topics)
    keys != [] and Enum.all?(keys, &MapSet.member?(done_topics, {step.skill_id, &1}))
  end

  defp first_open(steps, done_topics) do
    Enum.find_value(steps, fn step ->
      Enum.find(leaves(step.topics), fn node ->
        not MapSet.member?(done_topics, {step.skill_id, node.key})
      end)
    end)
  end

  defp leaves(nodes) do
    Enum.flat_map(nodes, fn
      %Node{topics: []} = node -> [node]
      %Node{topics: children} -> leaves(children)
    end)
  end

  defp open_hours(step, done_topics) do
    step.topics
    |> leaves()
    |> Enum.reject(&MapSet.member?(done_topics, {step.skill_id, &1.key}))
    |> Enum.map(& &1.hours)
    |> Enum.sum()
  end
end
