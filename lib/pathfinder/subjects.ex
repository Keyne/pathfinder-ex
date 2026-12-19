defmodule Pathfinder.Subjects do
  @moduledoc """
  Open subject suggestions for the target autocomplete.

  Catalog skills stay in the planner. These names cover other areas of
  knowledge so the target field is not limited to the engineering list.
  """

  @subjects [
    "World history",
    "Art history",
    "Philosophy",
    "Ethics",
    "Music theory",
    "Jazz piano",
    "Classical guitar",
    "Music composition",
    "Creative writing",
    "Poetry",
    "Spanish",
    "French",
    "Japanese",
    "Latin",
    "Calculus",
    "Linear algebra",
    "Statistics",
    "Biology",
    "Chemistry",
    "Physics",
    "Astronomy",
    "Psychology",
    "Economics",
    "Personal finance",
    "Photography",
    "Drawing",
    "Painting",
    "Graphic design",
    "Film studies",
    "Cooking",
    "Baking",
    "Nutrition",
    "Public speaking",
    "Academic writing",
    "Research methods",
    "Gardening",
    "Architecture",
    "Urban planning",
    "Law",
    "Political science",
    "Sociology",
    "Anthropology",
    "Linguistics",
    "Education",
    "Nursing fundamentals",
    "First aid",
    "Yoga",
    "Chess",
    "Woodworking"
  ]

  @spec all() :: [String.t()]
  def all, do: @subjects

  @spec search(String.t(), pos_integer()) :: [String.t()]
  def search(query, limit \\ 8) when is_binary(query) and is_integer(limit) and limit > 0 do
    needle = query |> String.trim() |> String.downcase()

    @subjects
    |> Enum.filter(fn name ->
      needle == "" or String.contains?(String.downcase(name), needle)
    end)
    |> Enum.take(limit)
  end
end
