defmodule Pathfinder.Book.Score do
  @moduledoc """
  Scores generated book prose against learning criteria.

  The four axes are progressive depth, concrete examples, pedagogical
  completeness, and signal-to-noise. Tests call this without a model.
  """

  @filler [
    "in this section we will explore",
    "in this section we will",
    "let's dive in",
    "lets dive in",
    "it's important to note",
    "it is important to note",
    "without further ado",
    "in conclusion",
    "this section covers",
    "welcome to this lesson",
    "as we will see",
    "nuances appear once the basic skeleton is in place"
  ]

  @closing_tokens MapSet.new(["end", "}", ")", "]"])

  @fabrication [
    "still preserved",
    "preserved in the mill archive",
    "mill archive",
    "preserved in the archive",
    "according to the mill ledger",
    "the ledger still shows"
  ]

  @spec score(map()) :: map()
  def score(sample) when is_map(sample) do
    parent = text(sample, :parent)
    child = article_text(sample)
    level = sample[:level] || sample["level"] || 2

    depth = depth_score(parent, child, sample)
    examples = example_score(child, sample)
    pedagogy = pedagogy_score(child, sample, level)
    hygiene = hygiene(child)
    signal = signal_score(child, hygiene)
    total = round(depth * 0.3 + examples * 0.25 + pedagogy * 0.25 + signal * 0.2)
    clean? = hygiene.fabrication == [] and hygiene.doubled == []

    %{
      depth: depth,
      examples: examples,
      pedagogy: pedagogy,
      signal: signal,
      total: total,
      pass: total >= 70 and depth >= 60 and signal >= 60 and clean?,
      overlap: trigram_overlap(parent, child),
      child_chars: String.length(child),
      parent_chars: String.length(parent),
      fabrication: hygiene.fabrication,
      doubled: hygiene.doubled
    }
  end

  defp depth_score(parent, child, sample) do
    parent_len = max(String.length(parent), 1)
    child_len = String.length(child)
    ratio = child_len / parent_len
    overlap = trigram_overlap(parent, child)
    new_terms = new_term_count(parent, child, sample)

    ratio_pts = cond_score(ratio >= 1.6, ratio >= 1.25, 40, 25, 8)
    overlap_pts = cond_score(overlap <= 0.28, overlap <= 0.45, 35, 20, 5)
    term_pts = cond_score(new_terms >= 6, new_terms >= 3, 25, 15, 5)
    min(100, ratio_pts + overlap_pts + term_pts)
  end

  defp example_score(child, sample) do
    example = text(sample, :example)
    blob = String.downcase(child <> " " <> example)
    has_example = example != "" or String.contains?(blob, "example")
    concrete = Regex.match?(~r/\d|`|=>|->|\{|\}|bar |bpm|act|query|file/, blob)
    intuition = Regex.match?(~r/because|so that|mental model|means|rather than/, blob)
    definition = Regex.match?(~r/\bis\b|\bare\b|means/, blob)

    points = 0
    points = if has_example, do: points + 35, else: points
    points = if concrete, do: points + 30, else: points
    points = if intuition, do: points + 20, else: points
    points = if definition, do: points + 15, else: points
    points
  end

  defp pedagogy_score(child, sample, level) do
    blob = String.downcase(child)
    pitfalls = list(sample, :pitfalls)
    check = text(sample, :check_question)
    practice = text(sample, :practice)
    refs = list(sample, :references) ++ list(sample, :wikipedia)

    flags = %{
      pitfall: pitfalls != [] or Regex.match?(~r/pitfall|mistake|misconception|avoid/, blob),
      check: check != "" or String.contains?(blob, "?"),
      practice: level < 3 or practice != "" or String.contains?(blob, "practice"),
      refs: refs != [] or Regex.match?(~r/wikipedia|reference|standard|source/, blob),
      continuity: Regex.match?(~r/level 2|parent|previous|next|form|because/, blob)
    }

    score_flags(flags, pitfall: 25, check: 25, practice: 20, refs: 15, continuity: 15)
  end

  defp score_flags(flags, weights) do
    Enum.reduce(weights, 0, fn {key, weight}, acc ->
      if Map.get(flags, key), do: acc + weight, else: acc
    end)
  end

  defp signal_score(child, hygiene) do
    blob = String.downcase(child)
    hits = Enum.count(@filler, &String.contains?(blob, &1))
    sentences = child |> String.split(~r/[.!?]/, trim: true) |> Enum.map(&String.trim/1)
    unique = sentences |> Enum.map(&String.downcase/1) |> Enum.uniq() |> length()
    repeat_penalty = max(length(sentences) - unique, 0)

    base =
      cond do
        hits >= 2 -> 35
        hits == 1 -> 60
        repeat_penalty >= 2 -> 55
        String.length(child) < 200 -> 50
        true -> 92
      end

    base
    |> penalty(hygiene.fabrication != [], 30)
    |> penalty(hygiene.doubled != [], 20)
  end

  defp penalty(score, true, amount), do: max(score - amount, 0)
  defp penalty(score, false, _amount), do: score

  defp hygiene(child) do
    blob = String.downcase(child)

    %{
      fabrication: Enum.filter(@fabrication, &String.contains?(blob, &1)),
      doubled: doubled_words(child)
    }
  end

  defp doubled_words(text) do
    prose = strip_code(text)
    ignore_closing? = unfenced_code_snippet?(prose)

    ~r/\b([[:alpha:]][[:alnum:]'-]*)\s+\1\b/iu
    |> Regex.scan(prose)
    |> Enum.map(fn [_full, word] -> String.downcase(word) end)
    |> Enum.reject(fn word ->
      ignore_closing? and MapSet.member?(@closing_tokens, word)
    end)
    |> Enum.uniq()
  end

  defp strip_code(text) do
    text
    |> String.replace(~r/```[\s\S]*?```/u, " ")
    |> String.replace(~r/`[^`]*`/u, " ")
  end

  defp unfenced_code_snippet?(text) do
    Regex.match?(
      ~r/\b(?:fn|do|defmodule|defp?|receive|spawn)\b|->|=>|[A-Za-z_][\w]*\s*\(/u,
      text
    )
  end

  defp article_text(sample) do
    [
      text(sample, :body),
      text(sample, :example),
      Enum.join(list(sample, :pitfalls), " "),
      text(sample, :check_question),
      text(sample, :practice)
    ]
    |> Enum.join(" ")
    |> String.trim()
  end

  defp trigram_overlap("", _child), do: 0.0

  defp trigram_overlap(parent, child) do
    left = trigrams(parent)
    right = trigrams(child)

    if MapSet.size(left) == 0 do
      0.0
    else
      MapSet.intersection(left, right) |> MapSet.size() |> Kernel./(MapSet.size(left))
    end
  end

  defp trigrams(text) do
    tokens =
      text
      |> String.downcase()
      |> String.split(~r/[^a-z0-9]+/u, trim: true)

    tokens
    |> Enum.chunk_every(3, 1, :discard)
    |> MapSet.new()
  end

  defp new_term_count(parent, child, sample) do
    parent_set = words(parent)
    child_words = words(child)
    listed = sample |> list(:terms) |> Enum.flat_map(&words/1) |> MapSet.new()

    child_words
    |> MapSet.union(listed)
    |> MapSet.difference(parent_set)
    |> MapSet.size()
  end

  defp words(text) do
    text
    |> String.downcase()
    |> String.split(~r/[^a-z0-9]+/u, trim: true)
    |> Enum.reject(&(String.length(&1) < 5))
    |> MapSet.new()
  end

  defp cond_score(true, _mid, high, _mid_pts, _low), do: high
  defp cond_score(false, true, _high, mid_pts, _low), do: mid_pts
  defp cond_score(false, false, _high, _mid_pts, low), do: low

  defp text(sample, key) do
    value = Map.get(sample, key) || Map.get(sample, Atom.to_string(key)) || ""
    if is_binary(value), do: String.trim(value), else: ""
  end

  defp list(sample, key) do
    value = Map.get(sample, key) || Map.get(sample, Atom.to_string(key)) || []
    if is_list(value), do: Enum.filter(value, &is_binary/1), else: []
  end
end
