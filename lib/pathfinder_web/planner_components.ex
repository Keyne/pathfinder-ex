defmodule PathfinderWeb.PlannerComponents do
  @moduledoc """
  Sections of the planner page.
  """

  use PathfinderWeb, :html

  alias Pathfinder.Catalog
  alias Pathfinder.LLM.Usage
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
    <section id="skill-profile" class="pf-section">
      <div class="pf-section-body">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <h2 class="pf-section-title">1. Skill profile</h2>
          <button
            id="load-demo"
            type="button"
            class="pf-btn pf-btn-secondary"
            phx-click="load_demo"
            disabled={@agent_busy}
          >
            Load demo learner
          </button>
        </div>
        <p :if={@demo_note} id="demo-note" role="status" class="pf-note">
          {@demo_note}
        </p>
        <.form
          for={@goal_form}
          id="goal-form"
          phx-submit="save_goal"
          phx-change="sync_goal"
          class="space-y-3"
        >
          <.input field={@goal_form[:name]} id="profile-name" label="Name" />
          <.input
            field={@goal_form[:goal_text]}
            id="profile-goal-text"
            type="textarea"
            label="Goal"
            placeholder="Become a React developer"
          />
          <.button class="pf-btn pf-btn-secondary">Save profile</.button>
        </.form>
        <div>
          <.button
            id="resolve-goal"
            class="pf-btn pf-btn-primary"
            phx-click="resolve_goal"
            variant="primary"
            disabled={@agent_busy}
          >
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
                class="pf-btn pf-btn-ghost pf-btn-sm"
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
          <div>
            <label class="pf-label" for="held-skill-name">Add a skill</label>
            <input
              id="held-skill-name"
              class="pf-input"
              type="text"
              name="skill[name]"
              value={@skill_form[:name].value}
              list="held-skill-options"
              autocomplete="off"
              placeholder="Catalog skill name"
            />
            <input type="hidden" name="skill[skill_id]" value={@skill_form[:skill_id].value} />
            <datalist id="held-skill-options">
              <option :for={{name, _id} <- @skill_options} value={name}></option>
            </datalist>
          </div>
          <.input
            field={@skill_form[:level]}
            type="select"
            label="Level"
            options={@level_options}
          />
          <.input field={@skill_form[:years]} type="number" label="Years" min="0" max="60" />
          <div class="flex items-end">
            <.button class="pf-btn pf-btn-secondary">Add skill</.button>
          </div>
        </.form>
      </div>
    </section>
    """
  end

  attr :gap_skills, :list, required: true
  attr :target_form, :map, required: true
  attr :goal_form, :map, required: true
  attr :skill_options, :list, required: true
  attr :target_query, :string, default: ""
  attr :target_suggestions, :list, default: []
  attr :note, :string, default: nil
  attr :agent_busy, :boolean, default: false

  def gap(assigns) do
    ~H"""
    <section id="gap-analysis" class="pf-section">
      <div class="pf-section-body">
        <h2 class="pf-section-title">2. Gap analysis</h2>
        <.form
          for={@goal_form}
          id="gap-goal-form"
          phx-submit="save_goal"
          phx-change="sync_goal"
          class="space-y-3"
        >
          <.input
            field={@goal_form[:goal_text]}
            id="gap-goal-text"
            type="textarea"
            label="Goal"
            placeholder="Become a React developer"
          />
          <div class="flex flex-wrap gap-2">
            <.button class="pf-btn pf-btn-secondary">Save goal</.button>
            <.button
              id="gap-resolve-goal"
              type="button"
              class="pf-btn pf-btn-primary"
              phx-click="resolve_goal"
              variant="primary"
              disabled={@agent_busy}
            >
              Find skills for this goal
            </.button>
          </div>
        </.form>
        <p :if={@note} id="goal-note" class="pf-note">{@note}</p>
        <p :if={@gap_skills == []} class="pf-muted">
          Nothing missing yet. Resolve a goal or add a target subject.
        </p>
        <ul id="gap-list" class="space-y-2">
          <li :for={skill <- @gap_skills} class="pf-gap-row">
            <span>{skill.name} · {skill.hours} h</span>
            <button
              id={"exclude-gap-#{skill.id}"}
              type="button"
              class="pf-btn pf-btn-ghost pf-btn-sm"
              phx-click="exclude_gap"
              phx-value-id={skill.id}
            >
              Remove from gap
            </button>
          </li>
        </ul>
        <.form
          for={@target_form}
          id="add-target"
          phx-submit="add_target"
          phx-change="suggest_target"
          class="pf-autocomplete"
        >
          <label class="pf-label" for="target-subject">Target subject</label>
          <div class="pf-autocomplete-row">
            <input
              id="target-subject"
              class="pf-input"
              type="text"
              name="target[subject]"
              value={@target_query}
              list="target-subject-options"
              autocomplete="off"
              placeholder="Any subject, e.g. jazz piano"
              disabled={@agent_busy}
            />
            <.button class="pf-btn pf-btn-secondary" disabled={@agent_busy}>Add to goal</.button>
          </div>
          <datalist id="target-subject-options">
            <option :for={name <- @target_suggestions} value={name}></option>
          </datalist>
          <ul :if={@target_suggestions != []} id="target-suggestions" class="pf-suggest-list">
            <li :for={name <- @target_suggestions}>
              <button
                type="button"
                class="pf-suggest-item"
                phx-click="pick_target"
                phx-value-subject={name}
              >
                {name}
              </button>
            </li>
          </ul>
        </.form>
      </div>
    </section>
    """
  end

  attr :path, :map, required: true
  attr :progress, :map, required: true
  attr :explanations, :map, required: true
  attr :expanded, :any, default: MapSet.new()
  attr :depths, :map, default: %{}
  attr :focus, :any, default: nil
  attr :deepen_reason, :string, default: nil
  attr :deepen_path, :any, default: nil
  attr :deepen_inflight, :any, default: MapSet.new()
  attr :deepen_error, :any, default: nil

  def path(assigns) do
    ~H"""
    <section id="learning-path" class="wbs-section">
      <h2 class="pf-section-title mb-1">3. Learning path</h2>
      <p :if={@path.steps == []} id="path-empty" class="mb-2 pf-muted">
        No steps yet. Add a target subject, or load the demo learner.
      </p>
      <p id="path-total" class="mb-3 pf-muted">{path_summary(@path, @progress)}</p>
      <PathfinderWeb.PlannerSheet.sheet
        :if={@path.steps != []}
        path={@path}
        progress={@progress}
        explanations={@explanations}
        expanded={@expanded}
        depths={@depths}
        focus={@focus}
        deepen_reason={@deepen_reason}
        deepen_path={@deepen_path}
        deepen_inflight={@deepen_inflight}
        deepen_error={@deepen_error}
      />
    </section>
    """
  end

  attr :progress, :map, required: true
  attr :path, :map, required: true
  attr :diff, :map, default: nil

  def progress(assigns) do
    ~H"""
    <section id="progress" class="pf-section">
      <div class="pf-section-body">
        <h2 class="pf-section-title">4. Progress</h2>
        <p id="up-next" class="font-medium">Up next: {next_label(@progress)}</p>
        <p class="pf-muted">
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
  attr :token_last, :any, default: nil
  attr :token_session, :map, default: %{}

  def agent(assigns) do
    ~H"""
    <section id="agent" class="pf-section" aria-busy={to_string(@agent_busy)}>
      <div class="pf-section-body">
        <div class="flex flex-wrap items-center gap-3">
          <h2 class="pf-section-title">5. Agent</h2>
          <.provider_badge id="goal-provider" provider={@answered_by || @goal_provider} />
        </div>
        <p :if={@fallback_reason} id="fallback-reason" role="status" class="pf-note">
          {@fallback_reason}
        </p>
        <p :if={@token_last} id="token-usage" class="pf-note">
          {token_last_text(@token_last)}
        </p>
        <p :if={token_session?(@token_session)} id="token-session" class="pf-muted">
          {token_session_text(@token_session)}
        </p>
        <p :if={@agent_status} id="agent-status" role="status" class="pf-note">
          {@agent_status}
        </p>
        <p class="pf-muted">
          The agent maps a goal to skills, explains steps, and proposes skips or a new order. The planner accepts a change only when the prerequisite graph allows it.
        </p>
        <div class="flex flex-wrap items-center gap-3">
          <button
            id="toggle-outage"
            type="button"
            class="pf-btn pf-btn-secondary"
            phx-click="toggle_outage"
            aria-pressed={to_string(@force_fail)}
          >
            {if @force_fail, do: "LLM outage on", else: "Simulate LLM outage"}
          </button>
          <p :if={@force_fail} id="outage-banner" role="status" class="pf-note">
            LLM outage simulated. Grok and Ollama are skipped. The deterministic planner answers.
          </p>
        </div>
        <div class="flex flex-wrap gap-2">
          <.button
            id="explain-path"
            class="pf-btn pf-btn-secondary"
            phx-click="explain_path"
            disabled={@agent_busy}
          >
            Explain why each step matters
          </.button>
          <.button
            id="suggest-path"
            class="pf-btn pf-btn-primary"
            phx-click="suggest_path"
            variant="primary"
            disabled={@agent_busy}
          >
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
                class="pf-btn pf-btn-primary pf-btn-sm"
                phx-click="accept_skip"
                phx-value-id={skip.skill_id}
              >
                Accept
              </button>
              <button
                id={"dismiss-skip-#{skip.skill_id}"}
                type="button"
                class="pf-btn pf-btn-ghost pf-btn-sm"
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
                class="pf-btn pf-btn-primary pf-btn-sm"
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

  attr :id, :string, required: true
  attr :provider, :any, required: true

  def provider_badge(assigns) do
    ~H"""
    <span id={@id} class={["provider-badge", badge_class(@provider)]}>
      {provider_label(@provider)}
    </span>
    """
  end

  attr :diff, :map, default: nil

  def plan_diff(assigns) do
    ~H"""
    <div id="plan-diff" class="rounded-box bg-base-100 p-3 text-sm">
      <h3 class="font-medium">Plan changes</h3>
      <p :if={is_nil(@diff)}>No plan yet. Resolve a goal or add a target subject.</p>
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

  defp level_name(0), do: "none"
  defp level_name(1), do: "beginner"
  defp level_name(2), do: "working"
  defp level_name(3), do: "proficient"
  defp level_name(4), do: "expert"
  defp level_name(_level), do: "unknown"

  defp token_last_text(%{provider: :fallback, operation: operation}) do
    "Last #{operation_label(operation)}: no token usage (deterministic fallback)."
  end

  defp token_last_text(%{provider: provider, operation: operation, usage: usage}) do
    "Last #{operation_label(operation)} (#{provider_name(provider)}): #{Usage.summary(usage)}."
  end

  defp token_session?(session) when is_map(session), do: Map.get(session, :calls, 0) > 0
  defp token_session?(_session), do: false

  defp token_session_text(session) do
    calls = session.calls
    total = session.total_tokens

    base =
      if is_integer(total) do
        "Session: #{calls} #{call_word(calls)}, #{total} tokens"
      else
        "Session: #{calls} #{call_word(calls)}, token usage was not reported"
      end

    base <> fallback_suffix(session) <> "."
  end

  defp fallback_suffix(%{fallbacks: n}) when is_integer(n) and n > 0, do: ", #{n} fallback"
  defp fallback_suffix(_session), do: ""

  defp call_word(1), do: "call"
  defp call_word(_n), do: "calls"

  defp operation_label(:resolve_goal), do: "goal recommendation"
  defp operation_label(:explain_steps), do: "explanation"
  defp operation_label(:suggest), do: "suggestion"
  defp operation_label(:deepen), do: "Go deeper"
  defp operation_label(_operation), do: "call"

  defp provider_name(:grok), do: "Grok"
  defp provider_name(:ollama), do: "Ollama"
  defp provider_name(:fallback), do: "fallback"
  defp provider_name(other), do: to_string(other)

  defp provider_label(nil), do: "No agent answer yet"
  defp provider_label(:grok), do: "Answered by Grok"
  defp provider_label("grok"), do: "Answered by Grok"
  defp provider_label(:ollama), do: "Answered by Ollama"
  defp provider_label("ollama"), do: "Answered by Ollama"
  defp provider_label(:fallback), do: "Fell back to the deterministic planner"
  defp provider_label("fallback"), do: "Fell back to the deterministic planner"
  defp provider_label(other), do: "Answered by #{other}"

  defp badge_class(provider) when provider in [:grok, "grok"], do: "is-grok"
  defp badge_class(provider) when provider in [:ollama, "ollama"], do: "is-ollama"
  defp badge_class(provider) when provider in [:fallback, "fallback"], do: "is-fallback"
  defp badge_class(_provider), do: "is-idle"
end
