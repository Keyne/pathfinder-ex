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

  @type child :: %{
          name: String.t(),
          summary: String.t(),
          slug: String.t(),
          wikipedia: [String.t()]
        }
  @type level :: %{detail: String.t(), children: [child()]}

  @spec max_depth() :: 6
  def max_depth, do: @max_depth

  @spec validate(term(), keyword()) :: {:ok, level()} | {:error, term()}
  def validate(payload, opts \\ [])

  def validate(%{"children" => children} = payload, opts) when is_list(children) do
    with {:ok, detail} <- take_detail(payload),
         {:ok, cleaned} <- take_children(children, forbidden_set(opts)) do
      {:ok, %{detail: detail, children: cleaned}}
    end
  end

  def validate(_payload, _opts), do: {:error, :malformed_json}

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

  defp take_children(children, forbidden) do
    unique =
      children
      |> Enum.flat_map(&clean_child/1)
      |> uniq_names()

    kept =
      unique
      |> Enum.reject(&MapSet.member?(forbidden, String.downcase(&1.name)))
      |> Enum.take(@max_children)

    cond do
      length(unique) < @min_children -> {:error, :too_few}
      length(kept) < 2 -> {:error, :too_few}
      true -> {:ok, kept}
    end
  end

  defp forbidden_set(opts) do
    opts
    |> Keyword.get(:forbidden, [])
    |> Enum.filter(&is_binary/1)
    |> MapSet.new(&(&1 |> String.trim() |> String.downcase()))
  end

  defp clean_child(%{"name" => name, "summary" => summary} = child)
       when is_binary(name) and is_binary(summary) do
    case {clip(name, @name_max), clip(summary, @summary_max)} do
      {nil, _} ->
        []

      {_, nil} ->
        []

      {name, summary} ->
        [%{name: name, summary: summary, slug: slug(name), wikipedia: wiki_titles(child)}]
    end
  end

  defp clean_child(_child), do: []

  defp wiki_titles(%{"wikipedia" => titles}) when is_list(titles) do
    titles
    |> Enum.flat_map(&wiki_title/1)
    |> Enum.uniq_by(&String.downcase/1)
    |> Enum.take(4)
  end

  defp wiki_titles(_child), do: []

  defp wiki_title(title) when is_binary(title) do
    case title |> String.trim() |> String.slice(0, 120) do
      "" -> []
      text -> [text]
    end
  end

  defp wiki_title(_title), do: []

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
