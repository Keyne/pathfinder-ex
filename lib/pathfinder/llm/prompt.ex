defmodule Pathfinder.LLM.Prompt do
  @moduledoc """
  Prompts for the three agent jobs.

  The catalog is listed with ids so the model can only be asked for
  skills that exist. Prerequisites are left to the planner.
  """

  alias Pathfinder.Catalog

  @spec resolve_goal(String.t()) :: String.t()
  def resolve_goal(goal) do
    """
    Map the learning goal to skill ids from the catalog.
    Reply with JSON: {"skill_ids": [1, 2], "note": "short reason"}
    Use only catalog ids. Pick the skills the goal needs.
    Do not add prerequisites. The planner adds those.

    Catalog:
    #{catalog()}

    Goal: #{goal}
    """
  end

  @spec explain([map()]) :: String.t()
  def explain(steps) do
    lines = Enum.map_join(steps, "\n", fn step -> "#{step.skill_id} #{step.name}" end)

    """
    Explain why each step on this learning path matters, in one sentence.
    Reply with JSON: {"steps": [{"skill_id": 1, "why": "one sentence"}]}
    Use only the ids listed here.

    Steps:
    #{lines}
    """
  end

  @spec suggest([map()]) :: String.t()
  def suggest(steps) do
    lines = Enum.map_join(steps, "\n", fn step -> "#{step.skill_id} #{step.name}" end)

    """
    Suggest skips or a new order for this learning path.
    Reply with JSON: {"skip": [], "order": [], "note": "short reason"}
    skip lists skill ids that could be skipped.
    order, when not empty, lists every step id in the suggested order.
    Use only the ids listed here. Return empty arrays if you would not change the plan.

    Steps:
    #{lines}
    """
  end

  defp catalog do
    Catalog.skills()
    |> Enum.sort_by(& &1.name)
    |> Enum.map_join("\n", fn skill -> "#{skill.id} #{skill.name}" end)
  end
end
