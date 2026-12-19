defmodule Pathfinder.Repo.Migrations.CreateBooks do
  use Ecto.Migration

  def change do
    create table(:books) do
      add :learner_id, references(:learners, on_delete: :delete_all), null: false
      add :title, :string, null: false
      add :goal, :text, null: false, default: ""
      add :target_subject, :string, null: false, default: ""
      add :fingerprint, :string, null: false
      add :last_node_path, :string, null: false, default: ""
      add :provider, :string
      add :last_opened_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:books, [:learner_id])
    create unique_index(:books, [:learner_id, :fingerprint])

    create table(:book_nodes) do
      add :book_id, references(:books, on_delete: :delete_all), null: false
      add :path, :string, null: false
      add :parent_path, :string, null: false, default: ""
      add :position, :integer, null: false, default: 0
      add :kind, :string, null: false, default: "section"
      add :title, :string, null: false
      add :summary, :text, null: false, default: ""
      add :skill_id, :integer
      add :expansion_depth, :integer, null: false, default: 1
      add :bookmarked, :boolean, null: false, default: false
      add :read, :boolean, null: false, default: false
      add :notes, :text, null: false, default: ""
      add :curated_text, :text, null: false, default: ""
      add :sources, :text, null: false, default: "[]"

      timestamps(type: :utc_datetime)
    end

    create unique_index(:book_nodes, [:book_id, :path])
    create index(:book_nodes, [:book_id, :parent_path])

    create table(:book_articles) do
      add :book_id, references(:books, on_delete: :delete_all), null: false
      add :node_path, :string, null: false
      add :level, :integer, null: false
      add :body, :text, null: false, default: ""
      add :example, :text, null: false, default: ""
      add :pitfalls, :text, null: false, default: "[]"
      add :check_question, :text, null: false, default: ""
      add :practice, :text, null: false, default: ""
      add :references, :text, null: false, default: "[]"
      add :terms, :text, null: false, default: "[]"
      add :sources, :text, null: false, default: "[]"
      add :provider, :string, null: false, default: "fallback"

      timestamps(type: :utc_datetime)
    end

    create unique_index(:book_articles, [:book_id, :node_path, :level])
  end
end
