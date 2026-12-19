defmodule Pathfinder.Learners.Book do
  @moduledoc "A saved learning book generated from a goal or a catalog path."

  use Ecto.Schema
  import Ecto.Changeset

  schema "books" do
    field :title, :string
    field :goal, :string, default: ""
    field :target_subject, :string, default: ""
    field :fingerprint, :string
    field :last_node_path, :string, default: ""
    field :provider, :string
    field :last_opened_at, :utc_datetime
    field :slug, :string
    field :subtitle, :string, default: ""
    field :description, :string, default: ""
    field :category, :string, default: ""
    field :display_order, :integer, default: 0
    field :published, :boolean, default: false
    belongs_to :learner, Pathfinder.Learners.Learner
    belongs_to :tenant, Pathfinder.Accounts.Tenant
    has_many :nodes, Pathfinder.Learners.BookNode
    has_many :articles, Pathfinder.Learners.BookArticle

    timestamps(type: :utc_datetime)
  end

  def changeset(book, attrs) do
    book
    |> cast(attrs, [
      :learner_id,
      :tenant_id,
      :title,
      :goal,
      :target_subject,
      :fingerprint,
      :last_node_path,
      :provider,
      :last_opened_at,
      :slug,
      :subtitle,
      :description,
      :category,
      :display_order,
      :published
    ])
    |> validate_required([:learner_id, :title, :fingerprint])
    |> unique_constraint([:learner_id, :fingerprint])
    |> unique_constraint([:tenant_id, :slug])
  end

  def metadata_changeset(book, attrs) do
    book
    |> cast(attrs, [
      :title,
      :subtitle,
      :description,
      :slug,
      :category,
      :display_order,
      :published
    ])
    |> update_change(:title, &trim/1)
    |> update_change(:slug, &normalize_slug/1)
    |> validate_required([:title, :slug])
    |> validate_length(:title, min: 1, max: 160)
    |> validate_length(:slug, min: 1, max: 80)
    |> validate_format(:slug, ~r/^[a-z0-9]+(?:-[a-z0-9]+)*$/,
      message: "must be lowercase letters, numbers, and hyphens"
    )
    |> unique_constraint([:tenant_id, :slug])
  end

  defp trim(nil), do: nil
  defp trim(value) when is_binary(value), do: String.trim(value)

  defp normalize_slug(nil), do: nil
  defp normalize_slug(value) when is_binary(value), do: Pathfinder.Slug.from(value, "")
end
