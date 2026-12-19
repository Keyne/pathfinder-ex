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
    belongs_to :learner, Pathfinder.Learners.Learner
    has_many :nodes, Pathfinder.Learners.BookNode
    has_many :articles, Pathfinder.Learners.BookArticle

    timestamps(type: :utc_datetime)
  end

  def changeset(book, attrs) do
    book
    |> cast(attrs, [
      :learner_id,
      :title,
      :goal,
      :target_subject,
      :fingerprint,
      :last_node_path,
      :provider,
      :last_opened_at
    ])
    |> validate_required([:learner_id, :title, :fingerprint])
    |> unique_constraint([:learner_id, :fingerprint])
  end
end
