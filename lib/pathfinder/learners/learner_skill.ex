defmodule Pathfinder.Learners.LearnerSkill do
  @moduledoc "A catalog skill the learner holds, with a level and years of experience."

  use Ecto.Schema
  import Ecto.Changeset

  alias Pathfinder.Learners.SkillCheck

  schema "learner_skills" do
    field :skill_id, :integer
    field :level, :integer
    field :years, :integer, default: 0
    belongs_to :learner, Pathfinder.Learners.Learner

    timestamps(type: :utc_datetime)
  end

  def changeset(skill, attrs) do
    skill
    |> cast(attrs, [:learner_id, :skill_id, :level, :years])
    |> validate_required([:learner_id, :skill_id, :level, :years])
    |> validate_number(:level, greater_than_or_equal_to: 0, less_than_or_equal_to: 4)
    |> validate_number(:years, greater_than_or_equal_to: 0, less_than_or_equal_to: 60)
    |> SkillCheck.validate_known()
    |> unique_constraint([:learner_id, :skill_id])
  end
end
