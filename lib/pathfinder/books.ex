defmodule Pathfinder.Books do
  @moduledoc """
  Persists generated books, node curation, and expanded articles.

  The LLM never writes these rows. LiveView asks this context after a
  validated outline or expansion. Private reads and writes take a
  tenant id. Unowned legacy rows stay out of other tenants' libraries.
  """

  import Ecto.Query

  alias Pathfinder.Book
  alias Pathfinder.Learners
  alias Pathfinder.Learners.Book, as: BookRow
  alias Pathfinder.Learners.BookArticle
  alias Pathfinder.Learners.BookNode
  alias Pathfinder.Learners.Learner
  alias Pathfinder.Repo
  alias Pathfinder.Slug

  @preloads [:nodes, :articles]

  @spec list(pos_integer()) :: [BookRow.t()]
  def list(learner_id) when is_integer(learner_id) do
    BookRow
    |> where([book], book.learner_id == ^learner_id)
    |> order_by([book], asc: book.display_order, desc: book.last_opened_at, desc: book.id)
    |> Repo.all()
    |> Enum.map(&preload/1)
  end

  @spec list_for_tenant(pos_integer()) :: [BookRow.t()]
  def list_for_tenant(tenant_id) when is_integer(tenant_id) do
    BookRow
    |> where([book], book.tenant_id == ^tenant_id)
    |> order_by([book], asc: book.display_order, desc: book.last_opened_at, desc: book.id)
    |> Repo.all()
    |> Enum.map(&preload/1)
  end

  @spec get(pos_integer()) :: BookRow.t() | nil
  def get(id) when is_integer(id) do
    case Repo.get(BookRow, id) do
      nil -> nil
      book -> preload(book)
    end
  end

  @spec get_for_tenant(pos_integer(), pos_integer()) :: BookRow.t() | nil
  def get_for_tenant(tenant_id, id) when is_integer(tenant_id) and is_integer(id) do
    case Repo.get_by(BookRow, id: id, tenant_id: tenant_id) do
      nil -> nil
      book -> preload(book)
    end
  end

  @spec get_by_fingerprint(pos_integer(), String.t()) :: BookRow.t() | nil
  def get_by_fingerprint(learner_id, fingerprint) do
    case Repo.get_by(BookRow, learner_id: learner_id, fingerprint: fingerprint) do
      nil -> nil
      book -> preload(book)
    end
  end

  @spec latest(pos_integer()) :: BookRow.t() | nil
  def latest(learner_id) do
    BookRow
    |> where([book], book.learner_id == ^learner_id)
    |> order_by([book], desc: book.last_opened_at, desc: book.id)
    |> limit(1)
    |> Repo.one()
    |> case do
      nil -> nil
      book -> preload(book)
    end
  end

  @spec save_tree(pos_integer(), map()) :: {:ok, BookRow.t()} | {:error, term()}
  def save_tree(learner_id, attrs) when is_integer(learner_id) and is_map(attrs) do
    fingerprint = attrs.fingerprint

    Repo.transaction(fn ->
      book = upsert_book!(learner_id, attrs)
      replace_nodes!(book, attrs.nodes)
      touch!(book)
    end)
    |> case do
      {:ok, book} -> {:ok, preload(book)}
      {:error, reason} -> recover_fingerprint(reason, learner_id, fingerprint)
    end
  end

  @spec open(pos_integer(), String.t() | nil) :: {:ok, BookRow.t()} | {:error, :not_found}
  def open(id, path \\ nil) do
    case get(id) do
      nil ->
        {:error, :not_found}

      book ->
        path = path || book.last_node_path || first_path(book)
        {:ok, book} = touch_path(book, path)
        {:ok, preload(book)}
    end
  end

  @spec open_for_tenant(pos_integer(), pos_integer(), String.t() | nil) ::
          {:ok, BookRow.t()} | {:error, :not_found}
  def open_for_tenant(tenant_id, id, path \\ nil) do
    case get_for_tenant(tenant_id, id) do
      nil -> {:error, :not_found}
      book -> open(book.id, path)
    end
  end

  @spec remember_path(BookRow.t(), String.t()) :: {:ok, BookRow.t()}
  def remember_path(%BookRow{} = book, path) when is_binary(path) do
    touch_path(book, path)
  end

  @spec put_article(BookRow.t(), String.t(), map(), atom() | String.t()) ::
          {:ok, BookArticle.t()} | {:error, term()}
  def put_article(%BookRow{} = book, path, article, provider) do
    attrs = article_attrs(book.id, path, article, provider)

    result =
      case Repo.get_by(BookArticle, book_id: book.id, node_path: path, level: attrs.level) do
        nil -> %BookArticle{}
        row -> row
      end
      |> BookArticle.changeset(attrs)
      |> Repo.insert_or_update()

    with {:ok, row} <- result,
         {:ok, _node} <- bump_depth(book.id, path, attrs.level) do
      {:ok, row}
    end
  end

  @spec toggle_bookmark(BookRow.t(), String.t()) :: {:ok, BookNode.t()} | {:error, term()}
  def toggle_bookmark(%BookRow{} = book, path) do
    update_node(book.id, path, fn node -> %{bookmarked: not node.bookmarked} end)
  end

  @spec set_read(BookRow.t(), String.t(), boolean()) :: {:ok, BookNode.t()} | {:error, term()}
  def set_read(%BookRow{} = book, path, read?) when is_boolean(read?) do
    update_node(book.id, path, fn _node -> %{read: read?} end)
  end

  @spec put_notes(BookRow.t(), String.t(), String.t()) :: {:ok, BookNode.t()} | {:error, term()}
  def put_notes(%BookRow{} = book, path, notes) when is_binary(notes) do
    update_node(book.id, path, fn _node -> %{notes: String.slice(notes, 0, 4_000)} end)
  end

  @spec put_curated(BookRow.t(), String.t(), String.t()) :: {:ok, BookNode.t()} | {:error, term()}
  def put_curated(%BookRow{} = book, path, text) when is_binary(text) do
    update_node(book.id, path, fn _node -> %{curated_text: String.slice(text, 0, 8_000)} end)
  end

  @spec articles_by_path(BookRow.t()) :: %{String.t() => %{integer() => map()}}
  def articles_by_path(%BookRow{} = book) do
    book.articles
    |> Enum.group_by(& &1.node_path)
    |> Map.new(fn {path, rows} ->
      {path, Map.new(rows, &{&1.level, present_article(&1)})}
    end)
  end

  @spec node_maps(BookRow.t()) :: [map()]
  def node_maps(%BookRow{} = book) do
    Enum.map(book.nodes, &present_node/1)
  end

  @spec markdown(BookRow.t(), String.t()) :: String.t()
  def markdown(%BookRow{} = book, filter \\ "all") do
    Book.markdown(book, node_maps(book), articles_by_path(book), filter)
  end

  @spec create_seed(Learner.t(), map()) :: {:ok, BookRow.t()} | {:error, term()}
  def create_seed(%Learner{} = learner, attrs) when is_map(attrs) do
    title = attrs[:title] || attrs["title"] || "Untitled path"
    goal = attrs[:goal] || attrs["goal"] || title
    tree = Book.from_outline(goal, Book.fallback_outline(goal))
    fingerprint = Book.fingerprint("#{goal}-#{System.unique_integer([:positive])}", [], title)

    save_tree(learner.id, %{
      title: title,
      goal: goal,
      target_subject: Book.subject_from_goal(goal),
      fingerprint: fingerprint,
      nodes: tree.nodes,
      provider: "fallback",
      tenant_id: learner.tenant_id
    })
  end

  @spec update_metadata(pos_integer(), pos_integer(), map()) ::
          {:ok, BookRow.t()} | {:error, :not_found | Ecto.Changeset.t()}
  def update_metadata(tenant_id, id, attrs) do
    case get_for_tenant(tenant_id, id) do
      nil ->
        {:error, :not_found}

      book ->
        book
        |> BookRow.metadata_changeset(attrs)
        |> Repo.update()
        |> case do
          {:ok, updated} -> {:ok, preload(updated)}
          {:error, changeset} -> {:error, changeset}
        end
    end
  end

  @spec set_published(pos_integer(), pos_integer(), boolean()) ::
          {:ok, BookRow.t()} | {:error, :not_found | Ecto.Changeset.t()}
  def set_published(tenant_id, id, published?) when is_boolean(published?) do
    case get_for_tenant(tenant_id, id) do
      nil ->
        {:error, :not_found}

      book ->
        slug = book.slug || unique_slug(tenant_id, book.title, book.id)

        book
        |> BookRow.metadata_changeset(%{slug: slug, published: published?, title: book.title})
        |> Repo.update()
        |> case do
          {:ok, updated} -> {:ok, preload(updated)}
          {:error, changeset} -> {:error, changeset}
        end
    end
  end

  @spec delete_for_tenant(pos_integer(), pos_integer()) :: :ok | {:error, :not_found}
  def delete_for_tenant(tenant_id, id) do
    case get_for_tenant(tenant_id, id) do
      nil ->
        {:error, :not_found}

      book ->
        Repo.delete!(book)
        :ok
    end
  end

  @spec claim_legacy!(Pathfinder.Accounts.Tenant.t()) :: :ok
  def claim_legacy!(%{id: tenant_id}) do
    learner = Learners.for_tenant!(tenant_id)

    from(book in BookRow, where: is_nil(book.tenant_id))
    |> Repo.all()
    |> Enum.each(fn book ->
      slug = unique_slug(tenant_id, book.title || "book", book.id)

      book
      |> BookRow.changeset(%{tenant_id: tenant_id, learner_id: learner.id, slug: slug})
      |> Repo.update!()
    end)

    :ok
  end

  defp recover_fingerprint(reason, learner_id, fingerprint) do
    case get_by_fingerprint(learner_id, fingerprint) do
      nil -> {:error, reason}
      book -> {:ok, book}
    end
  end

  defp upsert_book!(learner_id, attrs) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    tenant_id = attrs[:tenant_id] || learner_tenant_id(learner_id)

    fields = %{
      learner_id: learner_id,
      tenant_id: tenant_id,
      title: attrs.title,
      goal: attrs.goal || "",
      target_subject: attrs.target_subject || "",
      fingerprint: attrs.fingerprint,
      last_node_path: attrs[:last_node_path] || "",
      provider: attrs[:provider] && to_string(attrs.provider),
      last_opened_at: now
    }

    case Repo.get_by(BookRow, learner_id: learner_id, fingerprint: attrs.fingerprint) do
      nil ->
        slug = unique_slug(tenant_id, attrs.title, nil)

        %BookRow{}
        |> BookRow.changeset(Map.put(fields, :slug, slug))
        |> Repo.insert!()

      book ->
        book
        |> BookRow.changeset(Map.take(fields, [:title, :goal, :target_subject, :provider]))
        |> Repo.update!()
    end
  end

  defp learner_tenant_id(learner_id) do
    case Repo.get(Learner, learner_id) do
      %{tenant_id: tenant_id} -> tenant_id
      _ -> nil
    end
  end

  defp unique_slug(nil, title, _book_id), do: Slug.from(title, "book")

  defp unique_slug(tenant_id, title, book_id) do
    base = Slug.from(title, "book")

    Slug.unique(base, fn candidate ->
      query =
        from(book in BookRow,
          where: book.tenant_id == ^tenant_id and book.slug == ^candidate
        )

      query =
        if book_id, do: from(book in query, where: book.id != ^book_id), else: query

      Repo.exists?(query)
    end)
  end

  defp replace_nodes!(book, nodes) do
    existing =
      book
      |> Repo.preload(:nodes, force: true)
      |> Map.get(:nodes)
      |> Map.new(&{&1.path, &1})

    keep = MapSet.new(Enum.map(nodes, & &1.path))

    Enum.each(existing, fn {path, node} ->
      if not MapSet.member?(keep, path), do: Repo.delete!(node)
    end)

    Enum.each(nodes, fn seed ->
      attrs =
        seed
        |> Map.take([
          :path,
          :parent_path,
          :position,
          :kind,
          :title,
          :summary,
          :skill_id,
          :sources
        ])
        |> Map.put(:book_id, book.id)

      case Map.get(existing, seed.path) do
        nil ->
          %BookNode{}
          |> BookNode.changeset(attrs)
          |> Repo.insert!()

        node ->
          node
          |> BookNode.changeset(Map.take(attrs, [:title, :summary, :position, :sources, :kind]))
          |> Repo.update!()
      end
    end)
  end

  defp article_attrs(book_id, path, article, provider) do
    %{
      book_id: book_id,
      node_path: path,
      level: field(article, :level),
      body: field(article, :body) || "",
      example: field(article, :example) || "",
      pitfalls: field(article, :pitfalls) || [],
      check_question: field(article, :check_question) || "",
      practice: field(article, :practice) || "",
      references: field(article, :references) || [],
      terms: field(article, :terms) || [],
      sources: field(article, :sources) || [],
      provider: to_string(provider)
    }
  end

  defp field(article, key) do
    Map.get(article, key) || Map.get(article, Atom.to_string(key))
  end

  defp bump_depth(book_id, path, level) do
    update_node(book_id, path, fn node ->
      %{expansion_depth: max(node.expansion_depth || 1, level)}
    end)
  end

  defp update_node(book_id, path, fun) do
    case Repo.get_by(BookNode, book_id: book_id, path: path) do
      nil ->
        {:error, :not_found}

      node ->
        node
        |> BookNode.changeset(fun.(node))
        |> Repo.update()
    end
  end

  defp touch!(book) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    book
    |> BookRow.changeset(%{last_opened_at: now})
    |> Repo.update!()
  end

  defp touch_path(book, path) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    book
    |> BookRow.changeset(%{last_node_path: path || "", last_opened_at: now})
    |> Repo.update()
  end

  defp first_path(book) do
    book
    |> node_maps()
    |> Book.flatten()
    |> List.first()
    |> case do
      nil -> ""
      node -> node.path
    end
  end

  defp present_node(node) do
    %{
      id: node.id,
      path: node.path,
      parent_path: node.parent_path,
      position: node.position,
      kind: node.kind,
      title: node.title,
      summary: node.summary,
      skill_id: node.skill_id,
      expansion_depth: node.expansion_depth,
      bookmarked: node.bookmarked,
      read: node.read,
      notes: node.notes || "",
      curated_text: node.curated_text || "",
      sources: node.sources || []
    }
  end

  defp present_article(article) do
    %{
      level: article.level,
      body: article.body,
      example: article.example,
      pitfalls: article.pitfalls || [],
      check_question: article.check_question,
      practice: article.practice,
      references: article.references || [],
      terms: article.terms || [],
      sources: article.sources || [],
      provider: article.provider
    }
  end

  defp preload(book), do: Repo.preload(book, @preloads, force: true)
end
