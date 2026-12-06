defmodule Pathfinder.Schedule do
  @moduledoc """
  Work-breakdown schedule for a learning path.

  Skills stay in prerequisite order. Inside a skill, each subtopic
  follows the previous one. The first subtopic of a skill starts after
  the last subtopic of each prerequisite that is still on the path.
  A prerequisite the learner already knows is left off. Start and finish
  are week numbers at a fixed number of hours per week.
  """

  alias Pathfinder.Graph
  alias Pathfinder.Path

  defmodule Row do
    @moduledoc "One summary or task line on the sheet."

    defstruct [
      :wbs,
      :name,
      :hours,
      :summary?,
      :depth,
      :skill_id,
      :topic_key,
      :predecessors,
      :start_hour,
      :finish_hour,
      :start_week,
      :finish_week,
      children: []
    ]

    @type t :: %__MODULE__{
            wbs: String.t(),
            name: String.t(),
            hours: non_neg_integer(),
            summary?: boolean(),
            depth: non_neg_integer(),
            skill_id: pos_integer(),
            topic_key: String.t() | nil,
            predecessors: [String.t()],
            start_hour: non_neg_integer(),
            finish_hour: non_neg_integer(),
            start_week: pos_integer(),
            finish_week: pos_integer(),
            children: [t()]
          }
  end

  @type sheet :: %{
          rows: [Row.t()],
          total_hours: non_neg_integer(),
          total_weeks: non_neg_integer(),
          hours_per_week: pos_integer()
        }

  @spec build(Path.t(), Graph.t(), keyword()) :: sheet()
  def build(%Path{} = path, %Graph{} = graph, opts \\ []) do
    per = Keyword.get(opts, :hours_per_week, 10)
    leaves = leaves(path.steps)
    scheduled = schedule(leaves, path.steps, graph, per)

    %{
      rows: Enum.map(path.steps, &skill_row(&1, scheduled, per)),
      total_hours: path.total_hours,
      total_weeks: total_weeks(scheduled),
      hours_per_week: per
    }
  end

  @spec bar(Row.t(), sheet()) :: %{left: float(), width: float()}
  def bar(%Row{} = row, sheet) do
    span = max(sheet.total_weeks * sheet.hours_per_week, 1)

    %{
      left: row.start_hour * 100 / span,
      width: max(row.finish_hour - row.start_hour, 0) * 100 / span
    }
  end

  defp leaves(steps) do
    Enum.flat_map(steps, fn step -> collect(step.topics, step.skill_id) end)
  end

  defp collect(nodes, skill_id) do
    Enum.flat_map(nodes, fn node ->
      if node.topics == [] do
        [leaf(node, skill_id)]
      else
        collect(node.topics, skill_id)
      end
    end)
  end

  defp leaf(node, skill_id) do
    %{
      wbs: node.index,
      name: node.name,
      hours: node.hours,
      skill_id: skill_id,
      key: node.key
    }
  end

  defp schedule(leaves, steps, graph, per) do
    lasts =
      Map.new(Enum.group_by(leaves, & &1.skill_id), fn {id, group} ->
        {id, List.last(group).wbs}
      end)

    on_path = MapSet.new(Enum.map(steps, & &1.skill_id))
    order = Map.new(Enum.with_index(steps), fn {step, index} -> {step.skill_id, index} end)

    {done, _prev} =
      Enum.reduce(leaves, {%{}, nil}, fn leaf, {done, prev} ->
        place(leaf, prev, done, graph, on_path, order, lasts, per)
      end)

    done
  end

  defp place(leaf, prev, done, graph, on_path, order, lasts, per) do
    preds = predecessors(leaf, prev, graph, on_path, order, lasts)
    start = pred_finish(preds, done)
    finish = start + leaf.hours

    timed =
      Map.merge(leaf, %{
        predecessors: preds,
        start_hour: start,
        finish_hour: finish,
        start_week: start_week(start, per),
        finish_week: finish_week(finish, per)
      })

    {Map.put(done, leaf.wbs, timed), timed}
  end

  defp predecessors(leaf, %{skill_id: id, wbs: wbs}, _graph, _on_path, _order, _lasts)
       when id == leaf.skill_id do
    [wbs]
  end

  defp predecessors(leaf, _prev, graph, on_path, order, lasts) do
    graph
    |> Graph.requires(leaf.skill_id)
    |> Enum.filter(&MapSet.member?(on_path, &1))
    |> Enum.sort_by(&Map.get(order, &1, 0))
    |> Enum.map(&Map.fetch!(lasts, &1))
  end

  defp pred_finish([], _done), do: 0

  defp pred_finish(preds, done) do
    preds
    |> Enum.map(&done[&1].finish_hour)
    |> Enum.max()
  end

  defp skill_row(step, scheduled, per) do
    children = topic_rows(step.topics, step.skill_id, scheduled, per, 1)
    summary(step.index, step.name, step.hours, step.skill_id, nil, children, per, 0)
  end

  defp topic_rows(nodes, skill_id, scheduled, per, depth) do
    Enum.map(nodes, fn node ->
      topic_row(node, skill_id, scheduled, per, depth)
    end)
  end

  defp topic_row(%{topics: []} = node, skill_id, scheduled, _per, depth) do
    timed = Map.fetch!(scheduled, node.index)

    %Row{
      wbs: node.index,
      name: node.name,
      hours: node.hours,
      summary?: false,
      depth: depth,
      skill_id: skill_id,
      topic_key: node.key,
      predecessors: timed.predecessors,
      start_hour: timed.start_hour,
      finish_hour: timed.finish_hour,
      start_week: timed.start_week,
      finish_week: timed.finish_week
    }
  end

  defp topic_row(node, skill_id, scheduled, per, depth) do
    children = topic_rows(node.topics, skill_id, scheduled, per, depth + 1)
    summary(node.index, node.name, node.hours, skill_id, node.key, children, per, depth)
  end

  defp summary(wbs, name, hours, skill_id, key, children, per, depth) do
    start_hour = extreme(children, & &1.start_hour, &Enum.min/1)
    finish_hour = extreme(children, & &1.finish_hour, &Enum.max/1)

    %Row{
      wbs: wbs,
      name: name,
      hours: hours,
      summary?: true,
      depth: depth,
      skill_id: skill_id,
      topic_key: key,
      predecessors: first_preds(children),
      start_hour: start_hour,
      finish_hour: finish_hour,
      start_week: start_week(start_hour, per),
      finish_week: finish_week(finish_hour, per),
      children: children
    }
  end

  defp first_preds([first | _]), do: first.predecessors
  defp first_preds([]), do: []

  defp extreme([], _pick, _agg), do: 0

  defp extreme(children, pick, agg) do
    children |> Enum.map(pick) |> then(agg)
  end

  defp total_weeks(scheduled) when map_size(scheduled) == 0, do: 0

  defp total_weeks(scheduled) do
    scheduled
    |> Map.values()
    |> Enum.map(& &1.finish_week)
    |> Enum.max()
  end

  defp start_week(_hour, per) when per < 1, do: 1
  defp start_week(hour, per), do: div(hour, per) + 1

  defp finish_week(0, _per), do: 1
  defp finish_week(hour, per), do: div(hour - 1, per) + 1
end
