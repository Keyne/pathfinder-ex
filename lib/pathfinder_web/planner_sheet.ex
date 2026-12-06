defmodule PathfinderWeb.PlannerSheet do
  @moduledoc """
  Work-breakdown sheet for the learning path.

  One row per step, in the shape of a project plan: index, status,
  name, hours, predecessors, start, finish, and a compact bar.
  """

  use PathfinderWeb, :html

  alias Pathfinder.Graph
  alias Pathfinder.Schedule

  attr :path, :map, required: true
  attr :progress, :map, required: true
  attr :explanations, :map, required: true

  def sheet(assigns) do
    schedule = Schedule.build(assigns.path, Graph.default())
    assigns = assign(assigns, :schedule, schedule)

    ~H"""
    <div id="wbs" class="wbs" style={"--wbs-weeks: #{max(@schedule.total_weeks, 1)}"}>
      <div class="wbs-line wbs-head" role="row">
        <span>WBS</span>
        <span aria-hidden="true"></span>
        <span>Task</span>
        <span class="wbs-num wbs-hours">h</span>
        <span class="wbs-pred">Pred</span>
        <span class="wbs-num">Start</span>
        <span class="wbs-num wbs-finish">Finish</span>
        <span class="wbs-gantt">Timeline</span>
      </div>
      <.wbs_node
        :for={row <- @schedule.rows}
        row={row}
        schedule={@schedule}
        progress={@progress}
        explanations={@explanations}
      />
    </div>
    """
  end

  attr :row, :map, required: true
  attr :schedule, :map, required: true
  attr :progress, :map, required: true
  attr :explanations, :map, required: true

  def wbs_node(assigns) do
    ~H"""
    <%= if @row.summary? do %>
      <details
        id={group_id(@row)}
        class="wbs-group"
        open={open?(@progress, @row)}
      >
        <.line
          row={@row}
          schedule={@schedule}
          progress={@progress}
          explanations={@explanations}
        />
        <div>
          <p
            :for={why <- why(@explanations, @row)}
            class="wbs-why"
          >
            {why}
          </p>
          <.wbs_node
            :for={child <- @row.children}
            row={child}
            schedule={@schedule}
            progress={@progress}
            explanations={@explanations}
          />
        </div>
      </details>
    <% else %>
      <.line
        row={@row}
        schedule={@schedule}
        progress={@progress}
        explanations={@explanations}
      />
    <% end %>
    """
  end

  attr :row, :map, required: true
  attr :schedule, :map, required: true
  attr :progress, :map, required: true
  attr :explanations, :map, required: true

  def line(assigns) do
    icon = status(assigns.row, assigns.progress)
    row_state = row_state(assigns.row, assigns.progress, icon)

    assigns =
      assigns
      |> assign(:status, icon)
      |> assign(:row_class, row_class(assigns.row, row_state))

    ~H"""
    <%= if @row.summary? do %>
      <summary
        id={row_id(@row)}
        class={@row_class}
        data-preds={pred_text(@row)}
        data-start={week(@row.start_week)}
        data-finish={week(@row.finish_week)}
      >
        <.cells row={@row} schedule={@schedule} status={@status} />
      </summary>
    <% else %>
      <div
        id={row_id(@row)}
        class={@row_class}
        data-preds={pred_text(@row)}
        data-start={week(@row.start_week)}
        data-finish={week(@row.finish_week)}
      >
        <.cells row={@row} schedule={@schedule} status={@status} />
      </div>
    <% end %>
    """
  end

  attr :row, :map, required: true
  attr :schedule, :map, required: true
  attr :status, :atom, required: true

  def cells(assigns) do
    ~H"""
    <span class="wbs-id">PF-{@row.wbs}</span>
    <.status_button row={@row} status={@status} />
    <span class="wbs-task" style={"padding-left: #{@row.depth * 12}px"}>
      <span :if={@row.summary?} class="wbs-caret" aria-hidden="true">▸</span>
      <span class={[@row.summary? && "font-semibold", @status == :done && "line-through"]}>
        {@row.name}
      </span>
    </span>
    <span class="wbs-num wbs-hours">{@row.hours}</span>
    <span class="wbs-pred">{pred_label(@row)}</span>
    <span class="wbs-num">{week(@row.start_week)}</span>
    <span class="wbs-num wbs-finish">{week(@row.finish_week)}</span>
    <span class="wbs-gantt" aria-hidden="true">
      <span
        class={["wbs-bar", bar_class(@row, @status)]}
        style={bar_style(@row, @schedule)}
      ></span>
    </span>
    """
  end

  attr :row, :map, required: true
  attr :status, :atom, required: true

  def status_button(assigns) do
    ~H"""
    <button
      type="button"
      id={button_id(@row, @status)}
      class={["wbs-status", status_class(@status)]}
      phx-click={click(@row, @status)}
      phx-value-id={@row.skill_id}
      phx-value-skill={@row.skill_id}
      phx-value-topic={@row.topic_key}
      aria-label={aria(@row, @status)}
      aria-pressed={to_string(@status == :done)}
      onclick="event.preventDefault(); event.stopPropagation()"
    >
      <.status_icon status={@status} />
      <span class="sr-only">{action(@status)} {@row.name}</span>
    </button>
    """
  end

  attr :status, :atom, required: true

  def status_icon(%{status: :done} = assigns) do
    ~H"""
    <svg viewBox="0 0 16 16" aria-hidden="true">
      <circle cx="8" cy="8" r="7" fill="currentColor"></circle>
      <path
        d="M4.6 8.2 L7 10.4 L11.4 5.6"
        fill="none"
        stroke="white"
        stroke-width="1.6"
        stroke-linecap="round"
        stroke-linejoin="round"
      >
      </path>
    </svg>
    """
  end

  def status_icon(%{status: :next} = assigns) do
    ~H"""
    <svg viewBox="0 0 16 16" aria-hidden="true">
      <circle cx="8" cy="8" r="6" fill="none" stroke="currentColor" stroke-width="1.5"></circle>
      <path d="M8 2.2 A5.8 5.8 0 0 0 8 13.8 Z" fill="currentColor"></path>
    </svg>
    """
  end

  def status_icon(assigns) do
    ~H"""
    <svg viewBox="0 0 16 16" aria-hidden="true">
      <circle cx="8" cy="8" r="6" fill="none" stroke="currentColor" stroke-width="1.5"></circle>
    </svg>
    """
  end

  defp row_class(row, state) do
    ["wbs-line", row.summary? && "wbs-summary", status_class(state)]
  end

  defp row_state(row, progress, :done), do: if(next_leaf?(row, progress), do: :next, else: :done)
  defp row_state(row, progress, _icon), do: if(next_leaf?(row, progress), do: :next, else: :todo)

  defp open?(%{next: %{skill_id: id}}, %{summary?: true, topic_key: nil, skill_id: id}), do: true
  defp open?(_progress, _row), do: false

  defp status(row, progress) do
    cond do
      done?(row, progress) -> :done
      current?(row, progress) -> :next
      true -> :todo
    end
  end

  defp done?(%{topic_key: nil, skill_id: id}, progress), do: MapSet.member?(progress.done, id)

  defp done?(row, progress) do
    MapSet.member?(progress.done_topics, {row.skill_id, row.topic_key})
  end

  defp current?(row, progress) do
    next_leaf?(row, progress) or summary_of_next?(row, progress) or partial?(row, progress)
  end

  defp next_leaf?(%{topic_key: nil}, _progress), do: false

  defp next_leaf?(row, %{next_topic: %{key: key}, next: %{skill_id: id}}) do
    row.skill_id == id and row.topic_key == key
  end

  defp next_leaf?(_row, _progress), do: false

  defp summary_of_next?(%{summary?: true, topic_key: nil, skill_id: id}, %{next: %{skill_id: id}}) do
    true
  end

  defp summary_of_next?(_row, _progress), do: false

  defp partial?(%{summary?: true, topic_key: nil} = row, progress) do
    not done?(row, progress) and any_topic?(progress, row.skill_id)
  end

  defp partial?(_row, _progress), do: false

  defp any_topic?(progress, skill_id) do
    Enum.any?(progress.done_topics, fn {id, _key} -> id == skill_id end)
  end

  defp click(%{topic_key: nil}, :done), do: "unmark"
  defp click(%{topic_key: nil}, _status), do: "mark_done"
  defp click(_row, :done), do: "unmark_topic"
  defp click(_row, _status), do: "mark_topic"

  defp button_id(%{topic_key: nil, skill_id: id}, :done), do: "unmark-#{id}"
  defp button_id(%{topic_key: nil, skill_id: id}, _status), do: "mark-done-#{id}"
  defp button_id(row, :done), do: "unmark-topic-#{dom(row)}"
  defp button_id(row, _status), do: "mark-topic-#{dom(row)}"

  defp dom(row), do: "#{row.skill_id}-#{String.replace(row.topic_key, "/", "-")}"

  defp group_id(%{topic_key: nil, skill_id: id}), do: "step-#{id}"
  defp group_id(row), do: "group-#{dom(row)}"

  defp row_id(%{topic_key: nil, skill_id: id}), do: "wbs-#{id}"
  defp row_id(row), do: "wbs-#{dom(row)}"

  defp aria(row, :done), do: "Undo #{row.name}"
  defp aria(row, _status), do: "Mark #{row.name} done"

  defp action(:done), do: "Undo"
  defp action(_status), do: "Mark done"

  defp bar_class(%{summary?: true}, :done), do: "is-summary is-done"
  defp bar_class(%{summary?: true}, _status), do: "is-summary"
  defp bar_class(_row, status), do: status_class(status)

  defp status_class(:done), do: "is-done"
  defp status_class(:next), do: "is-next"
  defp status_class(_status), do: "is-todo"

  defp pred_text(row), do: Enum.join(row.predecessors, ", ")
  defp pred_label(%{predecessors: []}), do: "—"
  defp pred_label(row), do: Enum.join(row.predecessors, ", ")

  defp week(number), do: "W#{number}"

  defp why(_explanations, %{topic_key: key}) when is_binary(key), do: []

  defp why(explanations, row) do
    case Map.get(explanations, row.skill_id) do
      nil -> []
      text -> [text]
    end
  end

  defp bar_style(row, schedule) do
    bar = Schedule.bar(row, schedule)
    "left:#{fmt(bar.left)}%;width:#{fmt(bar.width)}%"
  end

  defp fmt(number) do
    number
    |> Float.round(1)
    |> :erlang.float_to_binary(decimals: 1)
  end
end
