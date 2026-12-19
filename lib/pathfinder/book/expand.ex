defmodule Pathfinder.Book.Expand do
  @moduledoc """
  Validates a Level 2 or Level 3 book expansion.

  The article must be longer than the parent summary and must not be a
  near copy of it. A short Level 1 summary may reuse its domain nouns
  when the child adds real length and new vocabulary. Level 2 needs a
  worked example. Level 3 needs a practice prompt, a self-check, and
  references.
  """

  @body_max 6_000
  @field_max 2_000
  @min_l2 280
  @min_l3 320
  @short_parent_words 10
  @min_novel_tokens 8
  @min_new_trigrams 10
  @short_expand_ratio 2.5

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
      normalize(body) == normalize(parent) -> {:error, :repeats_parent}
      repeats_parent?(parent, body) -> {:error, :repeats_parent}
      true -> :ok
    end
  end

  defp repeats_parent?(parent, body) do
    stats = similarity(parent, body)

    cond do
      stats.parent_words <= @short_parent_words -> short_parent_repeat?(stats)
      copied_without_growth?(stats) -> true
      stats.trigram > 0.55 and stats.novel < 16 -> true
      stats.unigram > 0.72 and weak_expansion?(stats) -> true
      true -> false
    end
  end

  defp short_parent_repeat?(stats) do
    thin_expansion?(stats) or quoted_without_growth?(stats) or parroted_short_parent?(stats)
  end

  defp thin_expansion?(stats) do
    stats.novel < @min_novel_tokens or stats.new_trigrams < @min_new_trigrams or
      stats.ratio < @short_expand_ratio
  end

  defp quoted_without_growth?(stats) do
    stats.copied_sentence and stats.new_trigrams < 16 and stats.ratio < 4.0
  end

  defp parroted_short_parent?(stats) do
    stats.trigram >= 0.72 and stats.novel < 12
  end

  defp copied_without_growth?(stats) do
    stats.copied_sentence and (stats.novel < 12 or stats.ratio < 1.35)
  end

  defp weak_expansion?(stats) do
    stats.novel < 10 or stats.ratio < 1.25 or stats.new_trigrams < 8
  end

  defp similarity(parent, body) do
    parent_tokens = token_set(parent)
    body_tokens = token_set(body)
    parent_trigrams = trigrams(parent)
    body_trigrams = trigrams(body)

    %{
      parent_words: MapSet.size(parent_tokens),
      novel: body_tokens |> MapSet.difference(parent_tokens) |> MapSet.size(),
      new_trigrams: body_trigrams |> MapSet.difference(parent_trigrams) |> MapSet.size(),
      ratio: String.length(body) / max(String.length(parent), 1),
      unigram: overlap_ratio(parent_tokens, body_tokens),
      trigram: overlap_ratio(parent_trigrams, body_trigrams),
      copied_sentence: copied_sentence?(parent, body)
    }
  end

  defp overlap_ratio(parent_set, body_set) do
    if MapSet.size(parent_set) == 0 do
      0.0
    else
      parent_set
      |> MapSet.intersection(body_set)
      |> MapSet.size()
      |> Kernel./(MapSet.size(parent_set))
    end
  end

  defp copied_sentence?(parent, body) do
    body_norm = normalize(body)
    parent_norm = normalize(parent)

    sentence_copied?(parent_norm, body_norm) or
      parent
      |> sentences()
      |> Enum.any?(&sentence_copied?(normalize(&1), body_norm))
  end

  defp sentence_copied?(sentence, body_norm) do
    word_count = sentence |> String.split(" ", trim: true) |> length()
    word_count >= 6 and String.contains?(body_norm, sentence)
  end

  defp sentences(text) do
    text
    |> String.split(~r/[.!?]+/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp token_set(text) do
    text
    |> tokens()
    |> Enum.reject(&(String.length(&1) < 4))
    |> MapSet.new()
  end

  defp trigrams(text) do
    text
    |> tokens()
    |> Enum.chunk_every(3, 1, :discard)
    |> MapSet.new()
  end

  defp tokens(text) do
    text
    |> String.downcase()
    |> String.split(~r/[^a-z0-9]+/u, trim: true)
  end

  defp normalize(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/u, " ")
    |> String.trim()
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
