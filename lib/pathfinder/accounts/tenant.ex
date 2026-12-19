defmodule Pathfinder.Accounts.Tenant do
  @moduledoc "A workspace that owns one learner and that tenant's books."

  use Ecto.Schema
  import Ecto.Changeset

  schema "tenants" do
    field :name, :string
    field :slug, :string
    has_one :user, Pathfinder.Accounts.User
    has_one :learner, Pathfinder.Learners.Learner
    has_many :books, Pathfinder.Learners.Book

    timestamps(type: :utc_datetime)
  end

  def changeset(tenant, attrs) do
    tenant
    |> cast(attrs, [:name, :slug])
    |> update_change(:name, &trim/1)
    |> update_change(:slug, &normalize_slug/1)
    |> validate_required([:name, :slug])
    |> validate_length(:name, min: 1, max: 80)
    |> validate_length(:slug, min: 1, max: 80)
    |> validate_format(:slug, ~r/^[a-z0-9]+(?:-[a-z0-9]+)*$/,
      message: "must be lowercase letters, numbers, and hyphens"
    )
    |> unique_constraint(:slug)
  end

  defp trim(nil), do: nil
  defp trim(value) when is_binary(value), do: String.trim(value)

  defp normalize_slug(nil), do: nil

  defp normalize_slug(value) when is_binary(value) do
    Pathfinder.Slug.from(value, "")
  end
end
