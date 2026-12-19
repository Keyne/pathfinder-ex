defmodule PathfinderWeb.Router do
  use PathfinderWeb, :router

  import PathfinderWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {PathfinderWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :require_auth do
    plug :require_authenticated_user
  end

  scope "/", PathfinderWeb do
    pipe_through :browser

    live_session :public,
      on_mount: [{PathfinderWeb.UserAuth, :mount_current_user}] do
      live "/", HomeLive
      live "/docs", DocsLive, :hub
      live "/docs/:book_slug", DocsLive, :book
      live "/docs/:book_slug/*node_path", DocsLive, :node
      live "/t/:tenant_slug/docs", DocsLive, :tenant_hub
      live "/t/:tenant_slug/docs/:book_slug", DocsLive, :tenant_book
      live "/t/:tenant_slug/docs/:book_slug/*node_path", DocsLive, :tenant_node
    end

    live_session :guest,
      on_mount: [{PathfinderWeb.UserAuth, :redirect_if_user_is_authenticated}] do
      live "/sign-in", UserLoginLive
      live "/register", UserRegistrationLive
    end

    post "/sign-in", UserSessionController, :create
    post "/register", UserRegistrationController, :create
    delete "/sign-out", UserSessionController, :delete
  end

  scope "/", PathfinderWeb do
    pipe_through [:browser, :require_auth]

    live_session :authenticated,
      on_mount: [{PathfinderWeb.UserAuth, :ensure_authenticated}] do
      live "/workspace", LibraryLive
      live "/studio", PlannerLive
      live "/settings", UserSettingsLive
    end

    get "/books/:id/markdown", BookMarkdownController, :show
  end
end
