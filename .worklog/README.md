# Work log

Record the decisions that shaped your solution, and why you made them. Pick real choices you had to weigh, not every small step. Judges and reviewers read this alongside your code, demo and agent files. Keep it short. Don't put your name or other personal details in this file.

## Linking decisions to your git history

Every decision must be traceable in your commits. Follow these three rules:

1. **Give each decision an ID**: `D1`, `D2`, `D3`, and so on, in the order you make them.
2. **Log it when you make it.** Add the entry to this file in the same commit as the first code that carries the decision out, or in an earlier commit. Don't write the log at the end.
3. **Tag every commit that carries the decision out** with a trailer on the last line of the commit message, for example `Decision: D4`. A commit that carries out more than one decision gets one trailer line per decision.

Don't squash, rebase or force-push your history, because that removes the link between this log and your code.

Check your links before you submit with `git log --grep="Decision: D4" --oneline` and `git log --oneline -- .worklog/README.md`. The first should list the commits for that decision. The second should show this file growing over the five days, not appearing in one commit at the end.

## About your build

| | |
|---|---|
| Stack you built in | Elixir + Phoenix LiveView |
| Interface (API, CLI, UI, other) | UI (Phoenix LiveView) |
| Coding agent(s) and model(s) | Cursor cloud agent, Grok 4.7 |
| LLM used in the agent feature | xAI Grok, then Ollama, then a deterministic fallback |
| Extensions built, if any | Go deeper (recursive LLM drill-down); Wikipedia links per topic; the recursive subtopic tree; the MS Project-style task sheet with WBS indexes |

## Decisions

### D1. Phoenix LiveView as the interface
- **When:** day 1. **Area:** interface
- **Context:** The five capabilities have to be visible on one screen, and the assigned stack is Elixir.
- **Options considered:** a JSON API with no UI; a CLI; Phoenix LiveView.
- **Choice:** Phoenix LiveView, from `mix phx.new` (Bandit, SQLite, no mailer, no gettext). **Why:** LiveView is the idiomatic UI for this stack and keeps the plan on the server. Trade-off: a larger scaffold than a library project.
- **Agent's role:** The brief fixed the stack. The agent ran the generator and kept the stock home page until the planner page replaced it.
- **Commits:** `c659be9`, `3512f21`, `42f33fa`. **Looking back:** Same choice. A thinner layout would have been enough, and the stock page is only a placeholder.
### D2. SQLite through Ecto for learner state
- **When:** day 1. **Area:** data
- **Context:** The profile, gap edits, and progress have to survive a restart, and the demo is a single local process.
- **Options considered:** ETS or DETS; Postgres; SQLite via Ecto (`ecto_sqlite3`).
- **Choice:** Ecto with SQLite, wired by the Phoenix generator. **Why:** Changesets and migrations are the usual Phoenix way to store a profile, and SQLite needs no extra service. Trade-off: tests stay synchronous, because SQLite does not like a shared sandbox running in parallel.
- **Agent's role:** The brief allowed ETS/DETS or SQLite. The agent picked SQLite at generation time so later commits only add schemas.
- **Commits:** `c659be9`, `dd602ca`. **Looking back:** Same choice for a local demo. Postgres would be the swap if this ever had more than one user writing at once.
### D3. Prerequisite DAG in a validated JSON file
- **When:** day 1. **Area:** data
- **Context:** `skills.json` `parent_id` is a taxonomy category. Treating it as "learn the parent first" is wrong for several skills.
- **Options considered:** use `parent_id` as the prerequisite; store edges in SQLite; a JSON file checked in code.
- **Choice:** `priv/prereqs.json` (direct prerequisites and base hours). `Pathfinder.Graph` rejects unknown ids, missing skills, bad hours, and cycles at compile time. **Why:** a file is easy to diff and test. Trade-off: the edges are judgment calls. RabbitMQ's parent is DevOps, but its learning prerequisite is Linux.
- **Agent's role:** The brief required a separate DAG. The agent authored the edges and the validator.
- **Commits:** `10a299c`. **Looking back:** Review the edges before the demo. A few (Jira after project management, LangChain after the OpenAI API skill) are opinions.
### D4. Gap is the unmet closure, with add and remove
- **When:** day 1. **Area:** architecture
- **Context:** A React.js target without HTML, CSS, and JavaScript is an incomplete plan, and the list still has to be editable.
- **Options considered:** direct targets only; the closure with no edits; the closure plus include and exclude.
- **Choice:** closure of the targets and any included skills, drop skills at working level (2) or above, then drop excluded skills. **Why:** prerequisites have to appear or the path is dishonest. Trade-off: an excluded prerequisite is skipped rather than blocking the dependent skill.
- **Agent's role:** The brief asked for an editable graph diff. The agent set "met" at working level.
- **Commits:** `a09ad48`, `3512f21`. **Looking back:** Review that threshold. Using proficient (3) would leave more skills on the path.
### D5. Topological path with level-adjusted hours
- **When:** day 1. **Area:** architecture
- **Context:** The path needs an order and a time estimate that responds to the profile.
- **Options considered:** let the LLM order the steps; alphabetical order; fixed hours in topological order; topological order with hours scaled by level and years.
- **Choice:** Kahn order, ties by skill name. Level 0 keeps full hours, level 1 keeps half, and level 1 with two or more years keeps 40%. Weeks are ten hours. **Why:** the order has to stay stable so tests and the replan diff mean something. Trade-off: the ratios are a simple model, not a curriculum.
- **Agent's role:** The brief asked for prerequisites first and estimates adjusted by level. The agent added the years discount and the ten-hour week.
- **Commits:** `0d14d91`, `3512f21`. **Looking back:** Review the ratios before recording the demo. They are easy to explain and easy to disagree with.
### D6. Show a diff when the plan changes
- **When:** day 1. **Area:** architecture
- **Context:** Progress has to say what is done, what is next, and what happens when the goal or the skills change.
- **Options considered:** recompute and drop the old plan; store done flags only; keep the previous skill ids and diff them.
- **Choice:** `Progress.diff/2` reports added ids, removed ids, and whether shared steps changed order. A finished skill stays finished if it remains. **Why:** the demo has to show the change, not only a new list. The diff is pure, so it is tested without LiveView.
- **Agent's role:** The brief required a visible diff. The agent kept the diff pure.
- **Commits:** `6934566`, `3512f21`. **Looking back:** Same shape. The page renders the added and removed skills when the plan changes.
### D7. LLM behind a behaviour, with a breaker and a fallback
- **When:** day 1. **Area:** agent setup
- **Context:** The agent has to map a goal and explain steps, and the demo still has to work when the model call fails. CI cannot need a key.
- **Options considered:** call Grok from the LiveView; one client with a try/rescue; a behaviour with Grok, then Ollama, then a deterministic fallback, plus a circuit breaker.
- **Choice:** Grok if `XAI_API_KEY` is set, then Ollama if `OLLAMA_URL` is set, then a keyword fallback. Timeouts and HTTP failures open the breaker. Bad JSON does not. **Why:** tests inject failures without a key. Trade-off: an odd goal starts from Git until a model is configured.
- **Agent's role:** The brief required this chain. The agent chose not to open the circuit on a schema failure, because a bad answer is not a dead network.
- **Commits:** `25ab712`, `3512f21`. **Looking back:** That split keeps one invented skill id from disabling Grok for the rest of a demo.
### D8. Format, Credo, and CI on day 1
- **When:** day 1. **Area:** tooling
- **Context:** The generator, the agent, and later edits will disagree about formatting, and a red `mix test` is hard to see in the history.
- **Options considered:** wait until the end of the week; check format and tests locally only; GitHub Actions plus a hook that rejects `.env`.
- **Choice:** `mix format`, `mix credo --strict`, GitHub Actions, and `.githooks/pre-commit` refusing `.env` (`.env.example` is allowed). **Why:** the history is part of the review. CI does not depend on the hook being installed.
- **Agent's role:** The brief asked for format, Credo, CI, and a secret-blocking hook. The agent added all four before calling the day done.
- **Commits:** `1fff80c`. **Looking back:** Same choice. The hook still has to be turned on once per clone.
### D9. Smoke task does not invent a Grok result
- **When:** day 2. **Area:** agent setup
- **Context:** The real model path has to be runnable, and this environment has no API key to call.
- **Options considered:** commit a fake successful transcript; skip the task; `mix pathfinder.smoke` calls Grok only when `XAI_API_KEY` is set.
- **Choice:** no key prints instructions and exits non-zero. Parsing still rejects unknown ids. **Why:** a fake transcript would not be a live call. Trade-off: CI cannot prove Grok itself.
- **Agent's role:** The brief said not to fake a live result. The agent stopped at instructions when no key was present.
- **Commits:** `a8ebccd` (not on main; on `origin/cursor/day2-suggestions-and-smoke-3ae9`). On main: `0178468` (squash of PR #2). **Looking back:** Same choice. The key must stay out of the repo.
### D10. Suggestions are checked against prerequisite edges
- **When:** day 2. **Area:** architecture
- **Context:** Applying a skip or a new order blindly can put a skill ahead of something it requires.
- **Options considered:** trust the model; accept any permutation; accept a reorder only when every prerequisite still on the path stays earlier.
- **Choice:** a skip sets working level and the gap is recomputed. A reorder that breaks an edge is rejected with a sentence that names both skills. **Why:** the graph, not the model, decides what is learnable next.
- **Agent's role:** The brief required accept or reject with a cited edge. The agent put that rule in a pure module so tests do not need a key.
- **Commits:** `c1ea200` (not on main; on `origin/cursor/day2-suggestions-and-smoke-3ae9`). On main: `0178468` (squash of PR #2). **Looking back:** Review the rejection wording. It has to be readable in the demo video.
### D11. Show accept or reject, and a switch for an LLM outage
- **When:** day 2. **Area:** interface
- **Context:** The demo has to show a suggestion applied or refused, and the fallback when the model is down, without a real outage.
- **Options considered:** hide suggestions until Grok answers; apply every suggestion; show Accept and Dismiss, refuse an illegal order, and a toggle plus `LLM_FORCE_FAIL`.
- **Choice:** five sections. An illegal order leaves the path and prints the rejection. The outage switch skips Grok and Ollama. **Why:** the video can show the failure path with one click. The fallback proposes an illegal order so the refusal is visible without a key.
- **Agent's role:** The brief asked for a visible outage. The graph sentence still appears when the model is skipped.
- **Commits:** `9e10f75`, `d24c3bd` (not on main; on `origin/cursor/day2-suggestions-and-smoke-3ae9`). On main: `0178468` (squash of PR #2). **Looking back:** The illegal fallback order is for the demo. A real model should usually propose a legal one.
### D12. Demo learner, async agent calls, and a named fallback
- **When:** day 3. **Area:** interface
- **Context:** The demo video needs a full path on screen, and a slow model call must not freeze the page.
- **Options considered:** type the profile by hand each take; block the LiveView on the HTTP call; load a demo learner and use `start_async`, with the badge naming the fallback reason.
- **Choice:** "Load demo learner" sets Ada, goal React, JavaScript already working. Agent calls use `start_async`. The badge says why the fallback was used. **Why:** the shot list can start on a full path. Trade-off: loading the demo replaces the current learner.
- **Agent's role:** The brief asked for a visible failure path. The agent added the named reason and the async call.
- **Commits:** `8253614`, `d7e224d`, `fe58cf8` (not on main; on `origin/cursor/day3-demo-and-docs-3ae9`). On main: `cead388` (squash of PR #3). **Looking back:** Same shape. The demo note has to stay out of the way of the path.
### D13. Typespecs in CI, not Dialyzer
- **When:** day 3. **Area:** tooling
- **Context:** Dialyzer would make CI slow, and the README still had to explain how to run the demo.
- **Options considered:** add Dialyzer; typespecs only in review; keep format in CI and `@spec` on public planning and LLM functions, plus a timed demo script.
- **Choice:** no Dialyzer job. `mix format --check-formatted` stays. Public planning and LLM functions keep `@spec`. **Why:** a PLT build dominates CI time. Trade-off: a wrong spec can still pass.
- **Agent's role:** The brief asked for a clean CI. The agent chose not to add Dialyzer.
- **Commits:** `dcd0d2b` (not on main; on `origin/cursor/day3-demo-and-docs-3ae9`). On main: `cead388` (squash of PR #3). **Looking back:** Same choice. Specs are documentation, not a proof.
### D14. Session logs sit next to the decision log
- **When:** day 4. **Area:** agent setup
- **Context:** Reviewers look at agent transcripts beside the decision log.
- **Options considered:** leave transcripts only in the agent UI; commit raw logs; commit a sanitized copy under `.worklog/sessions/`.
- **Choice:** `.worklog/sessions/`. A second pass redacts home paths, subscription ids, a numeric user id, and the Phoenix dev signing secrets. **Why:** reviewers look beside this file. The transcripts were copied, not rewritten.
- **Agent's role:** The brief asked for session logs. The agent exported them and redacted secrets.
- **Commits:** `b1eb1ca`. **Looking back:** Same choice. The redaction list has to be checked again if new logs are added.
### D15. Path weeks follow the hours still left
- **When:** day 4. **Area:** interface
- **Context:** After a step is marked done, the path header and Progress showed different week counts.
- **Options considered:** show the original full-path weeks; show only hours; use the same `weeks_left/2` as Progress.
- **Choice:** the path header uses `weeks_left/2`: total hours, hours left, and weeks left at 10 hours a week. **Why:** the two numbers disagreed. Trade-off: the header no longer shows the original full-path week count.
- **Agent's role:** The agent noticed the mismatch and used the progress formula.
- **Commits:** `a06b69f`. **Looking back:** Same choice. One formula is easier to explain on camera.
### D16. A held skill with no years omits the year count
- **When:** day 4. **Area:** interface
- **Context:** A skill with years 0 rendered as "0 years", including skips and skills added by hand.
- **Options considered:** always print years; print "known (skipped)"; omit the year count when years are 0.
- **Choice:** "HTML · working" when years are 0, and "JavaScript · working · 3 years" when years are set. **Why:** the profile stores level and years, not whether a skip added the skill.
- **Agent's role:** The agent dropped the zero-year suffix and left the skip out of the label.
- **Commits:** `a06b69f`. **Looking back:** Same choice. Zero years was the odd part.
### D17. Default Grok timeout is 20 seconds
- **When:** day 4. **Area:** agent setup
- **Context:** A live `grok-4` call takes several seconds, and the 8 second timeout opened the circuit mid-demo.
- **Options considered:** keep 8 seconds; raise the timeout only for the smoke task; raise the `XAI_TIMEOUT_MS` default to 20000.
- **Choice:** `XAI_TIMEOUT_MS` defaults to 20000. Ollama stayed at 8 seconds in this decision. **Why:** eight seconds was long enough to time out mid-demo. Trade-off: a dead Grok call waits longer.
- **Agent's role:** The agent raised the Grok default after a live timeout.
- **Commits:** `700bf4a`. **Looking back:** Same choice for Grok. Ollama on CPU needs longer. See D27.
### D18. The advisor must engage, and the graph still decides
- **When:** day 4. **Area:** agent setup
- **Context:** Live `grok-4` returned only "Current order is logical" because the prompt said to return empty arrays when nothing should change.
- **Options considered:** keep the quiet prompt; force a suggestion every time; ask for skips with confidence and a reason, and an `order_reason` even when the order matches.
- **Choice:** the suggest prompt includes held skills and asks for skips plus a full order and `order_reason`. `Suggestions` still refuses an illegal order and cites the edge. **Why:** the old prompt told the model to stay silent. The new shape is tested with a stub.
- **Agent's role:** The agent retuned the prompt and left the graph as the authority.
- **Commits:** `2263a5a`. **Looking back:** A live check still needs a key. The stub covers the shape.
### D19. Subtopics sit under the skill, and the DAG still orders skills
- **When:** day 4. **Area:** architecture
- **Context:** The path was only skill names. A learner needs the pieces inside HTML, CSS, and the rest.
- **Options considered:** leave skills as single steps; generate every subtopic with the LLM; curate `priv/topics.json` and let the DAG still order skills.
- **Choice:** `priv/topics.json`, keyed by skill id. A topic may contain topics. Hours of direct subtopics sum to the skill. `progress_marks.topic_id` stores a subtopic; blank means the whole skill. **Why:** the path was only HTML, CSS, and React. Trade-off: the hours are curated estimates. Skips stay at skill level.
- **Agent's role:** The brief's path was skill-level. The agent added the tree and kept the DAG on skills.
- **Commits:** `3d28160`. **Looking back:** Major skills later grew past six subtopics. The hour sum still holds.
### D20. Agent sentences use skill names
- **When:** day 4. **Area:** agent setup
- **Context:** A live Grok summary said "Skips for 21 and 22".
- **Options considered:** leave ids in prose; a prompt-only instruction; rewrite bare catalog ids after validation.
- **Choice:** prompts say to write names and keep ids in JSON. `Pathfinder.LLM.Names` rewrites a bare catalog id. Counts such as "10 hours" or "3 years" stay. **Why:** the reader should see skill names. Validation still uses the ids.
- **Agent's role:** The agent added the rewrite after the live summary used ids.
- **Commits:** `48bfcf5`. **Looking back:** Same choice. The rewrite is a safety net, not a substitute for the prompt.
### D21–D26. The task sheet, depth, links, and a visible wait
- **When:** day 4. **Area:** interface. Trailers `Decision: D21` through `Decision: D26` stay on the commits below (`git log --grep`).
- **Context:** The tree was a card list, then a sheet whose circle, depth, links, width, and Go deeper click each needed a pass.
- **Options considered:** keep the card list; ship one polished sheet; separate releases for the circle, depth, links, width, and loading state.
- **Choice:** one task sheet, six passes. D21 (`833d15d`) sets predecessors and weeks. D22 (`7fb4017`, `9b83c5f`) caches Go deeper by skill id and path. D23 (`831622c`) makes the circle mark done without toggling the row. D24 (`c072a64`) adds Wikipedia links. D25 (`466dc09`) uses the full window, a dark theme, and HTML and CSS at 24 hours. D26 (`fb921c7`) shows the wait at once and ignores a repeat click. **Why:** each pass fixed a demo problem: order and time, depth, a dead circle, sources, a narrow column, and a silent wait.
- **Agent's role:** The agent implemented each pass on the same sheet and tagged that commit with its own Decision trailer.
- **Commits:** `833d15d`, `7fb4017`, `9b83c5f`, `831622c`, `c072a64`, `466dc09`, `fb921c7` (all on main). **Looking back:** HTML and CSS grew to 24 hours. D26's label said "Asking Grok"; D27 makes it provider-neutral. The other 95 skills still have the shorter trees.
### D27. Ollama gets 60 seconds, and the log names the squashes
- **When:** day 5. **Area:** agent setup
- **Context:** An audit against the starter spec, plus a live Ollama check: `llama3.2` 3B on CPU answers Go deeper, but needs 10–37 seconds.
- **Options considered:** leave the 8 second Ollama timeout and the Grok-only labels; raise the timeout and make the waiting copy provider-neutral; rewrite history so the squashed commits reappear on main.
- **Choice:** `OLLAMA_TIMEOUT_MS` defaults to 60000. The Go deeper button says "Asking the LLM…". The fallback says it is not an LLM answer. This log restores Context, Options considered, Agent's role, and Looking back, and lists `0178468` and `cead388` beside the originals. History is not rewritten. **Why:** 8 seconds drops a working local model. The button was wrong when Ollama answered. Undoing the squash merges would need a force-push.
- **Agent's role:** The audit named the gaps. The agent restored the fields, pointed D9–D13 at the squash commits on main, and updated the timeout and the strings.
- **Commits:** `386a078`. **Looking back:** Confirm the 60 second timeout on the demo machine before recording.
### D28–D33. Review: rules, cost, eval, errors, retry, Wikipedia bounds
- **When:** review. **Area:** agent setup. Trailers `Decision: D28` through `Decision: D33`.
- **Choice:** D28 rewrites AGENTS.md from the code and this log. D29 logs Grok and Ollama token usage and shows last-call and session totals. D30 versions the four prompts and adds `mix pathfinder.eval` over eight catalog goals, writing `tmp/pathfinder-eval.json`. D31 maps Go deeper failures to one sentence. D32 retries a timeout or HTTP 5xx once before the circuit records a failure. D33 caps Wikipedia at 20 lookups and 1200 ms, with no retry. **Why:** review asked for cost, eval, plain errors, a single retry, and a documented lookup bound.
- **Agent's role:** The review named the six gaps. The agent kept gap, path, and catalog checks deterministic.
- **Commits:** `a5614e5`. **Looking back:** Live eval still needs `XAI_API_KEY`. The suite stays offline.
### D34. PHX_PATH prefixes generated URLs
- **When:** deploy. **Area:** interface
- **Choice:** `PHX_PATH` sets Endpoint `url: [path:]` at boot. nginx strips the prefix. Templates use `~p` and a `path-prefix` meta tag. **Why:** the app is published at `/pathfinder/` and still runs at `/` locally.
- **Commits:** `3f1a09c`.
### D35. Mix release, Docker, and SQLite directory on start
- **When:** deploy. **Area:** tooling
- **Choice:** `mix phx.gen.release --docker`, migrate on release start, create `DATABASE_PATH` parents. **Why:** the host can run systemd or Docker behind nginx.
- **Commits:** `d57c99c`.

## Anything else

PRs #2 and #3 were squash-merged by mistake (`0178468` and `cead388`). The original commits remain on `origin/cursor/day2-suggestions-and-smoke-3ae9` and `origin/cursor/day3-demo-and-docs-3ae9`. This history was not rewritten. Hour estimates and prerequisite edges are still judgment calls. One shared learner.
