defmodule Pathfinder.TenantIsolationTest do
  use Pathfinder.DataCase, async: false

  alias Pathfinder.Accounts
  alias Pathfinder.Books
  alias Pathfinder.Docs
  alias Pathfinder.Learners

  setup do
    {:ok, user_a} =
      Accounts.register_user(%{
        email: "a@example.com",
        password: "password123",
        tenant_slug: "tenant-a"
      })

    {:ok, user_b} =
      Accounts.register_user(%{
        email: "b@example.com",
        password: "password123",
        tenant_slug: "tenant-b"
      })

    learner_a = Learners.for_tenant!(user_a.tenant)
    {:ok, book} = Books.create_seed(learner_a, %{title: "Secret Guide", goal: "Secret Guide"})
    {:ok, _} = Books.put_notes(book, hd(book.nodes).path, "Private note")
    book = Books.get(book.id)

    %{user_a: user_a, user_b: user_b, book: book}
  end

  test "tenant B cannot read, edit, curate, publish, or delete tenant A books", %{
    user_b: user_b,
    book: book
  } do
    tenant_b = user_b.tenant.id

    refute Books.get_for_tenant(tenant_b, book.id)
    assert Books.list_for_tenant(tenant_b) == []
    assert {:error, :not_found} = Books.open_for_tenant(tenant_b, book.id)
    assert {:error, :not_found} = Books.update_metadata(tenant_b, book.id, %{title: "Hijack"})
    assert {:error, :not_found} = Books.set_published(tenant_b, book.id, true)
    assert {:error, :not_found} = Books.delete_for_tenant(tenant_b, book.id)

    kept = Books.get_for_tenant(book.tenant_id, book.id)
    assert kept.title == "Secret Guide"
    refute kept.published
  end

  test "unpublished books stay off public docs and notes never appear", %{
    user_a: user_a,
    book: book
  } do
    tenant = user_a.tenant
    refute Docs.get_published(tenant, book.slug)
    assert Docs.list_published(tenant) == []

    {:ok, published} = Books.set_published(tenant.id, book.id, true)
    page = Docs.page(published, hd(published.nodes).path)
    refute inspect(page.body) =~ "Private note"
    refute Enum.any?(page.nodes, &(&1.notes not in [nil, ""]))
    refute Map.has_key?(page.body, :notes)
    assert Docs.get_published(tenant, published.slug)
  end
end
