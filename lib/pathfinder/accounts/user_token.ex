defmodule Pathfinder.Accounts.UserToken do
  @moduledoc "Hashed session tokens. The raw token lives only in the signed cookie."

  use Ecto.Schema
  import Ecto.Query

  alias Pathfinder.Accounts.UserToken

  @rand_size 32
  @session_validity_in_days 60

  schema "user_tokens" do
    field :token, :binary
    field :context, :string
    field :sent_to, :string
    belongs_to :user, Pathfinder.Accounts.User

    timestamps(type: :utc_datetime, updated_at: false)
  end

  def build_session_token(user) do
    token = :crypto.strong_rand_bytes(@rand_size)
    {token, %UserToken{token: hash(token), context: "session", user_id: user.id}}
  end

  def verify_session_token_query(token) do
    hashed = hash(token)

    query =
      from token in by_token_and_context_query(hashed, "session"),
        join: user in assoc(token, :user),
        where: token.inserted_at > ago(@session_validity_in_days, "day"),
        select: user

    {:ok, query}
  end

  def by_token_and_context_query(token, context) do
    from UserToken, where: [token: ^token, context: ^context]
  end

  def by_user_and_contexts_query(user, :all) do
    from t in UserToken, where: t.user_id == ^user.id
  end

  def by_user_and_contexts_query(user, [_ | _] = contexts) do
    from t in UserToken, where: t.user_id == ^user.id and t.context in ^contexts
  end

  defp hash(token), do: :crypto.hash(:sha256, token)
end
