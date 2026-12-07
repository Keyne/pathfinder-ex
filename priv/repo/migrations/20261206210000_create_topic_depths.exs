defmodule Pathfinder.Repo.Migrations.CreateTopicDepths do
  use Ecto.Migration

  def change do
    create table(:topic_depths) do
      add :skill_id, :integer, null: false
      add :node_path, :string, null: false, default: ""
      add :detail, :text, null: false
      add :children, :text, null: false, default: "[]"
      add :provider, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:topic_depths, [:skill_id, :node_path])
  end
end
