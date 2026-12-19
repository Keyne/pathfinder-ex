defmodule Pathfinder.LLM.Prompt do
  @moduledoc """
  Prompts for the four agent jobs.

  Each prompt starts with a version id so eval results can name the
  wording that produced them. The catalog is listed with ids so the
  model can only be asked for skills that exist. Prerequisites are
  left to the planner.
  """

  alias Pathfinder.Catalog

  @versions %{
    resolve_goal: "resolve_goal.v1",
    explain_steps: "explain.v1",
    suggest: "suggest.v1",
    deepen: "deepen.v1",
    book_outline: "book_outline.v1",
    book_expand: "book_expand.v4"
  }

  @spec versions() :: %{atom() => String.t()}
  def versions, do: @versions

  @spec version(atom()) :: String.t()
  def version(purpose), do: Map.fetch!(@versions, purpose)

  @spec resolve_goal(String.t()) :: String.t()
  def resolve_goal(goal) do
    """
    Prompt-Version: #{version(:resolve_goal)}
    Map the learning goal to skill ids from the catalog.
    Reply with JSON: {"skill_ids": [1, 2], "note": "short reason"}
    Use only catalog ids inside skill_ids. Pick the skills the goal needs.
    In note, write skill names and never a numeric id.
    Do not add prerequisites. The planner adds those.

    Catalog:
    #{catalog()}

    Goal: #{goal}
    """
  end

  @spec explain([map()]) :: String.t()
  def explain(steps) do
    lines = Enum.map_join(steps, "\n", &step_line/1)

    """
    Prompt-Version: #{version(:explain_steps)}
    Explain why each step on this learning path matters, in one sentence.
    Reply with JSON: {"steps": [{"skill_id": 1, "why": "one sentence"}]}
    Use only the json ids listed here, and only inside skill_id.
    In why, write skill names and never a numeric id.
    You may mention a subtopic by name. Do not invent new skills.

    Steps:
    #{lines}
    """
  end

  @spec deepen(map()) :: String.t()
  def deepen(node) do
    """
    Prompt-Version: #{version(:deepen)}
    Write the next, more detailed level of one learning step.
    The parent is already outlined. Go narrower: concepts, one example, and a pitfall.
    Reply with JSON only:
    {"detail": "a short paragraph about the parent", "children": [{"name": "short name", "summary": "one sentence", "wikipedia": ["Broad article", "Specific article"]}]}
    Return 3 to 5 children. Names must be unique and must not be empty.
    Do not repeat an ancestor topic or a sibling topic.
    For each child, wikipedia is 2 to 4 English Wikipedia article titles.
    Put the broad article first and the narrower ones after it. Titles only, not URLs.
    In detail and summary, write words, not numeric skill ids.

    Skill: #{node[:skill]}
    Path: #{node[:breadcrumb]}
    Current summary: #{node[:summary]}
    Depth of the new children: #{node[:depth]}
    Ancestors: #{name_list(node[:ancestors])}
    Siblings: #{name_list(node[:siblings])}
    """
  end

  defp name_list(names) when is_list(names) and names != [] do
    Enum.join(names, ", ")
  end

  defp name_list(_names), do: "(none)"

  @spec book_outline(String.t()) :: String.t()
  def book_outline(goal) do
    """
    Prompt-Version: #{version(:book_outline)}
    Write a short learning-book index for this goal.
    Reply with JSON only:
    {"chapters":[{"title":"chapter title","summary":"two sentences","sections":[{"title":"section title","summary":"one or two sentences"}]}]}
    Return 3 to 6 chapters. Each chapter has 2 to 4 sections.
    Summaries must use domain terms and a concrete claim. No filler such as "In this section we will explore".
    Do not restate the goal as every summary.

    Goal: #{goal}
    """
  end

  @spec book_expand(map()) :: String.t()
  def book_expand(node) do
    """
    Prompt-Version: #{version(:book_expand)}
    Expand one book node to Level #{node[:level]}.
    Level 1 is the parent summary already written. Do not restate it in different words.
    Build forward: new mechanism, domain terms, and a concrete worked example.
    Level 2: full article with intuition, a worked example, and contrasts or pitfalls.
    Level 3: nuances, edge cases, a practice prompt, a self-check question, and curated references.
    Reply with JSON only:
    {"level":#{node[:level]},"body":"article paragraphs","example":"worked example","pitfalls":["pitfall"],"check_question":"one question","practice":"hands-on prompt or empty at level 2","references":["Wikipedia title"],"terms":["new term"],"wikipedia":["Broad article","Specific article"]}
    Body must be substantially longer than the parent summary.
    No filler: never write "In this section we will explore" or similar.
    Do not use a generic template such as "constraint you can check" or "observable result" unless those are the subject's own terms.
    Use a concrete artifact from this subject: markup, a voicing, a date, a query, or a named case.
    Write words, not numeric skill ids.

    Epistemic rules:
    Never invent archival details. Do not fabricate ship names, exact bale or ledger counts, mill inventories, or claims that a record is "still preserved" in a named archive.
    Use well-known verified facts, or frame a worked scenario as illustrative: "Suppose a mill runs...", "For example, consider...".
    Keep chronology in the real order. Do not place a later crisis before an earlier one.
    Verify concrete facts before writing. When you name chord tones or intervals, spell the chord first (G7 is G–B–D–F, so the 3rd is B and the 7th is F; C ii–V–I guide tones move F–C, then F–B, then E–B). When you state a code scoping or runtime rule, check it against the language (in Elixir, a variable bound inside receive stays bound in later code in the same function). When you generalize history, leave room for exceptions such as piece rates in mills.

    Domain and internal consistency:
    Every technical claim, musical interval, chord symbol, API contract, and historical date must be accurate.
    A minor ii–V–i resolves to the minor tonic (Cm7 or CmMaj7), never to Cmaj7.
    Stepwise motion is a second; F–B–E is not stepwise.
    Avoid absolute claims such as "always" or "never" when exceptions exist, including non-hydration meta tags.
    The self-check question must be answerable from the article body and must not contradict it.
    Level 3's self-check question must test a Level 3 concept: an edge case, a trade-off, or a failure mode. Never repeat Level 2's check question.

    Editorial prose:
    Write natural, lucid book prose. Do not repeat a word twice in a row. Avoid robotic or doubled phrasing such as "tightly sequenced sequence".
    No generic transitional filler such as "Nuances appear once the basic skeleton is in place".

    Book: #{node[:book]}
    Goal: #{node[:goal]}
    Path: #{node[:breadcrumb]}
    Title: #{node[:title]}
    Parent summary (Level 1): #{node[:summary]}
    Ancestor context:
    #{node[:ancestors]}
    Prior article at the previous level:
    #{node[:prior]}
    """
  end

  @spec suggest([map()], map()) :: String.t()
  def suggest(steps, context \\ %{}) do
    lines = Enum.map_join(steps, "\n", &step_line/1)

    """
    Prompt-Version: #{version(:suggest)}
    You advise a learner on this path. Use the profile.
    Do not stay silent when a step is likely already covered.

    Learner: #{context_name(context)}
    Goal: #{context_goal(context)}
    #{held_block(context)}

    Current path, in the planner's order:
    #{lines}

    Skip a step when the profile makes it likely the learner already covers it,
    even if that skill is not listed as held.
    Several years of a later skill usually cover its basics.
    For example, three years of JavaScript usually covers HTML and CSS,
    so those are skip candidates for a React path.
    Each skip needs a confidence of high, medium, or low,
    and a one-sentence reason tied to this profile.
    If nothing in the profile supports a skip, return an empty skip list
    and say why in the note.

    Always return your preferred order of every step id above, once each,
    even when you agree with the current order.
    order_reason must argue for that order in one or two sentences.
    If you keep the current order, say why it is the right one.
    A skip does not remove that id from order.
    The planner marks a skip as known on its own.
    In note, order_reason, and reason, write skill names.
    Never write a numeric skill id in those sentences.
    Ids belong only in skill_id and order.
    You may mention a subtopic by name. Skips and order stay at skill level.

    Reply with JSON only:
    {"skip":[{"skill_id":21,"confidence":"high","reason":"one sentence"}],
    "order":[21,22],"order_reason":"why this order","note":"short summary"}
    Use only the step ids listed above.
    The planner rejects an order that puts a skill ahead of a prerequisite
    it still requires, and it cites that edge.
    Prefer an order the prerequisites allow, and still argue for it.
    """
  end

  defp step_line(step) do
    line = "- #{step.name} (json id #{step.skill_id})"
    topics = step_topics(step)
    if topics == "", do: line, else: line <> ". Subtopics: " <> topics
  end

  defp step_topics(step) do
    step
    |> Map.get(:topics, [])
    |> Enum.map_join(", ", & &1.name)
  end

  defp context_name(%{name: name}) when is_binary(name) and name != "", do: name
  defp context_name(_context), do: "Learner"

  defp context_goal(%{goal: goal}) when is_binary(goal) and goal != "", do: goal
  defp context_goal(_context), do: "(none)"

  defp held_block(%{held: held}) when is_list(held) and held != [] do
    lines =
      held
      |> Enum.sort_by(& &1.name)
      |> Enum.map_join("\n", &held_line/1)

    "Skills already held:\n#{lines}"
  end

  defp held_block(_context), do: "Skills already held: none."

  defp held_line(skill) do
    "- #{skill.name}, #{level_name(skill.level)}, #{years_phrase(skill.years)}"
  end

  defp years_phrase(1), do: "1 year"
  defp years_phrase(years), do: "#{years} years"

  defp level_name(0), do: "none"
  defp level_name(1), do: "beginner"
  defp level_name(2), do: "working"
  defp level_name(3), do: "proficient"
  defp level_name(4), do: "expert"
  defp level_name(_level), do: "unknown"

  defp catalog do
    Catalog.skills()
    |> Enum.sort_by(& &1.name)
    |> Enum.map_join("\n", fn skill -> "#{skill.id} #{skill.name}" end)
  end
end
