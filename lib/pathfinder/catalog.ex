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
end
