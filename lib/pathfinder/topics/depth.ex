defmodule Pathfinder.Topics.Depth do
  @moduledoc "A generated outline level, cached by skill and node path."

  use Ecto.Schema
  import Ecto.Changeset

  schema "topic_depths" do
    field :skill_id, :integer
    field :node_path, :string, default: ""
    field :detail, :string
    field :children, Pathfinder.Ecto.JSON
    field :provider, :string

    timestamps(type: :utc_datetime)
  end

  def changeset(depth, attrs) do
    depth
    |> cast(attrs, [:skill_id, :node_path, :detail, :children, :provider])
    |> validate_required([:skill_id, :node_path, :detail, :children, :provider])
    |> unique_constraint([:skill_id, :node_path])
  end
end
