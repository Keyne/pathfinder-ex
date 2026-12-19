defmodule PathfinderWeb.DocsSubpathTest do
  use PathfinderWeb.ConnCase, async: false

  setup do
    original = Application.get_env(:pathfinder, PathfinderWeb.Endpoint)

    on_exit(fn ->
      restore_endpoint(original)
    end)

    :ok
  end

  test "PHX_PATH prefixes auth, workspace, and docs links", %{conn: conn} do
    put_path("/pathfinder")
    user = register_user(%{tenant_slug: "prefix-lab"})
    conn = log_in_user(conn, user)

    html = conn |> get("/") |> html_response(200)
    assert html =~ ~s(href="/pathfinder/docs")
    assert html =~ ~s(href="/pathfinder/workspace")
    assert html =~ ~s(href="/pathfinder/studio")

    {:ok, _view, docs} = live(conn, "/docs")
    assert docs =~ ~s(href="/pathfinder/")
    refute docs =~ ~s(href="/docs")
  end

  defp put_path(path) do
    current = Application.get_env(:pathfinder, PathfinderWeb.Endpoint)
    url = current |> Keyword.get(:url, []) |> Keyword.put(:path, path)
    restore_endpoint(Keyword.put(current, :url, url))
  end

  defp restore_endpoint(config) do
    Application.put_env(:pathfinder, PathfinderWeb.Endpoint, config)
    PathfinderWeb.Endpoint.config_change([{PathfinderWeb.Endpoint, config}], [])
  end
end
