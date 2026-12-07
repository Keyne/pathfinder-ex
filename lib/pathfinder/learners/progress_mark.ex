defmodule Pathfinder.Learners.ProgressMark do
  @moduledoc "A path step the learner has marked done."

  use Ecto.Schema
  import Ecto.Changeset

  alias Pathfinder.Learners.SkillCheck

  schema "progress_marks" do
    field :skill_id, :integer
    field :topic_id, :string, default: ""
    belongs_to :learner, Pathfinder.Learners.Learner

    timestamps(type: :utc_datetime)
  end

  def changeset(mark, attrs) do
    mark
    |> cast(attrs, [:learner_id, :skill_id, :topic_id])
    |> validate_required([:learner_id, :skill_id])
    |> put_blank_topic()
    |> SkillCheck.validate_known()
    |> unique_constraint([:learner_id, :skill_id, :topic_id])
  end

  defp put_blank_topic(changeset) do
    if get_field(changeset, :topic_id) in [nil, ""] do
      put_change(changeset, :topic_id, "")
    else
      changeset
    end
  end
end
