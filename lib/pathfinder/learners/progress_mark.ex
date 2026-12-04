defmodule Pathfinder.Learners.ProgressMark do
  @moduledoc "A path step the learner has marked done."

  use Ecto.Schema
  import Ecto.Changeset

  alias Pathfinder.Learners.SkillCheck

  schema "progress_marks" do
    field :skill_id, :integer
    belongs_to :learner, Pathfinder.Learners.Learner

    timestamps(type: :utc_datetime)
  end

  def changeset(mark, attrs) do
    mark
    |> cast(attrs, [:learner_id, :skill_id])
    |> validate_required([:learner_id, :skill_id])
    |> SkillCheck.validate_known()
    |> unique_constraint([:learner_id, :skill_id])
  end
end
