defmodule Pathfinder.Repo.Migrations.AddAcceptedOrder do
  use Ecto.Migration

  def change do
    alter table(:learners) do
      add :accepted_order, :text
    end
  end
end
