defmodule PathfinderWeb.SubpathTest do
  use PathfinderWeb.ConnCase, async: false

  setup do
    original = Application.get_env(:pathfinder, PathfinderWeb.Endpoint)

    on_exit(fn ->
      restore_endpoint(original)
    end)

    :ok
  end

  test "root deployment renders unprefixed links, assets, and LiveSocket meta", %{conn: conn} do
    put_path("/")

    html = conn |> get("/") |> html_response(200)

    assert html =~ ~s(name="path-prefix" content="/")
    assert html =~ ~s(href="/")
    assert html =~ ~s(href="/assets/css/app.css")
    assert html =~ ~s(src="/assets/js/app.js")
    assert html =~ ~s(src="/images/logo.svg")
    assert html =~ ~s(href="/favicon.ico")
    refute html =~ "/pathfinder/"
  end

  test "PHX_PATH=/pathfinder prefixes links, assets, and LiveSocket meta", %{conn: conn} do
    put_path("/pathfinder")

    html = conn |> get("/") |> html_response(200)

    assert html =~ ~s(name="path-prefix" content="/pathfinder")
    assert html =~ ~s(href="/pathfinder/")
    assert html =~ ~s(href="/pathfinder/assets/css/app.css")
    assert html =~ ~s(src="/pathfinder/assets/js/app.js")
    assert html =~ ~s(src="/pathfinder/images/logo.svg")
    assert html =~ ~s(href="/pathfinder/favicon.ico")
    refute html =~ ~s(href="/assets/css/app.css")
    refute html =~ ~s(src="/assets/js/app.js")
    refute html =~ ~s(src="/images/logo.svg")
  end

  test "LiveView still mounts at / when the public prefix is /pathfinder", %{conn: conn} do
    put_path("/pathfinder")

    {:ok, _view, html} = live(conn, "/")
    assert html =~ "Plan a path"
    assert html =~ ~s(href="/pathfinder/")
    assert html =~ ~s(href="/pathfinder/docs")
    assert html =~ ~s(href="/pathfinder/sign-in")
  end

  defp put_path(path) do
    current = Application.get_env(:pathfinder, PathfinderWeb.Endpoint)
    url = current |> Keyword.get(:url, []) |> Keyword.put(:path, path)
    updated = Keyword.put(current, :url, url)
    restore_endpoint(updated)
  end

  defp restore_endpoint(config) do
    Application.put_env(:pathfinder, PathfinderWeb.Endpoint, config)
    PathfinderWeb.Endpoint.config_change([{PathfinderWeb.Endpoint, config}], [])
  end
end
