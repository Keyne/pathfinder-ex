defmodule Pathfinder.Profile do
  @moduledoc """
  In-memory learner: skills held, a free-text goal, target skills, and gap edits.

  `Pathfinder.Learners` persists this struct. Planning stays pure and does
  not touch the database.
  """

  alias Pathfinder.Catalog

  defstruct name: "Learner",
            goal_text: "",
            skills: %{},
            targets: MapSet.new(),
            added: MapSet.new(),
            removed: MapSet.new()

  @type t :: %__MODULE__{
          name: String.t(),
          goal_text: String.t(),
          skills: %{Catalog.id() => %{level: non_neg_integer(), years: non_neg_integer()}},
          targets: MapSet.t(Catalog.id()),
          added: MapSet.t(Catalog.id()),
          removed: MapSet.t(Catalog.id())
        }

  @spec put_skill(t(), Catalog.id(), integer(), integer()) ::
          {:ok, t()} | {:error, :unknown_skill | :invalid_level | :invalid_years}
  def put_skill(%__MODULE__{} = profile, skill_id, level, years) do
    with :ok <- known(skill_id),
         :ok <- check_level(level),
         :ok <- check_years(years) do
      skills = Map.put(profile.skills, skill_id, %{level: level, years: years})
      {:ok, %{profile | skills: skills}}
    end
  end

  @spec drop_skill(t(), Catalog.id()) :: {:ok, t()}
  def drop_skill(%__MODULE__{} = profile, skill_id) do
    {:ok, %{profile | skills: Map.delete(profile.skills, skill_id)}}
  end

  @spec put_target(t(), Catalog.id()) :: {:ok, t()} | {:error, :unknown_skill}
  def put_target(%__MODULE__{} = profile, skill_id) do
    with :ok <- known(skill_id) do
      {:ok, %{profile | targets: MapSet.put(profile.targets, skill_id)}}
    end
  end

  @spec drop_target(t(), Catalog.id()) :: {:ok, t()}
  def drop_target(%__MODULE__{} = profile, skill_id) do
    {:ok, %{profile | targets: MapSet.delete(profile.targets, skill_id)}}
  end

  @doc """
  Replace target skills and clear manual gap edits.

  Resolving a new goal uses this so leftover add/remove edits do not
  fight the new target set.
  """
  @spec replace_targets(t(), [Catalog.id()]) ::
          {:ok, t()} | {:error, :invalid_skills | {:unknown_skills, list()}}
  def replace_targets(%__MODULE__{} = profile, skill_ids) do
    with {:ok, ids} <- known_list(skill_ids) do
      {:ok, %{profile | targets: MapSet.new(ids), added: MapSet.new(), removed: MapSet.new()}}
    end
  end

  @spec level(t(), Catalog.id()) :: non_neg_integer()
  def level(%__MODULE__{} = profile, skill_id) do
    case Map.get(profile.skills, skill_id) do
      %{level: level} -> level
      nil -> 0
    end
  end

  @spec years(t(), Catalog.id()) :: non_neg_integer()
  def years(%__MODULE__{} = profile, skill_id) do
    case Map.get(profile.skills, skill_id) do
      %{years: years} -> years
      nil -> 0
    end
  end

  defp known(id) do
    if Catalog.known?(id), do: :ok, else: {:error, :unknown_skill}
  end

  defp known_list(ids) when is_list(ids) do
    unknown = Enum.reject(ids, &(is_integer(&1) and Catalog.known?(&1)))

    case unknown do
      [] -> {:ok, Enum.uniq(ids)}
      ids -> {:error, {:unknown_skills, ids}}
    end
  end

  defp known_list(_ids), do: {:error, :invalid_skills}

  defp check_level(level) when is_integer(level) and level in 0..4, do: :ok
  defp check_level(_level), do: {:error, :invalid_level}

  defp check_years(years) when is_integer(years) and years >= 0 and years <= 60, do: :ok
  defp check_years(_years), do: {:error, :invalid_years}
end
