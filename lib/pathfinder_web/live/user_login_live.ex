defmodule PathfinderWeb.UserLoginLive do
  @moduledoc "Email and password sign-in."

  use PathfinderWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    form = to_form(%{"email" => "", "password" => ""}, as: :user)

    {:ok,
     socket
     |> assign(:page_title, "Sign in")
     |> assign(:page_description, "Sign in to your Pathfinder workspace.")
     |> assign(:form, form)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} current_tenant={@current_tenant}>
      <section class="auth-card">
        <p class="book-kicker">Account</p>
        <h1 class="pf-page-title">Sign in</h1>
        <p class="pf-muted">Use the email and password for your workspace.</p>

        <.form for={@form} id="login-form" action={~p"/sign-in"} method="post" class="auth-form">
          <.input field={@form[:email]} type="email" label="Email" required />
          <.input field={@form[:password]} type="password" label="Password" required />
          <button type="submit" class="pf-btn pf-btn-primary">Sign in</button>
        </.form>

        <p class="pf-muted">
          Need a workspace? <.link navigate={~p"/register"}>Create account</.link>
        </p>
      </section>
    </Layouts.app>
    """
  end
end
