defmodule Pathfinder.Topics.Cache do
  @moduledoc """
  Generated outline levels, keyed by skill id and node path.

  A path of `""` is the skill itself. A subtopic path is its slug.
  Deeper paths join slugs with `/`.
  """

  import Ecto.Query

  alias Pathfinder.Repo
  alias Pathfinder.Topics.Depth

  @type level :: %{detail: String.t(), children: [map()], provider: String.t()}

  @spec get(pos_integer(), String.t()) :: level() | nil
  def get(skill_id, node_path) when is_integer(skill_id) and is_binary(node_path) do
    case Repo.get_by(Depth, skill_id: skill_id, node_path: node_path) do
      nil -> nil
      row -> present(row)
    end
  end

  @spec put(pos_integer(), String.t(), String.t(), [map()], atom() | String.t()) ::
          {:ok, level()} | {:error, Ecto.Changeset.t()}
  def put(skill_id, node_path, detail, children, provider)
      when is_integer(skill_id) and is_binary(node_path) do
    attrs = %{
      skill_id: skill_id,
      node_path: node_path,
      detail: detail,
      children: children,
      provider: to_string(provider)
    }

    result =
      case Repo.get_by(Depth, skill_id: skill_id, node_path: node_path) do
        nil -> %Depth{}
        row -> row
      end
      |> Depth.changeset(attrs)
      |> Repo.insert_or_update()

    case result do
      {:ok, row} -> {:ok, present(row)}
      {:error, changeset} -> {:error, changeset}
    end
  end

  @spec map_for([pos_integer()]) :: %{{pos_integer(), String.t()} => level()}
  def map_for(skill_ids) when is_list(skill_ids) do
    Depth
    |> where([row], row.skill_id in ^skill_ids)
    |> Repo.all()
    |> Map.new(fn row -> {{row.skill_id, row.node_path}, present(row)} end)
  end

  defp present(row) do
    %{detail: row.detail, children: row.children || [], provider: row.provider}
  end
end
