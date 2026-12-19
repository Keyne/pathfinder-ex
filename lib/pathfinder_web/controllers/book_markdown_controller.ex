defmodule PathfinderWeb.BookMarkdownController do
  use PathfinderWeb, :controller

  alias Pathfinder.Books

  def show(conn, %{"id" => id} = params) do
    filter = params["filter"] || "all"
    tenant = conn.assigns.current_user.tenant

    with {book_id, ""} <- Integer.parse(id),
         %{} = book <- Books.get_for_tenant(tenant.id, book_id) do
      markdown = Books.markdown(book, filter)
      filename = slug(book.title) <> ".md"

      conn
      |> put_resp_content_type("text/markdown")
      |> send_download({:binary, markdown}, filename: filename)
    else
      _ ->
        conn
        |> put_status(:not_found)
        |> text("Book not found")
    end
  end

  defp slug(title) do
    title
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/u, "-")
    |> String.trim("-")
    |> case do
      "" -> "book"
      text -> text
    end
  end
end
