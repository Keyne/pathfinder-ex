defmodule PathfinderWeb.PlannerLive do
  @moduledoc """
  One page for the profile, the gap, the path, and progress.

  The agent buttons call `Pathfinder.LLM.Router`. The badge on the page
  names Grok, Ollama, or the deterministic fallback.
  """

  use PathfinderWeb, :live_view

  alias Pathfinder.Books
  alias Pathfinder.Catalog
  alias Pathfinder.Learners
  alias Pathfinder.Learners.Learner
  alias Pathfinder.LLM.Prompt
  alias Pathfinder.LLM.Reason
  alias Pathfinder.LLM.Router
  alias Pathfinder.LLM.Usage
  alias Pathfinder.Planning
  alias Pathfinder.Subjects
  alias Pathfinder.Suggestions
  alias Pathfinder.Topics
  alias Pathfinder.Topics.Cache
  alias Pathfinder.Wikipedia
  alias PathfinderWeb.BookSession

  @impl true
  def mount(params, _session, socket) do
    learner = Learners.for_tenant!(socket.assigns.current_tenant)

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
      |> assign(:token_last, nil)
      |> assign(:token_session, empty_tokens())
      |> assign(:demo_note, nil)
      |> assign(:expanded, nil)
      |> assign(:focus, nil)
      |> assign(:depths, %{})
      |> assign(:deepen_reason, nil)
      |> assign(:deepen_path, nil)
      |> assign(:deepen_error, nil)
      |> assign(:deepen_inflight, MapSet.new())
      |> assign(:target_query, "")
      |> assign(:target_suggestions, target_suggestions(""))
      |> assign_state(learner)
      |> BookSession.mount_assigns(learner)
      |> maybe_open_requested_book(params)

    {:ok, socket}
  end

  defp maybe_open_requested_book(socket, %{"book_id" => id}) do
    with {book_id, ""} <- Integer.parse(id),
         {:ok, book} <- Books.open_for_tenant(socket.assigns.current_tenant.id, book_id) do
      socket
      |> assign(:view_mode, :book)
      |> BookSession.put_book(book)
    else
      _ -> socket
    end
  end

  defp maybe_open_requested_book(socket, _params), do: socket

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} current_tenant={@current_tenant}>
      <div class="space-y-6">
        <div>
          <h1 class="pf-page-title">Learning path</h1>
          <nav aria-label="Planner sections" class="pf-section-nav">
            <a class="pf-nav-chip" href="#skill-profile">1 Profile</a>
            <a class="pf-nav-chip" href="#gap-analysis">2 Gap</a>
            <a class="pf-nav-chip" href="#book-reader">3 Book</a>
            <a class="pf-nav-chip" href="#learning-path">Timeline</a>
            <a class="pf-nav-chip" href="#progress">4 Progress</a>
            <a class="pf-nav-chip" href="#agent">5 Agent</a>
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
          goal_form={@goal_form}
          skill_options={@skill_options}
          target_query={@target_query}
          target_suggestions={@target_suggestions}
          note={@learner.goal_note}
          agent_busy={@agent_busy}
        />

        <PathfinderWeb.BookComponents.reader
          book={@book}
          nodes={@book_nodes}
          flat={@book_flat}
          articles={@book_articles}
          current={@book_current}
          filter={@book_filter}
          index_open={@index_open}
          library_open={@library_open}
          books={@books}
          progress={@book_progress}
          prev={@book_prev}
          next={@book_next}
          busy={@book_busy}
          expand_level={@book_expand_level}
          error={@book_error}
          provider={@book_provider}
          export_text={@export_text}
          view_mode={@view_mode}
          tenant={@current_tenant}
        />

        <div id="timeline-view" class={@view_mode != :timeline && "is-hidden"}>
          <PathfinderWeb.PlannerComponents.path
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
        </div>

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
          token_last={@token_last}
          token_session={@token_session}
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

  def handle_event("sync_goal", %{"learner" => params}, socket) do
    changeset = Learner.changeset(socket.assigns.learner, params)
    {:noreply, assign(socket, :goal_form, to_form(changeset, as: :learner))}
  end

  def handle_event("add_skill", %{"skill" => params}, socket) do
    with {:ok, skill_id} <- skill_id_from(params),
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
      learner = Learners.load_demo!(socket.assigns.learner) |> Planning.sync()

      socket =
        socket
        |> assign(:suggestion, nil)
        |> assign(:suggestion_provider, nil)
        |> assign(:review, nil)
        |> assign(:order_result, nil)
        |> assign(:skip_results, %{})
        |> assign(:fallback_reason, nil)
        |> assign(:answered_by, nil)
        |> assign(:token_last, nil)
        |> assign(:token_session, empty_tokens())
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

  def handle_event("suggest_target", %{"target" => params}, socket) do
    query = params["subject"] || ""

    {:noreply,
     socket
     |> assign(:target_query, query)
     |> assign(:target_suggestions, target_suggestions(query))
     |> assign(:target_form, to_form(%{"subject" => query}, as: :target))}
  end

  def handle_event("pick_target", %{"subject" => subject}, socket) do
    {:noreply,
     socket
     |> assign(:target_query, subject)
     |> assign(:target_suggestions, target_suggestions(subject))
     |> assign(:target_form, to_form(%{"subject" => subject}, as: :target))}
  end

  def handle_event("add_target", %{"target" => params}, socket) do
    subject = String.trim(params["subject"] || socket.assigns.target_query || "")

    cond do
      busy?(socket) ->
        {:noreply, socket}

      skill = catalog_target(params, subject) ->
        case Learners.put_target(socket.assigns.learner, skill.id) do
          {:ok, learner} ->
            {:noreply, socket |> clear_target_query() |> sync_plan(learner)}

          {:error, _changeset} ->
            {:noreply, put_flash(socket, :error, "That subject could not be added to the goal.")}
        end

      subject != "" ->
        {:noreply, resolve_subject(socket, subject)}

      true ->
        {:noreply, put_flash(socket, :error, "Type a subject to add to the goal.")}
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
    {:noreply, assign_progress(socket, learner)}
  end

  def handle_event("unmark", %{"id" => id}, socket) do
    {:ok, skill_id} = int(id)
    {:ok, learner} = Learners.unmark(socket.assigns.learner, skill_id)
    {:noreply, assign_progress(socket, learner)}
  end

  def handle_event("mark_topic", %{"skill" => skill, "topic" => topic}, socket) do
    {:ok, skill_id} = int(skill)

    case Learners.mark_topic(socket.assigns.learner, skill_id, topic) do
      {:ok, learner} ->
        {:noreply, assign_progress(socket, learner)}

      {:error, :unknown_topic} ->
        {:noreply, put_flash(socket, :error, "That subtopic is not on this skill.")}
    end
  end

  def handle_event("unmark_topic", %{"skill" => skill, "topic" => topic}, socket) do
    {:ok, skill_id} = int(skill)

    case Learners.unmark_topic(socket.assigns.learner, skill_id, topic) do
      {:ok, learner} ->
        {:noreply, assign_progress(socket, learner)}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "That subtopic could not be reopened.")}
    end
  end

  def handle_event("toggle_node", %{"skill" => skill, "path" => path}, socket) do
    {:ok, skill_id} = int(skill)
    key = node_key(skill_id, path)
    expanded = socket.assigns.expanded || MapSet.new()

    expanded =
      if MapSet.member?(expanded, key) do
        MapSet.delete(expanded, key)
      else
        expanded |> MapSet.put(key) |> expand_ancestors(skill_id, path)
      end

    {:noreply,
     socket
     |> assign(:expanded, expanded)
     |> assign(:focus, focus_for(skill_id, path))}
  end

  def handle_event("select_node", %{"skill" => skill, "path" => path}, socket) do
    {:ok, skill_id} = int(skill)
    expanded = socket.assigns.expanded || MapSet.new()

    {:noreply,
     socket
     |> assign(:expanded, expand_ancestors(expanded, skill_id, path))
     |> assign(:focus, focus_for(skill_id, path))}
  end

  def handle_event("go_deeper", %{"skill" => skill, "path" => path} = params, socket) do
    {:ok, skill_id} = int(skill)
    key = {skill_id, path}
    retry? = params["retry"] == "1"

    cond do
      inflight?(socket, key) ->
        {:noreply, socket}

      not retry? && Cache.get(skill_id, path) ->
        {:noreply, open_cached(socket, skill_id, path)}

      true ->
        {:noreply, start_deepen(socket, skill_id, path)}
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

  def handle_event("set_view", %{"mode" => "timeline"}, socket) do
    {:noreply, assign(socket, :view_mode, :timeline)}
  end

  def handle_event("set_view", _params, socket) do
    {:noreply, assign(socket, :view_mode, :book)}
  end

  def handle_event("toggle_library", _params, socket) do
    {:noreply, assign(socket, :library_open, not socket.assigns.library_open)}
  end

  def handle_event("toggle_index", _params, socket) do
    {:noreply, assign(socket, :index_open, not socket.assigns.index_open)}
  end

  def handle_event("filter_book", %{"filter" => filter}, socket) do
    {:noreply, assign(socket, :book_filter, filter)}
  end

  def handle_event("select_book_node", %{"path" => path}, socket) do
    {:noreply, BookSession.select(socket, path)}
  end

  def handle_event("open_book", %{"id" => id}, socket) do
    {:ok, book_id} = int(id)

    case Books.open_for_tenant(socket.assigns.current_tenant.id, book_id) do
      {:ok, book} ->
        {:noreply,
         socket
         |> assign(:library_open, false)
         |> assign(:view_mode, :book)
         |> BookSession.put_book(book)
         |> assign(:books, Books.list_for_tenant(socket.assigns.current_tenant.id))}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "That book could not be opened.")}
    end
  end

  def handle_event("toggle_bookmark", _params, socket) do
    {:noreply, curate(socket, &Books.toggle_bookmark(&1, &2))}
  end

  def handle_event("toggle_read", _params, socket) do
    current = socket.assigns.book_current
    read? = current && current.read
    {:noreply, curate(socket, fn book, path -> Books.set_read(book, path, not read?) end)}
  end

  def handle_event("save_notes", %{"notes" => notes}, socket) do
    {:noreply, curate(socket, fn book, path -> Books.put_notes(book, path, notes) end)}
  end

  def handle_event("save_curated", %{"curated_text" => text}, socket) do
    {:noreply, curate(socket, fn book, path -> Books.put_curated(book, path, text) end)}
  end

  def handle_event("expand_book", params, socket) do
    level = if params["level"] == "3", do: 3, else: 2

    if socket.assigns.book_busy or is_nil(socket.assigns.book_current) do
      {:noreply, socket}
    else
      {:noreply, start_expand(socket, level)}
    end
  end

  def handle_event("publish_book", _params, socket) do
    {:noreply, set_book_published(socket, true)}
  end

  def handle_event("unpublish_book", _params, socket) do
    {:noreply, set_book_published(socket, false)}
  end

  def handle_event("export_book", params, socket) do
    filter = params["filter"] || "all"

    case socket.assigns.book do
      nil ->
        {:noreply, socket}

      book ->
        {:noreply, assign(socket, :export_text, Books.markdown(book, filter))}
    end
  end

  def handle_event("copy_markdown", _params, socket) do
    {:noreply, push_event(socket, "copy-markdown", %{text: socket.assigns.export_text || ""})}
  end

  def handle_event("close_export", _params, socket) do
    {:noreply, assign(socket, :export_text, nil)}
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

  def handle_async({:deepen, skill_id, path}, {:ok, result}, socket) do
    socket =
      socket
      |> drop_inflight({skill_id, path})
      |> assign(:deepen_target, {skill_id, path})

    {:noreply, apply_agent(socket, :deepen, result)}
  end

  def handle_async(:book_expand, {:ok, result}, socket) do
    level = socket.assigns.book_expand_level || 2
    socket = BookSession.apply_expand(socket, result)

    socket =
      if socket.assigns.book_error do
        socket
      else
        push_event(socket, "book-landed", %{id: "book-article-#{level}"})
      end

    {:noreply, socket}
  end

  def handle_async(:book_expand, {:exit, reason}, socket) do
    {:noreply, BookSession.apply_expand(socket, {:error, {:exit, reason}})}
  end

  def handle_async({:deepen, skill_id, path}, {:exit, reason}, socket) do
    socket =
      socket
      |> drop_inflight({skill_id, path})
      |> assign(:deepen_error, %{
        skill_id: skill_id,
        path: path,
        text: Reason.deepen({:exit, reason})
      })

    {:noreply, socket}
  end

  defp start_deepen(socket, skill_id, path) do
    key = {skill_id, path}
    opts = router_opts(socket)
    request = deepen_request(skill_id, path)

    socket
    |> assign(:deepen_inflight, MapSet.put(socket.assigns.deepen_inflight, key))
    |> assign(:deepen_target, key)
    |> assign(:deepen_error, nil)
    |> start_async({:deepen, skill_id, path}, fn -> run_deepen(request, opts) end)
  end

  defp run_deepen(request, opts) do
    case Router.complete(request, opts) do
      {:ok, %{data: data} = result} ->
        children = attach_links(data.children, result.provider)
        {:ok, %{result | data: %{data | children: children}}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp inflight?(socket, key), do: MapSet.member?(socket.assigns.deepen_inflight, key)

  defp drop_inflight(socket, key) do
    assign(socket, :deepen_inflight, MapSet.delete(socket.assigns.deepen_inflight, key))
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
      |> record_tokens(:resolve_goal, result)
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
    |> record_tokens(:explain_steps, result)
    |> assign_state(learner)
  end

  defp apply_agent(socket, :suggest, {:ok, %{provider: provider, data: data} = result}) do
    socket
    |> assign(:suggestion, data)
    |> assign(:suggestion_provider, provider)
    |> assign(:fallback_reason, Reason.text(provider, result[:reason]))
    |> assign(:answered_by, provider)
    |> record_tokens(:suggest, result)
    |> assign(:order_result, nil)
    |> assign(:skip_results, %{})
    |> refresh_review()
  end

  defp apply_agent(socket, :deepen, {:ok, %{provider: provider, data: data} = result}) do
    {skill_id, path} = socket.assigns.deepen_target

    children = data.children
    note = Reason.text(provider, result[:reason])

    case Cache.put(skill_id, path, data.detail, children, provider) do
      {:ok, _level} ->
        socket
        |> assign(:deepen_reason, note)
        |> assign(:deepen_path, {skill_id, path})
        |> assign(:deepen_error, error_note(skill_id, path, note))
        |> record_tokens(:deepen, result)
        |> assign(:depths, load_depths(socket))
        |> open_node(skill_id, path)
        |> push_event("deepen-landed", %{id: landed_id(skill_id, path, children)})

      {:error, _changeset} ->
        assign(socket, :deepen_error, %{
          skill_id: skill_id,
          path: path,
          text: Reason.deepen(:save)
        })
    end
  end

  defp apply_agent(socket, :deepen, {:error, reason}) do
    {skill_id, path} = socket.assigns.deepen_target

    assign(socket, :deepen_error, %{
      skill_id: skill_id,
      path: path,
      text: Reason.deepen(reason)
    })
  end

  defp apply_agent(socket, _kind, {:error, _reason}) do
    put_flash(socket, :error, "The agent could not finish that request. Nothing was changed.")
  end

  defp error_note(_skill_id, _path, nil), do: nil

  defp error_note(skill_id, path, text) do
    %{skill_id: skill_id, path: path, text: text}
  end

  defp landed_id(skill_id, path, [%{slug: slug} | _]) do
    child = if path == "", do: slug, else: path <> "/" <> slug
    "study-#{skill_id}-#{String.replace(child, "/", "-")}"
  end

  defp landed_id(skill_id, path, _children) do
    "go-deeper-#{skill_id}-#{String.replace(path, "/", "-")}"
  end

  defp attach_links(children, :fallback) do
    Enum.map(children, &Map.put(&1, :links, [Wikipedia.search_link(&1.name)]))
  end

  defp attach_links(children, _provider) do
    Wikipedia.attach_links(children)
  end

  defp record_tokens(socket, operation, result) do
    last = %{
      operation: operation,
      provider: result.provider,
      usage: result[:usage]
    }

    session = add_session(socket.assigns.token_session, last)
    socket |> assign(:token_last, last) |> assign(:token_session, session)
  end

  defp add_session(session, %{provider: :fallback}) do
    %{session | calls: session.calls + 1, fallbacks: session.fallbacks + 1}
  end

  defp add_session(session, %{usage: usage}) do
    usage = usage || Usage.empty()

    %{
      session
      | calls: session.calls + 1,
        prompt_tokens: add_token(session.prompt_tokens, usage.prompt_tokens),
        completion_tokens: add_token(session.completion_tokens, usage.completion_tokens),
        total_tokens: add_token(session.total_tokens, usage.total_tokens),
        missing: session.missing + missing_usage(usage)
    }
  end

  defp missing_usage(usage) do
    if Usage.present?(usage), do: 0, else: 1
  end

  defp add_token(nil, nil), do: nil
  defp add_token(nil, n) when is_integer(n), do: n
  defp add_token(n, nil) when is_integer(n), do: n
  defp add_token(a, b) when is_integer(a) and is_integer(b), do: a + b

  defp empty_tokens do
    %{
      calls: 0,
      fallbacks: 0,
      missing: 0,
      prompt_tokens: nil,
      completion_tokens: nil,
      total_tokens: nil
    }
  end

  defp assign_progress(socket, learner) do
    view = Planning.present(learner)

    socket
    |> assign(:learner, view.learner)
    |> assign(:path, view.path)
    |> assign(:progress, view.progress)
    |> assign(:explanations, Learners.explanations_map(view.learner))
    |> assign(:gap_skills, view.gap_skills)
    |> refresh_review()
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
    |> assign(:target_form, target_form(socket.assigns[:target_query] || ""))
    |> assign(:skill_options, skill_options())
    |> assign(:target_suggestions, target_suggestions(socket.assigns[:target_query] || ""))
    |> assign(:level_options, level_options())
    |> refresh_review()
    |> sync_outline()
    |> sync_book()
  end

  defp sync_book(socket) do
    if socket.assigns[:learner] do
      BookSession.sync(socket, socket.assigns.learner, socket.assigns.path)
    else
      socket
    end
  end

  defp start_expand(socket, level) do
    opts = router_opts(socket)
    request = BookSession.expand_request(socket, level)

    socket
    |> assign(:book_busy, true)
    |> assign(:book_expand_level, level)
    |> assign(:book_error, nil)
    |> start_async(:book_expand, fn -> BookSession.run_expand(request, opts) end)
  end

  defp curate(socket, fun) do
    book = socket.assigns.book
    current = socket.assigns.book_current

    if book && current do
      fun.(book, current.path)
      BookSession.put_book(socket, owned_book(socket, book))
    else
      socket
    end
  end

  defp owned_book(socket, book) do
    Books.get_for_tenant(socket.assigns.current_tenant.id, book.id) || book
  end

  defp set_book_published(socket, published?) do
    case socket.assigns.book do
      nil ->
        socket

      book ->
        case Books.set_published(socket.assigns.current_tenant.id, book.id, published?) do
          {:ok, updated} ->
            socket
            |> BookSession.put_book(updated)
            |> assign(:books, Books.list_for_tenant(socket.assigns.current_tenant.id))

          {:error, _} ->
            put_flash(socket, :error, "Could not update publishing.")
        end
    end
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

  defp sync_outline(socket) do
    ids = Enum.map(socket.assigns.path.steps, & &1.skill_id)

    socket
    |> assign(:depths, Cache.map_for(ids))
    |> keep_expanded(ids)
  end

  defp keep_expanded(socket, ids) do
    same_path = socket.assigns[:path_ids] == ids and match?(%MapSet{}, socket.assigns[:expanded])
    base = if same_path, do: socket.assigns.expanded, else: MapSet.new()
    next_id = next_skill_id(socket.assigns.progress)

    open =
      base
      |> drop_finished_skills(socket)
      |> open_next(next_id)

    socket
    |> assign(:path_ids, ids)
    |> assign(:expanded, open)
    |> maybe_keep_focus(same_path, next_id)
  end

  defp next_skill_id(%{next: %{skill_id: id}}), do: id
  defp next_skill_id(_progress), do: nil

  defp drop_finished_skills(open, socket) do
    Enum.reduce(socket.assigns.path.steps, open, fn step, acc ->
      if MapSet.member?(socket.assigns.progress.done, step.skill_id) do
        MapSet.delete(acc, node_key(step.skill_id, ""))
      else
        acc
      end
    end)
  end

  defp open_next(open, nil), do: open
  defp open_next(open, skill_id), do: MapSet.put(open, node_key(skill_id, ""))

  defp maybe_keep_focus(socket, true, _next_id), do: socket

  defp maybe_keep_focus(socket, false, next_id) do
    focus = if next_id, do: focus_for(next_id, ""), else: nil
    assign(socket, :focus, focus)
  end

  defp expand_ancestors(expanded, skill_id, path) do
    Enum.reduce(ancestor_keys(skill_id, path), expanded, &MapSet.put(&2, &1))
  end

  defp ancestor_keys(_skill_id, ""), do: []

  defp ancestor_keys(skill_id, path) do
    parts = String.split(path, "/", trim: true)

    prefixes =
      parts
      |> Enum.drop(-1)
      |> Enum.scan(fn slug, parent -> parent <> "/" <> slug end)

    [node_key(skill_id, "") | Enum.map(prefixes, &node_key(skill_id, &1))]
  end

  defp load_depths(socket) do
    ids = Enum.map(socket.assigns.path.steps, & &1.skill_id)
    Cache.map_for(ids)
  end

  defp open_cached(socket, skill_id, path) do
    level = Cache.get(skill_id, path)

    socket
    |> assign(:deepen_reason, Reason.text(provider_atom(level.provider), nil))
    |> assign(:deepen_path, {skill_id, path})
    |> assign(:deepen_error, nil)
    |> assign(:depths, load_depths(socket))
    |> open_node(skill_id, path)
  end

  defp open_node(socket, skill_id, path) do
    key = node_key(skill_id, path)

    expanded =
      (socket.assigns.expanded || MapSet.new())
      |> MapSet.put(key)
      |> expand_ancestors(skill_id, path)

    socket
    |> assign(:expanded, expanded)
    |> assign(:focus, focus_for(skill_id, path))
  end

  defp deepen_request(skill_id, path) do
    node = outline_node(skill_id, path)
    ancestors = ancestor_names(skill_id, path)
    siblings = sibling_names(skill_id, path)

    %{
      purpose: :deepen,
      prompt:
        Prompt.deepen(%{
          skill: Catalog.fetch!(skill_id).name,
          breadcrumb: breadcrumb(skill_id, path),
          summary: node.summary || node.name,
          depth: level_of(path) + 1,
          ancestors: ancestors,
          siblings: siblings
        }),
      node_name: node.name,
      depth: level_of(path),
      forbidden: Enum.uniq(ancestors ++ siblings)
    }
  end

  defp focus_for(skill_id, path) do
    node = outline_node(skill_id, path)

    %{
      skill_id: skill_id,
      path: path,
      name: node.name,
      summary: node.summary,
      links: node.links,
      breadcrumb: breadcrumb(skill_id, path),
      level: level_of(path)
    }
  end

  defp node_key(skill_id, path), do: "#{skill_id}:#{path}"

  defp level_of(""), do: 1
  defp level_of(path), do: length(String.split(path, "/", trim: true)) + 1

  defp breadcrumb(skill_id, "") do
    Catalog.fetch!(skill_id).name
  end

  defp breadcrumb(skill_id, path) do
    names =
      path
      |> String.split("/", trim: true)
      |> Enum.reduce({[], ""}, fn slug, {names, parent} ->
        name =
          case lookup_child(skill_id, parent, slug) do
            nil -> slug
            node -> field(node, :name)
          end

        {names ++ [name], join_path(parent, slug)}
      end)
      |> elem(0)

    Enum.join([Catalog.fetch!(skill_id).name | names], " / ")
  end

  defp ancestor_names(skill_id, path) do
    breadcrumb(skill_id, path) |> String.split(" / ")
  end

  defp sibling_names(_skill_id, ""), do: []

  defp sibling_names(skill_id, path) do
    parent = parent_path(path)
    slug = path |> String.split("/") |> List.last()

    skill_id
    |> children_of(parent)
    |> Enum.reject(&(field(&1, :slug) == slug))
    |> Enum.map(&field(&1, :name))
    |> Enum.filter(&is_binary/1)
  end

  defp outline_node(skill_id, "") do
    %{
      name: Catalog.fetch!(skill_id).name,
      summary: Topics.skill_summary(skill_id) || Catalog.fetch!(skill_id).name,
      links: Topics.skill_links(skill_id)
    }
  end

  defp outline_node(skill_id, path) do
    parent = parent_path(path)
    slug = path |> String.split("/") |> List.last()

    case lookup_child(skill_id, parent, slug) do
      nil ->
        %{name: slug, summary: path, links: []}

      node ->
        %{
          name: field(node, :name),
          summary: field(node, :summary) || field(node, :name),
          links: link_list(field(node, :links))
        }
    end
  end

  defp lookup_child(skill_id, parent_path, slug) do
    case Enum.find(curated_children(skill_id, parent_path), &(field(&1, :slug) == slug)) do
      nil ->
        case Cache.get(skill_id, parent_path) do
          %{children: children} when is_list(children) ->
            Enum.find(children, &(field(&1, :slug) == slug))

          _other ->
            nil
        end

      node ->
        node
    end
  end

  defp curated_children(skill_id, "") do
    Topics.tree(skill_id)
  end

  defp curated_children(skill_id, parent_path) do
    case walk_topics(Topics.tree(skill_id), String.split(parent_path, "/", trim: true)) do
      %{topics: topics} when is_list(topics) -> topics
      _other -> []
    end
  end

  defp children_of(skill_id, parent_path) do
    case curated_children(skill_id, parent_path) do
      [] ->
        case Cache.get(skill_id, parent_path) do
          %{children: children} when is_list(children) -> children
          _other -> []
        end

      topics ->
        topics
    end
  end

  defp parent_path(path) do
    path |> String.split("/", trim: true) |> Enum.drop(-1) |> Enum.join("/")
  end

  defp join_path("", slug), do: slug
  defp join_path(parent, slug), do: parent <> "/" <> slug

  defp field(node, key) when is_map(node) do
    Map.get(node, key) || Map.get(node, Atom.to_string(key))
  end

  defp link_list(links) when is_list(links), do: links
  defp link_list(_links), do: []

  defp walk_topics(_nodes, []), do: nil

  defp walk_topics(nodes, [slug]) do
    Enum.find(nodes, &(&1.slug == slug))
  end

  defp walk_topics(nodes, [slug | rest]) do
    case Enum.find(nodes, &(&1.slug == slug)) do
      nil -> nil
      node -> walk_topics(node.topics, rest)
    end
  end

  defp status_text(:resolve), do: "Asking the agent to read the goal…"
  defp status_text(:deepen), do: "Asking the agent for a deeper level…"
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
    base =
      if socket.assigns.force_fail do
        [providers: [], fallback_reason: :outage]
      else
        []
      end

    Keyword.merge(base, Application.get_env(:pathfinder, :llm_opts, []))
  end

  defp provider_atom("grok"), do: :grok
  defp provider_atom("ollama"), do: :ollama
  defp provider_atom("fallback"), do: :fallback
  defp provider_atom(other) when is_atom(other), do: other
  defp provider_atom(_other), do: :fallback

  defp force_fail_env? do
    System.get_env("LLM_FORCE_FAIL") in ["1", "true", "TRUE", "yes", "on"]
  end

  defp skill_form do
    to_form(%{"skill_id" => "", "name" => "", "level" => "1", "years" => "0"}, as: :skill)
  end

  defp skill_id_from(params) do
    case int(params["skill_id"]) do
      {:ok, skill_id} ->
        if Catalog.known?(skill_id), do: {:ok, skill_id}, else: skill_id_from_name(params["name"])

      :error ->
        skill_id_from_name(params["name"])
    end
  end

  defp skill_id_from_name(name) when is_binary(name) do
    case Catalog.match_name(name) do
      %{id: id} -> {:ok, id}
      nil -> :error
    end
  end

  defp skill_id_from_name(_name), do: :error

  defp target_form(query) do
    to_form(%{"subject" => query}, as: :target)
  end

  defp target_suggestions(query) do
    catalog = Enum.map(Catalog.search(query, 4), & &1.name)
    extra = Subjects.search(query, 4)
    Enum.uniq(catalog ++ extra)
  end

  defp catalog_target(params, subject) do
    case int(params["skill_id"]) do
      {:ok, skill_id} ->
        case Catalog.fetch(skill_id) do
          {:ok, skill} -> skill
          :error -> Catalog.match_name(subject)
        end

      :error ->
        Catalog.match_name(subject)
    end
  end

  defp resolve_subject(socket, subject) do
    case Learners.update_learner(socket.assigns.learner, %{goal_text: subject}) do
      {:ok, learner} ->
        request = %{purpose: :resolve_goal, prompt: Prompt.resolve_goal(subject), goal: subject}

        socket
        |> assign_state(learner)
        |> clear_target_query()
        |> start_agent(:resolve, request)

      {:error, _changeset} ->
        put_flash(socket, :error, "Could not save that subject as the goal.")
    end
  end

  defp clear_target_query(socket) do
    socket
    |> assign(:target_query, "")
    |> assign(:target_suggestions, target_suggestions(""))
    |> assign(:target_form, target_form(""))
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
