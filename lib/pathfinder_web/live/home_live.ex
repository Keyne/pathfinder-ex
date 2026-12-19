defmodule PathfinderWeb.HomeLive do
  @moduledoc "Landing page for anonymous visitors and signed-in tenants."

  use PathfinderWeb, :live_view

  alias Pathfinder.Docs

  @impl true
  def mount(_params, _session, socket) do
    tenant = Docs.primary_tenant()

    {:ok,
     socket
     |> assign(:page_title, "Pathfinder")
     |> assign(:page_description, "Plan a learning path, keep a digital book, and publish docs.")
     |> assign(:docs_tenant, tenant)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} current_tenant={@current_tenant}>
      <section class="home-hero">
        <p class="book-kicker">Learning studio</p>
        <h1 class="pf-page-title">Plan a path. Keep the book. Publish the docs.</h1>
        <p class="home-lead">
          Pathfinder turns a goal into a skill gap, a timeline, and a digital book.
          Sign in to keep a private library, or read the published guides.
        </p>
        <div class="home-actions">
          <.link :if={@current_user} navigate={~p"/workspace"} class="pf-btn pf-btn-primary">
            Open workspace
          </.link>
          <.link :if={is_nil(@current_user)} navigate={~p"/register"} class="pf-btn pf-btn-primary">
            Create account
          </.link>
          <.link :if={is_nil(@current_user)} navigate={~p"/sign-in"} class="pf-btn pf-btn-secondary">
            Sign in
          </.link>
          <.link navigate={~p"/docs"} class="pf-btn pf-btn-secondary">Published docs</.link>
        </div>
      </section>
    </Layouts.app>
    """
  end
end
