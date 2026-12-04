defmodule Pathfinder.Learners.GapEdit do
  @moduledoc "An explicit add or remove on top of the computed gap."

  use Ecto.Schema
  import Ecto.Changeset

  alias Pathfinder.Learners.SkillCheck

  schema "gap_edits" do
    field :skill_id, :integer
    field :action, :string
    belongs_to :learner, Pathfinder.Learners.Learner

    timestamps(type: :utc_datetime)
  end

  def changeset(edit, attrs) do
    edit
    |> cast(attrs, [:learner_id, :skill_id, :action])
    |> validate_required([:learner_id, :skill_id, :action])
    |> validate_inclusion(:action, ["add", "remove"])
    |> SkillCheck.validate_known()
    |> unique_constraint([:learner_id, :skill_id])
  end
end
