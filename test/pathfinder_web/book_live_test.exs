defmodule PathfinderWeb.BookLiveTest do
  use PathfinderWeb.ConnCase, async: false

  setup :register_and_log_in_user

  test "demo learner opens a book, expands, curates, and exports", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/studio")
    assert html =~ "Book reader"
    assert html =~ "Timeline"

    view |> element("#load-demo") |> render_click()
    html = render(view)
    assert html =~ "Index"
    assert has_element?(view, "#book-index")
    assert has_element?(view, "#book-canvas")
    assert html =~ "HTML"
    assert html =~ "Summary"

    view |> element("#book-node-html") |> render_click()
    view |> element("#book-node-html-document-structure-and-metadata") |> render_click()
    html = render(view)
    assert html =~ "Document structure and metadata"
    assert html =~ "The skeleton of the page"

    view |> element("#expand-level-2") |> render_click()
    html = render_async(view)
    assert html =~ "Worked example"
    assert has_element?(view, "#book-article-2")
    assert html =~ "DOCTYPE"
    assert html =~ "Deep dive — Level 3"
    assert html =~ "deterministic fallback"

    view
    |> element("#book-node-html-document-structure-and-metadata-character-encoding")
    |> render_click()

    html = render(view)
    assert html =~ "Character encoding"
    refute html =~ "Expansion answered by"

    view |> element("#expand-level-2") |> render_click()
    html = render_async(view)
    assert html =~ "Worked example"
    assert html =~ "charset"
    refute html =~ "Couldn't expand this section"

    view |> element("#expand-level-3") |> render_click()
    html = render_async(view)
    assert html =~ "Practice"
    assert html =~ "Self-check"

    view |> element("#toggle-bookmark") |> render_click()
    assert render(view) =~ "Bookmarked"

    view |> element("#toggle-read") |> render_click()
    assert render(view) =~ "Mark unread"
    assert render(view) =~ "read"

    view
    |> form("#book-notes-form", notes: "Remember doctype.")
    |> render_submit()

    view
    |> form("#book-curate-form", curated_text: "A curated HTML chapter.")
    |> render_submit()

    html = render(view)
    assert html =~ "A curated HTML chapter."
    assert html =~ "Remember doctype."

    view |> element("#filter-bookmarked") |> render_click()
    assert has_element?(view, "#book-node-html")

    view |> element("#export-book") |> render_click()
    markdown = view |> element("#book-markdown") |> render()
    assert markdown =~ "# "
    assert markdown =~ "HTML"

    view |> element("#toggle-library") |> render_click()
    assert has_element?(view, "#book-library")

    view |> element("#view-timeline") |> render_click()
    refute has_element?(view, "#timeline-view.is-hidden")
    assert has_element?(view, "#wbs")
  end

  test "a saved book reopens after remount", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/studio")
    view |> element("#load-demo") |> render_click()
    view |> element("#book-node-html") |> render_click()
    view |> element("#toggle-bookmark") |> render_click()

    {:ok, view, html} = live(conn, ~p"/studio")
    assert html =~ "HTML"
    view |> element("#toggle-library") |> render_click()
    assert render(view) =~ "React"

    view |> element("#filter-bookmarked") |> render_click()
    assert has_element?(view, "#book-node-html")
  end

  test "markdown download is available for a saved book", %{conn: conn, tenant: tenant} do
    {:ok, view, _html} = live(conn, ~p"/studio")
    view |> element("#load-demo") |> render_click()
    book = Pathfinder.Books.latest(Pathfinder.Learners.for_tenant!(tenant.id).id)
    conn = get(conn, ~p"/books/#{book.id}/markdown")
    body = response(conn, 200)
    assert body =~ "# "
    assert body =~ "HTML"
  end
end
