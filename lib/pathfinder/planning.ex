defmodule Pathfinder.Planning do
  @moduledoc """
  Turns a stored learner into the gap, path, and progress the page shows.

  LiveView calls this instead of embedding the graph rules. Persisted
  order overrides are kept only while they still respect the DAG.
  """

  alias Pathfinder.Graph
  alias Pathfinder.Learners
  alias Pathfinder.Path
  alias Pathfinder.Progress
  alias Pathfinder.Suggestions

  @type view :: %{
          learner: Learners.Learner.t(),
          path: Path.t(),
          progress: Progress.t(),
          gap_skills: [map()]
        }

  @spec present(Learners.Learner.t()) :: view()
  def present(learner) do
    {learner, path} = displayed_path(learner)

    %{
      learner: learner,
      path: path,
      progress: Progress.from_path(path, Learners.progress_keys(learner)),
      gap_skills: gap_skills(path)
    }
  end

  @spec sync(Learners.Learner.t()) :: Learners.Learner.t()
  def sync(learner) do
    %{learner: learner, path: path} = present(learner)
    ids = Enum.map(path.steps, & &1.skill_id)
    previous = learner.path_snapshot || []

    if ids == previous do
      learner
    else
      {:ok, saved} = Learners.save_plan(learner, ids, Progress.diff(previous, ids))
      saved
    end
  end

  @spec align_order(map(), [integer()]) :: {map(), String.t() | nil}
  def align_order(%{order: order} = suggestion, ids) when is_list(order) and order != [] do
    if MapSet.new(order) == MapSet.new(ids) do
      {suggestion, nil}
    else
      {%{suggestion | order: []}, "The path changed, so the proposed order was dropped."}
    end
  end

  def align_order(suggestion, _ids), do: {suggestion, nil}

  @spec review(Learners.Learner.t(), Path.t(), map()) :: map()
  def review(learner, path, suggestion) do
    ids = Enum.map(path.steps, & &1.skill_id)

    Suggestions.review(
      Learners.to_profile(learner),
      Graph.default(),
      ids,
      suggestion
    )
  end

  defp displayed_path(learner) do
    profile = Learners.to_profile(learner)
    graph = Graph.default()
    topo = Path.build(profile, graph)
    topo_ids = Enum.map(topo.steps, & &1.skill_id)

    case Suggestions.review_order(graph, topo_ids, learner.accepted_order || []) do
      {:ok, custom} when is_list(custom) ->
        {learner, Path.build(profile, graph, order: custom)}

      _other ->
        {forget_order(learner), topo}
    end
  end

  defp forget_order(%{accepted_order: order} = learner) when is_list(order) and order != [] do
    {:ok, learner} = Learners.clear_order(learner)
    learner
  end

  defp forget_order(learner), do: learner

  defp gap_skills(path) do
    Enum.map(path.steps, fn step -> %{id: step.skill_id, name: step.name, hours: step.hours} end)
  end
end
