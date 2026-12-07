defmodule PathfinderWeb.PlannerLiveTest do
  use PathfinderWeb.ConnCase, async: false

  test "profile, gap, path, progress, replan, and the fallback agent", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/")
    assert html =~ "Skill profile"
    assert html =~ "No agent answer yet"

    view
    |> form("#goal-form", learner: %{name: "Ada", goal_text: "Become a React developer"})
    |> render_submit()

    view |> element("#resolve-goal") |> render_click()
    html = render_async(view)
    assert html =~ "Fell back to the deterministic planner"
    assert html =~ "96 hours"
    assert has_element?(view, "#step-21")
    assert has_element?(view, "#step-22")
    assert has_element?(view, "#step-7")
    assert has_element?(view, "#step-9")

    path_html = view |> element("#learning-path") |> render()
    assert path_html =~ ~r/step-21.*step-22.*step-7.*step-9/s
    assert html =~ "Added"

    view |> element("#mark-done-21") |> render_click()
    assert has_element?(view, "#up-next", "CSS")

    view
    |> form("#add-skill", skill: %{skill_id: "7", level: "2", years: "1"})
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
    {:ok, view, _html} = live(conn, ~p"/")

    refute has_element?(view, "#outage-banner")
    view |> element("#toggle-outage") |> render_click()
    assert has_element?(view, "#outage-banner")
    assert render(view) =~ "LLM outage simulated"

    view
    |> form("#add-target", target: %{skill_id: "9"})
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
    {:ok, view, _html} = live(conn, ~p"/")

    view |> element("#load-demo") |> render_click()
    html = render(view)
    assert html =~ "Ada"
    assert html =~ "JavaScript · working · 3 years"
    assert has_element?(view, "#step-21")
    assert has_element?(view, "#step-22")
    assert has_element?(view, "#step-9")
    refute has_element?(view, "#step-7")
    assert html =~ "56 hours total · 56 hours left · about 6 weeks left"

    view |> element("#mark-done-22") |> render_click()
    path = view |> element("#path-total") |> render()
    assert path =~ "56 hours total · 40 hours left · about 4 weeks left"
    assert view |> element("#progress") |> render() =~ "40 hours left · about 4 weeks"
  end

  test "the learning path is a task sheet and the status circle toggles done", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    view |> element("#load-demo") |> render_click()
    html = render(view)

    assert html =~ "PF-1"
    assert html =~ "PF-1.1"
    assert html =~ "Document structure &amp; semantic elements"
    assert html =~ ">CSS<"
    assert has_element?(view, "#toggle-21[aria-expanded='true']")
    refute has_element?(view, "#toggle-22[aria-expanded='true']")
    assert has_element?(view, "#wbs-22[data-preds='1.4'][data-start='W2']")
    assert html =~ "Overview"
    assert html =~ "Concepts"
    assert has_element?(view, "#wbs-21[data-start='W1'][data-finish='W1']")
    assert has_element?(view, "#mark-topic-21-document-structure-and-semantic-elements.is-next")
    assert has_element?(view, "#mark-done-22.is-todo")
    refute html =~ "btn btn-primary btn-xs\">\n                  Mark done"

    view |> element("#mark-topic-21-document-structure-and-semantic-elements") |> render_click()
    html = render(view)
    assert html =~ "Up next: 1.2 Forms &amp; inputs"
    assert html =~ "54 hours left"
    assert has_element?(view, "#unmark-topic-21-document-structure-and-semantic-elements.is-done")
    assert has_element?(view, "#wbs-21-forms-and-inputs.is-next")
    assert has_element?(view, "#mark-done-21.is-next")

    view |> element("#mark-done-21") |> render_click()
    html = render(view)
    assert html =~ "Up next: 2.1 CSS selectors &amp; cascade"
    assert html =~ "46 hours left"
    assert has_element?(view, "#toggle-21[aria-expanded='true']")
    refute has_element?(view, "#toggle-22[aria-expanded='true']")
    assert has_element?(view, "#unmark-21.is-done")

    view |> element("#toggle-22") |> render_click()
    assert has_element?(view, "#mark-topic-22-css-selectors-and-cascade.is-next")
  end

  test "the status circle itself marks a subtopic and leaves the row closed", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    view |> element("#load-demo") |> render_click()

    circle = "#wbs-21-document-structure-and-semantic-elements button.wbs-status"
    html = view |> element(circle) |> render()
    assert html =~ "phx-click=\"mark_topic\""
    assert html =~ "phx-value-topic=\"document-structure-and-semantic-elements\""
    refute html =~ "stopPropagation"
    refute html =~ "onclick"

    assert has_element?(
             view,
             "#toggle-21-document-structure-and-semantic-elements[aria-expanded='false']"
           )

    view |> element(circle) |> render_click()
    html = render(view)
    assert html =~ "Up next: 1.2 Forms &amp; inputs"
    assert html =~ "54 hours left"
    assert has_element?(view, "#unmark-topic-21-document-structure-and-semantic-elements.is-done")

    assert has_element?(
             view,
             "#toggle-21-document-structure-and-semantic-elements[aria-expanded='false']"
           )

    assert has_element?(view, "#toggle-21[aria-expanded='true']")

    mark =
      Pathfinder.Repo.get_by!(Pathfinder.Learners.ProgressMark,
        skill_id: 21,
        topic_id: "document-structure-and-semantic-elements"
      )

    assert mark.topic_id == "document-structure-and-semantic-elements"

    forms = "#wbs-21-forms-and-inputs button.wbs-status"
    view |> element(forms) |> render_click()
    assert render(view) =~ "Up next: 1.3 Media, links, and accessibility"

    assert has_element?(
             view,
             "#toggle-21-forms-and-inputs[aria-expanded='false']"
           )

    view |> element("#wbs-21 button.wbs-status") |> render_click()
    html = render(view)
    assert html =~ "Up next: 2.1 CSS selectors &amp; cascade"
    assert has_element?(view, "#toggle-21[aria-expanded='true']")
    assert has_element?(view, "#unmark-21.is-done")

    whole =
      Pathfinder.Repo.get_by!(Pathfinder.Learners.ProgressMark, skill_id: 21, topic_id: "")

    assert whole.topic_id == ""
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

    {:ok, view, _html} = live(conn, ~p"/")
    view |> element("#load-demo") |> render_click()
    view |> element("#toggle-21-document-structure-and-semantic-elements") |> render_click()
    html = render(view)

    assert html =~ "PF-1.1.1"
    assert html =~ "Document skeleton"
    assert html =~ "Doctype, html, head, and body"
    assert html =~ "Details"
    assert has_element?(view, "#wbs-focus")

    view
    |> element("#toggle-21-document-structure-and-semantic-elements-document-skeleton")
    |> render_click()

    view
    |> element("#go-deeper-21-document-structure-and-semantic-elements-document-skeleton")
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
    |> element("#toggle-21-document-structure-and-semantic-elements-headings-and-outline")
    |> render_click()

    static = render(view)
    refute static =~ "Answered by Grok"
    assert static =~ "One h1, then headings that nest without skipped levels."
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

    {:ok, view, _html} = live(conn, ~p"/")
    view |> element("#load-demo") |> render_click()
    view |> element("#toggle-21-document-structure-and-semantic-elements") |> render_click()

    view
    |> element("#toggle-21-document-structure-and-semantic-elements-document-skeleton")
    |> render_click()

    view
    |> element("#go-deeper-21-document-structure-and-semantic-elements-document-skeleton")
    |> render_click()

    render_async(view)
    assert_receive {:prompt, _first}

    generated =
      "#toggle-21-document-structure-and-semantic-elements-document-skeleton-doctype-declaration"

    view |> element(generated) |> render_click()
    focus = view |> element("#wbs-focus") |> render()
    assert focus =~ "Doctype Declaration"
    assert focus =~ summary
    refute focus =~ "doctype-declaration"
    refute focus =~ "document-skeleton/doctype-declaration"

    view
    |> element(
      "#go-deeper-21-document-structure-and-semantic-elements-document-skeleton-doctype-declaration"
    )
    |> render_click()

    render_async(view)
    assert_receive {:prompt, second}
    assert second =~ "Doctype Declaration"
    assert second =~ summary
    assert second =~ "Missing Doctype Pitfall"
    refute second =~ "doctype-declaration"
    refute second =~ "document-skeleton/doctype-declaration"
    assert render(view) =~ "Public identifier"
    refute render(view) =~ "This repeats a sibling."
  end

  test "a target skill can be added without the agent", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    view
    |> form("#add-target", target: %{skill_id: "14"})
    |> render_submit()

    assert has_element?(view, "#step-14")
    assert has_element?(view, "#step-92")
    assert render(view) =~ "PostgreSQL"
    assert render(view) =~ "SQL"
  end
end
