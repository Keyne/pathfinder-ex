defmodule Pathfinder.Catalog do
  @moduledoc """
  The fixed skill taxonomy from `skills.json`.

  `parent_id` groups a skill under a category. It is not a learning
  prerequisite. Prerequisites live in `Pathfinder.Graph`.
  """

  @type id :: pos_integer()
  @type skill :: %{id: id(), name: String.t(), parent_id: id() | nil}

  @skills_path Path.expand("../../skills.json", __DIR__)
  @external_resource @skills_path

  @skills @skills_path
          |> File.read!()
          |> Jason.decode!()
          |> Enum.map(fn raw ->
            %{id: raw["id"], name: raw["name"], parent_id: raw["parent_id"]}
          end)

  @by_id Map.new(@skills, &{&1.id, &1})
  @ids MapSet.new(Map.keys(@by_id))

  @spec skills() :: [skill()]
  def skills, do: @skills

  @spec by_id() :: %{id() => skill()}
  def by_id, do: @by_id

  @spec ids() :: MapSet.t(id())
  def ids, do: @ids

  @spec known?(id()) :: boolean()
  def known?(id), do: Map.has_key?(@by_id, id)

  @spec fetch(id()) :: {:ok, skill()} | :error
  def fetch(id), do: Map.fetch(@by_id, id)

  @spec fetch!(id()) :: skill()
  def fetch!(id), do: Map.fetch!(@by_id, id)

  @spec name(id()) :: String.t() | nil
  def name(id) do
    case fetch(id) do
      {:ok, skill} -> skill.name
      :error -> nil
    end
  end

  @spec match_name(String.t()) :: skill() | nil
  def match_name(name) when is_binary(name) do
    needle = normalize_name(name)

    Enum.find(@skills, fn skill -> normalize_name(skill.name) == needle end)
  end

  def match_name(_name), do: nil

  @spec search(String.t(), pos_integer()) :: [skill()]
  def search(query, limit \\ 8) when is_binary(query) and is_integer(limit) and limit > 0 do
    needle = normalize_name(query)

    @skills
    |> Enum.filter(fn skill ->
      needle == "" or String.contains?(normalize_name(skill.name), needle)
    end)
    |> Enum.sort_by(& &1.name)
    |> Enum.take(limit)
  end

  defp normalize_name(name) do
    name |> String.trim() |> String.downcase()
  end
end
