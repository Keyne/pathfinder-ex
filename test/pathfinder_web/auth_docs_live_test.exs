defmodule PathfinderWeb.AuthDocsLiveTest do
  use PathfinderWeb.ConnCase, async: false

  alias Pathfinder.Books
  alias Pathfinder.Learners

  test "anonymous visitors see the landing page and published docs", %{conn: conn} do
    html = conn |> get(~p"/") |> html_response(200)
    assert html =~ "Create account"
    assert html =~ "Sign in"
    assert html =~ "Published docs"

    {:ok, _view, docs} = live(conn, ~p"/docs")
    assert docs =~ "Published docs"
  end

  test "register, sign in, and open the workspace", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/register")
    assert html =~ "Create account"

    conn =
      post(conn, ~p"/register", %{
        "user" => %{"email" => "new@example.com", "password" => "password123"},
        "tenant_name" => "New Lab",
        "tenant_slug" => "new-lab"
      })

    assert redirected_to(conn) == ~p"/workspace"
    conn = recycle(conn)
    {:ok, _view, html} = live(conn, ~p"/workspace")
    assert html =~ "New Lab library"
  end

  test "library can create, edit, publish, and delete books", %{conn: conn} do
    user = register_user(%{tenant_slug: "lib-lab", tenant_name: "Lib Lab"})
    conn = log_in_user(conn, user)
    {:ok, view, _html} = live(conn, ~p"/workspace")

    view
    |> form("#create-book-form", book: %{title: "Alpha Path", goal: "Alpha Path"})
    |> render_submit()

    view
    |> form("#create-book-form", book: %{title: "Beta Path", goal: "Beta Path"})
    |> render_submit()

    html = render(view)
    assert html =~ "Alpha Path"
    assert html =~ "Beta Path"

    book = Enum.find(Books.list_for_tenant(user.tenant.id), &(&1.title == "Alpha Path"))

    view |> element("#edit-book-#{book.id}") |> render_click()

    view
    |> form("#edit-book-form-#{book.id}",
      book: %{
        id: book.id,
        title: "Alpha Guide",
        subtitle: "A short subtitle",
        slug: "alpha-guide",
        description: "Public description",
        category: "Guides",
        display_order: 1
      }
    )
    |> render_submit()

    assert render(view) =~ "Alpha Guide"

    view |> element("#publish-book-#{book.id}") |> render_click()
    html = render(view)
    assert html =~ "Open public docs"
    assert html =~ "/t/lib-lab/docs/alpha-guide"

    {:ok, _docs, public} = live(build_conn(), ~p"/docs/alpha-guide")
    assert public =~ "Alpha Guide"
    refute public =~ "Personal notes"

    view |> element("#delete-book-#{book.id}") |> render_click()
    view |> element("#confirm-delete-#{book.id}") |> render_click()
    refute render(view) =~ "Alpha Guide"
  end

  test "tenant B cannot open tenant A markdown or unpublished docs", %{conn: conn} do
    user_a = register_user(%{tenant_slug: "owner-a"})
    user_b = register_user(%{tenant_slug: "owner-b"})
    learner = Learners.for_tenant!(user_a.tenant)
    {:ok, book} = Books.create_seed(learner, %{title: "Owner Book", goal: "Owner Book"})
    path = hd(book.nodes).path
    {:ok, _} = Books.put_notes(book, path, "Do not publish this note")

    conn_b = log_in_user(conn, user_b)
    conn_b = get(conn_b, ~p"/books/#{book.id}/markdown")
    assert response(conn_b, 404)

    assert {:error, {:redirect, %{to: "/sign-in"}}} = live(build_conn(), ~p"/studio")

    assert_raise PathfinderWeb.NotFoundError, fn ->
      get(build_conn(), ~p"/docs/#{book.slug || "owner-book"}")
    end

    {:ok, published} = Books.set_published(user_a.tenant.id, book.id, true)
    {:ok, _view, html} = live(build_conn(), ~p"/t/owner-a/docs/#{published.slug}/#{path}")
    assert html =~ published.title
    refute html =~ "Do not publish this note"
  end

  test "account settings update the workspace slug", %{conn: conn} do
    user = register_user(%{tenant_slug: "old-slug", tenant_name: "Old"})
    conn = log_in_user(conn, user)
    {:ok, view, _html} = live(conn, ~p"/settings")

    view
    |> form("#tenant-form", tenant: %{name: "New Name", slug: "new-slug"})
    |> render_submit()

    assert render(view) =~ "Workspace updated."
  end
end
