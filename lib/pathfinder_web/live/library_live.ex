defmodule PathfinderWeb.LibraryLive do
  @moduledoc "Per-tenant library: create, edit, publish, and delete books."

  use PathfinderWeb, :live_view

  alias Pathfinder.Books
  alias Pathfinder.Learners
  alias PathfinderWeb.PathPrefix

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Library")
     |> assign(:page_description, "Your private paths and books.")
     |> assign(:editing_id, nil)
     |> assign(:confirm_id, nil)
     |> assign(:create_form, to_form(%{"title" => "", "goal" => ""}, as: :book))
     |> load_books()}
  end

  @impl true
  def handle_event("create", %{"book" => params}, socket) do
    learner = Learners.for_tenant!(socket.assigns.current_tenant)

    case Books.create_seed(learner, params) do
      {:ok, book} ->
        {:noreply,
         socket
         |> put_flash(:info, "Created #{book.title}.")
         |> load_books()
         |> assign(:create_form, to_form(%{"title" => "", "goal" => ""}, as: :book))}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Could not create that book.")}
    end
  end

  def handle_event("edit", %{"id" => id}, socket) do
    {:noreply, assign(socket, :editing_id, String.to_integer(id))}
  end

  def handle_event("cancel_edit", _params, socket) do
    {:noreply, assign(socket, :editing_id, nil)}
  end

  def handle_event("save_metadata", %{"book" => params}, socket) do
    id = String.to_integer(params["id"])
    tenant_id = socket.assigns.current_tenant.id

    case Books.update_metadata(tenant_id, id, params) do
      {:ok, _book} ->
        {:noreply,
         socket
         |> assign(:editing_id, nil)
         |> put_flash(:info, "Book details saved.")
         |> load_books()}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, "That book is not in this workspace.")}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Could not save those details.")}
    end
  end

  def handle_event("publish", %{"id" => id}, socket) do
    toggle_published(socket, id, true)
  end

  def handle_event("unpublish", %{"id" => id}, socket) do
    toggle_published(socket, id, false)
  end

  def handle_event("ask_delete", %{"id" => id}, socket) do
    {:noreply, assign(socket, :confirm_id, String.to_integer(id))}
  end

  def handle_event("cancel_delete", _params, socket) do
    {:noreply, assign(socket, :confirm_id, nil)}
  end

  def handle_event("delete", %{"id" => id}, socket) do
    tenant_id = socket.assigns.current_tenant.id

    case Books.delete_for_tenant(tenant_id, String.to_integer(id)) do
      :ok ->
        {:noreply,
         socket
         |> assign(:confirm_id, nil)
         |> put_flash(:info, "Book deleted.")
         |> load_books()}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, "That book is not in this workspace.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} current_tenant={@current_tenant}>
      <div class="library-head">
        <div>
          <p class="book-kicker">Workspace</p>
          <h1 class="pf-page-title">{@current_tenant.name} library</h1>
          <p class="pf-muted">Create, edit, publish, and delete the paths in this workspace.</p>
        </div>
        <div class="home-actions">
          <.link navigate={~p"/studio"} class="pf-btn pf-btn-primary">Open studio</.link>
          <.link navigate={~p"/docs"} class="pf-btn pf-btn-secondary">Published docs</.link>
        </div>
      </div>

      <section class="auth-card">
        <h2 class="pf-section-title">New path</h2>
        <.form for={@create_form} id="create-book-form" phx-submit="create" class="auth-form">
          <.input field={@create_form[:title]} type="text" label="Title" required />
          <.input field={@create_form[:goal]} type="text" label="Topic or goal" />
          <button type="submit" class="pf-btn pf-btn-primary">Create book</button>
        </.form>
      </section>

      <section id="library-list" class="library-list">
        <p :if={@books == []} class="pf-muted">
          No books yet. Create one here or generate a path in the studio.
        </p>
        <article :for={book <- @books} id={"library-book-#{book.id}"} class="library-card">
          <div class="library-card-head">
            <div>
              <h2 class="library-card-title">{book.title}</h2>
              <p :if={book.subtitle not in [nil, ""]} class="pf-muted">{book.subtitle}</p>
              <p class="pf-muted">
                {if book.published, do: "Published", else: "Private"}
                <span :if={book.category not in [nil, ""]}> · {book.category}</span>
              </p>
            </div>
            <div class="library-card-actions">
              <.link
                navigate={~p"/studio?#{[book_id: book.id]}"}
                class="pf-btn pf-btn-secondary pf-btn-sm"
              >
                Open
              </.link>
              <button
                type="button"
                id={"edit-book-#{book.id}"}
                class="pf-btn pf-btn-ghost pf-btn-sm"
                phx-click="edit"
                phx-value-id={book.id}
              >
                Edit
              </button>
              <button
                :if={!book.published}
                type="button"
                id={"publish-book-#{book.id}"}
                class="pf-btn pf-btn-secondary pf-btn-sm"
                phx-click="publish"
                phx-value-id={book.id}
              >
                Publish
              </button>
              <button
                :if={book.published}
                type="button"
                id={"unpublish-book-#{book.id}"}
                class="pf-btn pf-btn-ghost pf-btn-sm"
                phx-click="unpublish"
                phx-value-id={book.id}
              >
                Unpublish
              </button>
              <button
                type="button"
                id={"delete-book-#{book.id}"}
                class="pf-btn pf-btn-ghost pf-btn-sm"
                phx-click="ask_delete"
                phx-value-id={book.id}
              >
                Delete
              </button>
            </div>
          </div>

          <p :if={book.published} class="library-public-url">
            <a href={public_url(@current_tenant, book)} id={"public-url-#{book.id}"}>
              {public_url(@current_tenant, book)}
            </a>
            <.link
              navigate={public_path(@current_tenant, book)}
              class="pf-btn pf-btn-secondary pf-btn-sm"
            >
              Open public docs
            </.link>
          </p>

          <.form
            :if={@editing_id == book.id}
            for={metadata_form(book)}
            id={"edit-book-form-#{book.id}"}
            phx-submit="save_metadata"
            class="auth-form"
          >
            <input type="hidden" name="book[id]" value={book.id} />
            <.input
              field={metadata_form(book)[:title]}
              id={"edit-title-#{book.id}"}
              type="text"
              label="Title"
            />
            <.input
              field={metadata_form(book)[:subtitle]}
              id={"edit-subtitle-#{book.id}"}
              type="text"
              label="Subtitle"
            />
            <.input
              field={metadata_form(book)[:slug]}
              id={"edit-slug-#{book.id}"}
              type="text"
              label="URL slug"
            />
            <.input
              field={metadata_form(book)[:description]}
              id={"edit-description-#{book.id}"}
              type="textarea"
              label="Description"
            />
            <.input
              field={metadata_form(book)[:category]}
              id={"edit-category-#{book.id}"}
              type="text"
              label="Docs category"
            />
            <.input
              field={metadata_form(book)[:display_order]}
              id={"edit-order-#{book.id}"}
              type="number"
              label="Display order"
            />
            <div class="home-actions">
              <button type="submit" class="pf-btn pf-btn-primary pf-btn-sm">Save details</button>
              <button type="button" class="pf-btn pf-btn-ghost pf-btn-sm" phx-click="cancel_edit">
                Cancel
              </button>
            </div>
          </.form>

          <div :if={@confirm_id == book.id} id={"delete-confirm-#{book.id}"} class="library-confirm">
            <p>Delete {book.title}? This removes its chapters, notes, and articles.</p>
            <button
              type="button"
              id={"confirm-delete-#{book.id}"}
              class="pf-btn pf-btn-primary pf-btn-sm"
              phx-click="delete"
              phx-value-id={book.id}
            >
              Delete book
            </button>
            <button type="button" class="pf-btn pf-btn-ghost pf-btn-sm" phx-click="cancel_delete">
              Keep book
            </button>
          </div>
        </article>
      </section>
    </Layouts.app>
    """
  end

  defp toggle_published(socket, id, published?) do
    tenant_id = socket.assigns.current_tenant.id

    case Books.set_published(tenant_id, String.to_integer(id), published?) do
      {:ok, book} ->
        message =
          if book.published, do: "Published #{book.title}.", else: "Unpublished #{book.title}."

        {:noreply, socket |> put_flash(:info, message) |> load_books()}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, "That book is not in this workspace.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not update publishing.")}
    end
  end

  defp load_books(socket) do
    assign(socket, :books, Books.list_for_tenant(socket.assigns.current_tenant.id))
  end

  defp metadata_form(book) do
    to_form(
      %{
        "title" => book.title,
        "subtitle" => book.subtitle || "",
        "slug" => book.slug || "",
        "description" => book.description || "",
        "category" => book.category || "",
        "display_order" => book.display_order || 0
      },
      as: :book
    )
  end

  defp public_path(tenant, book) do
    ~p"/t/#{tenant.slug}/docs/#{book.slug}"
  end

  defp public_url(tenant, book) do
    prefix = PathPrefix.current()
    path = "/t/#{tenant.slug}/docs/#{book.slug}"
    if prefix == "/", do: path, else: prefix <> path
  end
end
