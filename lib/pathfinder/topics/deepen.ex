defmodule Pathfinder.Topics.Deepen do
  @moduledoc """
  The next, more detailed level of one outline node.

  A model returns a paragraph and three to five children. Invalid pieces
  are dropped. If fewer than three children remain, the payload is rejected
  so the router can fall through. Depth stops at 6.
  """

  @max_depth 6
  @min_children 3
  @max_children 5
  @name_max 80
  @summary_max 240
  @detail_max 600

  @type child :: %{name: String.t(), summary: String.t(), slug: String.t()}
  @type level :: %{detail: String.t(), children: [child()]}

  @spec max_depth() :: 6
  def max_depth, do: @max_depth

  @spec validate(term()) :: {:ok, level()} | {:error, term()}
  def validate(%{"children" => children} = payload) when is_list(children) do
    with {:ok, detail} <- take_detail(payload),
         {:ok, cleaned} <- take_children(children) do
      {:ok, %{detail: detail, children: cleaned}}
    end
  end

  def validate(_payload), do: {:error, :malformed_json}

  @spec slug(String.t()) :: String.t()
  def slug(name) when is_binary(name) do
    name
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/u, "-")
    |> String.trim("-")
    |> case do
      "" -> "step"
      text -> String.slice(text, 0, 48)
    end
  end

  defp take_detail(%{"detail" => text}) when is_binary(text) do
    case clip(text, @detail_max) do
      nil -> {:error, :empty_detail}
      detail -> {:ok, detail}
    end
  end

  defp take_detail(_payload), do: {:error, :empty_detail}

  defp take_children(children) do
    cleaned =
      children
      |> Enum.flat_map(&clean_child/1)
      |> uniq_names()
      |> Enum.take(@max_children)

    if length(cleaned) >= @min_children do
      {:ok, cleaned}
    else
      {:error, :too_few}
    end
  end

  defp clean_child(%{"name" => name, "summary" => summary})
       when is_binary(name) and is_binary(summary) do
    case {clip(name, @name_max), clip(summary, @summary_max)} do
      {nil, _} -> []
      {_, nil} -> []
      {name, summary} -> [%{name: name, summary: summary, slug: slug(name)}]
    end
  end

  defp clean_child(_child), do: []

  defp uniq_names(children) do
    {kept, _seen} =
      Enum.reduce(children, {[], MapSet.new()}, fn child, {kept, seen} ->
        key = String.downcase(child.name)

        if MapSet.member?(seen, key) do
          {kept, seen}
        else
          {kept ++ [child], MapSet.put(seen, key)}
        end
      end)

    kept
  end

  defp clip(text, max) do
    case String.trim(text) do
      "" -> nil
      trimmed -> String.slice(trimmed, 0, max)
    end
  end
end
