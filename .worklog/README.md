# Work log

Record the decisions that shaped your solution, and why you made them. Pick real choices you had to weigh, not every small step. Judges and reviewers read this alongside your code, demo and agent files.

Keep it short: a few lines per field is enough. Don't put your name or other personal details in this file.

## Linking decisions to your git history

Every decision must be traceable in your commits. Follow these three rules:

1. **Give each decision an ID**: `D1`, `D2`, `D3`, and so on, in the order you make them.
2. **Log it when you make it.** Add the entry to this file in the same commit as the first code that carries the decision out, or in an earlier commit. Don't write the log at the end.
3. **Tag every commit that carries the decision out** with a trailer on the last line of the commit message:

   ```
   Add retry wrapper for outbound HTTP calls

   Decision: D4
   ```

   A commit that carries out more than one decision gets one trailer line per decision.

Don't squash, rebase or force-push your history, because that removes the link between this log and your code.

Check your links before you submit:

```
git log --grep="Decision: D4" --oneline
git log --oneline -- .worklog/README.md
```

The first command should list the commits for that decision. The second should show this file growing over the five days, not appearing in one commit at the end.

## About your build

| | |
|---|---|
| Stack you built in | Elixir + Phoenix LiveView |
| Interface (API, CLI, UI, other) | UI (Phoenix LiveView) |
| Coding agent(s) and model(s) | Cursor cloud agent, Grok 4.7 |
| LLM used in the agent feature | xAI Grok, then Ollama, then a deterministic fallback |
| Extensions built, if any | None yet |

## Decisions

### D1. Phoenix LiveView as the interface

- **When:** day 1
- **Area:** interface
- **Context:** The five capabilities have to be visible on one screen, and the assigned stack is Elixir.
- **Options considered:** a JSON API with no UI; a CLI; Phoenix LiveView.
- **Choice:** Phoenix LiveView, from `mix phx.new` (Bandit, SQLite, no mailer, no gettext).
- **Why:** LiveView is the idiomatic UI for this stack and keeps the plan on the server. Trade-off: a larger scaffold than a library project.
- **Agent's role:** The brief fixed the stack. The agent ran the generator and kept the stock home page until the planner page replaced it.
- **Commits:** `c659be9`, `3512f21`, `42f33fa`
- **Looking back:** Same choice. A thinner layout would have been enough, and the stock page is only a placeholder.

### D2. SQLite through Ecto for learner state

- **When:** day 1
- **Area:** data
- **Context:** The profile, gap edits, and progress have to survive a restart, and the demo is a single local process.
- **Options considered:** ETS or DETS; Postgres; SQLite via Ecto (`ecto_sqlite3`).
- **Choice:** Ecto with SQLite, wired by the Phoenix generator.
- **Why:** Changesets and migrations are the usual Phoenix way to store a profile. SQLite needs no extra service. Trade-off: tests stay synchronous, because SQLite does not like a shared sandbox running in parallel.
- **Agent's role:** The brief allowed ETS/DETS or SQLite. The agent picked SQLite at generation time so later commits only add schemas.
- **Commits:** `c659be9`, `dd602ca`
- **Looking back:** Same choice for a local demo. Postgres would be the swap if this ever had more than one user writing at once.

### D3. Prerequisite DAG in a validated JSON file

- **When:** day 1
- **Area:** data
- **Context:** `skills.json` `parent_id` is a taxonomy category. Treating it as "learn the parent first" is wrong for several skills.
- **Options considered:** use `parent_id` as the prerequisite; store edges in SQLite; a JSON file checked in code.
- **Choice:** `priv/prereqs.json`, one entry per catalog id (direct prerequisites and a base hour estimate). `Pathfinder.Graph` rejects unknown ids, missing skills, bad hours, and cycles, and the default graph is built at compile time.
- **Why:** the catalog is fixed for the hackathon, and a file is easy to diff and test. Trade-off: the edges are judgment calls, not Proxify data. RabbitMQ's parent is DevOps, but its learning prerequisite is Linux, which is the check that the two graphs stayed apart.
- **Agent's role:** The brief required a separate DAG. The agent authored the edges and the validator.
- **Commits:** `10a299c`
- **Looking back:** Review the edges before the demo. A few (Jira after project management, LangChain after the OpenAI API skill) are opinions.

### D4. Gap is the unmet closure, with add and remove

- **When:** day 1
- **Area:** architecture
- **Context:** A React.js target without HTML, CSS, and JavaScript is an incomplete plan, and the list still has to be editable.
- **Options considered:** direct targets only; the closure with no edits; the closure plus include and exclude.
- **Choice:** closure of the targets and any included skills, drop skills at working level (2) or above, then drop excluded skills.
- **Why:** prerequisites have to appear or the path is dishonest. Excluding one skill is how the gap is edited, even when a later step still depends on it. Trade-off: an excluded prerequisite is skipped rather than blocking the dependent skill.
- **Agent's role:** The brief asked for an editable graph diff. The agent set "met" at working level.
- **Commits:** `a09ad48`, `3512f21`
- **Looking back:** Review that threshold. Using proficient (3) would leave more skills on the path.

### D5. Topological path with level-adjusted hours

- **When:** day 1
- **Area:** architecture
- **Context:** The path needs an order and a time estimate that responds to the profile.
- **Options considered:** let the LLM order the steps; alphabetical order; fixed hours in topological order; topological order with hours scaled by level and years.
- **Choice:** Kahn order, ties broken by skill name. Base hours come from the DAG. Level 0 keeps the full estimate, level 1 keeps half, and level 1 with two or more years keeps 40%. The total is also shown as weeks of ten hours.
- **Why:** the order has to stay stable so tests and the replan diff mean something. The LLM may explain a step; on day 1 it does not own the order. Trade-off: the ratios are a simple model, not a curriculum.
- **Agent's role:** The brief asked for prerequisites first and estimates adjusted by level. The agent added the years discount and the ten-hour week.
- **Commits:** `0d14d91`, `3512f21`
- **Looking back:** Review the ratios before recording the demo. They are easy to explain and easy to disagree with.

### D6. Show a diff when the plan changes

- **When:** day 1
- **Area:** architecture
- **Context:** Progress has to say what is done, what is next, and what happens when the goal or the skills change.
- **Options considered:** recompute and drop the old plan; store done flags only; keep the previous skill ids and diff them.
- **Choice:** done flags are skill ids. `Progress.diff/2` reports added ids, removed ids, and whether the shared steps changed order. A finished skill stays finished if it is still on the new path.
- **Why:** the demo has to show the change, not only a new list. Trade-off: day 1's topological order does not reshuffle a set of skills that stayed, so the order flag matters more once an agent may suggest a new order. Added and removed are the visible part now.
- **Agent's role:** The brief required a visible diff. The agent kept the diff pure so it is tested without LiveView.
- **Commits:** `6934566`, `3512f21`
- **Looking back:** Same shape. The page renders the added and removed skills when the plan changes.

### D7. LLM behind a behaviour, with a breaker and a fallback

- **When:** day 1
- **Area:** agent setup
- **Context:** The agent has to map a goal and explain steps, and the demo still has to work when the model call fails. CI cannot need a key.
- **Options considered:** call Grok from the LiveView; one client with a try/rescue; a behaviour with Grok, then Ollama, then a deterministic fallback, plus a circuit breaker process.
- **Choice:** `Pathfinder.LLM`. Order is Grok (`XAI_API_KEY`, OpenAI-compatible API), then Ollama (only if `OLLAMA_URL` is set), then a keyword fallback. Each call has a timeout and a max token count. JSON is checked against the catalog. The breaker is a supervised GenServer. Timeouts and HTTP failures open it. Malformed JSON and unknown skill ids do not.
- **Why:** tests inject failures without a key. An open circuit skips a dead provider instead of hanging the page. Trade-off: the fallback is a keyword map, so an odd goal starts from Git until a model is configured.
- **Agent's role:** The brief required this chain. The agent chose not to open the circuit on a schema failure, because a bad answer is not a dead network.
- **Commits:** `25ab712`, `3512f21`
- **Looking back:** Review that split before day 2. It keeps one invented skill id from disabling Grok for the rest of a demo.

### D8. Format, Credo, and CI on day 1

- **When:** day 1
- **Area:** tooling
- **Context:** The generator, the agent, and later edits will disagree about formatting, and a red `mix test` is hard to see in the history.
- **Options considered:** wait until the end of the week; check format and tests locally only; GitHub Actions running format, Credo, and tests, plus a hook that rejects `.env` files.
- **Choice:** `mix format`, `mix credo --strict`, and a GitHub Actions workflow. `.githooks/pre-commit` refuses to commit `.env` (`.env.example` is allowed). Enable it with `git config core.hooksPath .githooks`.
- **Why:** the history is part of the review. A hook in the repo is visible even when a laptop never installed it, and CI is the check that does not depend on that. Trade-off: Credo's nesting limit pushed a few functions apart.
- **Agent's role:** The brief asked for format, Credo, CI, and a secret-blocking hook. The agent added all four before calling the day done.
- **Commits:** `1fff80c`
- **Looking back:** Same choice. The hook still has to be turned on once per clone.

### D9. Smoke task does not invent a Grok result

- **When:** day 2
- **Area:** agent setup
- **Context:** The real model path has to be runnable, and this environment has no API key to call.
- **Options considered:** commit a fake successful transcript; skip the task; `mix pathfinder.smoke` calls Grok only when `XAI_API_KEY` is set.
- **Choice:** the task reads the key from the environment only. No key prints instructions and exits non-zero. Parsing accepts numeric strings and a JSON object wrapped in prose, then the catalog check still rejects unknown ids.
- **Why:** a fake transcript would not be a live call. Trade-off: CI cannot prove Grok itself. Run `export XAI_API_KEY=...` then `mix pathfinder.smoke` locally.
- **Agent's role:** The brief said not to fake a live result. The agent stopped at instructions when no key was present.
- **Commits:** `a8ebccd`
- **Looking back:** Same choice. The key must stay out of the repo.

### D10. Suggestions are checked against prerequisite edges before they apply

- **When:** day 2
- **Area:** architecture
- **Context:** An agent can propose skips and a new order. Applying either blindly can put a skill ahead of something it requires.
- **Options considered:** trust the model; accept any permutation of the path; accept a reorder only when every prerequisite still on the path stays earlier, and treat a skip as marking the skill known.
- **Choice:** `Pathfinder.Suggestions`. A skip sets the skill to working level and the gap is recomputed. A reorder that breaks an edge is rejected with a sentence that names both skills and the edge. The same check runs on Grok output in the smoke task.
- **Why:** the graph, not the model, decides what is learnable next. Trade-off: a creative order that is still a valid learning sequence is kept, but only if it respects direct edges.
- **Agent's role:** The brief required accept or reject with a cited edge. The agent put that rule in a pure module so tests do not need a key.
- **Commits:** `c1ea200`
- **Looking back:** Review the wording of the rejection. It has to be readable in the demo video.

### D11. Show accept or reject, and a switch for an LLM outage

- **When:** day 2
- **Area:** interface
- **Context:** The demo has to show a suggestion being applied or refused, and the fallback when the model is down, without a real outage.
- **Options considered:** hide suggestions until Grok answers; apply every suggestion; show Accept and Dismiss, refuse an illegal order with the edge sentence, and a toggle plus `LLM_FORCE_FAIL` that skips Grok and Ollama.
- **Choice:** the page has five sections. Accepting a skip stores working level and recomputes the path. Accepting an illegal order leaves the path and prints the rejection. The outage switch is `aria-pressed` and starts on when `LLM_FORCE_FAIL` is `1`, `true`, `yes`, or `on`.
- **Why:** the video can show the failure path with one click. Trade-off: the deterministic fallback proposes a deliberately illegal order so the refusal is visible without a key.
- **Agent's role:** The brief asked for a visible outage and for the agent to argue about order. The argument is the graph sentence, so it still appears when the model is skipped.
- **Commits:** `9e10f75`, `d24c3bd`
- **Looking back:** The illegal fallback order is for the demo. A real model should usually propose a legal one.

### D12. Demo learner, async agent calls, and a named fallback

- **When:** day 3
- **Area:** interface
- **Context:** The video is three minutes. A frozen page or an unnamed fallback would fail it.
- **Options considered:** type the scenario live; seed on boot; a button that loads one learner. Block on the HTTP call, or `start_async`.
- **Choice:** "Load demo learner" sets Ada, goal React, JavaScript already working. Agent calls use `start_async`. The badge stays, and a sentence says why the fallback was used. A partly valid suggestion keeps the known ids.
- **Why:** the shot list can start on a full path, and a bad model reply does not crash the view. Trade-off: loading the demo replaces the current learner.
- **Agent's role:** The brief asked for a one-click start and a loading state. The agent used `start_async`.
- **Commits:** `8253614`, `d7e224d`, `fe58cf8`

### D13. Typespecs in CI, not Dialyzer

- **When:** day 3
- **Area:** tooling
- **Context:** Format and Credo already run. Dialyzer would check the specs.
- **Options considered:** add Dialyzer to GitHub Actions; leave specs as documentation.
- **Choice:** no Dialyzer job. `mix format --check-formatted` stays. Public planning and LLM functions keep `@spec`.
- **Why:** a PLT build dominates CI time. Trade-off: a wrong spec can still pass.
- **Agent's role:** The brief allowed Dialyzer if it was cheap. The agent judged it was not.
- **Commits:** `dcd0d2b`
