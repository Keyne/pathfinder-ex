defmodule PathfinderWeb.BookComponents do
  @moduledoc "Book reader, index, library, and curation controls."

  use PathfinderWeb, :html

  alias Pathfinder.Book

  attr :book, :map, default: nil
  attr :nodes, :list, default: []
  attr :flat, :list, default: []
  attr :articles, :map, default: %{}
  attr :current, :map, default: nil
  attr :filter, :string, default: "all"
  attr :index_open, :boolean, default: true
  attr :library_open, :boolean, default: false
  attr :books, :list, default: []
  attr :progress, :map, default: %{read: 0, total: 0, percent: 0}
  attr :prev, :map, default: nil
  attr :next, :map, default: nil
  attr :busy, :boolean, default: false
  attr :expand_level, :any, default: nil
  attr :error, :string, default: nil
  attr :provider, :any, default: nil
  attr :export_text, :string, default: nil
  attr :view_mode, :atom, default: :book
  attr :tenant, :map, default: nil

  def reader(assigns) do
    ~H"""
    <section id="book-reader" class="book-shell" phx-hook="CopyMarkdown">
      <div class="book-toolbar">
        <div class="book-switch" role="tablist" aria-label="Path views">
          <button
            id="view-book"
            type="button"
            class={[
              "pf-btn",
              "pf-btn-sm",
              @view_mode == :book && "pf-btn-primary",
              @view_mode != :book && "pf-btn-secondary"
            ]}
            phx-click="set_view"
            phx-value-mode="book"
          >
            Book reader
          </button>
          <button
            id="view-timeline"
            type="button"
            class={[
              "pf-btn",
              "pf-btn-sm",
              @view_mode == :timeline && "pf-btn-primary",
              @view_mode != :timeline && "pf-btn-secondary"
            ]}
            phx-click="set_view"
            phx-value-mode="timeline"
          >
            Timeline
          </button>
        </div>
        <div class="book-toolbar-actions">
          <button
            id="toggle-library"
            type="button"
            class={[
              "pf-btn",
              "pf-btn-sm",
              @library_open && "pf-btn-primary",
              !@library_open && "pf-btn-secondary"
            ]}
            phx-click="toggle_library"
            aria-pressed={@library_open}
          >
            Library
          </button>
          <button
            :if={@book && !@book.published}
            id="publish-book"
            type="button"
            class="pf-btn pf-btn-secondary pf-btn-sm"
            phx-click="publish_book"
          >
            Publish
          </button>
          <button
            :if={@book && @book.published}
            id="unpublish-book"
            type="button"
            class="pf-btn pf-btn-ghost pf-btn-sm"
            phx-click="unpublish_book"
          >
            Unpublish
          </button>
          <.link
            :if={@book && @book.published && @tenant && @book.slug}
            id="open-public-docs"
            navigate={~p"/t/#{@tenant.slug}/docs/#{@book.slug}"}
            class="pf-btn pf-btn-secondary pf-btn-sm"
          >
            Open public docs
          </.link>
          <button
            :if={@book}
            id="export-book"
            type="button"
            class="pf-btn pf-btn-secondary pf-btn-sm"
            phx-click="export_book"
            phx-value-filter="all"
          >
            Export Markdown
          </button>
          <button
            :if={@book}
            id="export-bookmarked"
            type="button"
            class="pf-btn pf-btn-ghost pf-btn-sm"
            phx-click="export_book"
            phx-value-filter="bookmarked"
          >
            Export bookmarked
          </button>
        </div>
      </div>

      <div :if={@library_open} id="book-library" class="book-library">
        <h3 class="pf-section-title">Saved books</h3>
        <p :if={@books == []} class="pf-muted">
          No saved books yet. Resolve a goal to write the first one.
        </p>
        <ul class="book-library-list">
          <li :for={item <- @books} id={"library-book-#{item.id}"}>
            <button
              type="button"
              class="book-library-item"
              phx-click="open_book"
              phx-value-id={item.id}
            >
              <span>
                <span class="book-library-title">{item.title}</span>
                <span :if={item.target_subject not in [nil, "", item.title]} class="pf-muted">
                  · {item.target_subject}
                </span>
              </span>
              <span class="pf-chip">Open</span>
            </button>
          </li>
        </ul>
      </div>

      <div :if={@export_text} id="book-export" class="book-export">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h3 class="pf-section-title">Markdown export</h3>
          <div class="flex flex-wrap gap-2">
            <button
              id="copy-markdown"
              type="button"
              class="pf-btn pf-btn-secondary pf-btn-sm"
              phx-click="copy_markdown"
            >
              Copy
            </button>
            <a
              :if={@book}
              id="download-markdown"
              class="pf-btn pf-btn-secondary pf-btn-sm"
              href={~p"/books/#{@book.id}/markdown"}
            >
              Download
            </a>
            <button type="button" class="pf-btn pf-btn-ghost pf-btn-sm" phx-click="close_export">Close</button>
          </div>
        </div>
        <textarea id="book-markdown" class="pf-textarea book-markdown" readonly>{@export_text}</textarea>
      </div>

      <p :if={is_nil(@book)} id="book-empty" class="pf-muted book-empty">
        Resolve a goal or load the demo learner to open a book. The timeline stays available beside it.
      </p>

      <div :if={@book && @view_mode == :book} class={["book-layout", !@index_open && "is-collapsed"]}>
        <aside id="book-index" class="book-index" aria-label="Book index">
          <div class="book-index-head">
            <div>
              <p class="book-kicker">Index</p>
              <h2 class="book-title">{@book.title}</h2>
              <p id="book-progress" class="pf-muted">
                {@progress.read} of {@progress.total} read · {@progress.percent}%
              </p>
            </div>
            <button
              id="toggle-index"
              type="button"
              class="pf-btn pf-btn-ghost pf-btn-sm"
              phx-click="toggle_index"
            >
              {if @index_open, do: "Hide index", else: "Show index"}
            </button>
          </div>
          <div class="book-filters" role="group" aria-label="Index filters">
            <button
              :for={name <- ["all", "bookmarked", "unread"]}
              id={"filter-#{name}"}
              type="button"
              class={["pf-chip", @filter == name && "is-active"]}
              phx-click="filter_book"
              phx-value-filter={name}
            >
              {filter_label(name)}
            </button>
          </div>
          <nav class="book-tree">
            <.index_nodes
              nodes={visible_roots(@nodes, @filter)}
              all={@nodes}
              current={@current}
              filter={@filter}
            />
          </nav>
        </aside>

        <article :if={@current} id="book-canvas" class="book-canvas" phx-hook="BookLanded">
          <nav id="book-breadcrumbs" class="book-crumbs" aria-label="Breadcrumb">
            <span class="book-crumb">{@book.title}</span>
            <span :for={crumb <- crumbs(@current, @nodes)} class="book-crumb">
              <span class="book-crumb-sep" aria-hidden="true">›</span>
              {crumb}
            </span>
          </nav>
          <p class="book-kicker">{kind_label(@current)} · Level {@current.expansion_depth}</p>
          <h1 class="book-h1">{@current.title}</h1>
          <div class="book-curation">
            <button
              id="toggle-bookmark"
              type="button"
              class={[
                "pf-btn",
                "pf-btn-sm",
                @current.bookmarked && "pf-btn-primary",
                !@current.bookmarked && "pf-btn-secondary"
              ]}
              phx-click="toggle_bookmark"
            >
              {if @current.bookmarked, do: "Bookmarked", else: "Bookmark"}
            </button>
            <button
              id="toggle-read"
              type="button"
              class="pf-btn pf-btn-secondary pf-btn-sm"
              phx-click="toggle_read"
            >
              {if @current.read, do: "Mark unread", else: "Mark read"}
            </button>
          </div>

          <section class="book-summary" id="book-summary">
            <h2 class="book-h2">Summary</h2>
            <p>{@current.summary}</p>
          </section>

          <section :if={curated?(@current)} id="book-curated" class="book-curated">
            <h2 class="book-h2">Curated text</h2>
            <.prose text={@current.curated_text} />
          </section>

          <.article_block
            :if={article(@articles, @current.path, 2)}
            article={article(@articles, @current.path, 2)}
            level={2}
          />
          <.article_block
            :if={article(@articles, @current.path, 3)}
            article={article(@articles, @current.path, 3)}
            level={3}
          />

          <div :if={@busy} id="book-expanding" class="book-expanding" aria-live="polite">
            <p id="book-status" role="status" class="book-expanding-status">
              {expand_status(@expand_level)}
            </p>
            <div class="book-skeleton" aria-hidden="true">
              <span class="book-skeleton-line is-wide"></span>
              <span class="book-skeleton-line"></span>
              <span class="book-skeleton-line is-mid"></span>
            </div>
          </div>

          <div class="book-expand-row">
            <button
              :if={@current.expansion_depth < 2}
              id="expand-level-2"
              type="button"
              class="pf-btn pf-btn-primary"
              phx-click="expand_book"
              phx-value-level="2"
              disabled={@busy}
            >
              Read deeper — Level 2
            </button>
            <button
              :if={@current.expansion_depth == 2}
              id="expand-level-3"
              type="button"
              class="pf-btn pf-btn-primary"
              phx-click="expand_book"
              phx-value-level="3"
              disabled={@busy}
            >
              Deep dive — Level 3
            </button>
            <button
              :if={@current.expansion_depth >= 2}
              id="regenerate-level-2"
              type="button"
              class="pf-btn pf-btn-secondary"
              phx-click="expand_book"
              phx-value-level="2"
              phx-value-retry="1"
              disabled={@busy}
            >
              Regenerate Level 2
            </button>
            <button
              :if={@current.expansion_depth >= 3}
              id="regenerate-level"
              type="button"
              class="pf-btn pf-btn-secondary"
              phx-click="expand_book"
              phx-value-level="3"
              phx-value-retry="1"
              disabled={@busy}
            >
              Regenerate Level 3
            </button>
          </div>
          <p :if={@error} id="book-error" role="status" class="pf-note">{@error}</p>
          <p :if={@provider} id="book-provider" class="pf-muted">
            Expansion answered by {provider_name(@provider)}.
          </p>

          <.sources sources={sources_for(@current, @articles)} />

          <form id="book-notes-form" phx-submit="save_notes" class="book-notes">
            <label class="pf-label" for="book-notes">Personal notes</label>
            <textarea id="book-notes" name="notes" class="pf-textarea">{@current.notes}</textarea>
            <button class="pf-btn pf-btn-secondary" type="submit">Save notes</button>
          </form>

          <form id="book-curate-form" phx-submit="save_curated" class="book-notes">
            <label class="pf-label" for="book-curated-text">Edit or refine this node</label>
            <textarea id="book-curated-text" name="curated_text" class="pf-textarea">{curated_value(@current)}</textarea>
            <button class="pf-btn pf-btn-secondary" type="submit">Save curated version</button>
          </form>

          <div class="book-pager">
            <button
              :if={@prev}
              id="book-prev"
              type="button"
              class="pf-btn pf-btn-secondary"
              phx-click="select_book_node"
              phx-value-path={@prev.path}
            >
              Previous: {@prev.title}
            </button>
            <button
              :if={@next}
              id="book-next"
              type="button"
              class="pf-btn pf-btn-primary"
              phx-click="select_book_node"
              phx-value-path={@next.path}
            >
              Next: {@next.title}
            </button>
          </div>
        </article>
      </div>
    </section>
    """
  end

  attr :nodes, :list, required: true
  attr :all, :list, required: true
  attr :current, :map, default: nil
  attr :filter, :string, default: "all"

  def index_nodes(assigns) do
    ~H"""
    <ul class="book-tree-list">
      <li :for={node <- @nodes} class="book-tree-item">
        <button
          id={"book-node-#{dom_id(node.path)}"}
          type="button"
          class={["book-tree-btn", active?(@current, node) && "is-active", node.read && "is-read"]}
          phx-click="select_book_node"
          phx-value-path={node.path}
        >
          <span class="book-tree-title">{node.title}</span>
          <span class="book-tree-meta">
            <span :if={node.bookmarked} class="book-flag" title="Bookmarked">●</span>
            <span :if={node.read} class="book-flag is-read" title="Read">✓</span>
            <span class="book-depth">L{node.expansion_depth}</span>
          </span>
        </button>
        <.index_nodes
          :if={children(@all, node.path, @filter) != []}
          nodes={children(@all, node.path, @filter)}
          all={@all}
          current={@current}
          filter={@filter}
        />
      </li>
    </ul>
    """
  end

  attr :article, :map, required: true
  attr :level, :integer, required: true

  def article_block(assigns) do
    ~H"""
    <section id={"book-article-#{@level}"} class={"book-article is-l#{@level}"}>
      <h2 class="book-h2">{if @level == 3, do: "Deep dive", else: "Article"}</h2>
      <.prose text={@article.body} />
      <div :if={present?(@article.example)} class="book-example">
        <h3 class="book-h3">Worked example</h3>
        <.prose text={@article.example} />
      </div>
      <div :if={@article.pitfalls != []} class="book-pitfalls">
        <h3 class="book-h3">Pitfalls</h3>
        <ul>
          <li :for={pitfall <- @article.pitfalls}>{pitfall}</li>
        </ul>
      </div>
      <div :if={present?(@article.practice)} class="book-practice">
        <h3 class="book-h3">Practice</h3>
        <.prose text={@article.practice} />
      </div>
      <div :if={present?(@article.check_question)} class="book-check">
        <h3 class="book-h3">Self-check</h3>
        <p>{@article.check_question}</p>
      </div>
    </section>
    """
  end

  attr :text, :string, required: true

  def prose(assigns) do
    assigns = assign(assigns, :paragraphs, paragraphs(assigns.text))

    ~H"""
    <div class="book-prose">
      <p :for={para <- @paragraphs}>{raw(inline(para))}</p>
    </div>
    """
  end

  defp inline(text) do
    escaped = text |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()
    Regex.replace(~r/`([^`]+)`/, escaped, "<code class=\"book-code\">\\1</code>")
  end

  attr :sources, :list, default: []

  def sources(assigns) do
    ~H"""
    <div :if={@sources != []} id="book-sources" class="book-sources">
      <h3 class="book-h3">Sources</h3>
      <div class="book-source-row">
        <a
          :for={source <- @sources}
          class="pf-chip"
          href={source_url(source)}
          target="_blank"
          rel="noreferrer"
        >
          {source_title(source)}
        </a>
      </div>
    </div>
    """
  end

  defp visible_roots(nodes, filter) do
    roots = Enum.filter(nodes, &(&1.parent_path in [nil, ""]))

    if filter == "all" do
      roots
    else
      Enum.filter(roots, fn root ->
        Book.filter_nodes(nodes, filter)
        |> Enum.any?(&(&1.path == root.path or String.starts_with?(&1.path, root.path <> "/")))
      end)
    end
  end

  defp children(nodes, parent, filter) do
    kids = nodes |> Enum.filter(&(&1.parent_path == parent)) |> Enum.sort_by(& &1.position)

    if filter == "all" do
      kids
    else
      allowed = MapSet.new(Enum.map(Book.filter_nodes(nodes, filter), & &1.path))

      Enum.filter(kids, fn kid ->
        MapSet.member?(allowed, kid.path) or
          Enum.any?(allowed, &String.starts_with?(&1, kid.path <> "/"))
      end)
    end
  end

  defp crumbs(current, nodes) do
    ancestors =
      nodes
      |> Enum.filter(fn node ->
        current.path == node.path or String.starts_with?(current.path, node.path <> "/")
      end)
      |> Enum.sort_by(&String.length(&1.path))
      |> Enum.map(& &1.title)

    ancestors
  end

  defp article(articles, path, level) do
    articles |> Map.get(path, %{}) |> Map.get(level)
  end

  defp sources_for(current, articles) do
    article_sources =
      [2, 3]
      |> Enum.flat_map(fn level ->
        case article(articles, current.path, level) do
          nil -> []
          art -> art.sources || []
        end
      end)

    Enum.uniq_by((current.sources || []) ++ article_sources, &source_url/1)
  end

  defp source_url(%{"url" => url}), do: url
  defp source_url(%{url: url}), do: url
  defp source_url(_source), do: "#"

  defp source_title(%{"title" => title}), do: title
  defp source_title(%{title: title}), do: title
  defp source_title(_source), do: "Source"

  defp paragraphs(text) when is_binary(text) do
    text
    |> String.split(~r/\n{2,}/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> case do
      [] -> [text]
      parts -> parts
    end
  end

  defp paragraphs(_text), do: []

  defp present?(text) when is_binary(text), do: String.trim(text) != ""
  defp present?(_text), do: false

  defp curated?(node), do: present?(node.curated_text)
  defp curated_value(node), do: if(curated?(node), do: node.curated_text, else: node.summary)

  defp active?(nil, _node), do: false
  defp active?(current, node), do: current.path == node.path

  defp filter_label("bookmarked"), do: "Bookmarked"
  defp filter_label("unread"), do: "Unread"
  defp filter_label(_name), do: "All"

  defp kind_label(%{kind: "chapter"}), do: "Chapter"
  defp kind_label(_node), do: "Section"

  defp provider_name(:grok), do: "Grok"
  defp provider_name(:ollama), do: "Ollama"
  defp provider_name(:fallback), do: "the deterministic fallback"
  defp provider_name("grok"), do: "Grok"
  defp provider_name("ollama"), do: "Ollama"
  defp provider_name("fallback"), do: "the deterministic fallback"
  defp provider_name(_other), do: "the agent"

  defp expand_status(3), do: "Writing Level 3 deep dive…"
  defp expand_status(_level), do: "Writing Level 2 article…"

  defp dom_id(path), do: String.replace(path, "/", "-")
end
