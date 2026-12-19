defmodule Pathfinder.Accounts do
  @moduledoc """
  Email and password accounts. Registration creates a personal tenant and
  signs the user in. No mailer is required.
  """

  import Ecto.Query

  alias Pathfinder.Accounts.Tenant
  alias Pathfinder.Accounts.User
  alias Pathfinder.Accounts.UserToken
  alias Pathfinder.Learners
  alias Pathfinder.Repo
  alias Pathfinder.Slug

  @spec register_user(map()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def register_user(attrs) when is_map(attrs) do
    attrs = stringify(attrs)
    email = attrs["email"] || ""
    tenant_name = blank_to(attrs["tenant_name"], default_tenant_name(email))
    tenant_slug = blank_to(attrs["tenant_slug"], Slug.from(tenant_name, "workspace"))

    Repo.transaction(fn ->
      with {:ok, tenant} <- insert_tenant(tenant_name, tenant_slug),
           {:ok, user} <- insert_user(tenant, attrs) do
        maybe_claim_legacy!(tenant)
        _learner = Learners.for_tenant!(tenant)
        Repo.preload(user, :tenant)
      else
        {:error, changeset} -> Repo.rollback(changeset)
      end
    end)
  end

  @spec get_user_by_email_and_password(String.t(), String.t()) :: User.t() | nil
  def get_user_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    user = get_user_by_email(email)
    if User.valid_password?(user, password), do: Repo.preload(user, :tenant)
  end

  @spec get_user_by_email(String.t()) :: User.t() | nil
  def get_user_by_email(email) when is_binary(email) do
    Repo.get_by(User, email: email |> String.trim() |> String.downcase())
  end

  @spec get_user!(pos_integer()) :: User.t()
  def get_user!(id), do: User |> Repo.get!(id) |> Repo.preload(:tenant)

  @spec generate_user_session_token(User.t()) :: binary()
  def generate_user_session_token(user) do
    {token, user_token} = UserToken.build_session_token(user)
    Repo.insert!(user_token)
    token
  end

  @spec get_user_by_session_token(binary()) :: User.t() | nil
  def get_user_by_session_token(token) when is_binary(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)

    case Repo.one(query) do
      nil -> nil
      user -> Repo.preload(user, :tenant)
    end
  end

  @spec delete_user_session_token(binary()) :: :ok
  def delete_user_session_token(token) when is_binary(token) do
    hashed = :crypto.hash(:sha256, token)
    Repo.delete_all(UserToken.by_token_and_context_query(hashed, "session"))
    :ok
  end

  @spec update_tenant(Tenant.t(), map()) :: {:ok, Tenant.t()} | {:error, Ecto.Changeset.t()}
  def update_tenant(%Tenant{} = tenant, attrs) do
    tenant
    |> Tenant.changeset(attrs)
    |> Repo.update()
  end

  @spec update_user_password(User.t(), String.t(), map()) ::
          {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def update_user_password(%User{} = user, current_password, attrs) do
    changeset =
      user
      |> User.password_changeset(attrs)
      |> User.validate_current_password(current_password)

    Ecto.Multi.new()
    |> Ecto.Multi.update(:user, changeset)
    |> Ecto.Multi.delete_all(:tokens, UserToken.by_user_and_contexts_query(user, :all))
    |> Repo.transaction()
    |> case do
      {:ok, %{user: user}} -> {:ok, Repo.preload(user, :tenant, force: true)}
      {:error, :user, changeset, _} -> {:error, changeset}
    end
  end

  @spec change_user_registration(User.t(), map()) :: Ecto.Changeset.t()
  def change_user_registration(%User{} = user, attrs \\ %{}) do
    User.registration_changeset(user, attrs)
  end

  @spec change_tenant(Tenant.t(), map()) :: Ecto.Changeset.t()
  def change_tenant(%Tenant{} = tenant, attrs \\ %{}) do
    Tenant.changeset(tenant, attrs)
  end

  @spec get_tenant_by_slug(String.t()) :: Tenant.t() | nil
  def get_tenant_by_slug(slug) when is_binary(slug) do
    Repo.get_by(Tenant, slug: slug)
  end

  @spec first_tenant() :: Tenant.t() | nil
  def first_tenant do
    Repo.one(from t in Tenant, order_by: [asc: t.id], limit: 1)
  end

  defp insert_tenant(name, slug) do
    unique = Slug.unique(Slug.from(slug, "workspace"), &slug_taken?/1)

    %Tenant{}
    |> Tenant.changeset(%{name: name, slug: unique})
    |> Repo.insert()
  end

  defp insert_user(tenant, attrs) do
    %User{tenant_id: tenant.id}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  defp slug_taken?(slug), do: Repo.exists?(from t in Tenant, where: t.slug == ^slug)

  defp maybe_claim_legacy!(tenant) do
    tenant_count = Repo.aggregate(Tenant, :count, :id)

    if tenant_count == 1 do
      Learners.claim_legacy!(tenant)
      Pathfinder.Books.claim_legacy!(tenant)
    end

    :ok
  end

  defp default_tenant_name(email) when is_binary(email) do
    email
    |> String.split("@")
    |> List.first()
    |> blank_to("Workspace")
  end

  defp default_tenant_name(_), do: "Workspace"

  defp blank_to(nil, fallback), do: fallback
  defp blank_to("", fallback), do: fallback

  defp blank_to(value, fallback) when is_binary(value) do
    case String.trim(value) do
      "" -> fallback
      text -> text
    end
  end

  defp stringify(attrs) do
    Map.new(attrs, fn
      {key, value} when is_atom(key) -> {Atom.to_string(key), value}
      {key, value} -> {key, value}
    end)
  end
end
