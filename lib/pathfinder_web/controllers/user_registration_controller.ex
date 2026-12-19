defmodule PathfinderWeb.UserRegistrationController do
  use PathfinderWeb, :controller

  alias Pathfinder.Accounts
  alias PathfinderWeb.UserAuth

  def create(conn, params) do
    user_params = params["user"] || %{}

    attrs =
      user_params
      |> Map.put("tenant_name", params["tenant_name"])
      |> Map.put("tenant_slug", params["tenant_slug"])

    case Accounts.register_user(attrs) do
      {:ok, user} ->
        conn
        |> put_flash(:info, "Workspace created.")
        |> UserAuth.log_in_user(user)

      {:error, _changeset} ->
        conn
        |> put_flash(:error, "Could not create that account. Check the email and password.")
        |> redirect(to: ~p"/register")
    end
  end
end
