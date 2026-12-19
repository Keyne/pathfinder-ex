defmodule PathfinderWeb.PathPrefix do
  @moduledoc """
  Normalizes `PHX_PATH` and reads the endpoint URL prefix.

  nginx strips this prefix before proxying to Phoenix, so routing stays at
  `/`. Generated links, static assets, and the LiveSocket path include it.
  """

  @spec normalize(String.t() | nil) :: String.t()
  def normalize(nil), do: "/"
  def normalize(""), do: "/"

  def normalize(path) when is_binary(path) do
    trimmed =
      path
      |> String.trim()
      |> String.trim_leading("/")
      |> String.trim_trailing("/")

    case trimmed do
      "" -> "/"
      rest -> "/" <> rest
    end
  end

  @spec current() :: String.t()
  def current do
    :pathfinder
    |> Application.get_env(PathfinderWeb.Endpoint, [])
    |> Keyword.get(:url, [])
    |> Keyword.get(:path, "/")
    |> normalize()
  end

  @spec live_socket() :: String.t()
  def live_socket do
    case current() do
      "/" -> "/live"
      prefix -> prefix <> "/live"
    end
  end
end
