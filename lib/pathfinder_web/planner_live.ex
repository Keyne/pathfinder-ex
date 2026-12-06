defmodule PathfinderWeb.PlannerLive do
  @moduledoc """
  One page for the profile, the gap, the path, and progress.

  The agent buttons call `Pathfinder.LLM.Router`. The badge on the page
  names Grok, Ollama, or the deterministic fallback.
  """

  use PathfinderWeb, :live_view

  alias Pathfinder.Catalog
  alias Pathfinder.Learners
  alias Pathfinder.Learners.Learner
  alias Pathfinder.LLM.Prompt
  alias Pathfinder.LLM.Reason
  alias Pathfinder.LLM.Router
  alias Pathfinder.Planning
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
      |> assign(:agent_busy, false)
      |> assign(:agent_status, nil)
      |> assign(:fallback_reason, nil)
      |> assign(:answered_by, nil)
      |> assign(:demo_note, nil)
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
          agent_busy={@agent_busy}
          demo_note={@demo_note}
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
          agent_busy={@agent_busy}
          agent_status={@agent_status}
          fallback_reason={@fallback_reason}
          answered_by={@answered_by}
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

  def handle_event("load_demo", _params, socket) do
    if busy?(socket) do
      {:noreply, socket}
    else
      learner = Learners.load_demo!() |> Planning.sync()

      socket =
        socket
        |> assign(:suggestion, nil)
        |> assign(:suggestion_provider, nil)
        |> assign(:review, nil)
        |> assign(:order_result, nil)
        |> assign(:skip_results, %{})
        |> assign(:fallback_reason, nil)
        |> assign(:answered_by, nil)
        |> assign(
          :demo_note,
          "Loaded Ada's React path. JavaScript is already at a working level."
        )
        |> assign_state(learner)

      {:noreply, socket}
    end
  end

  def handle_event("resolve_goal", _params, socket) do
    goal = socket.assigns.learner.goal_text || ""

    cond do
      busy?(socket) ->
        {:noreply, socket}

      String.trim(goal) == "" ->
        {:noreply, put_flash(socket, :error, "Write a goal first.")}

      true ->
        request = %{purpose: :resolve_goal, prompt: Prompt.resolve_goal(goal), goal: goal}
        {:noreply, start_agent(socket, :resolve, request)}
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

  def handle_event("mark_topic", %{"skill" => skill, "topic" => topic}, socket) do
    {:ok, skill_id} = int(skill)

    case Learners.mark_topic(socket.assigns.learner, skill_id, topic) do
      {:ok, learner} ->
        {:noreply, assign_state(socket, learner)}

      {:error, :unknown_topic} ->
        {:noreply, put_flash(socket, :error, "That subtopic is not on this skill.")}
    end
  end

  def handle_event("unmark_topic", %{"skill" => skill, "topic" => topic}, socket) do
    {:ok, skill_id} = int(skill)

    case Learners.unmark_topic(socket.assigns.learner, skill_id, topic) do
      {:ok, learner} ->
        {:noreply, assign_state(socket, learner)}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "That subtopic could not be reopened.")}
    end
  end

  def handle_event("explain_path", _params, socket) do
    if busy?(socket) or socket.assigns.path.steps == [] do
      {:noreply, empty_or_busy(socket, "Add a path before asking for an explanation.")}
    else
      steps = socket.assigns.path.steps
      ids = Enum.map(steps, & &1.skill_id)
      request = %{purpose: :explain_steps, prompt: Prompt.explain(steps), skill_ids: ids}
      {:noreply, start_agent(socket, :explain, request)}
    end
  end

  def handle_event("suggest_path", _params, socket) do
    if busy?(socket) or socket.assigns.path.steps == [] do
      {:noreply, empty_or_busy(socket, "Add a path before asking for suggestions.")}
    else
      {:noreply, start_agent(socket, :suggest, suggest_request(socket))}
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

  @impl true
  def handle_async(:agent, {:ok, {kind, result}}, socket) do
    socket = clear_busy(socket)
    {:noreply, apply_agent(socket, kind, result)}
  end

  def handle_async(:agent, {:exit, _reason}, socket) do
    socket =
      socket
      |> clear_busy()
      |> put_flash(:error, "The agent stopped unexpectedly. Nothing was changed.")

    {:noreply, socket}
  end

  defp start_agent(socket, kind, request) do
    opts = router_opts(socket)

    socket
    |> assign(:agent_busy, true)
    |> assign(:agent_status, status_text(kind))
    |> start_async(:agent, fn -> {kind, Router.complete(request, opts)} end)
  end

  defp apply_agent(socket, :resolve, {:ok, %{provider: provider, data: data} = result}) do
    note = data.note
    ids = data.skill_ids

    with {:ok, learner} <- Learners.replace_targets(socket.assigns.learner, ids),
         {:ok, learner} <- Learners.set_goal_provider(learner, provider, note) do
      socket
      |> assign(:fallback_reason, Reason.text(provider, result[:reason]))
      |> assign(:answered_by, provider)
      |> sync_plan(learner)
    else
      _error -> put_flash(socket, :error, "Could not save the skills for that goal.")
    end
  end

  defp apply_agent(
         socket,
         :explain,
         {:ok, %{provider: provider, data: %{reasons: reasons}} = result}
       ) do
    {:ok, learner} = Learners.replace_explanations(socket.assigns.learner, reasons, provider)

    socket
    |> assign(:fallback_reason, Reason.text(provider, result[:reason]))
    |> assign(:answered_by, provider)
    |> assign_state(learner)
  end

  defp apply_agent(socket, :suggest, {:ok, %{provider: provider, data: data} = result}) do
    socket
    |> assign(:suggestion, data)
    |> assign(:suggestion_provider, provider)
    |> assign(:fallback_reason, Reason.text(provider, result[:reason]))
    |> assign(:answered_by, provider)
    |> assign(:order_result, nil)
    |> assign(:skip_results, %{})
    |> refresh_review()
  end

  defp apply_agent(socket, _kind, {:error, _reason}) do
    put_flash(socket, :error, "The agent could not finish that request. Nothing was changed.")
  end

  defp assign_state(socket, learner) do
    view = Planning.present(learner)

    socket
    |> assign(:learner, view.learner)
    |> assign(:path, view.path)
    |> assign(:progress, view.progress)
    |> assign(:explanations, Learners.explanations_map(view.learner))
    |> assign(:gap_skills, view.gap_skills)
    |> assign(:goal_form, view.learner |> Learner.changeset(%{}) |> to_form(as: :learner))
    |> assign(:skill_form, skill_form())
    |> assign(:target_form, target_form())
    |> assign(:skill_options, skill_options())
    |> assign(:level_options, level_options())
    |> refresh_review()
  end

  defp sync_plan(socket, learner) do
    assign_state(socket, Planning.sync(learner))
  end

  defp refresh_review(socket) do
    case socket.assigns[:suggestion] do
      nil ->
        socket

      suggestion ->
        ids = Enum.map(socket.assigns.path.steps, & &1.skill_id)
        {suggestion, note} = Planning.align_order(suggestion, ids)
        review = Planning.review(socket.assigns.learner, socket.assigns.path, suggestion)

        socket
        |> assign(:suggestion, suggestion)
        |> assign(:review, review)
        |> maybe_order_note(note)
    end
  end

  defp maybe_order_note(socket, nil), do: socket
  defp maybe_order_note(socket, note), do: assign(socket, :order_result, note)

  defp clear_busy(socket) do
    socket
    |> assign(:agent_busy, false)
    |> assign(:agent_status, nil)
  end

  defp busy?(socket), do: socket.assigns.agent_busy

  defp empty_or_busy(socket, message) do
    if busy?(socket), do: socket, else: put_flash(socket, :error, message)
  end

  defp suggest_request(socket) do
    steps = socket.assigns.path.steps

    %{
      purpose: :suggest,
      prompt: Prompt.suggest(steps, advisor_context(socket.assigns.learner)),
      skill_ids: Enum.map(steps, & &1.skill_id)
    }
  end

  defp advisor_context(learner) do
    %{
      name: learner.name,
      goal: learner.goal_text,
      held: Enum.map(learner.skills, &held_for_prompt/1)
    }
  end

  defp held_for_prompt(skill) do
    %{
      name: Catalog.fetch!(skill.skill_id).name,
      level: skill.level,
      years: skill.years
    }
  end

  defp status_text(:resolve), do: "Asking the agent to read the goal…"
  defp status_text(:explain), do: "Asking the agent why each step matters…"
  defp status_text(:suggest), do: "Asking the agent for skips and order…"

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
    if socket.assigns.force_fail do
      [providers: [], fallback_reason: :outage]
    else
      []
    end
  end

  defp force_fail_env? do
    System.get_env("LLM_FORCE_FAIL") in ["1", "true", "TRUE", "yes", "on"]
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
