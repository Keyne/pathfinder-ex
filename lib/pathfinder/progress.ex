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

  defstruct steps: [], done: MapSet.new(), next: nil, completed: 0, total: 0

  @type diff :: %{
          added: [integer()],
          removed: [integer()],
          order_changed: boolean(),
          unchanged: boolean()
        }

  @type t :: %__MODULE__{
          steps: [Step.t()],
          done: MapSet.t(integer()),
          next: Step.t() | nil,
          completed: non_neg_integer(),
          total: non_neg_integer()
        }

  @spec from_path(Path.t(), Enumerable.t()) :: t()
  def from_path(%Path{} = path, done_ids) do
    done = MapSet.new(done_ids)
    next = Enum.find(path.steps, fn step -> not MapSet.member?(done, step.skill_id) end)
    completed = Enum.count(path.steps, &MapSet.member?(done, &1.skill_id))

    %__MODULE__{
      steps: path.steps,
      done: done,
      next: next,
      completed: completed,
      total: length(path.steps)
    }
  end

  @spec mark(t(), integer()) :: t()
  def mark(%__MODULE__{} = progress, skill_id) do
    if Enum.any?(progress.steps, &(&1.skill_id == skill_id)) do
      rebuild(progress.steps, MapSet.put(progress.done, skill_id))
    else
      progress
    end
  end

  @spec unmark(t(), integer()) :: t()
  def unmark(%__MODULE__{} = progress, skill_id) do
    rebuild(progress.steps, MapSet.delete(progress.done, skill_id))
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

  defp rebuild(steps, done) do
    from_path(%Path{steps: steps}, done)
  end
end
