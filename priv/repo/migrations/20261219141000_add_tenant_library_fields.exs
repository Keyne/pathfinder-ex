defmodule Pathfinder.Repo.Migrations.AddTenantLibraryFields do
  use Ecto.Migration

  def change do
    alter table(:learners) do
      add :tenant_id, references(:tenants, on_delete: :nilify_all)
    end

    create unique_index(:learners, [:tenant_id])

    alter table(:books) do
      add :tenant_id, references(:tenants, on_delete: :nilify_all)
      add :slug, :string
      add :subtitle, :string, null: false, default: ""
      add :description, :text, null: false, default: ""
      add :category, :string, null: false, default: ""
      add :display_order, :integer, null: false, default: 0
      add :published, :boolean, null: false, default: false
    end

    create index(:books, [:tenant_id])
    create unique_index(:books, [:tenant_id, :slug])
    create index(:books, [:published])
  end
end
