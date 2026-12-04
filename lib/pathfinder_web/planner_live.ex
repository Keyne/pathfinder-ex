defmodule PathfinderWeb.PlannerLive do
  @moduledoc """
  One page for the profile, the gap, the path, and progress.

  The agent buttons call `Pathfinder.LLM.Router`. The badge on the page
  names Grok, Ollama, or the deterministic fallback.
  """

  use PathfinderWeb, :live_view

  alias Pathfinder.Graph
  alias Pathfinder.Learners
  alias Pathfinder.Learners.Learner
  alias Pathfinder.LLM.Prompt
  alias Pathfinder.LLM.Router
  alias Pathfinder.Path
  alias Pathfinder.Progress
  alias Pathfinder.Suggestions

  @impl true
  def mount(_params, _session, socket) do
    learner = Learners.current!()

    socket =
      socket
      |> assign(:page_title, "Learning path")
      |> assign(:suggestion, nil)
      |> assign(:suggestion_provider, nil)
      |> assign(:review, nil)
      |> assign(:order_result, nil)
      |> assign(:skip_results, %{})
      |> assign(:force_fail, force_fail_env?())
      |> assign_state(learner)

    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="space-y-6">
        <div>
          <h1 class="text-3xl font-semibold">Learning path</h1>
          <nav aria-label="Planner sections" class="mt-3 flex flex-wrap gap-2 text-sm">
            <a class="link" href="#skill-profile">1 Profile</a>
            <a class="link" href="#gap-analysis">2 Gap</a>
            <a class="link" href="#learning-path">3 Path</a>
            <a class="link" href="#progress">4 Progress</a>
            <a class="link" href="#agent">5 Agent</a>
          </nav>
        </div>

        <PathfinderWeb.PlannerComponents.profile
          learner={@learner}
          goal_form={@goal_form}
          skill_form={@skill_form}
          skill_options={@skill_options}
          level_options={@level_options}
        />

        <PathfinderWeb.PlannerComponents.gap
          gap_skills={@gap_skills}
          target_form={@target_form}
          skill_options={@skill_options}
          note={@learner.goal_note}
        />

        <PathfinderWeb.PlannerComponents.path
          path={@path}
          progress={@progress}
          explanations={@explanations}
        />

        <PathfinderWeb.PlannerComponents.progress
          progress={@progress}
          path={@path}
          diff={@learner.last_diff}
        />

        <PathfinderWeb.PlannerComponents.agent
          force_fail={@force_fail}
          goal_provider={@learner.goal_provider}
          explanation_provider={@learner.explanation_provider}
          suggestion={@suggestion}
          suggestion_provider={@suggestion_provider}
          review={@review}
          order_result={@order_result}
          skip_results={@skip_results}
        />
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def handle_event("save_goal", %{"learner" => params}, socket) do
    case Learners.update_learner(socket.assigns.learner, params) do
      {:ok, learner} ->
        {:noreply, assign_state(socket, learner)}

      {:error, changeset} ->
        {:noreply, assign(socket, :goal_form, to_form(changeset, as: :learner))}
    end
  end

  def handle_event("add_skill", %{"skill" => params}, socket) do
    with {:ok, skill_id} <- int(params["skill_id"]),
         {:ok, level} <- int(params["level"]),
         {:ok, years} <- int(params["years"]),
         {:ok, learner} <- Learners.upsert_skill(socket.assigns.learner, skill_id, level, years) do
      {:noreply, sync_plan(socket, learner)}
    else
      _error ->
        {:noreply, put_flash(socket, :error, "Choose a catalog skill, a level, and years.")}
    end
  end

  def handle_event("remove_skill", %{"id" => id}, socket) do
    {:ok, skill_id} = int(id)
    {:ok, learner} = Learners.delete_skill(socket.assigns.learner, skill_id)
    {:noreply, sync_plan(socket, learner)}
  end

  def handle_event("resolve_goal", _params, socket) do
    goal = socket.assigns.learner.goal_text || ""

    if String.trim(goal) == "" do
      {:noreply, put_flash(socket, :error, "Write a goal first.")}
    else
      resolve_goal(socket, goal)
    end
  end

  def handle_event("add_target", %{"target" => params}, socket) do
    with {:ok, skill_id} <- int(params["skill_id"]),
         {:ok, learner} <- Learners.put_target(socket.assigns.learner, skill_id) do
      {:noreply, sync_plan(socket, learner)}
    else
      _error ->
        {:noreply, put_flash(socket, :error, "Choose a catalog skill to add to the goal.")}
    end
  end

  def handle_event("remove_target", %{"id" => id}, socket) do
    {:ok, skill_id} = int(id)
    {:ok, learner} = Learners.drop_target(socket.assigns.learner, skill_id)
    {:noreply, sync_plan(socket, learner)}
  end

  def handle_event("exclude_gap", %{"id" => id}, socket) do
    {:ok, skill_id} = int(id)

    case Learners.exclude_skill(socket.assigns.learner, skill_id) do
      {:ok, learner} ->
        {:noreply, sync_plan(socket, learner)}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "That skill is not in the catalog.")}
    end
  end

  def handle_event("include_gap", %{"id" => id}, socket) do
    {:ok, skill_id} = int(id)

    case Learners.include_skill(socket.assigns.learner, skill_id) do
      {:ok, learner} ->
        {:noreply, sync_plan(socket, learner)}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "That skill is not in the catalog.")}
    end
  end

  def handle_event("mark_done", %{"id" => id}, socket) do
    {:ok, skill_id} = int(id)
    {:ok, learner} = Learners.mark_done(socket.assigns.learner, skill_id)
    {:noreply, assign_state(socket, learner)}
  end

  def handle_event("unmark", %{"id" => id}, socket) do
    {:ok, skill_id} = int(id)
    {:ok, learner} = Learners.unmark(socket.assigns.learner, skill_id)
    {:noreply, assign_state(socket, learner)}
  end

  def handle_event("explain_path", _params, socket) do
    steps = socket.assigns.path.steps
    ids = Enum.map(steps, & &1.skill_id)
    request = %{purpose: :explain_steps, prompt: Prompt.explain(steps), skill_ids: ids}

    case Router.complete(request, router_opts(socket)) do
      {:ok, %{provider: provider, data: %{reasons: reasons}}} ->
        {:ok, learner} = Learners.replace_explanations(socket.assigns.learner, reasons, provider)
        {:noreply, assign_state(socket, learner)}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "The agent could not explain this path.")}
    end
  end

  def handle_event("suggest_path", _params, socket) do
    steps = socket.assigns.path.steps
    ids = Enum.map(steps, & &1.skill_id)
    request = %{purpose: :suggest, prompt: Prompt.suggest(steps), skill_ids: ids}

    case Router.complete(request, router_opts(socket)) do
      {:ok, %{provider: provider, data: data}} ->
        socket =
          socket
          |> assign(:suggestion, data)
          |> assign(:suggestion_provider, provider)
          |> assign(:order_result, nil)
          |> assign(:skip_results, %{})
          |> refresh_review()

        {:noreply, socket}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "The agent could not review this path.")}
    end
  end

  def handle_event("toggle_outage", _params, socket) do
    {:noreply, assign(socket, :force_fail, not socket.assigns.force_fail)}
  end

  def handle_event("accept_skip", %{"id" => id}, socket) do
    {:ok, skill_id} = int(id)
    profile = Learners.to_profile(socket.assigns.learner)
    path_ids = Enum.map(socket.assigns.path.steps, & &1.skill_id)

    case Suggestions.apply_skip(profile, path_ids, skill_id) do
      {:ok, updated} ->
        skill = updated.skills[skill_id]

        {:ok, learner} =
          Learners.upsert_skill(socket.assigns.learner, skill_id, skill.level, skill.years)

        socket = drop_skip(socket, skill_id)
        {:noreply, sync_plan(socket, learner)}

      {:error, reason} ->
        results = Map.put(socket.assigns.skip_results, skill_id, reason)
        {:noreply, assign(socket, :skip_results, results)}
    end
  end

  def handle_event("dismiss_skip", %{"id" => id}, socket) do
    {:ok, skill_id} = int(id)
    {:noreply, socket |> drop_skip(skill_id) |> refresh_review()}
  end

  def handle_event("accept_order", _params, socket) do
    case socket.assigns.review.order do
      %{status: status, order: order} when status in [:ok, :unchanged] ->
        {:ok, learner} = Learners.save_order(socket.assigns.learner, order)
        {:noreply, sync_plan(socket, learner)}

      %{reason: reason} ->
        {:noreply, assign(socket, :order_result, "Rejected: " <> reason)}
    end
  end

  defp resolve_goal(socket, goal) do
    request = %{purpose: :resolve_goal, prompt: Prompt.resolve_goal(goal), goal: goal}

    case Router.complete(request, router_opts(socket)) do
      {:ok, %{provider: provider, data: %{skill_ids: ids, note: note}}} ->
        save_resolution(socket, ids, provider, note)

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "The agent could not read that goal.")}
    end
  end

  defp save_resolution(socket, ids, provider, note) do
    with {:ok, learner} <- Learners.replace_targets(socket.assigns.learner, ids),
         {:ok, learner} <- Learners.set_goal_provider(learner, provider, note) do
      {:noreply, sync_plan(socket, learner)}
    else
      _error ->
        {:noreply, put_flash(socket, :error, "Could not save the skills for that goal.")}
    end
  end

  defp assign_state(socket, learner) do
    {learner, path} = displayed_path(learner)
    progress = Progress.from_path(path, Learners.done_ids(learner))

    socket
    |> assign(:learner, learner)
    |> assign(:path, path)
    |> assign(:progress, progress)
    |> assign(:explanations, Learners.explanations_map(learner))
    |> assign(:gap_skills, gap_skills(path))
    |> assign(:goal_form, learner |> Learner.changeset(%{}) |> to_form(as: :learner))
    |> assign(:skill_form, skill_form())
    |> assign(:target_form, target_form())
    |> assign(:skill_options, skill_options())
    |> assign(:level_options, level_options())
    |> refresh_review()
  end

  defp sync_plan(socket, learner) do
    {learner, path} = displayed_path(learner)
    ids = Enum.map(path.steps, & &1.skill_id)
    previous = learner.path_snapshot || []

    learner =
      if ids == previous do
        learner
      else
        {:ok, saved} = Learners.save_plan(learner, ids, Progress.diff(previous, ids))
        saved
      end

    assign_state(socket, learner)
  end

  defp displayed_path(learner) do
    profile = Learners.to_profile(learner)
    graph = Graph.default()
    topo = Path.build(profile, graph)
    topo_ids = Enum.map(topo.steps, & &1.skill_id)

    case Suggestions.review_order(graph, topo_ids, learner.accepted_order || []) do
      {:ok, custom} when is_list(custom) ->
        {learner, Path.build(profile, graph, order: custom)}

      _other ->
        {forget_order(learner), topo}
    end
  end

  defp forget_order(%{accepted_order: order} = learner) when is_list(order) and order != [] do
    {:ok, learner} = Learners.clear_order(learner)
    learner
  end

  defp forget_order(learner), do: learner

  defp refresh_review(socket) do
    case socket.assigns[:suggestion] do
      nil ->
        socket

      suggestion ->
        ids = Enum.map(socket.assigns.path.steps, & &1.skill_id)
        {suggestion, note} = align_order(suggestion, ids)

        review =
          Suggestions.review(
            Learners.to_profile(socket.assigns.learner),
            Graph.default(),
            ids,
            suggestion
          )

        socket
        |> assign(:suggestion, suggestion)
        |> assign(:review, review)
        |> maybe_order_note(note)
    end
  end

  defp align_order(%{order: order} = suggestion, ids) when is_list(order) and order != [] do
    if MapSet.new(order) == MapSet.new(ids) do
      {suggestion, nil}
    else
      {%{suggestion | order: []}, "The path changed, so the proposed order was dropped."}
    end
  end

  defp align_order(suggestion, _ids), do: {suggestion, nil}

  defp maybe_order_note(socket, nil), do: socket
  defp maybe_order_note(socket, note), do: assign(socket, :order_result, note)

  defp drop_skip(socket, skill_id) do
    case socket.assigns.suggestion do
      nil ->
        socket

      suggestion ->
        assign(socket, :suggestion, %{
          suggestion
          | skip: Enum.reject(suggestion.skip, &(&1 == skill_id))
        })
    end
  end

  defp router_opts(socket) do
    if socket.assigns.force_fail, do: [providers: []], else: []
  end

  defp force_fail_env? do
    System.get_env("LLM_FORCE_FAIL") in ["1", "true", "TRUE", "yes", "on"]
  end

  defp gap_skills(path) do
    Enum.map(path.steps, fn step -> %{id: step.skill_id, name: step.name, hours: step.hours} end)
  end

  defp skill_form do
    to_form(%{"skill_id" => "", "level" => "1", "years" => "0"}, as: :skill)
  end

  defp target_form do
    to_form(%{"skill_id" => ""}, as: :target)
  end

  defp skill_options do
    Pathfinder.Catalog.skills()
    |> Enum.sort_by(& &1.name)
    |> Enum.map(fn skill -> {skill.name, skill.id} end)
  end

  defp level_options do
    [
      {"Beginner", "1"},
      {"Working", "2"},
      {"Proficient", "3"},
      {"Expert", "4"}
    ]
  end

  defp int(value) when is_integer(value), do: {:ok, value}

  defp int(value) when is_binary(value) do
    case Integer.parse(String.trim(value)) do
      {number, ""} -> {:ok, number}
      _ -> :error
    end
  end

  defp int(_value), do: :error
end
