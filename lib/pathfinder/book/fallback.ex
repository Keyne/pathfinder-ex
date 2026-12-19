defmodule Pathfinder.Book.Fallback do
  @moduledoc """
  Deterministic book outlines and expansions.

  Catalog chapters reuse curated topic summaries. General subjects use a
  short outline with domain terms. Expansions add a worked example and
  new detail instead of restating the Level 1 summary.
  """

  alias Pathfinder.Catalog
  alias Pathfinder.Topics

  @spec outline(String.t()) :: [map()]
  def outline(goal) do
    key = normalize(goal)

    cond do
      contains?(key, "jazz") -> jazz_outline()
      contains?(key, "history") -> history_outline()
      contains?(key, "elixir") -> elixir_outline()
      contains?(key, "react") -> react_outline()
      true -> generic_outline(goal)
    end
  end

  @spec expand(map(), 2 | 3) :: map()
  def expand(node, 2), do: level_two(node)
  def expand(node, 3), do: level_three(node)

  defp level_two(node) do
    pack = pack_for(node)

    %{
      "level" => 2,
      "body" => pack.l2_body,
      "example" => pack.example,
      "pitfalls" => pack.pitfalls,
      "check_question" => pack.check,
      "practice" => "",
      "references" => pack.references,
      "terms" => pack.terms,
      "wikipedia" => pack.references
    }
  end

  defp level_three(node) do
    pack = pack_for(node)

    %{
      "level" => 3,
      "body" => pack.l3_body,
      "example" => pack.l3_example,
      "pitfalls" => pack.l3_pitfalls,
      "check_question" => pack.l3_check,
      "practice" => pack.practice,
      "references" => pack.references,
      "terms" => pack.l3_terms,
      "wikipedia" => pack.references
    }
  end

  defp pack_for(node) do
    title = pick(node, :title, "this section")
    summary = pick(node, :summary, title)
    subject = pick(node, :subject, pick(node, :goal, ""))
    skill_id = pick(node, :skill_id, nil)
    path = pick(node, :path, "")
    curated = curated_detail(skill_id, path)
    domain_pack(subject, title, summary, curated, skill_id, path)
  end

  defp pick(node, key, default) do
    Map.get(node, key) || Map.get(node, Atom.to_string(key)) || default
  end

  defp curated_detail(skill_id, path) when is_integer(skill_id) do
    skill_detail = Topics.skill_detail(skill_id)

    case topic_detail(skill_id, path) do
      nil -> skill_detail
      detail -> detail
    end
  end

  defp curated_detail(_skill_id, _path), do: nil

  defp topic_detail(skill_id, path) do
    slugs = path |> String.split("/", trim: true) |> Enum.drop(1)

    case walk(Topics.tree(skill_id), slugs) do
      %{detail: detail} when is_binary(detail) and detail != "" -> detail
      _other -> nil
    end
  end

  defp walk(nodes, []), do: List.first(nodes)

  defp walk(nodes, [slug | rest]) do
    case Enum.find(nodes, &(&1.slug == slug)) do
      nil -> nil
      node when rest == [] -> node
      node -> walk(node.topics || [], rest)
    end
  end

  defp domain_pack(subject, title, summary, curated, skill_id, path) do
    key = normalize("#{subject} #{title} #{skill_name(skill_id)}")

    case domain_kind(key, curated) do
      :jazz -> jazz_pack(title, summary)
      :history -> history_pack(title, summary)
      :elixir -> elixir_pack(title, summary)
      :catalog -> catalog_pack(title, summary, curated, skill_id, path)
      :generic -> generic_pack(subject, title, summary)
    end
  end

  defp domain_kind(key, curated) do
    cond do
      jazz_key?(key) -> :jazz
      history_key?(key) -> :history
      elixir_key?(key) -> :elixir
      catalog_key?(key) or is_binary(curated) -> :catalog
      true -> :generic
    end
  end

  defp jazz_key?(key) do
    contains?(key, "jazz") or contains?(key, "voicing") or contains?(key, "ii-v")
  end

  defp history_key?(key) do
    contains?(key, "history") or contains?(key, "industrial") or contains?(key, "revolution")
  end

  defp elixir_key?(key) do
    contains?(key, "elixir") or contains?(key, "process") or contains?(key, "otp")
  end

  defp catalog_key?(key) do
    contains?(key, "react") or contains?(key, "html") or contains?(key, "css")
  end

  defp catalog_pack(title, summary, curated, skill_id, path) do
    detail = curated || summary
    skill = skill_name(skill_id) || title
    topic_key = normalize("#{title} #{path}")
    example = catalog_example(title, skill, topic_key)

    %{
      l2_body:
        "#{detail} #{catalog_intuition(title, skill, topic_key)} " <>
          "Start from the input, make the change, and inspect the result before moving on. " <>
          "For #{title}, write the smallest artifact that shows the idea, then name the check that proves it is in place.",
      example: example,
      pitfalls: catalog_pitfalls(title, skill, topic_key),
      check: catalog_check(title, skill, topic_key),
      references: wiki_for(title),
      terms: [title, "contract", "check"],
      l3_body:
        "Once the Level 2 check for #{title} passes, look at the edges. " <>
          "Empty input, a missing required piece, and a value of the wrong kind each fail differently. " <>
          "#{catalog_edge(title)} Write the symptom, the cause, and the smallest repair. " <>
          "If two repairs both make the demo look fine, keep the one that still fails the empty-input check.",
      l3_example: catalog_break(title),
      l3_pitfalls: [
        "Calling a workaround a fix before the original check for #{title} passes again.",
        "Skipping the empty or missing-input case because the demo data was complete."
      ],
      l3_check: "Which failure of #{title} would you notice first, and how?",
      practice:
        "Practice: rebuild the Level 2 artifact for #{title} from a blank start, then introduce one fault and repair it.",
      l3_terms: ["edge case", "missing input", "repair"]
    }
  end

  defp catalog_example(title, skill, topic_key) do
    html_example(topic_key) || css_example(topic_key) || react_example(normalize(skill)) ||
      generic_example(title, skill)
  end

  defp html_example(key) do
    cond do
      encoding_key?(key) ->
        "Worked example: put `<meta charset=\"utf-8\">` first in head, save the file as UTF-8, and confirm that `café` still shows the accented e."

      html_text_key?(key) ->
        "Worked example: `<h1>Field notes</h1><p>One claim, then the evidence.</p><ul><li>First observation</li></ul>`. The heading names the page, the paragraph carries the claim, and the list holds the items."

      html_form_key?(key) ->
        "Worked example: `<form><label>Email <input name=\"email\" type=\"email\"></label><button>Save</button></form>`. The label names the control, and the button submits the named field."

      document_key?(key) ->
        "Worked example: write `<!DOCTYPE html><html lang=\"en\"><head><meta charset=\"utf-8\"><title>Notes</title></head><body><h1>Notes</h1></body></html>`. The doctype and lang sit on the root, charset and title sit in head, and the heading sits in body."

      true ->
        nil
    end
  end

  defp encoding_key?(key) do
    contains?(key, "encoding") or contains?(key, "charset") or contains?(key, "utf")
  end

  defp document_key?(key) do
    contains?(key, "doctype") or contains?(key, "document") or contains?(key, "metadata") or
      contains?(key, "head")
  end

  defp css_example(key) do
    css_layout_example(key) || css_cascade_example(key)
  end

  defp css_layout_example(key) do
    cond do
      contains?(key, "grid") ->
        "Worked example: `.cards { display: grid; grid-template-columns: repeat(3, 1fr); gap: 1rem; }` places three equal columns. A card with `grid-column: span 2` then occupies two tracks."

      contains?(key, "flex") ->
        "Worked example: `.toolbar { display: flex; gap: 0.5rem; align-items: center; }` lines the controls on one axis. `margin-left: auto` then pushes the last button to the far edge."

      box_model_key?(key) ->
        "Worked example: `.card { width: 16rem; padding: 1rem; border: 1px solid #234; }` is 16rem plus padding and border unless `box-sizing: border-box` is set."

      true ->
        nil
    end
  end

  defp css_cascade_example(key) do
    if contains?(key, "css") or contains?(key, "selector") or contains?(key, "cascade") do
      "Worked example: `label { color: #234; }` colors every label. Then `label.required { color: #a40; }` wins for a required label because the class selector is more specific."
    end
  end

  defp box_model_key?(key) do
    contains?(key, "box model") or contains?(key, "padding") or contains?(key, "margin")
  end

  defp react_example(key) do
    if contains?(key, "react") do
      "Worked example: a `Counter` component keeps `count` in state. A click calls `setCount(count + 1)`, React renders again, and the button label changes from 0 to 1."
    end
  end

  defp generic_example(title, skill) do
    "Worked example for #{title} in #{skill}: build the smallest artifact that shows the idea, inspect the result, and write the before and after in one sentence."
  end

  defp catalog_intuition(title, skill, topic_key) do
    family = normalize(skill)

    cond do
      encoding_key?(topic_key) ->
        "The charset tells the browser how to turn bytes into characters. Declare it before any text."

      contains?(family, "html") ->
        "The browser builds a tree from the tags. Head metadata is not drawn; body content is."

      contains?(topic_key, "grid") ->
        "Grid places items in the rows and columns you define. Tracks, gaps, and spanning decide the layout."

      contains?(topic_key, "flex") ->
        "Flexbox lays items on one axis. Direction, wrapping, and leftover space decide the line."

      contains?(family, "css") ->
        "The cascade picks one winning declaration from origin, importance, specificity, and order."

      contains?(family, "react") ->
        "The UI is a function of state. Events write the next state; they do not patch the DOM by hand."

      true ->
        "#{title} is the mechanism behind the summary, not a longer restatement of it."
    end
  end

  defp html_text_key?(key) do
    contains?(key, "heading") or contains?(key, "paragraph") or
      contains?(key, "text and semantics") or
      contains?(key, "list")
  end

  defp html_form_key?(key), do: contains?(key, "form")

  defp catalog_pitfalls(title, skill, topic_key) do
    family = normalize(skill)

    cond do
      encoding_key?(topic_key) ->
        [
          "Saving the file as Latin-1 while the page declares UTF-8.",
          "Putting the charset meta after a large block of text so the browser has already guessed."
        ]

      contains?(topic_key, "grid") ->
        [
          "Leaving an implicit row unsized so #{title} overflows the track.",
          "Spanning more columns than the grid actually defines."
        ]

      contains?(family, "html") ->
        [
          "Leaving visible copy in head, where the browser will not draw it as page content.",
          "Skipping the doctype so the browser guesses quirks mode for #{title}."
        ]

      contains?(family, "css") ->
        [
          "Adding a more specific selector later and wondering why #{title} stopped applying.",
          "Using !important before checking origin, specificity, and order."
        ]

      true ->
        [
          "Memorizing the name of #{title} without producing the artifact that proves it.",
          "Copying a snippet for #{title} without naming which check it satisfies."
        ]
    end
  end

  defp catalog_check(title, skill, topic_key) do
    family = normalize(skill)

    cond do
      encoding_key?(topic_key) ->
        "If the file is saved as UTF-8, which tag proves the browser will decode #{title} correctly?"

      contains?(topic_key, "grid") ->
        "Which tracks and gaps does #{title} define, and what happens to an item that spans two columns?"

      contains?(family, "html") ->
        "If you view source for #{title}, which tags prove the structure is real?"

      contains?(family, "css") ->
        "Which declaration wins for #{title}, and why?"

      true ->
        "What check tells you that #{title} is actually in place?"
    end
  end

  defp catalog_edge(title) do
    "For #{title}, a missing required piece usually fails louder than a slightly wrong value."
  end

  defp catalog_break(title) do
    "Break the Level 2 artifact for #{title} on purpose. Remove one required piece, inspect the failure, then restore it."
  end

  defp jazz_pack(title, _summary) do
    %{
      l2_body:
        "On jazz piano, #{title} is a physical and harmonic job. Shell voicings put the 3rd and 7th in the left hand " <>
          "so the right hand can keep the melody or a sparse upper structure. Voice leading means the next chord " <>
          "moves by step where it can: C7 to Fmaj7 keeps E as a common tone or drops it to F, and B♭ falls to A. " <>
          "Count the form out loud. If the 3rd and 7th are missing, the quality of the chord is a guess.",
      example:
        "Worked example: play a ii–V–I in C. Left hand: Dm7 as C–F, G7 as B–F, Cmaj7 as B–E. " <>
          "Right hand holds a guide-tone line D–D–E or F–F–E. Loop it at 60 bpm until the left-hand shift is silent.",
      pitfalls: [
        "Rooting every chord in the left hand so the 3rds and 7ths never appear.",
        "Jumping registers between chords instead of keeping common tones."
      ],
      check: "In a G7 shell, which two notes tell you the chord is dominant rather than major?",
      references: ["Jazz piano", "Voice leading", "Seventh chord", "ii–V–I progression"],
      terms: ["shell voicing", "guide tones", "ii–V–I", "common tone"],
      l3_body:
        "Deep dive on #{title}: tritone substitution replaces G7 with D♭7 because both share B and F, the 3rd and 7th. " <>
          "Altered dominants raise or lower the 5th and 9th; the shell can stay while the right hand colors the tension. " <>
          "In a blues, bar 9 often wants a minor iv or a diminished passing chord, not another loop of the I. " <>
          "Time feel matters as much as the notes: shells on 2 and 4 leave space that a four-note block chord fills.",
      l3_example:
        "Take the C ii–V–I and replace G7 with D♭7. Keep the left-hand shell moving by half step: C–F to C–F♭/E, then B–E.",
      l3_pitfalls: [
        "Substituting a tritone without checking that the guide tones still resolve.",
        "Playing every tension on every beat so the form disappears."
      ],
      l3_check: "Which two tones does G7 share with D♭7, and where do they resolve in C major?",
      practice:
        "Practice: comp a 12-bar blues in F using only shells, then add one tritone sub on the last dominant.",
      l3_terms: ["tritone substitution", "altered dominant", "comping", "blues form"]
    }
  end

  defp history_pack(title, _summary) do
    %{
      l2_body:
        "#{title} is a change in energy, labor, and institutions, not a list of inventions. " <>
          "Coal and later steam shifted production from rivers and muscle to factories that could run after dark. " <>
          "The spinning jenny and the power loom raised output, which pushed enclosure, urban wages, and new time discipline. " <>
          "A useful mental model is a chain: energy source, machine, factory, city, statute. Break one link and the story changes.",
      example:
        "Worked example: compare a putting-out weaver in 1750 with a Manchester mill hand in 1830. " <>
          "Name who owned the tools, where the work happened, how hours were counted, and which law a child worker fell under after 1833.",
      pitfalls: [
        "Treating the Industrial Revolution as a sudden British miracle with no agricultural or colonial inputs.",
        "Listing machines without the labor and legal changes that followed."
      ],
      check: "Why did steam matter even in districts that already had water mills?",
      references: ["Industrial Revolution", "Steam engine", "Factory system", "Urbanization"],
      terms: ["factory system", "steam power", "enclosure", "wage labor"],
      l3_body:
        "Deep dive: the first industrial takeoff was uneven. Britain had cheap coal, high wages that rewarded labor-saving machines, " <>
          "and Atlantic markets. Continental regions industrialized later around different bottlenecks. " <>
          "Luddite attacks targeted wage cuts and unapprenticed labor, not a hatred of gears. " <>
          "Public health crises in Manchester were part of the same urban concentration that raised output. " <>
          "Ask who captured the productivity gain: owners, skilled mechanics, or the unskilled majority.",
      l3_example:
        "Read one factory inspector report detail: a named mill, the age of the workers, and the hours. Tie that record to the 1833 Factory Act clauses.",
      l3_pitfalls: [
        "Using a single date, such as 1760 or Watt's patent, as if the change flipped overnight.",
        "Ignoring colonial cotton and slave-produced inputs when explaining British textiles."
      ],
      l3_check:
        "What problem did the 1833 Factory Act try to regulate, and whom did it leave out?",
      practice:
        "Practice: write a one-page causal chain from coal to a city statute, with one piece of evidence on each link.",
      l3_terms: ["Luddites", "Factory Act", "Atlantic trade", "uneven development"]
    }
  end

  defp elixir_pack(title, _summary) do
    %{
      l2_body:
        "In Elixir, #{title} sits on the BEAM: lightweight processes, message passing, and immutable data. " <>
          "A process has a mailbox. `send/2` is asynchronous; `receive` pattern-matches the next useful message. " <>
          "Failure is isolated. A supervisor restarts a child with a known strategy instead of sharing mutable state. " <>
          "The mental model is many small heaps, not one object graph with locks.",
      example:
        "Worked example: spawn a process that holds a counter. Send `{:inc, self()}` and `receive` the reply. " <>
          "Kill the process and show that the caller stays alive. Then put the counter under a supervisor and watch the restart.",
      pitfalls: [
        "Treating a process like a thread that shares memory with its caller.",
        "Using `receive` without a timeout so a missing reply hangs the caller."
      ],
      check: "What happens to linked processes when one of them exits with an error?",
      references: [
        "Elixir (programming language)",
        "Actor model",
        "Message passing",
        "Open Telecom Platform"
      ],
      terms: ["BEAM process", "mailbox", "supervisor", "immutability"],
      l3_body:
        "Deep dive: `GenServer` is a behaviour over the same mailbox. `handle_call` replies; `handle_cast` does not. " <>
          "A timeout in `handle_info` is how periodic work stays inside the process. " <>
          "Registry and `via` tuples name processes without a global atom leak. " <>
          "Backpressure appears when a mailbox grows without bound; a bounded queue or demand-driven `GenStage` is the repair. " <>
          "Hot code reload and distribution are BEAM features, but a process dictionary is still local state you must justify.",
      l3_example:
        "Write a GenServer whose `handle_call(:pop, ...)` returns `{:reply, :empty, state}` on an empty list instead of crashing.",
      l3_pitfalls: [
        "Doing a long HTTP call inside `handle_call` and blocking every other caller.",
        "Registering processes with atoms built from user input."
      ],
      l3_check: "When would you choose `handle_cast` over `handle_call`, and what do you lose?",
      practice:
        "Practice: supervise two counters, crash one, and log which pid changed after the restart.",
      l3_terms: ["GenServer", "handle_call", "Registry", "backpressure"]
    }
  end

  defp generic_pack(subject, title, _summary) do
    subject = if subject in [nil, ""], do: title, else: subject

    %{
      l2_body:
        "#{title} in #{subject} needs a working definition, a mechanism, and a case you can inspect. " <>
          "Move past the overview: name the parts, the order they interact, and the result a learner can check. " <>
          "Use the domain's own terms. If a term is new, define it in the same sentence as the example that uses it.",
      example:
        "Worked example: pick one concrete instance of #{title} in #{subject}, walk it from start to finish, " <>
          "and write the intermediate state after each step. A reader should be able to repeat those steps without guessing.",
      pitfalls: [
        "Restating the overview of #{title} in longer sentences.",
        "Using a generic study tip instead of a #{subject} example."
      ],
      check: "Which intermediate state proves you understood #{title}?",
      references: wiki_for(title) ++ wiki_for(subject),
      terms: [title, subject, "mechanism"],
      l3_body:
        "Deep dive on #{title}: look at the boundary cases in #{subject}. What happens at the minimum, the maximum, " <>
          "and when a required input is missing? Contrast the common misconception with the mechanism from Level 2. " <>
          "Then name a primary source, a standard, or a canonical work a careful learner would open next. " <>
          "Write the symptom of each boundary, the cause, and the smallest repair that still matches the Level 2 mechanism.",
      l3_example:
        "Take the Level 2 instance and change one input. Record what stays the same and what must change in the result.",
      l3_pitfalls: [
        "Calling an edge case rare and skipping it.",
        "Citing a source that does not actually discuss #{title}."
      ],
      l3_check:
        "What misconception about #{title} would a beginner still hold after the overview?",
      practice:
        "Practice: teach #{title} to a blank page in eight sentences, including one edge case.",
      l3_terms: ["edge case", "misconception", "primary source"]
    }
  end

  defp jazz_outline do
    [
      chapter(
        "Keyboard geography and posture",
        "Hands, bench height, and finding roots without looking.",
        [
          section(
            "Intervals under the hand",
            "Seconds, thirds, and octaves as distances, not note names."
          ),
          section("Major and minor shells", "Root, 3rd, and 7th as the smallest jazz chord.")
        ]
      ),
      chapter(
        "Guide tones and voice leading",
        "The 3rd and 7th carry the quality from chord to chord.",
        [
          section("ii–V–I in C", "Dm7 to G7 to Cmaj7 with stepwise left-hand motion."),
          section("Common tones", "Keep a shared note instead of leaping the whole voicing.")
        ]
      ),
      chapter("Blues form and time", "Twelve bars, dominant quality, and space on 2 and 4.", [
        section("F blues shells", "A 12-bar map with I7, IV7, and V7."),
        section("Comping rhythms", "Short shells that leave room for a soloist.")
      ]),
      chapter(
        "Substitution and color",
        "Tritone subs and altered tensions after the shells are steady.",
        [
          section("Tritone substitution", "G7 and D♭7 share guide tones."),
          section("Practice plan", "A weekly loop: shells, blues, one substitution.")
        ]
      )
    ]
  end

  defp history_outline do
    [
      chapter("Energy before steam", "Water, wood, and muscle set the ceiling on output.", [
        section("Putting-out textiles", "Merchants owned the cloth; households owned the time."),
        section("Coal and iron", "Coke and cheaper iron made machines and rails possible.")
      ]),
      chapter("The factory system", "Machines, clocks, and wage labor under one roof.", [
        section("Spinning and weaving machines", "Output rose faster than household production."),
        section("Time discipline", "Bells and fines replaced task work.")
      ]),
      chapter("Cities and labor", "Manchester grew faster than its water and housing.", [
        section("Child labor", "Mills hired children; reformers answered with statutes."),
        section("Luddites and wages", "Machine breaking sat on top of wage and skill fights.")
      ]),
      chapter("Law, health, and spread", "Statutes and later industrial regions.", [
        section("Factory Acts", "1833 limited some child hours and added inspectors."),
        section(
          "Uneven industrialization",
          "Other regions industrialized around different bottlenecks."
        )
      ])
    ]
  end

  defp elixir_outline do
    [
      chapter("Values and functions", "Immutable data, pattern matching, and the pipe.", [
        section("Pattern matching", "Equals binds; it does not assign over old memory."),
        section("Modules and Mix", "A Mix project compiles modules and runs tests.")
      ]),
      chapter("Processes and messages", "Each process has a heap and a mailbox.", [
        section("Spawn and receive", "Messages copy; they do not share."),
        section("Links and monitors", "Failure is a signal, not a shared exception.")
      ]),
      chapter("OTP behaviours", "GenServer, Supervisor, and Application.", [
        section("GenServer calls and casts", "Calls reply; casts do not."),
        section("Supervision trees", "Restart strategies keep a known shape.")
      ]),
      chapter("Fault tolerance in practice", "Timeouts, registries, and backpressure.", [
        section("Named processes", "Registry avoids leaking atoms."),
        section("Mailbox growth", "Unbounded queues fail slowly, then suddenly.")
      ])
    ]
  end

  defp react_outline do
    [
      chapter("UI as a function of state", "Render from data; events write the next state.", [
        section("Elements and components", "A component returns a tree, not a DOM mutation."),
        section("Props", "Inputs flow down and stay read-only.")
      ]),
      chapter("State and effects", "Local state, derived values, and synchronization.", [
        section("useState", "A setter schedules a new render."),
        section("useEffect", "Effects sync with systems outside React.")
      ])
    ]
  end

  defp generic_outline(goal) do
    subject = String.trim(goal || "this subject")

    [
      chapter("Foundations of #{subject}", "The core objects, terms, and a first mental model.", [
        section("Key terms in #{subject}", "Define the words a beginner must use precisely."),
        section("A first worked case", "One complete instance from start to finish.")
      ]),
      chapter("Methods and practice", "How work in #{subject} is actually done.", [
        section("A standard method", "The usual sequence a practitioner follows."),
        section("Common mistakes", "The errors that waste the first weeks.")
      ]),
      chapter("Judgment and sources", "How to check a claim and where to read next.", [
        section("Edge cases", "What changes when inputs are missing or extreme."),
        section("References", "Primary sources and standard references for #{subject}.")
      ])
    ]
  end

  defp chapter(title, summary, sections) do
    %{"title" => title, "summary" => summary, "sections" => sections}
  end

  defp section(title, summary), do: %{"title" => title, "summary" => summary}

  defp wiki_for(title) when is_binary(title) and title != "", do: [title]
  defp wiki_for(_title), do: []

  defp normalize(text) when is_binary(text), do: String.downcase(text)
  defp normalize(_text), do: ""

  defp contains?(text, key), do: String.contains?(text, key)

  @spec skill_name(integer() | nil) :: String.t() | nil
  def skill_name(id) when is_integer(id) do
    case Catalog.fetch(id) do
      {:ok, skill} -> skill.name
      :error -> nil
    end
  end

  def skill_name(_id), do: nil
end
