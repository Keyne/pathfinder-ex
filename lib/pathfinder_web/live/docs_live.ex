defmodule PathfinderWeb.DocsLive do
  @moduledoc "Public GitBook-like docs hub and chapter pages."

  use PathfinderWeb, :live_view

  alias Pathfinder.Docs
  alias PathfinderWeb.NotFoundError

  @impl true
  def mount(params, _session, socket) do
    tenant_slug = params["tenant_slug"]
    tenant = Docs.tenant_for(tenant_slug)

    socket =
      socket
      |> assign(:docs_tenant, tenant)
      |> assign(:tenant_scoped?, is_binary(tenant_slug))
      |> assign(:query, "")
      |> assign(:nav_open, false)
      |> assign(:filter, "")
      |> assign(:flat, [])
      |> assign(:books, [])
      |> assign(:book, nil)
      |> assign(:current, nil)

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, load_page(socket, params)}
  end

  @impl true
  def handle_event("search", %{"q" => query}, socket) do
    {:noreply, assign(socket, :query, query) |> load_hub()}
  end

  def handle_event("filter_nav", %{"q" => query}, socket) do
    {:noreply, assign(socket, :filter, query)}
  end

  def handle_event("toggle_nav", _params, socket) do
    {:noreply, assign(socket, :nav_open, not socket.assigns.nav_open)}
  end

  def handle_event("copy_link", _params, socket) do
    {:noreply, push_event(socket, "copy-link", %{})}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id="docs-root" class="docs-shell" phx-hook="CopyLink">
      <header class="docs-topbar">
        <button
          type="button"
          id="docs-nav-toggle"
          class="pf-btn pf-btn-secondary pf-btn-sm docs-nav-toggle"
          phx-click="toggle_nav"
        >
          Contents
        </button>
        <a href={~p"/"} class="docs-brand">Pathfinder Docs</a>
        <nav class="docs-top-links">
          <.link navigate={~p"/"}>Studio</.link>
          <.link :if={@current_user} navigate={~p"/workspace"}>Library</.link>
          <.link :if={is_nil(@current_user)} navigate={~p"/sign-in"}>Sign in</.link>
        </nav>
      </header>

      <div class={["docs-layout", @nav_open && "is-nav-open"]}>
        <aside id="docs-sidebar" class="docs-sidebar" aria-label="Docs contents">
          <form id="docs-nav-filter" phx-change="filter_nav" class="docs-filter">
            <label class="pf-label" for="docs-filter-q">Filter</label>
            <input
              id="docs-filter-q"
              type="search"
              name="q"
              value={@filter}
              class="pf-input"
              placeholder="Filter contents"
            />
          </form>
          <nav class="docs-tree">
            <div :for={book <- filtered_books(@books, @filter)} class="docs-tree-book">
              <.link
                navigate={book_path(@tenant_scoped?, @docs_tenant, book)}
                class={["docs-tree-title", @book && @book.id == book.id && "is-active"]}
              >
                {book.title}
              </.link>
              <ul>
                <li :for={node <- book_nodes(book, @filter)}>
                  <.link
                    navigate={node_path(@tenant_scoped?, @docs_tenant, book, node.path)}
                    class={[
                      "docs-tree-node",
                      @current && @book && @book.id == book.id && @current.path == node.path &&
                        "is-active"
                    ]}
                  >
                    {node.title}
                  </.link>
                </li>
              </ul>
            </div>
          </nav>
        </aside>

        <main class="docs-main">
          <%= if @live_action in [:hub, :tenant_hub] do %>
            <p class="book-kicker">Published docs</p>
            <h1 class="pf-page-title">{hub_title(@docs_tenant)}</h1>
            <p class="docs-lead">Guides and technical notes from this workspace.</p>
            <form id="docs-search" phx-change="search" class="docs-search">
              <label class="pf-label" for="docs-search-q">Search</label>
              <input
                id="docs-search-q"
                type="search"
                name="q"
                value={@query}
                class="pf-input"
                placeholder="Search published guides"
              />
            </form>
            <p :if={@groups == []} class="pf-muted">No published books yet.</p>
            <section :for={{category, books} <- @groups} class="docs-group">
              <h2 class="pf-section-title">{category}</h2>
              <div class="docs-cards">
                <.link
                  :for={book <- books}
                  navigate={book_path(@tenant_scoped?, @docs_tenant, book)}
                  class="docs-card"
                  id={"docs-card-#{book.id}"}
                >
                  <h3>{book.title}</h3>
                  <p :if={book.subtitle not in [nil, ""]} class="pf-muted">{book.subtitle}</p>
                  <p>{book.description}</p>
                </.link>
              </div>
            </section>
          <% else %>
            <nav class="docs-crumbs" aria-label="Breadcrumb">
              <.link navigate={hub_path(@tenant_scoped?, @docs_tenant)}>Docs</.link>
              <span>/</span>
              <.link navigate={book_path(@tenant_scoped?, @docs_tenant, @book)}>{@book.title}</.link>
              <span :if={@current && @live_action in [:node, :tenant_node]}>/</span>
              <span :if={@current && @live_action in [:node, :tenant_node]}>{@current.title}</span>
            </nav>
            <article class="docs-article">
              <div class="docs-article-head">
                <h1 class="pf-page-title">
                  {if @live_action in [:book, :tenant_book], do: @book.title, else: @current.title}
                </h1>
                <button
                  type="button"
                  id="copy-docs-link"
                  class="pf-btn pf-btn-ghost pf-btn-sm"
                  phx-click="copy_link"
                >
                  Copy link
                </button>
              </div>
              <div :if={@live_action in [:book, :tenant_book]} class="docs-prose">
                <p :if={@book.subtitle not in [nil, ""]} class="docs-lead">{@book.subtitle}</p>
                <p>{@book.description || @book.goal}</p>
                <h2>Contents</h2>
                <ul class="docs-overview-list">
                  <li :for={node <- @flat}>
                    <.link navigate={node_path(@tenant_scoped?, @docs_tenant, @book, node.path)}>
                      {node.title}
                    </.link>
                  </li>
                </ul>
              </div>
              <div :if={@live_action in [:node, :tenant_node]} class="docs-prose">
                <p>{@body.lead}</p>
                <.article_block :if={@body.article2} article={@body.article2} level={2} />
                <.article_block :if={@body.article3} article={@body.article3} level={3} />
              </div>
              <footer :if={@live_action in [:node, :tenant_node]} class="docs-pager">
                <.link
                  :if={@prev}
                  navigate={node_path(@tenant_scoped?, @docs_tenant, @book, @prev.path)}
                  class="pf-btn pf-btn-secondary"
                >
                  Previous · {@prev.title}
                </.link>
                <.link
                  :if={@next}
                  navigate={node_path(@tenant_scoped?, @docs_tenant, @book, @next.path)}
                  class="pf-btn pf-btn-secondary"
                >
                  Next · {@next.title}
                </.link>
              </footer>
            </article>
          <% end %>
        </main>

        <aside
          :if={@live_action in [:node, :tenant_node]}
          class="docs-rail"
          aria-label="On this page"
        >
          <p class="book-kicker">On this page</p>
          <ul>
            <li :for={item <- @outline}>
              <a href={"##{item.id}"}>{item.title}</a>
            </li>
          </ul>
          <dl class="docs-meta">
            <div>
              <dt>Updated</dt>
              <dd>{format_date(@updated_at)}</dd>
            </div>
            <div>
              <dt>Reading time</dt>
              <dd>{@reading_minutes} min</dd>
            </div>
            <div>
              <dt>Level</dt>
              <dd>{@level}</dd>
            </div>
          </dl>
        </aside>
      </div>
    </div>
    """
  end

  attr :article, :map, required: true
  attr :level, :integer, required: true

  defp article_block(assigns) do
    ~H"""
    <section class="docs-level">
      <h2>{if @level == 3, do: "Deep dive", else: "Article"}</h2>
      <p>{@article.body}</p>
      <div :if={present?(@article.example)} id="worked-example">
        <h3>Worked example</h3>
        <p>{@article.example}</p>
      </div>
      <div :if={@article.pitfalls not in [nil, []]}>
        <h3>Pitfalls</h3>
        <ul>
          <li :for={item <- @article.pitfalls}>{item}</li>
        </ul>
      </div>
      <div :if={present?(@article.practice)} id="practice">
        <h3>Practice</h3>
        <p>{@article.practice}</p>
      </div>
      <div :if={present?(@article.check_question)} id="self-check">
        <h3>Self-check</h3>
        <p>{@article.check_question}</p>
      </div>
    </section>
    """
  end

  defp load_page(socket, params) do
    tenant = socket.assigns.docs_tenant

    cond do
      socket.assigns.live_action in [:hub, :tenant_hub] ->
        load_hub(socket)

      is_nil(tenant) ->
        raise NotFoundError

      true ->
        load_book(socket, tenant, params)
    end
  end

  defp load_hub(socket) do
    tenant = socket.assigns.docs_tenant
    books = if tenant, do: Docs.list_published(tenant), else: []
    groups = if tenant, do: Docs.grouped_published(tenant, socket.assigns.query), else: []

    socket
    |> assign(:page_title, hub_title(tenant))
    |> assign(:page_description, "Published guides and technical notes.")
    |> assign(:books, books)
    |> assign(:groups, groups)
    |> assign(:book, nil)
    |> assign(:flat, [])
    |> assign(:current, nil)
    |> assign(:body, %{lead: "", article2: nil, article3: nil})
    |> assign(:prev, nil)
    |> assign(:next, nil)
    |> assign(:outline, [])
    |> assign(:reading_minutes, 1)
    |> assign(:level, 1)
    |> assign(:updated_at, nil)
  end

  defp load_book(socket, tenant, params) do
    book = Docs.get_published(tenant, params["book_slug"])
    node_path = node_path_param(params)

    case book && Docs.page(book, node_path) do
      nil ->
        raise NotFoundError

      page ->
        books = Docs.list_published(tenant)
        overview? = socket.assigns.live_action in [:book, :tenant_book]

        socket
        |> assign(:flat, page.flat)
        |> assign(
          :page_title,
          if(overview?, do: book.title, else: "#{page.current.title} · #{book.title}")
        )
        |> assign(:page_description, page.body.lead |> to_string() |> String.slice(0, 160))
        |> assign(:books, books)
        |> assign(:groups, [])
        |> assign(:book, book)
        |> assign(:current, page.current)
        |> assign(:body, page.body)
        |> assign(:prev, page.prev)
        |> assign(:next, page.next)
        |> assign(:outline, page.outline)
        |> assign(:reading_minutes, page.reading_minutes)
        |> assign(:level, page.level)
        |> assign(:updated_at, page.updated_at)
    end
  end

  defp node_path_param(%{"node_path" => parts}) when is_list(parts), do: Enum.join(parts, "/")
  defp node_path_param(%{"node_path" => path}) when is_binary(path), do: path
  defp node_path_param(_), do: nil

  defp hub_title(nil), do: "Docs"
  defp hub_title(tenant), do: "#{tenant.name} docs"

  defp hub_path(true, tenant), do: ~p"/t/#{tenant.slug}/docs"
  defp hub_path(_, _), do: ~p"/docs"

  defp book_path(true, tenant, book), do: ~p"/t/#{tenant.slug}/docs/#{book.slug}"
  defp book_path(_, _tenant, book), do: ~p"/docs/#{book.slug}"

  defp node_path(scoped?, tenant, book, path) do
    parts = String.split(path, "/", trim: true)

    if scoped? do
      ~p"/t/#{tenant.slug}/docs/#{book.slug}/#{parts}"
    else
      ~p"/docs/#{book.slug}/#{parts}"
    end
  end

  defp filtered_books(books, ""), do: books

  defp filtered_books(books, filter) do
    needle = String.downcase(filter)

    Enum.filter(books, fn book ->
      String.contains?(String.downcase(book.title), needle) or
        Enum.any?(book.nodes, &String.contains?(String.downcase(&1.title), needle))
    end)
  end

  defp book_nodes(book, filter) do
    nodes = Pathfinder.Book.flatten(Pathfinder.Books.node_maps(book))

    if filter in [nil, ""] do
      nodes
    else
      needle = String.downcase(filter)
      Enum.filter(nodes, &String.contains?(String.downcase(&1.title), needle))
    end
  end

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_), do: false

  defp format_date(nil), do: "—"
  defp format_date(%DateTime{} = datetime), do: Calendar.strftime(datetime, "%Y-%m-%d")
  defp format_date(%NaiveDateTime{} = datetime), do: Calendar.strftime(datetime, "%Y-%m-%d")
end
