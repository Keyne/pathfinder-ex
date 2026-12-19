defmodule Pathfinder.AccountsTest do
  use Pathfinder.DataCase, async: false

  alias Pathfinder.Accounts
  alias Pathfinder.Learners

  test "registers a user, tenant, and learner without email" do
    assert {:ok, user} =
             Accounts.register_user(%{
               email: "Ada@Example.com",
               password: "password123",
               tenant_name: "Ada Lab",
               tenant_slug: "ada-lab"
             })

    assert user.email == "ada@example.com"
    assert user.tenant.slug == "ada-lab"
    learner = Learners.for_tenant!(user.tenant)
    assert learner.tenant_id == user.tenant.id
    assert Accounts.get_user_by_email_and_password("ada@example.com", "password123").id == user.id
    refute Accounts.get_user_by_email_and_password("ada@example.com", "wrong-password")
  end

  test "rejects a short password" do
    assert {:error, changeset} =
             Accounts.register_user(%{email: "short@example.com", password: "short"})

    assert "should be at least 8 character(s)" in errors_on(changeset).password
  end

  test "session tokens identify the user and can be deleted" do
    {:ok, user} =
      Accounts.register_user(%{email: "token@example.com", password: "password123"})

    token = Accounts.generate_user_session_token(user)
    assert Accounts.get_user_by_session_token(token).id == user.id
    assert :ok = Accounts.delete_user_session_token(token)
    refute Accounts.get_user_by_session_token(token)
  end
end
