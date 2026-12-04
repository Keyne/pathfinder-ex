defmodule Pathfinder.Repo.Migrations.CreateLearners do
  use Ecto.Migration

  def change do
    create table(:learners) do
      add :name, :string, null: false, default: "Learner"
      add :goal_text, :text, null: false, default: ""
      add :goal_provider, :string
      add :goal_note, :text
      add :explanation_provider, :string
      add :path_snapshot, :text, null: false, default: "[]"
      add :last_diff, :text

      timestamps(type: :utc_datetime)
    end

    create table(:learner_skills) do
      add :learner_id, references(:learners, on_delete: :delete_all), null: false
      add :skill_id, :integer, null: false
      add :level, :integer, null: false
      add :years, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create unique_index(:learner_skills, [:learner_id, :skill_id])

    create table(:learner_targets) do
      add :learner_id, references(:learners, on_delete: :delete_all), null: false
      add :skill_id, :integer, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:learner_targets, [:learner_id, :skill_id])

    create table(:gap_edits) do
      add :learner_id, references(:learners, on_delete: :delete_all), null: false
      add :skill_id, :integer, null: false
      add :action, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:gap_edits, [:learner_id, :skill_id])

    create table(:progress_marks) do
      add :learner_id, references(:learners, on_delete: :delete_all), null: false
      add :skill_id, :integer, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:progress_marks, [:learner_id, :skill_id])

    create table(:explanations) do
      add :learner_id, references(:learners, on_delete: :delete_all), null: false
      add :skill_id, :integer, null: false
      add :body, :text, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:explanations, [:learner_id, :skill_id])
  end
end
