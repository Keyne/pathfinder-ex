defmodule Pathfinder.Learners.Learner do
  @moduledoc "A learner profile and the plan snapshot stored with them."

  use Ecto.Schema
  import Ecto.Changeset

  schema "learners" do
    field :name, :string, default: "Learner"
    field :goal_text, :string, default: ""
    field :goal_provider, :string
    field :goal_note, :string
    field :explanation_provider, :string
    field :path_snapshot, Pathfinder.Ecto.JSON, default: []
    field :accepted_order, Pathfinder.Ecto.JSON
    field :last_diff, Pathfinder.Ecto.JSON
    belongs_to :tenant, Pathfinder.Accounts.Tenant

    has_many :skills, Pathfinder.Learners.LearnerSkill
    has_many :targets, Pathfinder.Learners.Target
    has_many :gap_edits, Pathfinder.Learners.GapEdit
    has_many :marks, Pathfinder.Learners.ProgressMark
    has_many :explanations, Pathfinder.Learners.Explanation

    timestamps(type: :utc_datetime)
  end

  @fields [
    :name,
    :goal_text,
    :goal_provider,
    :goal_note,
    :explanation_provider,
    :path_snapshot,
    :accepted_order,
    :last_diff,
    :tenant_id
  ]

  def changeset(learner, attrs) do
    learner
    |> cast(attrs, @fields)
    |> validate_required([:name])
    |> unique_constraint(:tenant_id)
    |> validate_length(:name, min: 1, max: 80)
    |> validate_length(:goal_text, max: 2_000)
  end
end
