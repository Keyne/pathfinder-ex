defmodule PathfinderWeb.PlannerSheet do
  @moduledoc """
  Work-breakdown sheet for the learning path.

  One row per step, in the shape of a project plan: index, status,
  name, hours, predecessors, start, finish, and a compact bar.
  """

  use PathfinderWeb, :html

  alias Pathfinder.Graph
  alias Pathfinder.Schedule
  alias Pathfinder.Topics
  alias Pathfinder.Wikipedia

  attr :path, :map, required: true
  attr :progress, :map, required: true
  attr :explanations, :map, required: true
  attr :expanded, :any, required: true
  attr :depths, :map, required: true
  attr :focus, :any, default: nil
  attr :deepen_reason, :string, default: nil
  attr :deepen_path, :any, default: nil
  attr :deepen_inflight, :any, default: MapSet.new()
  attr :deepen_error, :any, default: nil

  def sheet(assigns) do
    schedule = Schedule.build(assigns.path, Graph.default())
    weeks = max(schedule.total_weeks, 1)

    assigns =
      assigns
      |> assign(:schedule, schedule)
      |> assign(:weeks, weeks)
      |> assign(:now, current_week(schedule, assigns.progress))
      |> assign(:groups, week_groups(weeks))

    ~H"""
    <.focus_panel
      focus={@focus}
      depths={@depths}
      provider={shown_provider(@focus, @depths)}
      reason={shown_reason(@focus, @depths, @deepen_path, @deepen_reason)}
    />
    <div id="wbs-scroll" class="wbs-scroll" phx-hook="DeepenLanded">
      <div
        id="wbs"
        class="wbs"
        style={"--wbs-weeks: #{@weeks}; --wbs-now: #{@now}"}
      >
        <div class="wbs-line wbs-head" role="row">
          <span class="wbs-c1"></span>
          <span class="wbs-c2" aria-hidden="true"></span>
          <span class="wbs-c3"></span>
          <span class="wbs-c4"></span>
          <span class="wbs-c5"></span>
          <span class="wbs-c6"></span>
          <span class="wbs-c7"></span>
          <span class="wbs-gantt wbs-scale">
            <span class="wbs-scale-top">
              <span :for={group <- @groups} style={"flex: #{group.span}"}>{group.label}</span>
            </span>
          </span>
        </div>
        <div class="wbs-line wbs-head" role="row">
          <span class="wbs-c1">WBS</span>
          <span class="wbs-c2" aria-hidden="true"></span>
          <span class="wbs-c3">Task</span>
          <span class="wbs-c4 wbs-num wbs-hours">h</span>
          <span class="wbs-c5 wbs-pred">Pred</span>
          <span class="wbs-c6 wbs-num">Start</span>
          <span class="wbs-c7 wbs-num wbs-finish">Finish</span>
          <span class="wbs-gantt wbs-scale">
            <span class="wbs-scale-bottom">
              <span :for={week <- 1..@weeks} class={week == @now && "is-now"}>W{week}</span>
            </span>
          </span>
        </div>
        <.wbs_node
          :for={row <- @schedule.rows}
          row={row}
          schedule={@schedule}
          progress={@progress}
          explanations={@explanations}
          expanded={@expanded}
          depths={@depths}
          path=""
          deepen_inflight={@deepen_inflight}
          deepen_error={@deepen_error}
        />
      </div>
    </div>
    """
  end

  attr :row, :map, required: true
  attr :schedule, :map, required: true
  attr :progress, :map, required: true
  attr :explanations, :map, required: true
  attr :expanded, :any, required: true
  attr :depths, :map, required: true
  attr :path, :string, required: true
  attr :deepen_inflight, :any, default: MapSet.new()
  attr :deepen_error, :any, default: nil

  def wbs_node(assigns) do
    path = row_path(assigns.row, assigns.path)
    open = open?(assigns.expanded, assigns.row.skill_id, path)
    copy = node_copy(assigns.row, path, assigns.depths)

    assigns =
      assigns
      |> assign(:node_path, path)
      |> assign(:open, open)
      |> assign(:copy, copy)

    ~H"""
    <div id={group_id(@row)} class="wbs-block">
      <.line
        row={@row}
        schedule={@schedule}
        progress={@progress}
        explanations={@explanations}
        path={@node_path}
        open={@open}
        level={level_of(@node_path)}
      />
      <div :if={@open} class="wbs-reveal">
        <p class="wbs-blurb">
          <span class="wbs-level">{level_name(level_of(@node_path))}</span>
          {@copy.summary}
        </p>
        <.wiki_strip links={@copy.links} name={@row.name} />
        <p :if={@copy.sources != []} class="wbs-sources">
          Based on
          <span :for={source <- @copy.sources} class="wbs-source">
            <a
              :if={source.url}
              href={source.url}
              target="_blank"
              rel="noopener noreferrer"
            >
              {source.title}
            </a>
            <span :if={!source.url}>{source.title}</span>
          </span>
        </p>
        <p :if={@copy.detail} class="wbs-detail">{@copy.detail}</p>
        <p :for={why <- why(@explanations, @row)} class="wbs-why">{why}</p>
        <%= if @row.summary? do %>
          <.wbs_node
            :for={child <- @row.children}
            row={child}
            schedule={@schedule}
            progress={@progress}
            explanations={@explanations}
            expanded={@expanded}
            depths={@depths}
            path=""
            deepen_inflight={@deepen_inflight}
            deepen_error={@deepen_error}
          />
        <% else %>
          <.study_node
            :for={{child, index} <- Enum.with_index(@copy.children, 1)}
            node={child}
            index={"#{@row.wbs}.#{index}"}
            skill_id={@row.skill_id}
            path={child_path(@node_path, child)}
            expanded={@expanded}
            depths={@depths}
            deepen_inflight={@deepen_inflight}
            deepen_error={@deepen_error}
          />
          <.deeper_control
            skill_id={@row.skill_id}
            path={@node_path}
            has_children={@copy.children != []}
            inflight={@deepen_inflight}
            error={@deepen_error}
          />
        <% end %>
      </div>
    </div>
    """
  end

  attr :row, :map, required: true
  attr :schedule, :map, required: true
  attr :progress, :map, required: true
  attr :explanations, :map, required: true
  attr :path, :string, required: true
  attr :open, :boolean, required: true
  attr :level, :integer, required: true

  def line(assigns) do
    icon = status(assigns.row, assigns.progress)
    row_state = row_state(assigns.row, assigns.progress, icon)

    assigns =
      assigns
      |> assign(:status, icon)
      |> assign(:row_class, row_class(assigns.row, row_state))
      |> assign(:blurb, topic_blurb(assigns.row))
      |> assign(:links, row_links(assigns.row))

    ~H"""
    <div
      id={row_id(@row)}
      class={@row_class}
      data-preds={pred_text(@row)}
      data-start={week(@row.start_week)}
      data-finish={week(@row.finish_week)}
    >
      <.cells
        row={@row}
        schedule={@schedule}
        status={@status}
        path={@path}
        open={@open}
        level={@level}
        blurb={@blurb}
        links={@links}
      />
    </div>
    """
  end

  attr :row, :map, required: true
  attr :schedule, :map, required: true
  attr :status, :atom, required: true
  attr :path, :string, required: true
  attr :open, :boolean, required: true
  attr :level, :integer, required: true
  attr :blurb, :string, default: nil
  attr :links, :list, default: []

  def cells(assigns) do
    ~H"""
    <span class="wbs-id wbs-c1">PF-{@row.wbs}</span>
    <span class="wbs-c2"><.status_button row={@row} status={@status} /></span>
    <span class="wbs-task wbs-c3" style={"padding-left: #{@row.depth * 12}px"}>
      <button
        type="button"
        id={toggle_id(@row.skill_id, @path)}
        class="wbs-disclosure"
        phx-click="toggle_node"
        phx-value-skill={@row.skill_id}
        phx-value-path={@path}
        aria-expanded={to_string(@open)}
      >
        <span class={["wbs-caret", @open && "is-open"]} aria-hidden="true">▸</span>
        <span class="sr-only">{if @open, do: "Collapse", else: "Expand"} {@row.name}</span>
      </button>
      <span class="wbs-namecol">
        <span class={[@row.summary? && "font-semibold", @status == :done && "line-through"]}>
          {@row.name}
        </span>
        <span :if={@blurb} class="wbs-mini">{@blurb}</span>
        <.wiki_strip :if={not @open} links={@links} name={@row.name} compact />
      </span>
      <span class="wbs-level">{level_name(@level)}</span>
    </span>
    <span class="wbs-num wbs-hours wbs-c4">{@row.hours}</span>
    <span class="wbs-pred wbs-c5">{pred_label(@row)}</span>
    <span class="wbs-num wbs-c6">{week(@row.start_week)}</span>
    <span class="wbs-num wbs-finish wbs-c7">{week(@row.finish_week)}</span>
    <span class="wbs-gantt" aria-hidden="true">
      <span
        :if={@row.predecessors != []}
        class="wbs-link"
        style={link_style(@row, @schedule)}
      ></span>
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

  attr :focus, :any, default: nil
  attr :depths, :map, required: true
  attr :provider, :any, default: nil
  attr :reason, :string, default: nil

  def focus_panel(assigns) do
    ~H"""
    <div :if={@focus} id="wbs-focus" class="wbs-focus">
      <p class="wbs-crumbs">{@focus.breadcrumb}</p>
      <p>
        <span class="wbs-level">{level_name(@focus.level)}</span>
        {@focus.name}
      </p>
      <p :if={@focus.summary} class="wbs-blurb">{@focus.summary}</p>
      <.wiki_strip links={@focus.links} name={@focus.name} />
      <PathfinderWeb.PlannerComponents.provider_badge
        :if={@provider}
        id="deepen-provider"
        provider={@provider}
      />
      <p :if={@reason} id="deepen-reason" class="wbs-blurb">{@reason}</p>
    </div>
    """
  end

  attr :node, :map, required: true
  attr :index, :string, required: true
  attr :skill_id, :integer, required: true
  attr :path, :string, required: true
  attr :expanded, :any, required: true
  attr :depths, :map, required: true
  attr :deepen_inflight, :any, default: MapSet.new()
  attr :deepen_error, :any, default: nil

  def study_node(assigns) do
    copy = content_copy(assigns.node, assigns.skill_id, assigns.path, assigns.depths)
    open = open?(assigns.expanded, assigns.skill_id, assigns.path)
    assigns = assigns |> assign(:copy, copy) |> assign(:open, open)

    ~H"""
    <div class="wbs-block" id={study_id(@skill_id, @path)}>
      <div class="wbs-line wbs-study">
        <span class="wbs-id wbs-c1">PF-{@index}</span>
        <span class="wbs-c2" aria-hidden="true"></span>
        <span class="wbs-task wbs-c3" style={"padding-left: #{study_indent(@path)}px"}>
          <button
            type="button"
            id={toggle_id(@skill_id, @path)}
            class="wbs-disclosure"
            phx-click="toggle_node"
            phx-value-skill={@skill_id}
            phx-value-path={@path}
            aria-expanded={to_string(@open)}
          >
            <span class={["wbs-caret", @open && "is-open"]} aria-hidden="true">▸</span>
            <span class="sr-only">{if @open, do: "Collapse", else: "Expand"} {@node.name}</span>
          </button>
          <span class="wbs-namecol">
            <span>{@node.name}</span>
            <span :if={@node.summary} class="wbs-mini">{@node.summary}</span>
            <.wiki_strip :if={not @open} links={node_links(@node)} name={@node.name} compact />
          </span>
          <span class="wbs-level">{level_name(level_of(@path))}</span>
        </span>
        <span class="wbs-c4"></span>
        <span class="wbs-c5"></span>
        <span class="wbs-c6"></span>
        <span class="wbs-c7"></span>
        <span class="wbs-gantt" aria-hidden="true"></span>
      </div>
      <div :if={@open} class="wbs-reveal">
        <p class="wbs-blurb">
          <span class="wbs-level">{level_name(level_of(@path))}</span>
          {@copy.summary}
        </p>
        <.wiki_strip links={node_links(@node)} name={@node.name} />
        <p :if={@copy.detail} class="wbs-detail">{@copy.detail}</p>
        <.study_node
          :for={{child, index} <- Enum.with_index(@copy.children, 1)}
          node={child}
          index={"#{@index}.#{index}"}
          skill_id={@skill_id}
          path={child_path(@path, child)}
          expanded={@expanded}
          depths={@depths}
          deepen_inflight={@deepen_inflight}
          deepen_error={@deepen_error}
        />
        <.deeper_control
          skill_id={@skill_id}
          path={@path}
          has_children={@copy.children != []}
          inflight={@deepen_inflight}
          error={@deepen_error}
        />
      </div>
    </div>
    """
  end

  attr :skill_id, :integer, required: true
  attr :path, :string, required: true
  attr :has_children, :boolean, required: true
  attr :inflight, :any, required: true
  attr :error, :any, default: nil

  def deeper_control(assigns) do
    pending = pending?(assigns.inflight, assigns.skill_id, assigns.path)
    message = error_text(assigns.error, assigns.skill_id, assigns.path)

    assigns =
      assigns
      |> assign(:pending, pending)
      |> assign(:message, message)
      |> assign(:button_id, deeper_id(assigns.skill_id, assigns.path))

    ~H"""
    <button
      :if={not @has_children and level_of(@path) < 6 and not @pending}
      type="button"
      id={@button_id}
      class="wbs-deeper"
      phx-click="go_deeper"
      phx-value-skill={@skill_id}
      phx-value-path={@path}
      phx-disable-with="Asking the LLM…"
    >
      Go deeper
    </button>
    <button
      :if={@pending}
      type="button"
      id={@button_id}
      class="wbs-deeper is-waiting"
      disabled
      aria-busy="true"
    >
      <span class="wbs-spin" aria-hidden="true"></span>
      Asking the LLM…
      <span id={"elapsed-#{@button_id}"} phx-hook="Elapsed" class="wbs-elapsed"></span>
    </button>
    <div :if={@pending} class="wbs-skeleton" aria-hidden="true">
      <span></span><span></span><span></span>
    </div>
    <p :if={@message} id={"deepen-error-#{@button_id}"} class="wbs-deeper-error">
      {@message}
      <button
        type="button"
        class="wbs-deeper"
        phx-click="go_deeper"
        phx-value-skill={@skill_id}
        phx-value-path={@path}
        phx-value-retry="1"
      >
        Retry
      </button>
    </p>
    """
  end

  defp pending?(inflight, skill_id, path) do
    MapSet.member?(inflight || MapSet.new(), {skill_id, path})
  end

  defp error_text(%{skill_id: skill_id, path: path, text: text}, skill_id, path)
       when is_binary(text) and text != "" do
    text
  end

  defp error_text(_error, _skill_id, _path), do: nil

  defp shown_provider(nil, _depths), do: nil

  defp shown_provider(focus, depths) do
    case Map.get(depths, {focus.skill_id, focus.path}) do
      %{provider: provider} = level ->
        if generated_visible?(focus, level), do: provider, else: nil

      _other ->
        nil
    end
  end

  defp shown_reason(focus, depths, {skill_id, path}, reason) do
    if shown_provider(focus, depths) && focus.skill_id == skill_id && focus.path == path do
      reason
    end
  end

  defp shown_reason(_focus, _depths, _target, _reason), do: nil

  defp generated_visible?(%{path: ""}, _level), do: false

  defp generated_visible?(focus, level) do
    case find_topic(focus.skill_id, focus.path) do
      %{topics: topics} when is_list(topics) and topics != [] ->
        false

      _node ->
        children = level.children || []
        detail = level.detail
        children != [] or (is_binary(detail) and detail != "")
    end
  end

  attr :links, :list, default: []
  attr :name, :string, required: true
  attr :compact, :boolean, default: false

  def wiki_strip(assigns) do
    assigns = assign(assigns, :shown, shown_links(assigns.links, assigns.name))

    ~H"""
    <span class={["wiki-row", @compact && "is-compact"]} aria-label="Wikipedia">
      <a
        :for={link <- @shown}
        class="wiki-card"
        href={link.url}
        target="_blank"
        rel="noopener noreferrer"
      >
        <.wiki_mark />
        <span class="wiki-copy">
          <span class="wiki-title">{link.title}</span>
          <span :if={not @compact && link.extract} class="wiki-extract">{link.extract}</span>
        </span>
      </a>
    </span>
    """
  end

  def wiki_mark(assigns) do
    ~H"""
    <svg class="wiki-mark" viewBox="0 0 16 16" aria-hidden="true">
      <circle cx="8" cy="8" r="6.2" fill="none" stroke="currentColor" stroke-width="1.2"></circle>
      <path
        d="M3.3 5.4 L5.3 11 L8 6.5 L10.7 11 L12.7 5.4"
        fill="none"
        stroke="currentColor"
        stroke-width="1.2"
        stroke-linecap="round"
        stroke-linejoin="round"
      >
      </path>
    </svg>
    """
  end

  defp shown_links(links, name) do
    case Enum.filter(link_list(links), &wikipedia_link?/1) do
      [] -> [Wikipedia.search_link(name)]
      kept -> kept
    end
  end

  defp wikipedia_link?(%{url: url}) when is_binary(url) do
    String.starts_with?(url, "https://en.wikipedia.org/wiki/")
  end

  defp wikipedia_link?(%{"url" => url}) when is_binary(url) do
    String.starts_with?(url, "https://en.wikipedia.org/wiki/")
  end

  defp wikipedia_link?(_link), do: false

  defp row_links(%{topic_key: nil, skill_id: id}), do: Topics.skill_links(id)

  defp row_links(row) do
    case find_topic(row.skill_id, row.topic_key) do
      nil -> []
      node -> node.links
    end
  end

  defp node_links(nil), do: []

  defp node_links(node) do
    link_list(Map.get(node, :links) || Map.get(node, "links"))
  end

  defp link_list(links) when is_list(links) do
    Enum.flat_map(links, fn
      %{title: title, url: url} = link when is_binary(title) and is_binary(url) ->
        [%{title: title, url: url, extract: Map.get(link, :extract)}]

      %{"title" => title, "url" => url} = link when is_binary(title) and is_binary(url) ->
        [%{title: title, url: url, extract: link["extract"]}]

      _other ->
        []
    end)
  end

  defp link_list(_links), do: []

  defp row_class(row, state) do
    ["wbs-line", row.summary? && "wbs-summary", status_class(state)]
  end

  defp row_state(row, progress, :done), do: if(next_leaf?(row, progress), do: :next, else: :done)
  defp row_state(row, progress, _icon), do: if(next_leaf?(row, progress), do: :next, else: :todo)

  defp open?(expanded, skill_id, path) do
    MapSet.member?(expanded || MapSet.new(), "#{skill_id}:#{path}")
  end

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

  defp topic_blurb(%{topic_key: nil}), do: nil

  defp topic_blurb(row) do
    case find_topic(row.skill_id, row.topic_key) do
      nil -> nil
      node -> node.summary
    end
  end

  defp node_copy(%{topic_key: nil, skill_id: id}, _path, depths) do
    cached = Map.get(depths, {id, ""})

    %{
      summary: Topics.skill_summary(id),
      detail: cached_detail(cached) || Topics.skill_detail(id),
      links: Topics.skill_links(id),
      sources: Topics.skill_sources(id),
      children: []
    }
  end

  defp node_copy(row, path, depths) do
    node = find_topic(row.skill_id, path)
    cached = Map.get(depths, {row.skill_id, path})

    %{
      summary: (node && node.summary) || row.name,
      detail: cached_detail(cached) || (node && node.detail),
      links: node_links(node),
      sources: [],
      children: topic_children(node, cached)
    }
  end

  defp content_copy(node, skill_id, path, depths) do
    cached = Map.get(depths, {skill_id, path})

    %{
      summary: Map.get(node, :summary),
      detail: cached_detail(cached) || Map.get(node, :detail),
      children: topic_children(node, cached)
    }
  end

  defp topic_children(%{topics: topics}, _cached) when is_list(topics) and topics != [] do
    topics
  end

  defp topic_children(_node, cached), do: cached_children(cached)

  defp cached_children(nil), do: []

  defp cached_children(%{children: children}) when is_list(children) do
    Enum.map(children, fn child ->
      %{
        name: child["name"] || child[:name],
        summary: child["summary"] || child[:summary],
        detail: child["detail"] || child[:detail],
        slug: child["slug"] || child[:slug],
        links: link_list(child["links"] || child[:links]),
        topics: []
      }
    end)
  end

  defp cached_detail(%{detail: detail}) when is_binary(detail) and detail != "", do: detail
  defp cached_detail(_cached), do: nil

  defp find_topic(skill_id, path) do
    Topics.tree(skill_id)
    |> walk_slugs(String.split(path, "/", trim: true))
  end

  defp walk_slugs(nodes, [slug]) do
    Enum.find(nodes, &(&1.slug == slug))
  end

  defp walk_slugs(nodes, [slug | rest]) do
    case Enum.find(nodes, &(&1.slug == slug)) do
      nil -> nil
      node -> walk_slugs(node.topics, rest)
    end
  end

  defp walk_slugs(_nodes, _), do: nil

  defp child_path(path, child) do
    slug = Map.get(child, :slug) || Map.get(child, "slug")
    if path == "", do: slug, else: path <> "/" <> slug
  end

  defp row_path(%{topic_key: nil}, _parent), do: ""
  defp row_path(%{topic_key: key}, _parent), do: key

  defp level_of(""), do: 1
  defp level_of(path), do: length(String.split(path, "/", trim: true)) + 1

  defp study_indent(path) do
    extra = min(max(level_of(path) - 2, 0), 3) * 6
    12 + extra
  end

  defp level_name(1), do: "Overview"
  defp level_name(2), do: "Concepts"
  defp level_name(3), do: "Details"
  defp level_name(_level), do: "Deep dive"

  defp toggle_id(skill_id, ""), do: "toggle-#{skill_id}"
  defp toggle_id(skill_id, path), do: "toggle-#{skill_id}-#{dom_path(path)}"

  defp deeper_id(skill_id, path), do: "go-deeper-#{skill_id}-#{dom_path(path)}"
  defp study_id(skill_id, path), do: "study-#{skill_id}-#{dom_path(path)}"
  defp dom_path(path), do: String.replace(path, "/", "-")

  defp current_week(schedule, %{next_topic: %{index: index}}) when is_binary(index) do
    find_week(schedule.rows, index) || 1
  end

  defp current_week(_schedule, _progress), do: 1

  defp find_week(rows, index) do
    Enum.find_value(rows, fn row ->
      if row.wbs == index, do: row.start_week, else: find_week(row.children, index)
    end)
  end

  defp week_groups(total) do
    1..max(total, 1)
    |> Enum.chunk_every(4)
    |> Enum.map(fn weeks ->
      %{label: "W#{hd(weeks)}–#{List.last(weeks)}", span: length(weeks)}
    end)
  end

  defp link_style(row, schedule) do
    bar = Schedule.bar(row, schedule)
    "left:0;width:#{fmt(bar.left)}%"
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
