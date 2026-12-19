defmodule PathfinderWeb.PlannerLiveTest do
  use PathfinderWeb.ConnCase, async: false

  setup :register_and_log_in_user

  test "profile, gap, path, progress, replan, and the fallback agent", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/studio")
    assert html =~ "Skill profile"
    assert html =~ "No agent answer yet"

    view
    |> form("#goal-form", learner: %{name: "Ada", goal_text: "Become a React developer"})
    |> render_submit()

    view |> element("#resolve-goal") |> render_click()
    html = render_async(view)
    assert html =~ "Fell back to the deterministic planner"
    assert html =~ "no token usage (deterministic fallback)"
    assert html =~ "118 hours"
    assert has_element?(view, "#step-21")
    assert has_element?(view, "#step-22")
    assert has_element?(view, "#step-7")
    assert has_element?(view, "#step-9")

    path_html = view |> element("#learning-path") |> render()
    assert path_html =~ ~r/step-21.*step-22.*step-7.*step-9/s
    assert html =~ "Added"

    view |> element("#mark-done-21") |> render_click()
    assert has_element?(view, "#up-next", "Selectors and the cascade")

    view
    |> form("#add-skill", skill: %{name: "JavaScript", level: "2", years: "1"})
    |> render_submit()

    refute has_element?(view, "#step-7")
    assert render(view) =~ "JavaScript · working · 1 year"

    view |> element("#exclude-gap-22") |> render_click()
    refute has_element?(view, "#step-22")
    assert render(view) =~ "Removed"

    view
    |> form("#goal-form", learner: %{name: "Ada", goal_text: "Learn Django"})
    |> render_submit()

    view |> element("#resolve-goal") |> render_click()
    render_async(view)
    assert has_element?(view, "#step-57")
    assert has_element?(view, "#step-75")
    assert has_element?(view, "#step-92")
    assert render(view) =~ "Added"
    refute has_element?(view, "#step-9")

    view |> element("#explain-path") |> render_click()
    explained = render_async(view)
    assert explained =~ "Fell back to the deterministic planner"
    assert explained =~ "depends on it"

    view |> element("#suggest-path") |> render_click()
    suggested = render_async(view)
    assert suggested =~ "requires"
    assert has_element?(view, "#order-reason")

    view |> element("#accept-order") |> render_click()
    assert has_element?(view, "#suggestion-result")
    assert render(view) =~ "Rejected:"
  end

  test "an outage toggle skips the model and a valid skip is applied", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/studio")

    refute has_element?(view, "#outage-banner")
    view |> element("#toggle-outage") |> render_click()
    assert has_element?(view, "#outage-banner")
    assert render(view) =~ "LLM outage simulated"

    view
    |> form("#add-target", target: %{subject: "React.js"})
    |> render_submit()

    view |> element("#suggest-path") |> render_click()
    render_async(view)
    assert has_element?(view, "#accept-skip-21")
    assert render(view) =~ "Fell back because the LLM outage is on."
    assert render(view) =~ "React.js requires"

    view |> element("#accept-skip-21") |> render_click()
    refute has_element?(view, "#step-21")
    held = view |> element("#held-skills") |> render()
    assert held =~ "HTML · working"
    refute held =~ "0 years"
    refute has_element?(view, "#order-suggestion")
    assert render(view) =~ "proposed order was dropped"
  end

  test "load demo learner starts on a React path with JavaScript already known", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/studio")

    view |> element("#load-demo") |> render_click()
    html = render(view)
    assert html =~ "Ada"
    assert html =~ "JavaScript · working · 3 years"
    assert has_element?(view, "#step-21")
    assert has_element?(view, "#step-22")
    assert has_element?(view, "#step-9")
    refute has_element?(view, "#step-7")
    assert html =~ "78 hours total · 78 hours left · about 8 weeks left"

    view |> element("#mark-done-22") |> render_click()
    path = view |> element("#path-total") |> render()
    assert path =~ "78 hours total · 54 hours left · about 6 weeks left"
    assert view |> element("#progress") |> render() =~ "54 hours left · about 6 weeks"
  end

  test "the learning path is a task sheet and the status circle toggles done", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/studio")
    view |> element("#load-demo") |> render_click()
    html = render(view)

    assert html =~ "PF-1"
    assert html =~ "PF-1.1"
    assert html =~ "Document structure and metadata"
    assert has_element?(view, "#wbs-22", "CSS")
    assert has_element?(view, "#toggle-21[aria-expanded='true']")
    refute has_element?(view, "#toggle-22[aria-expanded='true']")
    assert has_element?(view, "#wbs-22[data-preds='1.13'][data-start='W3']")
    assert html =~ "Overview"
    assert html =~ "Concepts"
    assert has_element?(view, "#wbs-21[data-start='W1'][data-finish='W3']")
    assert has_element?(view, "#mark-topic-21-document-structure-and-metadata.is-next")
    assert has_element?(view, "#mark-done-22.is-todo")
    refute html =~ "btn btn-primary btn-xs\">\n                  Mark done"

    view |> element("#mark-topic-21-document-structure-and-metadata") |> render_click()
    html = render(view)
    assert html =~ "Up next: 1.2 Text and semantics"
    assert html =~ "76 hours left"
    assert has_element?(view, "#unmark-topic-21-document-structure-and-metadata.is-done")
    assert has_element?(view, "#wbs-21-text-and-semantics.is-next")
    assert has_element?(view, "#mark-done-21.is-next")

    view |> element("#mark-done-21") |> render_click()
    html = render(view)
    assert html =~ "Up next: 2.1 Selectors and the cascade"
    assert html =~ "54 hours left"
    assert has_element?(view, "#toggle-21[aria-expanded='true']")
    refute has_element?(view, "#toggle-22[aria-expanded='true']")
    assert has_element?(view, "#unmark-21.is-done")

    view |> element("#toggle-22") |> render_click()
    assert has_element?(view, "#mark-topic-22-selectors-and-the-cascade.is-next")
  end

  test "the status circle itself marks a subtopic and leaves the row closed", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/studio")
    view |> element("#load-demo") |> render_click()

    circle = "#wbs-21-document-structure-and-metadata button.wbs-status"
    html = view |> element(circle) |> render()
    assert html =~ "phx-click=\"mark_topic\""
    assert html =~ "phx-value-topic=\"document-structure-and-metadata\""
    refute html =~ "stopPropagation"
    refute html =~ "onclick"

    assert has_element?(
             view,
             "#toggle-21-document-structure-and-metadata[aria-expanded='false']"
           )

    view |> element(circle) |> render_click()
    html = render(view)
    assert html =~ "Up next: 1.2 Text and semantics"
    assert html =~ "76 hours left"
    assert has_element?(view, "#unmark-topic-21-document-structure-and-metadata.is-done")

    assert has_element?(
             view,
             "#toggle-21-document-structure-and-metadata[aria-expanded='false']"
           )

    assert has_element?(view, "#toggle-21[aria-expanded='true']")

    mark =
      Pathfinder.Repo.get_by!(Pathfinder.Learners.ProgressMark,
        skill_id: 21,
        topic_id: "document-structure-and-metadata"
      )

    assert mark.topic_id == "document-structure-and-metadata"

    forms = "#wbs-21-text-and-semantics button.wbs-status"
    view |> element(forms) |> render_click()
    assert render(view) =~ "Up next: 1.3 Links and navigation"

    assert has_element?(
             view,
             "#toggle-21-text-and-semantics[aria-expanded='false']"
           )

    view |> element("#wbs-21 button.wbs-status") |> render_click()
    html = render(view)
    assert html =~ "Up next: 2.1 Selectors and the cascade"
    assert has_element?(view, "#toggle-21[aria-expanded='true']")
    assert has_element?(view, "#unmark-21.is-done")

    whole =
      Pathfinder.Repo.get_by!(Pathfinder.Learners.ProgressMark, skill_id: 21, topic_id: "")

    assert whole.topic_id == ""
  end

  test "go deeper shows a loading state and ignores a second click", %{conn: conn} do
    parent = self()

    Application.put_env(:pathfinder, :llm_opts,
      providers: [{:grok, Pathfinder.LLM.Scripted}],
      provider_opts: %{
        grok: [
          respond: fn ->
            send(parent, {:called, self()})

            receive do
              :finish ->
                {:ok,
                 %{
                   "detail" => "A closer look at the doctype.",
                   "children" => [
                     %{
                       "name" => "Standards mode",
                       "summary" => "The doctype selects standards mode."
                     },
                     %{
                       "name" => "Quirks mode",
                       "summary" => "A missing doctype leaves quirks mode."
                     },
                     %{"name" => "The html element", "summary" => "lang belongs on the root."}
                   ]
                 }}
            after
              15_000 -> {:error, :timeout}
            end
          end
        ]
      }
    )

    on_exit(fn -> Application.delete_env(:pathfinder, :llm_opts) end)

    {:ok, view, _html} = live(conn, ~p"/studio")
    view |> element("#load-demo") |> render_click()
    view |> element("#toggle-21-document-structure-and-metadata") |> render_click()

    view
    |> element("#toggle-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    button = "#go-deeper-21-document-structure-and-metadata-doctype-and-the-root-element"
    view |> element(button) |> render_click()
    assert_receive {:called, pid}

    html = render(view)
    assert html =~ "Asking the LLM"
    assert html =~ "wbs-skeleton"
    assert html =~ "phx-hook=\"Elapsed\""

    render_click(view, "go_deeper", %{
      "skill" => "21",
      "path" => "document-structure-and-metadata/doctype-and-the-root-element"
    })

    refute_receive {:called, _pid}, 50

    send(pid, :finish)
    html = render_async(view)
    assert html =~ "Standards mode"
    assert html =~ "Quirks mode"
    refute html =~ "Asking the LLM"
  end

  test "expanding a subtopic shows level 3, and go deeper uses a stub", %{conn: conn} do
    Application.put_env(:pathfinder, :llm_opts,
      providers: [{:grok, Pathfinder.LLM.Scripted}],
      provider_opts: %{
        grok: [
          respond: fn ->
            {:ok,
             %{
               "detail" =>
                 "Headings nest without skips. Example: h1 then h2. Pitfall: picking a level for its size.",
               "children" => [
                 %{"name" => "Heading order", "summary" => "Use one h1 and do not skip levels."},
                 %{
                   "name" => "Sectioning",
                   "summary" => "section groups a heading and its content."
                 },
                 %{
                   "name" => "Outline tools",
                   "summary" => "Check the outline in browser devtools."
                 }
               ]
             }}
          end
        ]
      }
    )

    on_exit(fn -> Application.delete_env(:pathfinder, :llm_opts) end)

    {:ok, view, _html} = live(conn, ~p"/studio")
    view |> element("#load-demo") |> render_click()
    view |> element("#toggle-21-document-structure-and-metadata") |> render_click()
    html = render(view)

    assert html =~ "PF-1.1.1"
    assert html =~ "Doctype and the root element"
    assert html =~ "Details"
    assert has_element?(view, "#wbs-focus")
    refute html =~ "wbs-mini"

    view
    |> element("#study-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    panel = view |> element("#wbs-focus") |> render()
    assert panel =~ "The doctype selects standards mode"
    assert panel =~ "Pitfall"

    view
    |> element("#toggle-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    view
    |> element("#go-deeper-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    html = render_async(view)
    assert html =~ "Answered by Grok"
    assert html =~ "Heading order"
    assert html =~ "PF-1.1.1.1"
    assert html =~ "Search Wikipedia for Heading order"
    assert html =~ "noopener noreferrer"
    assert html =~ "target=\"_blank\""
    refute html =~ "upload.wikimedia.org"

    view
    |> element("#toggle-21-document-structure-and-metadata-head-and-the-document-title")
    |> render_click()

    static = render(view)
    refute static =~ "Answered by Grok"
    panel = view |> element("#wbs-focus") |> render()
    assert panel =~ "head holds metadata"
  end

  test "a second deepen uses the generated name, not its slug", %{conn: conn} do
    test_pid = self()
    summary = "The doctype tells the browser which HTML rules to use."

    Application.put_env(:pathfinder, :llm_opts,
      providers: [{:grok, Pathfinder.LLM.Scripted}],
      provider_opts: %{
        grok: [
          respond: fn request ->
            send(test_pid, {:prompt, request.prompt})

            if request.prompt =~ "Doctype Declaration" do
              {:ok,
               %{
                 "detail" => "The declaration itself, not the rest of the document.",
                 "children" => [
                   %{"name" => "Missing Doctype Pitfall", "summary" => "This repeats a sibling."},
                   %{"name" => "Public identifier", "summary" => "The public id names the DTD."},
                   %{"name" => "System identifier", "summary" => "The system id is a URL."}
                 ]
               }}
            else
              {:ok,
               %{
                 "detail" => "What the doctype line is for.",
                 "children" => [
                   %{"name" => "Doctype Declaration", "summary" => summary},
                   %{
                     "name" => "Missing Doctype Pitfall",
                     "summary" => "Browsers guess when the declaration is missing."
                   },
                   %{
                     "name" => "Quirks and standards",
                     "summary" => "The declaration selects the rendering mode."
                   }
                 ]
               }}
            end
          end
        ]
      }
    )

    on_exit(fn -> Application.delete_env(:pathfinder, :llm_opts) end)

    {:ok, view, _html} = live(conn, ~p"/studio")
    view |> element("#load-demo") |> render_click()
    view |> element("#toggle-21-document-structure-and-metadata") |> render_click()

    view
    |> element("#toggle-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    view
    |> element("#go-deeper-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    render_async(view)
    assert_receive {:prompt, _first}

    generated =
      "#toggle-21-document-structure-and-metadata-doctype-and-the-root-element-doctype-declaration"

    view |> element(generated) |> render_click()
    focus = view |> element("#wbs-focus") |> render()
    assert focus =~ "Doctype Declaration"
    assert focus =~ summary
    title = view |> element("#wbs-focus .wbs-detail-title") |> render()
    crumbs = view |> element("#wbs-focus .wbs-crumbs") |> render()
    refute title =~ "doctype-declaration"
    refute crumbs =~ "doctype-declaration"
    refute crumbs =~ "doctype-and-the-root-element/doctype-declaration"

    view
    |> element(
      "#go-deeper-21-document-structure-and-metadata-doctype-and-the-root-element-doctype-declaration"
    )
    |> render_click()

    render_async(view)
    assert_receive {:prompt, second}
    assert second =~ "Doctype Declaration"
    assert second =~ summary
    assert second =~ "Missing Doctype Pitfall"
    refute second =~ "doctype-declaration"
    refute second =~ "doctype-and-the-root-element/doctype-declaration"
    assert render(view) =~ "Public identifier"
    refute render(view) =~ "This repeats a sibling."
  end

  test "go deeper failure shows a plain sentence and hides the raw error", %{conn: conn} do
    Application.put_env(:pathfinder, :llm_opts,
      providers: [{:grok, Pathfinder.LLM.Scripted}],
      provider_opts: %{
        grok: [respond: fn -> {:error, :timeout} end]
      },
      fallback: Pathfinder.FailingFallback
    )

    on_exit(fn -> Application.delete_env(:pathfinder, :llm_opts) end)

    {:ok, view, _html} = live(conn, ~p"/studio")
    view |> element("#load-demo") |> render_click()
    view |> element("#toggle-21-document-structure-and-metadata") |> render_click()

    view
    |> element("#toggle-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    view
    |> element("#go-deeper-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    html = render_async(view)
    assert html =~ "go deeper because the model timed out."
    refute html =~ ":timeout"
    refute html =~ "{:timeout"
    refute html =~ "go deeper: :"
  end

  test "a stubbed Grok goal call shows token usage", %{conn: conn} do
    Application.put_env(:pathfinder, :llm_opts,
      providers: [{:grok, Pathfinder.LLM.Scripted}],
      provider_opts: %{
        grok: [
          respond: fn ->
            {:ok, %{"skill_ids" => [9], "note" => "React"},
             %{prompt_tokens: 12, completion_tokens: 4, total_tokens: 16}}
          end
        ]
      }
    )

    on_exit(fn -> Application.delete_env(:pathfinder, :llm_opts) end)

    {:ok, view, _html} = live(conn, ~p"/studio")

    view
    |> form("#goal-form", learner: %{name: "Ada", goal_text: "Become a React developer"})
    |> render_submit()

    view |> element("#resolve-goal") |> render_click()
    html = render_async(view)
    assert html =~ "Answered by Grok"
    assert html =~ "12 prompt + 4 completion = 16 tokens"
    assert html =~ "Session: 1 call, 16 tokens"
  end

  test "a target skill can be added without the agent", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/studio")

    view
    |> form("#add-target", target: %{subject: "PostgreSQL"})
    |> render_submit()

    assert has_element?(view, "#step-14")
    assert has_element?(view, "#step-92")
    assert render(view) =~ "PostgreSQL"
    assert render(view) =~ "SQL"
  end

  test "gap analysis includes the goal textarea and stays synced with the profile", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/studio")

    assert html =~ "Gap analysis"
    assert has_element?(view, "#gap-goal-form")
    assert has_element?(view, "#gap-goal-text")
    assert has_element?(view, "#profile-goal-text")

    view
    |> form("#gap-goal-form", learner: %{goal_text: "Become a React developer"})
    |> render_change()

    assert view |> element("#profile-goal-text") |> render() =~ "Become a React developer"

    view
    |> form("#gap-goal-form", learner: %{goal_text: "Become a React developer"})
    |> render_submit()

    view |> element("#gap-resolve-goal") |> render_click()
    html = render_async(view)
    assert html =~ "HTML"
    assert has_element?(view, "#step-21")
  end

  test "selecting a gantt row opens the side detail panel", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/studio")
    view |> element("#load-demo") |> render_click()

    html = render(view)
    assert html =~ "Start"
    assert html =~ "Finish"
    refute html =~ "STARTFINISH"
    assert has_element?(view, "#wbs-focus")
    assert has_element?(view, ".wbs-badge")

    view |> element("#wbs-21") |> render_click()
    panel = view |> element("#wbs-focus") |> render()
    assert panel =~ "HTML"
    assert panel =~ "PF-1"
    assert panel =~ "Overview"
    assert panel =~ "Hours"
    assert panel =~ "Wikipedia"
    refute view |> element("#wbs-21") |> render() =~ "HTML is the document"

    view |> element("#toggle-21-document-structure-and-metadata") |> render_click()

    view
    |> element("#study-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    leaf = view |> element("#wbs-focus") |> render()
    assert leaf =~ "Doctype and the root element"
    assert leaf =~ "The doctype selects standards mode"

    assert has_element?(
             view,
             "#go-deeper-21-document-structure-and-metadata-doctype-and-the-root-element"
           )

    view
    |> element("#go-deeper-21-document-structure-and-metadata-doctype-and-the-root-element")
    |> render_click()

    deeper = render_async(view)
    assert deeper =~ "Fell back because no model is configured."
    assert deeper =~ "Retry"
    assert deeper =~ "Terms"
    assert deeper =~ "Example"
    assert deeper =~ "Pitfalls"
    assert has_element?(view, ".wbs-callout")
  end

  test "the target subject is an open autocomplete, including non-catalog areas", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/studio")

    refute html =~ "Add a target skill"
    refute has_element?(view, "#add-target select")
    assert has_element?(view, "#target-subject")
    assert has_element?(view, "#target-subject-options")
    assert html =~ "World history"
    assert html =~ "Art history"

    view
    |> form("#add-target", target: %{subject: "jazz"})
    |> render_change()

    suggestions = view |> element("#target-suggestions") |> render()
    assert suggestions =~ "Jazz piano"
    refute suggestions =~ "PostgreSQL"

    view |> element("#target-suggestions button", "Jazz piano") |> render_click()
    assert view |> element("#target-subject") |> render() =~ "Jazz piano"

    view
    |> form("#add-target", target: %{subject: "Jazz piano"})
    |> render_submit()

    html = render_async(view)
    assert html =~ "Jazz piano"
    assert has_element?(view, "#gap-goal-text")
    assert view |> element("#gap-goal-text") |> render() =~ "Jazz piano"
  end
end
