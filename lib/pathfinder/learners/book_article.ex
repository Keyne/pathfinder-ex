defmodule Pathfinder.Learners.BookArticle do
  @moduledoc "An expanded article for one book node at Level 2 or Level 3."

  use Ecto.Schema
  import Ecto.Changeset

  schema "book_articles" do
    field :node_path, :string
    field :level, :integer
    field :body, :string, default: ""
    field :example, :string, default: ""
    field :pitfalls, Pathfinder.Ecto.JSON, default: []
    field :check_question, :string, default: ""
    field :practice, :string, default: ""
    field :references, Pathfinder.Ecto.JSON, default: []
    field :terms, Pathfinder.Ecto.JSON, default: []
    field :sources, Pathfinder.Ecto.JSON, default: []
    field :provider, :string, default: "fallback"
    belongs_to :book, Pathfinder.Learners.Book

    timestamps(type: :utc_datetime)
  end

  def changeset(article, attrs) do
    article
    |> cast(attrs, [
      :book_id,
      :node_path,
      :level,
      :body,
      :example,
      :pitfalls,
      :check_question,
      :practice,
      :references,
      :terms,
      :sources,
      :provider
    ])
    |> validate_required([:book_id, :node_path, :level, :body, :provider])
    |> unique_constraint([:book_id, :node_path, :level])
  end
end
