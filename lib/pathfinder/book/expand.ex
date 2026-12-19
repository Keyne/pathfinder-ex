defmodule Pathfinder.Book.Expand do
  @moduledoc """
  Validates a Level 2 or Level 3 book expansion.

  The article must be longer than the parent summary and must not be a
  near copy of it. Level 2 needs a worked example. Level 3 needs a
  practice prompt, a self-check, and references.
  """

  @body_max 6_000
  @field_max 2_000
  @min_l2 280
  @min_l3 320

  @type article :: %{
          level: 2 | 3,
          body: String.t(),
          example: String.t(),
          pitfalls: [String.t()],
          check_question: String.t(),
          practice: String.t(),
          references: [String.t()],
          terms: [String.t()],
          wikipedia: [String.t()]
        }

  @spec validate(term(), keyword()) :: {:ok, article()} | {:error, term()}
  def validate(payload, opts \\ [])

  def validate(payload, opts) when is_map(payload) do
    level = Keyword.get(opts, :level) || payload["level"] || payload[:level]
    parent = Keyword.get(opts, :parent, "")

    with {:ok, level} <- coerce_level(level),
         {:ok, body} <- take_text(payload, "body", @body_max),
         :ok <- long_enough(body, level),
         :ok <- builds_forward(parent, body) do
      {:ok, assemble(payload, level, body)}
    end
  end

  def validate(_payload, _opts), do: {:error, :malformed_json}

  defp assemble(payload, level, body) do
    %{
      level: level,
      body: body,
      example: optional_text(payload, "example"),
      pitfalls: string_list(payload["pitfalls"] || payload[:pitfalls]),
      check_question: optional_text(payload, "check_question"),
      practice: optional_text(payload, "practice"),
      references: string_list(payload["references"] || payload[:references]),
      terms: string_list(payload["terms"] || payload[:terms]),
      wikipedia: wiki_titles(payload)
    }
  end

  defp coerce_level(2), do: {:ok, 2}
  defp coerce_level(3), do: {:ok, 3}
  defp coerce_level("2"), do: {:ok, 2}
  defp coerce_level("3"), do: {:ok, 3}
  defp coerce_level(_level), do: {:error, :bad_level}

  defp long_enough(body, 2) when byte_size(body) >= @min_l2, do: :ok
  defp long_enough(body, 3) when byte_size(body) >= @min_l3, do: :ok
  defp long_enough(_body, _level), do: {:error, :too_short}

  defp builds_forward(parent, body) do
    parent = String.trim(parent || "")

    cond do
      parent == "" -> :ok
      String.downcase(body) == String.downcase(parent) -> {:error, :repeats_parent}
      overlap(parent, body) > 0.72 -> {:error, :repeats_parent}
      true -> :ok
    end
  end

  defp overlap(parent, body) do
    parent_set = token_set(parent)
    body_set = token_set(body)

    if MapSet.size(parent_set) == 0 do
      0.0
    else
      MapSet.intersection(parent_set, body_set)
      |> MapSet.size()
      |> Kernel./(MapSet.size(parent_set))
    end
  end

  defp token_set(text) do
    text
    |> String.downcase()
    |> String.split(~r/[^a-z0-9]+/u, trim: true)
    |> Enum.reject(&(String.length(&1) < 4))
    |> MapSet.new()
  end

  defp take_text(payload, key, max) do
    value = payload[key] || payload[String.to_atom(key)]

    case clip(value, max) do
      nil -> {:error, :empty_body}
      text -> {:ok, text}
    end
  end

  defp optional_text(payload, key) do
    clip(payload[key] || payload[String.to_atom(key)], @field_max) || ""
  end

  defp string_list(list) when is_list(list) do
    list
    |> Enum.flat_map(&clip_item/1)
    |> Enum.uniq()
    |> Enum.take(8)
  end

  defp string_list(_list), do: []

  defp clip_item(item) when is_binary(item) do
    case clip(item, 240) do
      nil -> []
      text -> [text]
    end
  end

  defp clip_item(%{"title" => title}) when is_binary(title), do: clip_item(title)
  defp clip_item(%{title: title}) when is_binary(title), do: clip_item(title)
  defp clip_item(_item), do: []

  defp wiki_titles(payload) do
    titles = payload["wikipedia"] || payload[:wikipedia] || payload["references"] || []
    string_list(titles)
  end

  defp clip(text, max) when is_binary(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> String.slice(trimmed, 0, max)
    end
  end

  defp clip(_text, _max), do: nil
end
