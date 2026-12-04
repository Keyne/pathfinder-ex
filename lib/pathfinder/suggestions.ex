defmodule Pathfinder.Suggestions do
  @moduledoc """
  Checks agent skips and reorders against the prerequisite DAG.

  A skip is accepted when the skill is on the path and not already known.
  Applying it marks the skill at a working level so the closure is
  recomputed. A reorder must list the same steps, and every prerequisite
  that is still on the path has to stay earlier. The rejection names that
  edge.
  """

  alias Pathfinder.Catalog
  alias Pathfinder.Graph
  alias Pathfinder.Levels
  alias Pathfinder.Profile

  @type skip :: %{
          skill_id: integer(),
          name: String.t(),
          status: :ok | :reject,
          reason: String.t()
        }

  @type order_review :: %{
          status: :none | :ok | :unchanged | :reject,
          order: [integer()],
          reason: String.t()
        }

  @spec review(Profile.t(), Graph.t(), [integer()], map()) :: %{
          skips: [skip()],
          order: order_review()
        }
  def review(%Profile{} = profile, %Graph{} = graph, path_ids, suggestion)
      when is_map(suggestion) do
    skips = suggestion[:skip] || suggestion["skip"] || []
    order = suggestion[:order] || suggestion["order"] || []

    %{
      skips: Enum.map(skips, &review_skip(profile, path_ids, &1)),
      order: order_review(graph, path_ids, order)
    }
  end

  @spec review_skip(Profile.t(), [integer()], integer()) :: skip()
  def review_skip(%Profile{} = profile, path_ids, skill_id) do
    name = skill_name(skill_id)

    cond do
      not Catalog.known?(skill_id) ->
        rejected(skill_id, name, "#{name} is not in the catalog.")

      skill_id not in path_ids ->
        rejected(skill_id, name, "#{name} is not on this path.")

      Profile.level(profile, skill_id) >= Levels.met_level() ->
        rejected(skill_id, name, "#{name} is already at a working level.")

      true ->
        %{
          skill_id: skill_id,
          name: name,
          status: :ok,
          reason: "Mark #{name} as known and recompute the gap."
        }
    end
  end

  @spec apply_skip(Profile.t(), [integer()], integer()) ::
          {:ok, Profile.t()} | {:error, String.t()}
  def apply_skip(%Profile{} = profile, path_ids, skill_id) do
    case review_skip(profile, path_ids, skill_id) do
      %{status: :ok} ->
        Profile.put_skill(profile, skill_id, Levels.met_level(), Profile.years(profile, skill_id))

      %{reason: reason} ->
        {:error, reason}
    end
  end

  @spec review_order(Graph.t(), [integer()], [integer()]) ::
          {:ok, :none | [integer()]} | {:error, String.t()}
  def review_order(%Graph{} = _graph, _path_ids, []), do: {:ok, :none}

  def review_order(%Graph{} = graph, path_ids, order) when is_list(order) do
    cond do
      length(Enum.uniq(order)) != length(order) ->
        {:error, "The order lists a skill more than once."}

      MapSet.new(order) != MapSet.new(path_ids) ->
        {:error, set_reason(path_ids, order)}

      true ->
        case first_violation(graph, order) do
          nil -> {:ok, order}
          reason -> {:error, reason}
        end
    end
  end

  def review_order(%Graph{} = _graph, _path_ids, _order),
    do: {:error, "The order is not a list of skills."}

  @spec order_review(Graph.t(), [integer()], [integer()]) :: order_review()
  def order_review(%Graph{} = graph, path_ids, order) do
    case review_order(graph, path_ids, order) do
      {:ok, :none} ->
        %{status: :none, order: [], reason: "No reorder was proposed."}

      {:ok, custom} ->
        status = if custom == path_ids, do: :unchanged, else: :ok
        %{status: status, order: custom, reason: accepted_reason(status)}

      {:error, reason} ->
        %{status: :reject, order: List.wrap(order), reason: reason}
    end
  end

  defp rejected(skill_id, name, reason) do
    %{skill_id: skill_id, name: name, status: :reject, reason: reason}
  end

  defp accepted_reason(:unchanged), do: "That order matches the current path."

  defp accepted_reason(:ok),
    do: "Every prerequisite on the path stays before the skill that needs it."

  defp set_reason(path_ids, order) do
    missing = names(path_ids -- order)
    extra = names(order -- path_ids)
    "The order must list every current step. Missing: #{missing}. Extra: #{extra}."
  end

  defp first_violation(graph, order) do
    index = Map.new(Enum.with_index(order))

    Enum.find_value(order, fn skill_id ->
      violation_for(graph, index, skill_id)
    end)
  end

  defp violation_for(graph, index, skill_id) do
    Enum.find_value(Graph.requires(graph, skill_id), fn prereq_id ->
      edge_violation(index, skill_id, prereq_id)
    end)
  end

  defp edge_violation(index, skill_id, prereq_id) do
    prereq_at = Map.get(index, prereq_id)

    if is_integer(prereq_at) and prereq_at > index[skill_id] do
      skill = skill_name(skill_id)
      prereq = skill_name(prereq_id)
      "#{skill} cannot come before #{prereq}. #{skill} requires #{prereq}."
    end
  end

  defp names([]), do: "none"

  defp names(ids) do
    Enum.map_join(ids, ", ", &skill_name/1)
  end

  defp skill_name(skill_id) do
    Catalog.name(skill_id) || "Skill #{skill_id}"
  end
end
