defmodule PathfinderWeb.NotFoundError do
  @moduledoc "Raised when a public docs page is missing or unpublished."
  defexception message: "Not Found", plug_status: 404
end
