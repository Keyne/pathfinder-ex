defmodule PathfinderWeb.UserSettingsLive do
  @moduledoc "Change workspace name, slug, and password."

  use PathfinderWeb, :live_view

  alias Pathfinder.Accounts

  @impl true
  def mount(_params, _session, socket) do
    tenant = socket.assigns.current_tenant
    user = socket.assigns.current_user

    {:ok,
     socket
     |> assign(:page_title, "Account")
     |> assign(:page_description, "Workspace and password settings.")
     |> assign(:tenant_form, to_form(Accounts.change_tenant(tenant), as: :tenant))
     |> assign(:password_form, to_form(%{"current_password" => "", "password" => ""}, as: :user))
     |> assign(:email, user.email)}
  end

  @impl true
  def handle_event("validate_tenant", %{"tenant" => params}, socket) do
    form =
      socket.assigns.current_tenant
      |> Accounts.change_tenant(params)
      |> Map.put(:action, :validate)
      |> to_form(as: :tenant)

    {:noreply, assign(socket, :tenant_form, form)}
  end

  def handle_event("update_tenant", %{"tenant" => params}, socket) do
    case Accounts.update_tenant(socket.assigns.current_tenant, params) do
      {:ok, tenant} ->
        {:noreply,
         socket
         |> assign(:current_tenant, tenant)
         |> assign(:tenant_form, to_form(Accounts.change_tenant(tenant), as: :tenant))
         |> put_flash(:info, "Workspace updated.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :tenant_form, to_form(changeset, as: :tenant))}
    end
  end

  def handle_event("update_password", %{"user" => params}, socket) do
    user = socket.assigns.current_user

    case Accounts.update_user_password(user, params["current_password"] || "", params) do
      {:ok, _user} ->
        {:noreply,
         socket
         |> put_flash(:info, "Password updated. Sign in again.")
         |> redirect(to: ~p"/sign-in")}

      {:error, changeset} ->
        {:noreply, assign(socket, :password_form, to_form(changeset, as: :user))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} current_tenant={@current_tenant}>
      <section class="auth-card">
        <p class="book-kicker">Account</p>
        <h1 class="pf-page-title">Workspace settings</h1>
        <p class="pf-muted">{@email}</p>

        <.form
          for={@tenant_form}
          id="tenant-form"
          phx-change="validate_tenant"
          phx-submit="update_tenant"
          class="auth-form"
        >
          <.input field={@tenant_form[:name]} type="text" label="Workspace name" required />
          <.input field={@tenant_form[:slug]} type="text" label="Workspace slug" required />
          <button type="submit" class="pf-btn pf-btn-primary">Save workspace</button>
        </.form>
      </section>

      <section class="auth-card">
        <h2 class="pf-section-title">Change password</h2>
        <.form for={@password_form} id="password-form" phx-submit="update_password" class="auth-form">
          <.input
            field={@password_form[:current_password]}
            type="password"
            label="Current password"
            required
          />
          <.input field={@password_form[:password]} type="password" label="New password" required />
          <button type="submit" class="pf-btn pf-btn-secondary">Update password</button>
        </.form>
      </section>
    </Layouts.app>
    """
  end
end
