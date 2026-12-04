defmodule PathfinderWeb.PlannerComponents do
  @moduledoc """
  Sections of the planner page.
  """

  use PathfinderWeb, :html

  alias Pathfinder.Catalog

  attr :learner, :map, required: true
  attr :goal_form, :map, required: true
  attr :skill_form, :map, required: true
  attr :skill_options, :list, required: true
  attr :level_options, :list, required: true

  def profile(assigns) do
    ~H"""
    <section id="skill-profile" class="card bg-base-200">
      <div class="card-body gap-4">
        <h2 class="card-title">Skill profile</h2>
        <.form for={@goal_form} id="goal-form" phx-submit="save_goal" class="space-y-3">
          <.input field={@goal_form[:name]} label="Name" />
          <.input
            field={@goal_form[:goal_text]}
            type="textarea"
            label="Goal"
            placeholder="Become a React developer"
          />
          <.button>Save profile</.button>
        </.form>
        <div>
          <.button id="resolve-goal" phx-click="resolve_goal" variant="primary">
            Find skills for this goal
          </.button>
        </div>

        <div id="held-skills">
          <h3 class="font-medium">Skills held</h3>
          <p :if={@learner.skills == []} class="text-sm opacity-70">No skills yet.</p>
          <ul class="mt-2 space-y-2">
            <li :for={skill <- @learner.skills} class="flex items-center justify-between gap-3">
              <span>
                {Catalog.fetch!(skill.skill_id).name} · {level_name(skill.level)} · {years_label(
                  skill.years
                )}
              </span>
              <button
                id={"remove-skill-#{skill.skill_id}"}
                type="button"
                class="btn btn-ghost btn-xs"
                phx-click="remove_skill"
                phx-value-id={skill.skill_id}
              >
                Remove
              </button>
            </li>
          </ul>
        </div>

        <.form
          for={@skill_form}
          id="add-skill"
          phx-submit="add_skill"
          class="grid gap-3 sm:grid-cols-4"
        >
          <.input
            field={@skill_form[:skill_id]}
            type="select"
            label="Add a skill"
            prompt="Choose a skill"
            options={@skill_options}
          />
          <.input
            field={@skill_form[:level]}
            type="select"
            label="Level"
            options={@level_options}
          />
          <.input field={@skill_form[:years]} type="number" label="Years" min="0" max="60" />
          <div class="flex items-end">
            <.button>Add skill</.button>
          </div>
        </.form>
      </div>
    </section>
    """
  end

  attr :gap_skills, :list, required: true
  attr :target_form, :map, required: true
  attr :skill_options, :list, required: true
  attr :note, :string, default: nil

  def gap(assigns) do
    ~H"""
    <section id="gap-analysis" class="card bg-base-200">
      <div class="card-body gap-4">
        <h2 class="card-title">Gap analysis</h2>
        <p :if={@note} id="goal-note" class="text-sm opacity-80">{@note}</p>
        <p :if={@gap_skills == []} class="text-sm opacity-70">
          Nothing missing yet. Resolve a goal or add a target skill.
        </p>
        <ul id="gap-list" class="space-y-2">
          <li :for={skill <- @gap_skills} class="flex items-center justify-between gap-3">
            <span>{skill.name} · {skill.hours} h</span>
            <button
              id={"exclude-gap-#{skill.id}"}
              type="button"
              class="btn btn-ghost btn-xs"
              phx-click="exclude_gap"
              phx-value-id={skill.id}
            >
              Remove from gap
            </button>
          </li>
        </ul>
        <.form for={@target_form} id="add-target" phx-submit="add_target" class="flex items-end gap-3">
          <.input
            field={@target_form[:skill_id]}
            type="select"
            label="Add a target skill"
            prompt="Choose a skill"
            options={@skill_options}
          />
          <.button>Add to goal</.button>
        </.form>
      </div>
    </section>
    """
  end

  attr :path, :map, required: true
  attr :progress, :map, required: true
  attr :explanations, :map, required: true
  attr :goal_provider, :string, default: nil
  attr :explanation_provider, :string, default: nil
  attr :suggestion, :map, default: nil
  attr :suggestion_provider, :atom, default: nil
  attr :diff, :map, default: nil

  def path(assigns) do
    ~H"""
    <section id="learning-path" class="card bg-base-200">
      <div class="card-body gap-4">
        <div class="flex flex-wrap items-center gap-3">
          <h2 class="card-title">Learning path</h2>
          <.provider_badge id="goal-provider" provider={@goal_provider} />
        </div>
        <p id="path-total" class="text-sm">
          {@path.total_hours} hours total · {remaining_hours(@path, @progress)} hours left · about {@path.weeks_at_ten_hours} weeks at 10 hours a week
        </p>
        <p id="up-next" class="font-medium">
          Up next: {next_label(@progress)}
        </p>
        <ol class="space-y-3">
          <li :for={{step, index} <- Enum.with_index(@path.steps, 1)} id={"step-#{step.skill_id}"}>
            <div class="flex flex-wrap items-baseline justify-between gap-2">
              <span class={step_class(@progress, step.skill_id)}>
                {index}. {step.name} · {step.hours} h
              </span>
              <span class="flex gap-2">
                <button
                  :if={not done?(@progress, step.skill_id)}
                  id={"mark-done-#{step.skill_id}"}
                  type="button"
                  class="btn btn-primary btn-xs"
                  phx-click="mark_done"
                  phx-value-id={step.skill_id}
                >
                  Mark done
                </button>
                <button
                  :if={done?(@progress, step.skill_id)}
                  id={"unmark-#{step.skill_id}"}
                  type="button"
                  class="btn btn-ghost btn-xs"
                  phx-click="unmark"
                  phx-value-id={step.skill_id}
                >
                  Undo
                </button>
              </span>
            </div>
            <p
              :for={why <- explanation_for(@explanations, step.skill_id)}
              class="text-sm opacity-80"
            >
              {why}
            </p>
          </li>
        </ol>
        <div class="flex flex-wrap gap-2">
          <.button id="explain-path" phx-click="explain_path">
            Explain why each step matters
          </.button>
          <.button id="suggest-path" phx-click="suggest_path">
            Ask about skips
          </.button>
        </div>
        <div :if={@explanation_provider} class="flex flex-wrap items-center gap-2 text-sm">
          <span>Explanations</span>
          <.provider_badge id="explanation-provider" provider={@explanation_provider} />
        </div>
        <div :if={@suggestion} id="suggestion" class="space-y-2 text-sm">
          <div class="flex flex-wrap items-center gap-2">
            <span>Suggestion</span>
            <.provider_badge id="suggestion-provider" provider={@suggestion_provider} />
          </div>
          <p>{@suggestion.note}</p>
          <p :if={@suggestion.skip != []}>Could skip: {names(@suggestion.skip)}</p>
        </div>
        <.plan_diff diff={@diff} />
      </div>
    </section>
    """
  end

  attr :id, :string, required: true
  attr :provider, :any, required: true

  def provider_badge(assigns) do
    ~H"""
    <span id={@id} class={["badge provider-badge text-left", badge_class(@provider)]}>
      {provider_label(@provider)}
    </span>
    """
  end

  attr :diff, :map, default: nil

  def plan_diff(assigns) do
    ~H"""
    <div id="plan-diff" class="rounded-box bg-base-100 p-3 text-sm">
      <h3 class="font-medium">Plan changes</h3>
      <p :if={is_nil(@diff)}>No plan yet. Resolve a goal or add a target skill.</p>
      <p :if={unchanged?(@diff)}>Plan unchanged.</p>
      <p :if={present?(@diff, "added")}>Added: {names(@diff["added"])}</p>
      <p :if={present?(@diff, "removed")}>Removed: {names(@diff["removed"])}</p>
      <p :if={order_changed?(@diff)}>Shared steps changed order.</p>
    </div>
    """
  end

  defp remaining_hours(path, progress) do
    path.steps
    |> Enum.reject(&done?(progress, &1.skill_id))
    |> Enum.map(& &1.hours)
    |> Enum.sum()
  end

  defp next_label(%{next: nil}), do: "nothing left on this path"
  defp next_label(%{next: step}), do: step.name

  defp done?(progress, skill_id), do: MapSet.member?(progress.done, skill_id)

  defp step_class(progress, skill_id) do
    if done?(progress, skill_id), do: "line-through opacity-60", else: ""
  end

  defp unchanged?(diff), do: is_map(diff) and diff["unchanged"] == true

  defp present?(diff, key), do: is_map(diff) and is_list(diff[key]) and diff[key] != []

  defp order_changed?(diff), do: is_map(diff) and diff["order_changed"] == true

  defp names(ids) do
    Enum.map_join(ids, ", ", &Catalog.fetch!(&1).name)
  end

  defp years_label(1), do: "1 year"
  defp years_label(years), do: "#{years} years"

  defp explanation_for(explanations, skill_id) do
    case Map.get(explanations, skill_id) do
      nil -> []
      why -> [why]
    end
  end

  defp level_name(0), do: "none"
  defp level_name(1), do: "beginner"
  defp level_name(2), do: "working"
  defp level_name(3), do: "proficient"
  defp level_name(4), do: "expert"
  defp level_name(_level), do: "unknown"

  defp provider_label(nil), do: "No agent answer yet"
  defp provider_label(:grok), do: "Answered by Grok"
  defp provider_label("grok"), do: "Answered by Grok"
  defp provider_label(:ollama), do: "Answered by Ollama"
  defp provider_label("ollama"), do: "Answered by Ollama"
  defp provider_label(:fallback), do: "Fell back to the deterministic planner"
  defp provider_label("fallback"), do: "Fell back to the deterministic planner"
  defp provider_label(other), do: "Answered by #{other}"

  defp badge_class(provider) when provider in [:grok, "grok"], do: "badge-info"
  defp badge_class(provider) when provider in [:ollama, "ollama"], do: "badge-secondary"
  defp badge_class(provider) when provider in [:fallback, "fallback"], do: "badge-warning"
  defp badge_class(_provider), do: "badge-ghost"
end
