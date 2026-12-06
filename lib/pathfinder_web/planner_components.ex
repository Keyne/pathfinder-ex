defmodule PathfinderWeb.PlannerComponents do
  @moduledoc """
  Sections of the planner page.
  """

  use PathfinderWeb, :html

  alias Pathfinder.Catalog
  alias Pathfinder.Progress

  attr :learner, :map, required: true
  attr :goal_form, :map, required: true
  attr :skill_form, :map, required: true
  attr :skill_options, :list, required: true
  attr :level_options, :list, required: true
  attr :agent_busy, :boolean, default: false
  attr :demo_note, :string, default: nil

  def profile(assigns) do
    ~H"""
    <section id="skill-profile" class="card bg-base-200">
      <div class="card-body gap-4">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h2 class="card-title">1. Skill profile</h2>
          <button
            id="load-demo"
            type="button"
            class="btn btn-outline btn-sm"
            phx-click="load_demo"
            disabled={@agent_busy}
          >
            Load demo learner
          </button>
        </div>
        <p :if={@demo_note} id="demo-note" role="status" class="text-sm">
          {@demo_note}
        </p>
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
          <.button id="resolve-goal" phx-click="resolve_goal" variant="primary" disabled={@agent_busy}>
            Find skills for this goal
          </.button>
        </div>

        <div id="held-skills">
          <h3 class="font-medium">Skills held</h3>
          <p :if={@learner.skills == []} class="text-sm opacity-70">No skills yet.</p>
          <ul class="mt-2 space-y-2">
            <li :for={skill <- @learner.skills} class="flex items-center justify-between gap-3">
              <span>{held_label(skill)}</span>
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
        <h2 class="card-title">2. Gap analysis</h2>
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

  def path(assigns) do
    ~H"""
    <section id="learning-path" class="card bg-base-200">
      <div class="card-body gap-4">
        <h2 class="card-title">3. Learning path</h2>
        <p :if={@path.steps == []} id="path-empty" class="text-sm opacity-70">
          No steps yet. Add a target skill, or load the demo learner.
        </p>
        <p id="path-total" class="text-sm">{path_summary(@path, @progress)}</p>
        <ol class="path-tree space-y-2">
          <li :for={step <- @path.steps} id={"step-#{step.skill_id}"}>
            <div class="flex items-start justify-between gap-2">
              <details class="min-w-0 flex-1" open={open_step?(@progress, step)}>
                <summary class={["cursor-pointer text-sm", step_class(@progress, step.skill_id)]}>
                  <span class="path-twist mr-1 inline-block" aria-hidden="true">▸</span>
                  {step.index} {step.name} ({step.hours} h)
                </summary>
                <p
                  :for={why <- explanation_for(@explanations, step.skill_id)}
                  class="mt-1 text-sm opacity-80"
                >
                  {why}
                </p>
                <.topic_list topics={step.topics} skill_id={step.skill_id} progress={@progress} />
              </details>
              <span class="flex shrink-0 gap-2">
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
          </li>
        </ol>
      </div>
    </section>
    """
  end

  attr :progress, :map, required: true
  attr :path, :map, required: true
  attr :diff, :map, default: nil

  def progress(assigns) do
    ~H"""
    <section id="progress" class="card bg-base-200">
      <div class="card-body gap-3">
        <h2 class="card-title">4. Progress</h2>
        <p id="up-next" class="font-medium">Up next: {next_label(@progress)}</p>
        <p class="text-sm opacity-80">
          {remaining_hours(@path, @progress)} hours left · about {weeks_left(@path, @progress)} weeks at 10 hours a week
        </p>
        <.plan_diff diff={@diff} />
      </div>
    </section>
    """
  end

  attr :force_fail, :boolean, required: true
  attr :goal_provider, :string, default: nil
  attr :explanation_provider, :string, default: nil
  attr :suggestion, :map, default: nil
  attr :suggestion_provider, :any, default: nil
  attr :review, :map, default: nil
  attr :order_result, :string, default: nil
  attr :skip_results, :map, default: %{}
  attr :agent_busy, :boolean, default: false
  attr :agent_status, :string, default: nil
  attr :fallback_reason, :string, default: nil
  attr :answered_by, :any, default: nil

  def agent(assigns) do
    ~H"""
    <section id="agent" class="card bg-base-200" aria-busy={to_string(@agent_busy)}>
      <div class="card-body gap-4">
        <div class="flex flex-wrap items-center gap-3">
          <h2 class="card-title">5. Agent</h2>
          <.provider_badge id="goal-provider" provider={@answered_by || @goal_provider} />
        </div>
        <p :if={@fallback_reason} id="fallback-reason" role="status" class="text-sm">
          {@fallback_reason}
        </p>
        <p :if={@agent_status} id="agent-status" role="status" class="text-sm">
          {@agent_status}
        </p>
        <p class="text-sm opacity-80">
          The agent maps a goal to skills, explains steps, and proposes skips or a new order. The planner accepts a change only when the prerequisite graph allows it.
        </p>
        <div class="flex flex-wrap items-center gap-3">
          <button
            id="toggle-outage"
            type="button"
            class="btn btn-outline btn-sm"
            phx-click="toggle_outage"
            aria-pressed={to_string(@force_fail)}
          >
            {if @force_fail, do: "LLM outage on", else: "Simulate LLM outage"}
          </button>
          <p :if={@force_fail} id="outage-banner" role="status" class="text-sm">
            LLM outage simulated. Grok and Ollama are skipped. The deterministic planner answers.
          </p>
        </div>
        <div class="flex flex-wrap gap-2">
          <.button id="explain-path" phx-click="explain_path" disabled={@agent_busy}>
            Explain why each step matters
          </.button>
          <.button id="suggest-path" phx-click="suggest_path" variant="primary" disabled={@agent_busy}>
            Ask for skips and order
          </.button>
        </div>
        <div :if={@explanation_provider} class="flex flex-wrap items-center gap-2 text-sm">
          <span>Explanations</span>
          <.provider_badge id="explanation-provider" provider={@explanation_provider} />
        </div>
        <div :if={@suggestion} id="suggestion" class="space-y-3 text-sm">
          <div class="flex flex-wrap items-center gap-2">
            <span>Suggestions</span>
            <.provider_badge id="suggestion-provider" provider={@suggestion_provider} />
          </div>
          <p>{@suggestion.note}</p>
          <p :if={@order_result} id="suggestion-result" role="status">{@order_result}</p>
          <div
            :for={skip <- @review.skips}
            id={"skip-#{skip.skill_id}"}
            class="rounded-box bg-base-100 p-3"
          >
            <p class="font-medium">Skip {skip.name}</p>
            <p
              :for={line <- model_skip_lines(@suggestion, skip.skill_id)}
              id={"skip-why-#{skip.skill_id}"}
            >
              {line}
            </p>
            <p>{skip.reason}</p>
            <p
              :for={reason <- skip_result(@skip_results, skip.skill_id)}
              id={"skip-result-#{skip.skill_id}"}
              role="status"
            >
              Rejected: {reason}
            </p>
            <div class="mt-2 flex gap-2">
              <button
                id={"accept-skip-#{skip.skill_id}"}
                type="button"
                class="btn btn-primary btn-xs"
                phx-click="accept_skip"
                phx-value-id={skip.skill_id}
              >
                Accept
              </button>
              <button
                id={"dismiss-skip-#{skip.skill_id}"}
                type="button"
                class="btn btn-ghost btn-xs"
                phx-click="dismiss_skip"
                phx-value-id={skip.skill_id}
              >
                Dismiss
              </button>
            </div>
          </div>
          <div
            :if={@review.order.status != :none}
            id="order-suggestion"
            class="rounded-box bg-base-100 p-3"
          >
            <p class="font-medium">Proposed order: {names(@review.order.order)}</p>
            <p :if={order_argument(@suggestion)} id="order-argument">{order_argument(@suggestion)}</p>
            <p id="order-reason">{@review.order.reason}</p>
            <div class="mt-2">
              <button
                id="accept-order"
                type="button"
                class="btn btn-primary btn-xs"
                phx-click="accept_order"
              >
                Accept order
              </button>
            </div>
          </div>
        </div>
      </div>
    </section>
    """
  end

  attr :topics, :list, required: true
  attr :skill_id, :integer, required: true
  attr :progress, :map, required: true

  def topic_list(assigns) do
    ~H"""
    <ol class="mt-1 space-y-1 border-l border-base-300 pl-3">
      <li :for={topic <- @topics} id={"topic-#{topic_dom(@skill_id, topic)}"} class="text-sm">
        <div class="flex flex-wrap items-baseline justify-between gap-2">
          <span class={topic_class(@progress, @skill_id, topic)}>
            {topic.index} {topic.name} ({topic.hours} h)
          </span>
          <span class="flex gap-2">
            <button
              :if={leaf?(topic) and not topic_done?(@progress, @skill_id, topic.key)}
              id={"mark-topic-#{topic_dom(@skill_id, topic)}"}
              type="button"
              class="btn btn-primary btn-xs"
              phx-click="mark_topic"
              phx-value-skill={@skill_id}
              phx-value-topic={topic.key}
            >
              Mark done
            </button>
            <button
              :if={leaf?(topic) and topic_done?(@progress, @skill_id, topic.key)}
              id={"unmark-topic-#{topic_dom(@skill_id, topic)}"}
              type="button"
              class="btn btn-ghost btn-xs"
              phx-click="unmark_topic"
              phx-value-skill={@skill_id}
              phx-value-topic={topic.key}
            >
              Undo
            </button>
          </span>
        </div>
        <.topic_list
          :if={topic.topics != []}
          topics={topic.topics}
          skill_id={@skill_id}
          progress={@progress}
        />
      </li>
    </ol>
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

  defp path_summary(path, progress) do
    left = remaining_hours(path, progress)
    weeks = weeks_left(path, progress)

    "#{path.total_hours} hours total · #{left} hours left · about #{weeks} weeks left at 10 hours a week"
  end

  defp open_step?(%{next: %{skill_id: id}}, %{skill_id: id}), do: true
  defp open_step?(_progress, _step), do: false

  defp leaf?(%{topics: []}), do: true
  defp leaf?(_topic), do: false

  defp topic_done?(progress, skill_id, key) do
    MapSet.member?(progress.done_topics, {skill_id, key})
  end

  defp topic_class(progress, skill_id, topic) do
    if topic_done?(progress, skill_id, topic.key), do: "line-through opacity-60", else: ""
  end

  defp topic_dom(skill_id, topic) do
    "#{skill_id}-#{String.replace(topic.key, "/", "-")}"
  end

  defp weeks_left(path, progress) do
    hours = remaining_hours(path, progress)
    if hours == 0, do: 0, else: div(hours + 9, 10)
  end

  defp model_skip_lines(suggestion, skill_id) do
    suggestion
    |> skip_detail(skill_id)
    |> detail_lines()
  end

  defp skip_detail(%{skip_reasons: reasons}, skill_id) when is_map(reasons) do
    Map.get(reasons, skill_id)
  end

  defp skip_detail(_suggestion, _skill_id), do: nil

  defp detail_lines(%{reason: reason} = detail) when is_binary(reason) and reason != "" do
    [confidence_prefix(detail.confidence) <> reason]
  end

  defp detail_lines(_detail), do: []

  defp confidence_prefix(level) when level in ["high", "medium", "low"] do
    "#{level} confidence. "
  end

  defp confidence_prefix(_level), do: ""

  defp order_argument(%{order_reason: reason}) when is_binary(reason) and reason != "", do: reason
  defp order_argument(_suggestion), do: nil

  defp skip_result(results, skill_id) do
    case Map.get(results, skill_id) do
      nil -> []
      reason -> [reason]
    end
  end

  defp remaining_hours(_path, progress), do: Progress.remaining_hours(progress)

  defp next_label(%{next: nil}), do: "nothing left on this path"
  defp next_label(%{next_topic: %{index: index, name: name}}), do: "#{index} #{name}"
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

  defp held_label(skill) do
    name = Catalog.fetch!(skill.skill_id).name

    [name, level_name(skill.level), years_suffix(skill.years)]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" · ")
  end

  defp years_suffix(0), do: nil
  defp years_suffix(years), do: years_label(years)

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
