defmodule Pathfinder.LLM.Names do
  @moduledoc """
  Rewrites catalog ids in model prose into skill names.

  Structured fields still carry ids so the planner can validate them.
  A number followed by a unit, such as "10 hours" or "3 years", is left
  alone, because that is a count rather than a skill.
  """

  alias Pathfinder.Catalog

  @units ~w(hour hours h year years week weeks)

  @spec expand(nil) :: nil
  def expand(nil), do: nil

  @spec expand(String.t()) :: String.t()
  def expand(text) when is_binary(text) do
    Regex.replace(~r/(?<!\d)(\d+)(?!\d)(?:\s+([A-Za-z]+))?/, text, &replace/3)
  end

  defp replace(whole, number, unit) do
    id = String.to_integer(number)
    name = Catalog.name(id)
    word = blank(unit)

    cond do
      unit_count?(word) -> whole
      is_binary(name) and is_binary(word) -> name <> " " <> word
      is_binary(name) -> name
      true -> whole
    end
  end

  defp blank(nil), do: nil
  defp blank(""), do: nil
  defp blank(text), do: text

  defp unit_count?(unit) when is_binary(unit), do: String.downcase(unit) in @units
  defp unit_count?(_unit), do: false
end
