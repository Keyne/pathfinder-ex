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

  defmodule Step do
    @moduledoc "One skill on the path, with the hours left for this learner."

    defstruct [:skill_id, :name, :hours, :base_hours, :level, :years]

    @type t :: %__MODULE__{
            skill_id: Catalog.id(),
            name: String.t(),
            hours: non_neg_integer(),
            base_hours: pos_integer(),
            level: non_neg_integer(),
            years: non_neg_integer()
          }
  end

  defstruct steps: [], total_hours: 0, weeks_at_ten_hours: 0

  @type t :: %__MODULE__{
          steps: [Step.t()],
          total_hours: non_neg_integer(),
          weeks_at_ten_hours: non_neg_integer()
        }

  @hours_per_week 10

  @spec build(Profile.t(), Graph.t()) :: t()
  def build(%Profile{} = profile, %Graph{} = graph) do
    gap = Gap.analyze(profile, graph)
    {:ok, ids} = Graph.topo_sort(graph, gap.missing)
    steps = Enum.map(ids, &step(profile, graph, &1))
    total = steps |> Enum.map(& &1.hours) |> Enum.sum()

    %__MODULE__{steps: steps, total_hours: total, weeks_at_ten_hours: weeks(total)}
  end

  defp step(profile, graph, id) do
    base = Graph.hours(graph, id)
    level = Profile.level(profile, id)
    years = Profile.years(profile, id)

    %Step{
      skill_id: id,
      name: Catalog.fetch!(id).name,
      base_hours: base,
      hours: estimate(base, level, years),
      level: level,
      years: years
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
