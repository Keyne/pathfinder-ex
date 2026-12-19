defmodule Pathfinder.Slug do
  @moduledoc "URL-safe slugs for tenants, books, and docs paths."

  @spec from(String.t() | nil, String.t()) :: String.t()
  def from(text, fallback \\ "item")

  def from(nil, fallback), do: fallback

  def from(text, fallback) when is_binary(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/u, "-")
    |> String.trim("-")
    |> String.slice(0, 80)
    |> case do
      "" -> fallback
      slug -> slug
    end
  end

  @spec unique(String.t(), (String.t() -> boolean())) :: String.t()
  def unique(base, taken?) when is_binary(base) and is_function(taken?, 1) do
    Stream.iterate(0, &(&1 + 1))
    |> Enum.find_value(fn
      0 ->
        if taken?.(base), do: nil, else: base

      n ->
        candidate = "#{base}-#{n}"
        if taken?.(candidate), do: nil, else: candidate
    end)
  end
end
