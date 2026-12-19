defmodule PathfinderWeb.PathPrefixTest do
  use ExUnit.Case, async: false

  alias PathfinderWeb.PathPrefix

  test "normalize defaults blank values to root" do
    assert PathPrefix.normalize(nil) == "/"
    assert PathPrefix.normalize("") == "/"
    assert PathPrefix.normalize("   ") == "/"
    assert PathPrefix.normalize("/") == "/"
    assert PathPrefix.normalize("///") == "/"
  end

  test "normalize adds a leading slash and strips a trailing slash" do
    assert PathPrefix.normalize("pathfinder") == "/pathfinder"
    assert PathPrefix.normalize("/pathfinder") == "/pathfinder"
    assert PathPrefix.normalize("/pathfinder/") == "/pathfinder"
    assert PathPrefix.normalize(" /pathfinder/ ") == "/pathfinder"
    assert PathPrefix.normalize("/foo/bar/") == "/foo/bar"
  end

  test "live_socket follows the configured prefix" do
    original = Application.get_env(:pathfinder, PathfinderWeb.Endpoint)

    on_exit(fn ->
      Application.put_env(:pathfinder, PathfinderWeb.Endpoint, original)
    end)

    put_path("/")
    assert PathPrefix.current() == "/"
    assert PathPrefix.live_socket() == "/live"

    put_path("/pathfinder")
    assert PathPrefix.current() == "/pathfinder"
    assert PathPrefix.live_socket() == "/pathfinder/live"
  end

  defp put_path(path) do
    current = Application.get_env(:pathfinder, PathfinderWeb.Endpoint)
    url = current |> Keyword.get(:url, []) |> Keyword.put(:path, path)
    Application.put_env(:pathfinder, PathfinderWeb.Endpoint, Keyword.put(current, :url, url))
  end
end
