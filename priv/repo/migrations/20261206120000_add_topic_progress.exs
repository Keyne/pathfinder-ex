defmodule Pathfinder.Repo.Migrations.AddTopicProgress do
  use Ecto.Migration

  def change do
    alter table(:progress_marks) do
      add :topic_id, :string, null: false, default: ""
    end

    drop_if_exists unique_index(:progress_marks, [:learner_id, :skill_id])

    create unique_index(:progress_marks, [:learner_id, :skill_id, :topic_id])
  end
end
