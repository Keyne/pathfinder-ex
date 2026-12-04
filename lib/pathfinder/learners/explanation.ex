defmodule Pathfinder.Learners.Explanation do
  @moduledoc "Why a path step matters, as returned by a provider."

  use Ecto.Schema
  import Ecto.Changeset

  alias Pathfinder.Learners.SkillCheck

  schema "explanations" do
    field :skill_id, :integer
    field :body, :string
    belongs_to :learner, Pathfinder.Learners.Learner

    timestamps(type: :utc_datetime)
  end

  def changeset(explanation, attrs) do
    explanation
    |> cast(attrs, [:learner_id, :skill_id, :body])
    |> validate_required([:learner_id, :skill_id, :body])
    |> validate_length(:body, min: 1, max: 500)
    |> SkillCheck.validate_known()
    |> unique_constraint([:learner_id, :skill_id])
  end
end
