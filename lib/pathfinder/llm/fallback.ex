defmodule Pathfinder.LLM.Fallback do
  @moduledoc """
  Deterministic stand-in for the model.

  Goals are matched to catalog names and a few role phrases. Explanations
  are template sentences based on the prerequisite graph. Suggestions do
  not change the order. The result is still validated like a model reply.
  """

  @behaviour Pathfinder.LLM

  alias Pathfinder.Book.Fallback, as: BookFallback
  alias Pathfinder.Catalog
  alias Pathfinder.Graph
  alias Pathfinder.Topics

  @recipes [
    %{keys: ["react native"], ids: [21, 22, 7, 9, 41]},
    %{keys: ["full stack", "fullstack", "full-stack"], ids: [21, 22, 7, 9, 33, 49, 92, 14]},
    %{keys: ["front end", "front-end", "frontend"], ids: [21, 22, 7, 9]},
    %{keys: ["back end", "back-end", "backend"], ids: [33, 49, 92, 14, 377]},
    %{keys: ["machine learning"], ids: [75, 167, 173, 385]},
    %{keys: ["data engineer"], ids: [75, 92, 14, 179]},
    %{keys: ["data analyst", "data analytics"], ids: [92, 315, 454]},
    %{keys: ["next.js", "nextjs"], ids: [21, 22, 7, 9, 33, 113]},
    %{keys: ["react"], ids: [21, 22, 7, 9]},
    %{keys: ["vue"], ids: [21, 22, 7, 10]},
    %{keys: ["angular"], ids: [21, 22, 7, 26, 181]},
    %{keys: ["node"], ids: [7, 33, 49]},
    %{keys: ["django"], ids: [75, 92, 57]},
    %{keys: ["fastapi"], ids: [75, 430]},
    %{keys: ["flask"], ids: [75, 58]},
    %{keys: ["laravel"], ids: [1, 92, 4]},
    %{keys: ["spring"], ids: [56, 92, 80]},
    %{keys: ["kubernetes", "k8s"], ids: [204, 13, 88]},
    %{keys: ["devops"], ids: [204, 233, 13, 88, 1183]},
    %{keys: ["aws"], ids: [204, 17, 96]},
    %{keys: ["android"], ids: [124, 110]},
    %{keys: ["flutter"], ids: [186, 42]},
    %{keys: ["python"], ids: [75]},
    %{keys: ["qa", "test automation"], ids: [386, 414, 521]}
  ]

  @impl true
  def configured?(_opts), do: true

  @impl true
  def complete(%{purpose: :resolve_goal} = request, _opts) do
    {ids, note} = resolve(request[:goal] || request.prompt)
    {:ok, %{"skill_ids" => ids, "note" => note}}
  end

  def complete(%{purpose: :explain_steps} = request, _opts) do
    ids = request[:skill_ids] || []
    steps = Enum.map(ids, fn id -> %{"skill_id" => id, "why" => why(id, ids)} end)
    {:ok, %{"steps" => steps}}
  end

  def complete(%{purpose: :deepen} = request, _opts) do
    name = request[:node_name] || "this step"
    {:ok, %{"detail" => deepen_detail(name), "children" => deepen_children(name)}}
  end

  def complete(%{purpose: :book_outline} = request, _opts) do
    goal = request[:goal] || request.prompt
    {:ok, %{"chapters" => BookFallback.outline(goal)}}
  end

  def complete(%{purpose: :book_expand} = request, _opts) do
    level = request[:level] || 2
    node = request[:node] || %{}
    {:ok, BookFallback.expand(node, level)}
  end

  def complete(%{purpose: :suggest} = request, _opts) do
    ids = request[:skill_ids] || []

    {:ok,
     %{
       "skip" => skip_ids(ids),
       "order" => proposed_order(ids),
       "note" => suggest_note(ids)
     }}
  end

  def complete(_request, _opts), do: {:error, :unsupported_purpose}

  defp deepen_detail(name) do
    "Couldn't go deeper with a model, so this is a template for #{name}: terms, one example, and a pitfall. It is not an LLM answer."
  end

  defp deepen_children(name) do
    [
      %{"name" => "Terms", "summary" => "Name the words people use for #{name}."},
      %{
        "name" => "Example",
        "summary" => "Walk one small example of #{name} from start to finish."
      },
      %{"name" => "Pitfalls", "summary" => "Notice the usual mistake when learning #{name}."}
    ]
  end

  defp skip_ids([]), do: []
  defp skip_ids([first | _rest]), do: [first]

  defp suggest_note(ids) do
    base =
      "Proposed a skip and an order. The planner accepts them only when prerequisite edges still hold."

    case first_topic(ids) do
      nil -> base
      name -> base <> " The first subtopic is #{name}."
    end
  end

  defp first_topic([id | _rest]) do
    case Topics.tree(id) do
      [%{name: name} | _] -> name
      _other -> nil
    end
  end

  defp first_topic(_ids), do: nil

  defp proposed_order(ids) when length(ids) < 2, do: ids

  defp proposed_order([first | rest]) do
    {lead, [last]} = Enum.split(rest, length(rest) - 1)
    [last, first | lead]
  end

  defp resolve(goal) do
    text = String.downcase(goal || "")

    recipe_ids =
      @recipes
      |> Enum.filter(fn recipe -> Enum.any?(recipe.keys, &contains?(text, &1)) end)
      |> Enum.flat_map(& &1.ids)

    ids = Enum.uniq(recipe_ids ++ named_skills(text))

    case ids do
      [] ->
        {[233], "No catalog skill matched the goal, so the plan starts with Git."}

      found ->
        {found, "Matched the goal to catalog skills without a model."}
    end
  end

  defp named_skills(text) do
    Catalog.skills()
    |> Enum.sort_by(fn skill -> -String.length(skill.name) end)
    |> Enum.reduce({text, []}, fn skill, {remaining, ids} ->
      key = String.downcase(skill.name)

      if contains?(remaining, key) do
        {String.replace(remaining, key, " ", global: false), ids ++ [skill.id]}
      else
        {remaining, ids}
      end
    end)
    |> elem(1)
  end

  defp contains?(text, key) do
    Regex.match?(~r/(^|[^a-z0-9+])#{Regex.escape(key)}([^a-z0-9+]|$)/, text)
  end

  defp why(id, ids) do
    name = Catalog.fetch!(id).name
    graph = Graph.default()

    later =
      ids
      |> Enum.filter(fn other -> id in Graph.requires(graph, other) end)
      |> Enum.map(&Catalog.fetch!(&1).name)

    case later do
      [] ->
        "#{name} is on the path because the goal still needs it at a working level."

      names ->
        "#{name} comes first because #{Enum.join(names, ", ")} depends on it."
    end
  end
end
