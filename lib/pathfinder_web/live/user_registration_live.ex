defmodule PathfinderWeb.UserRegistrationLive do
  @moduledoc "Create an account and a personal tenant. No email confirmation."

  use PathfinderWeb, :live_view

  alias Pathfinder.Accounts
  alias Pathfinder.Accounts.User

  @impl true
  def mount(_params, _session, socket) do
    changeset = Accounts.change_user_registration(%User{})

    {:ok,
     socket
     |> assign(:page_title, "Create account")
     |> assign(:page_description, "Create a Pathfinder workspace.")
     |> assign_form(changeset)
     |> assign(:tenant_name, "")
     |> assign(:tenant_slug, "")}
  end

  @impl true
  def handle_event("validate", %{"user" => params} = all, socket) do
    changeset =
      %User{}
      |> Accounts.change_user_registration(params)
      |> Map.put(:action, :validate)

    {:noreply,
     socket
     |> assign_form(changeset)
     |> assign(:tenant_name, all["tenant_name"] || "")
     |> assign(:tenant_slug, all["tenant_slug"] || "")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} current_tenant={@current_tenant}>
      <section class="auth-card">
        <p class="book-kicker">Account</p>
        <h1 class="pf-page-title">Create account</h1>
        <p class="pf-muted">Registration creates your personal workspace. No email is sent.</p>

        <.form
          for={@form}
          id="registration-form"
          action={~p"/register"}
          method="post"
          phx-change="validate"
          class="auth-form"
        >
          <.input field={@form[:email]} type="email" label="Email" required />
          <.input field={@form[:password]} type="password" label="Password" required />
          <label class="pf-label" for="tenant_name">Workspace name</label>
          <input
            id="tenant_name"
            name="tenant_name"
            type="text"
            value={@tenant_name}
            class="pf-input"
            placeholder="Keyne"
          />
          <label class="pf-label" for="tenant_slug">Workspace slug</label>
          <input
            id="tenant_slug"
            name="tenant_slug"
            type="text"
            value={@tenant_slug}
            class="pf-input"
            placeholder="keyne"
          />
          <button type="submit" class="pf-btn pf-btn-primary">Create account</button>
        </.form>

        <p class="pf-muted">
          Already have a workspace? <.link navigate={~p"/sign-in"}>Sign in</.link>
        </p>
      </section>
    </Layouts.app>
    """
  end

  defp assign_form(socket, changeset) do
    assign(socket, :form, to_form(changeset, as: :user))
  end
end
