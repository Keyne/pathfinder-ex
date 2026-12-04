defmodule Pathfinder.Ecto.JSON do
  @moduledoc """
  Ecto type that stores a JSON list or map in a text column.

  SQLite has no native array type. Snapshots and plan diffs use this
  so the schema still speaks Elixir values.
  """

  use Ecto.Type

  @impl true
  def type, do: :text

  @impl true
  def cast(value) when is_map(value) or is_list(value), do: {:ok, value}
  def cast(nil), do: {:ok, nil}
  def cast(_value), do: :error

  @impl true
  def load(nil), do: {:ok, nil}

  def load(data) when is_binary(data) do
    case Jason.decode(data) do
      {:ok, value} when is_map(value) or is_list(value) -> {:ok, value}
      _ -> :error
    end
  end

  @impl true
  def dump(nil), do: {:ok, nil}

  def dump(value) when is_map(value) or is_list(value) do
    Jason.encode(value)
  end

  def dump(_value), do: :error

  @impl true
  def equal?(left, right), do: left == right
end
