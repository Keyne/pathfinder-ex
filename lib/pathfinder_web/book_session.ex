defmodule PathfinderWeb.BookSession do
  @moduledoc "LiveView helpers for opening, expanding, and curating the current book."

  alias Pathfinder.Book
  alias Pathfinder.Books
  alias Pathfinder.LLM.Prompt
  alias Pathfinder.LLM.Reason
  alias Pathfinder.LLM.Router
  alias Pathfinder.Wikipedia

  def mount_assigns(socket, learner) do
    socket
    |> Phoenix.Component.assign(:view_mode, :book)
    |> Phoenix.Component.assign(:library_open, false)
    |> Phoenix.Component.assign(:index_open, true)
    |> Phoenix.Component.assign(:book_filter, "all")
    |> Phoenix.Component.assign(:book_busy, false)
    |> Phoenix.Component.assign(:book_expand_level, nil)
    |> Phoenix.Component.assign(:book_error, nil)
    |> Phoenix.Component.assign(:book_provider, nil)
    |> Phoenix.Component.assign(:export_text, nil)
    |> sync(learner, socket.assigns[:path])
  end

  def sync(socket, learner, path) do
    books = list_books(learner)
    book = ensure_book(learner, path, books)

    socket
    |> Phoenix.Component.assign(:books, list_books(learner))
    |> put_book(book)
  end

  def put_book(socket, nil) do
    socket
    |> Phoenix.Component.assign(:book, nil)
    |> Phoenix.Component.assign(:book_nodes, [])
    |> Phoenix.Component.assign(:book_flat, [])
    |> Phoenix.Component.assign(:book_articles, %{})
    |> Phoenix.Component.assign(:book_current, nil)
    |> Phoenix.Component.assign(:book_prev, nil)
    |> Phoenix.Component.assign(:book_next, nil)
    |> Phoenix.Component.assign(:book_progress, %{read: 0, total: 0, percent: 0})
  end

  def put_book(socket, book) do
    nodes = Books.node_maps(book)
    flat = Book.flatten(nodes)
    path = current_path(socket, book, flat)
    current = Enum.find(flat, &(&1.path == path)) || List.first(flat)
    {prev, next} = if current, do: Book.neighbors(flat, current.path), else: {nil, nil}

    socket
    |> Phoenix.Component.assign(:book, book)
    |> Phoenix.Component.assign(:book_nodes, nodes)
    |> Phoenix.Component.assign(:book_flat, flat)
    |> Phoenix.Component.assign(:book_articles, Books.articles_by_path(book))
    |> Phoenix.Component.assign(:book_current, current)
    |> Phoenix.Component.assign(:book_prev, prev)
    |> Phoenix.Component.assign(:book_next, next)
    |> Phoenix.Component.assign(:book_progress, Book.progress(nodes))
  end

  def select(socket, path) do
    case socket.assigns.book do
      nil ->
        socket

      book ->
        {:ok, book} = Books.remember_path(book, path)

        socket
        |> Phoenix.Component.assign(:book_current, %{path: path})
        |> Phoenix.Component.assign(:book_error, nil)
        |> Phoenix.Component.assign(:book_provider, nil)
        |> put_book(reload_book(book))
    end
  end

  def expand_request(socket, level) do
    current = socket.assigns.book_current
    book = socket.assigns.book
    prior = prior_text(socket, current, level)
    parent = if level == 3 and prior != "", do: prior, else: current.summary

    node = %{
      title: current.title,
      summary: current.summary,
      subject: book.target_subject,
      goal: book.goal,
      path: current.path,
      skill_id: current.skill_id
    }

    %{
      purpose: :book_expand,
      prompt:
        Prompt.book_expand(%{
          level: level,
          book: book.title,
          goal: book.goal,
          breadcrumb: breadcrumb(socket, current),
          title: current.title,
          summary: current.summary,
          ancestors: ancestor_text(socket, current),
          prior: prior
        }),
      level: level,
      parent: parent,
      goal: book.goal,
      node: node,
      max_tokens: 2_048,
      timeout_ms: 45_000
    }
  end

  def run_expand(request, opts) do
    case Router.complete(request, opts) do
      {:ok, %{data: data} = result} ->
        sources = sources_for(data, result.provider, request.node.title)
        {:ok, %{result | data: Map.put(data, :sources, sources)}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def apply_expand(socket, {:ok, %{provider: provider, data: data}}) do
    book = socket.assigns.book
    path = socket.assigns.book_current.path

    case Books.put_article(book, path, data, provider) do
      {:ok, _article} ->
        socket
        |> Phoenix.Component.assign(:book_busy, false)
        |> Phoenix.Component.assign(:book_expand_level, nil)
        |> Phoenix.Component.assign(:book_error, nil)
        |> Phoenix.Component.assign(:book_provider, provider)
        |> put_book(reload_book(book))

      {:error, _reason} ->
        socket
        |> Phoenix.Component.assign(:book_busy, false)
        |> Phoenix.Component.assign(:book_error, Reason.book(:save))
    end
  end

  def apply_expand(socket, {:error, reason}) do
    socket
    |> Phoenix.Component.assign(:book_busy, false)
    |> Phoenix.Component.assign(:book_expand_level, nil)
    |> Phoenix.Component.assign(:book_error, Reason.book(reason))
  end

  def outline_request(goal) do
    %{
      purpose: :book_outline,
      prompt: Prompt.book_outline(goal),
      goal: goal,
      max_tokens: 1_536,
      timeout_ms: 45_000
    }
  end

  defp ensure_book(learner, path, books) do
    path = path || %{steps: []}
    goal = learner.goal_text || ""

    cond do
      Book.catalog_path?(learner, path) ->
        save_catalog(learner, path, goal)

      String.trim(goal) != "" ->
        save_subject(learner, goal)

      books != [] ->
        hd(books)

      true ->
        nil
    end
  end

  defp save_catalog(learner, path, goal) do
    ids = Enum.map(path.steps, & &1.skill_id)
    subject = Book.subject_from_goal(goal)
    tree = Book.from_path(goal, path)

    {:ok, book} =
      Books.save_tree(learner.id, %{
        title: tree.title,
        goal: goal,
        target_subject: subject,
        fingerprint: Book.fingerprint(goal, ids, subject),
        nodes: tree.nodes,
        provider: learner.goal_provider
      })

    book
  end

  defp save_subject(learner, goal) do
    subject = Book.subject_from_goal(goal)
    fingerprint = Book.fingerprint(goal, [], subject)

    case Books.get_by_fingerprint(learner.id, fingerprint) do
      nil ->
        tree = Book.from_outline(goal, Book.fallback_outline(goal))

        {:ok, book} =
          Books.save_tree(learner.id, %{
            title: tree.title,
            goal: goal,
            target_subject: subject,
            fingerprint: fingerprint,
            nodes: tree.nodes,
            provider: "fallback"
          })

        book

      book ->
        book
    end
  end

  defp list_books(%{tenant_id: tenant_id}) when is_integer(tenant_id),
    do: Books.list_for_tenant(tenant_id)

  defp list_books(learner), do: Books.list(learner.id)

  defp reload_book(%{tenant_id: tenant_id, id: id}) when is_integer(tenant_id) do
    Books.get_for_tenant(tenant_id, id)
  end

  defp reload_book(book), do: Books.get(book.id)

  defp current_path(socket, book, flat) do
    wanted = socket.assigns[:book_current] && socket.assigns.book_current.path
    paths = MapSet.new(Enum.map(flat, & &1.path))

    cond do
      is_binary(book.last_node_path) and MapSet.member?(paths, book.last_node_path) ->
        book.last_node_path

      is_binary(wanted) and MapSet.member?(paths, wanted) ->
        wanted

      flat != [] ->
        hd(flat).path

      true ->
        ""
    end
  end

  defp prior_text(socket, current, 3) do
    case get_in(socket.assigns.book_articles, [current.path, 2]) do
      %{body: body} -> body
      _ -> ""
    end
  end

  defp prior_text(_socket, _current, _level), do: ""

  defp breadcrumb(socket, current) do
    socket.assigns.book_nodes
    |> Enum.filter(fn node ->
      current.path == node.path or String.starts_with?(current.path, node.path <> "/")
    end)
    |> Enum.sort_by(&String.length(&1.path))
    |> Enum.map_join(" > ", & &1.title)
  end

  defp ancestor_text(socket, current) do
    socket.assigns.book_nodes
    |> Enum.filter(fn node ->
      node.path != current.path and
        (current.path == node.path or String.starts_with?(current.path, node.path <> "/"))
    end)
    |> Enum.map_join("\n", fn node -> "#{node.title}: #{node.summary}" end)
    |> case do
      "" -> current.summary
      text -> text
    end
  end

  defp sources_for(_data, :fallback, title) do
    [Wikipedia.search_link(title)]
  end

  defp sources_for(data, _provider, title) do
    titles = data[:wikipedia] || data[:references] || []
    links = Wikipedia.resolve_titles(Enum.take(titles, 4))
    if links == [], do: [Wikipedia.search_link(title)], else: links
  end
end
