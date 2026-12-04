defmodule Pathfinder.Learners.Target do
  @moduledoc "A skill the learner's goal asks for, before prerequisites are expanded."

  use Ecto.Schema
  import Ecto.Changeset

  alias Pathfinder.Learners.SkillCheck

  schema "learner_targets" do
    field :skill_id, :integer
    belongs_to :learner, Pathfinder.Learners.Learner

    timestamps(type: :utc_datetime)
  end

  def changeset(target, attrs) do
    target
    |> cast(attrs, [:learner_id, :skill_id])
    |> validate_required([:learner_id, :skill_id])
    |> SkillCheck.validate_known()
    |> unique_constraint([:learner_id, :skill_id])
  end
end
