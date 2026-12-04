defmodule Pathfinder.Gap do
  @moduledoc """
  Skills still to learn for a profile's targets.

  The gap is the transitive closure of the targets and any included
  skills, minus skills already held at a working level, minus skills
  the learner explicitly removed.
  """

  alias Pathfinder.Catalog
  alias Pathfinder.Graph
  alias Pathfinder.Levels
  alias Pathfinder.Profile

  defstruct [:targets, :added, :removed, :closure, :met, :missing]

  @type t :: %__MODULE__{
          targets: MapSet.t(Catalog.id()),
          added: MapSet.t(Catalog.id()),
          removed: MapSet.t(Catalog.id()),
          closure: MapSet.t(Catalog.id()),
          met: MapSet.t(Catalog.id()),
          missing: MapSet.t(Catalog.id())
        }

  @spec analyze(Profile.t(), Graph.t()) :: t()
  def analyze(%Profile{} = profile, %Graph{} = graph) do
    closure = Graph.closure(graph, MapSet.union(profile.targets, profile.added))
    met = met_ids(profile)

    missing =
      closure
      |> MapSet.difference(met)
      |> MapSet.difference(profile.removed)

    %__MODULE__{
      targets: profile.targets,
      added: profile.added,
      removed: profile.removed,
      closure: closure,
      met: met,
      missing: missing
    }
  end

  @spec include(Profile.t(), Catalog.id()) :: {:ok, Profile.t()} | {:error, :unknown_skill}
  def include(%Profile{} = profile, skill_id) do
    if Catalog.known?(skill_id) do
      profile = %{
        profile
        | added: MapSet.put(profile.added, skill_id),
          removed: MapSet.delete(profile.removed, skill_id)
      }

      {:ok, profile}
    else
      {:error, :unknown_skill}
    end
  end

  @spec exclude(Profile.t(), Catalog.id()) :: {:ok, Profile.t()} | {:error, :unknown_skill}
  def exclude(%Profile{} = profile, skill_id) do
    if Catalog.known?(skill_id) do
      profile = %{
        profile
        | removed: MapSet.put(profile.removed, skill_id),
          added: MapSet.delete(profile.added, skill_id)
      }

      {:ok, profile}
    else
      {:error, :unknown_skill}
    end
  end

  defp met_ids(profile) do
    profile.skills
    |> Enum.filter(fn {_id, %{level: level}} -> Levels.met?(level) end)
    |> MapSet.new(fn {id, _skill} -> id end)
  end
end
