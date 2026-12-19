defmodule Pathfinder.Book.Outline do
  @moduledoc "Validates a generated book outline of chapters and sections."

  @max_chapters 8
  @max_sections 6

  @spec validate(term()) :: {:ok, [map()]} | {:error, term()}
  def validate(%{"chapters" => chapters}) when is_list(chapters), do: take_chapters(chapters)
  def validate(%{chapters: chapters}) when is_list(chapters), do: take_chapters(chapters)
  def validate(_payload), do: {:error, :malformed_json}

  defp take_chapters(chapters) do
    cleaned =
      chapters
      |> Enum.flat_map(&clean_chapter/1)
      |> Enum.take(@max_chapters)

    if length(cleaned) >= 2, do: {:ok, cleaned}, else: {:error, :too_few}
  end

  defp clean_chapter(chapter) when is_map(chapter) do
    title = text(chapter, "title") || text(chapter, "name")
    summary = text(chapter, "summary") || title
    sections = chapter["sections"] || chapter[:sections] || chapter["children"] || []

    if is_binary(title) and title != "" do
      [%{"title" => title, "summary" => summary, "sections" => clean_sections(sections)}]
    else
      []
    end
  end

  defp clean_chapter(_chapter), do: []

  defp clean_sections(sections) when is_list(sections) do
    sections
    |> Enum.flat_map(&clean_section/1)
    |> Enum.take(@max_sections)
  end

  defp clean_sections(_sections), do: []

  defp clean_section(section) when is_map(section) do
    title = text(section, "title") || text(section, "name")
    summary = text(section, "summary") || title

    if is_binary(title) and title != "" do
      [%{"title" => title, "summary" => summary}]
    else
      []
    end
  end

  defp clean_section(_section), do: []

  defp text(map, key) do
    value = map[key] || map[String.to_atom(key)]

    case value do
      text when is_binary(text) ->
        case String.trim(text) do
          "" -> nil
          trimmed -> String.slice(trimmed, 0, 280)
        end

      _other ->
        nil
    end
  end
end
