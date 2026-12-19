defmodule Pathfinder.Learners.BookNode do
  @moduledoc "One chapter or section in a saved book, with curation state."

  use Ecto.Schema
  import Ecto.Changeset

  schema "book_nodes" do
    field :path, :string
    field :parent_path, :string, default: ""
    field :position, :integer, default: 0
    field :kind, :string, default: "section"
    field :title, :string
    field :summary, :string, default: ""
    field :skill_id, :integer
    field :expansion_depth, :integer, default: 1
    field :bookmarked, :boolean, default: false
    field :read, :boolean, default: false
    field :notes, :string, default: ""
    field :curated_text, :string, default: ""
    field :sources, Pathfinder.Ecto.JSON, default: []
    belongs_to :book, Pathfinder.Learners.Book

    timestamps(type: :utc_datetime)
  end

  def changeset(node, attrs) do
    node
    |> cast(attrs, [
      :book_id,
      :path,
      :parent_path,
      :position,
      :kind,
      :title,
      :summary,
      :skill_id,
      :expansion_depth,
      :bookmarked,
      :read,
      :notes,
      :curated_text,
      :sources
    ])
    |> validate_required([:book_id, :path, :title, :kind])
    |> unique_constraint([:book_id, :path])
  end
end
