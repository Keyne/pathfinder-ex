defmodule Pathfinder.Path do
  @moduledoc """
  Learning path for a gap.

  Steps are a topological order of the missing skills, prerequisites
  first. Hours start from the base estimate in the prerequisite graph
  and shrink when the learner is already a beginner, and a bit more
  when that beginner has two or more years of experience.

  The summary also converts the total into weeks of ten hours.
  """

  alias Pathfinder.Catalog
  alias Pathfinder.Gap
  alias Pathfinder.Graph
  alias Pathfinder.Profile
  alias Pathfinder.Suggestions
  alias Pathfinder.Topics

  defmodule Step do
    @moduledoc "One skill on the path, with the hours left for this learner."

    defstruct [:skill_id, :name, :hours, :base_hours, :level, :years, :index, topics: []]

    @type t :: %__MODULE__{
            skill_id: Catalog.id(),
            name: String.t(),
            hours: non_neg_integer(),
            base_hours: pos_integer(),
            level: non_neg_integer(),
            years: non_neg_integer(),
            index: String.t() | nil,
            topics: [Topics.Node.t()]
          }
  end

  defstruct steps: [], total_hours: 0, weeks_at_ten_hours: 0

  @type t :: %__MODULE__{
          steps: [Step.t()],
          total_hours: non_neg_integer(),
          weeks_at_ten_hours: non_neg_integer()
        }

  @hours_per_week 10

  @spec build(Profile.t(), Graph.t(), keyword()) :: t()
  def build(%Profile{} = profile, %Graph{} = graph, opts \\ []) do
    gap = Gap.analyze(profile, graph)
    {:ok, topo} = Graph.topo_sort(graph, gap.missing)
    ids = chosen_order(graph, topo, Keyword.get(opts, :order))
    steps = ids |> Enum.map(&step(profile, graph, &1)) |> index_steps()
    total = steps |> Enum.map(& &1.hours) |> Enum.sum()

    %__MODULE__{steps: steps, total_hours: total, weeks_at_ten_hours: weeks(total)}
  end

  defp chosen_order(graph, topo, order) when is_list(order) and order != [] do
    case Suggestions.review_order(graph, topo, order) do
      {:ok, custom} when is_list(custom) -> custom
      _other -> topo
    end
  end

  defp chosen_order(_graph, topo, _order), do: topo

  defp index_steps(steps) do
    steps
    |> Enum.with_index(1)
    |> Enum.map(fn {step, number} ->
      prefix = Integer.to_string(number)
      %{step | index: prefix, topics: Topics.index(step.topics, prefix)}
    end)
  end

  defp step(profile, graph, id) do
    base = Graph.hours(graph, id)
    level = Profile.level(profile, id)
    years = Profile.years(profile, id)
    hours = estimate(base, level, years)

    %Step{
      skill_id: id,
      name: Catalog.fetch!(id).name,
      base_hours: base,
      hours: hours,
      level: level,
      years: years,
      topics: id |> Topics.tree() |> Topics.scale(hours)
    }
  end

  defp estimate(base, level, years) do
    ratio =
      cond do
        level <= 0 -> 1.0
        level == 1 and years >= 2 -> 0.4
        level == 1 -> 0.5
        true -> 0.0
      end

    hours = round(base * ratio)
    if ratio == 0.0, do: 0, else: max(hours, 1)
  end

  defp weeks(0), do: 0
  defp weeks(hours), do: div(hours + @hours_per_week - 1, @hours_per_week)
end
