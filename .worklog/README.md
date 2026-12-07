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

- **When:** day 1. **Area:** interface
- **Choice:** Phoenix LiveView, from `mix phx.new` (Bandit, SQLite, no mailer, no gettext).
- **Why:** LiveView keeps the plan on the server. Trade-off: a larger scaffold than a library project.
- **Commits:** `c659be9`, `3512f21`, `42f33fa`
### D2. SQLite through Ecto for learner state

- **When:** day 1. **Area:** data
- **Choice:** Ecto with SQLite, wired by the Phoenix generator.
- **Why:** Changesets store the profile and SQLite needs no extra service. Trade-off: tests stay synchronous.
- **Commits:** `c659be9`, `dd602ca`

### D3. Prerequisite DAG in a validated JSON file

- **When:** day 1. **Area:** data
- **Choice:** `priv/prereqs.json`, checked by `Pathfinder.Graph` at compile time. `parent_id` stays a taxonomy category.
- **Why:** a file is easy to diff. Trade-off: the edges are judgment calls. RabbitMQ's parent is DevOps, but its prerequisite is Linux.
- **Commits:** `10a299c`

### D4. Gap is the unmet closure, with add and remove

- **When:** day 1. **Area:** architecture
- **Choice:** closure of the targets, drop skills at working level (2) or above, then drop excluded skills.
- **Why:** prerequisites have to appear. An excluded prerequisite is skipped rather than blocking the dependent skill.
- **Commits:** `a09ad48`, `3512f21`

### D5. Topological path with level-adjusted hours

- **When:** day 1. **Area:** architecture
- **Choice:** Kahn order, ties by skill name. Level 0 keeps full hours, level 1 keeps half, and level 1 with two or more years keeps 40%.
- **Why:** a stable order makes the replan diff mean something. The ratios are a simple model, not a curriculum.
- **Commits:** `0d14d91`, `3512f21`

### D6. Show a diff when the plan changes

- **When:** day 1. **Area:** architecture
- **Choice:** `Progress.diff/2` reports added ids, removed ids, and whether shared steps changed order. Done flags stay if the skill remains.
- **Why:** the demo has to show the change. The diff is pure, so it is tested without LiveView.
- **Commits:** `6934566`, `3512f21`

### D7. LLM behind a behaviour, with a breaker and a fallback

- **When:** day 1. **Area:** agent setup
- **Choice:** Grok, then Ollama if `OLLAMA_URL` is set, then a keyword fallback. Timeouts and HTTP failures open the breaker. Bad JSON does not.
- **Why:** tests inject failures without a key. Trade-off: an odd goal starts from Git until a model is configured.
- **Commits:** `25ab712`, `3512f21`

### D8. Format, Credo, and CI on day 1

- **When:** day 1. **Area:** tooling
- **Choice:** `mix format`, `mix credo --strict`, GitHub Actions, and a hook that refuses `.env` (`.env.example` is allowed).
- **Why:** the history is part of the review. Enable the hook with `git config core.hooksPath .githooks`.
- **Commits:** `1fff80c`

### D9. Smoke task does not invent a Grok result

- **When:** day 2. **Area:** agent setup
- **Choice:** `mix pathfinder.smoke` reads `XAI_API_KEY` from the environment. No key prints instructions and exits non-zero.
- **Why:** a fake transcript would not be a live call. CI cannot prove Grok itself.
- **Commits:** `a8ebccd`

### D10. Suggestions are checked against prerequisite edges

- **When:** day 2. **Area:** architecture
- **Choice:** a skip sets working level and the gap is recomputed. A reorder that breaks an edge is rejected with a sentence that names both skills.
- **Why:** the graph, not the model, decides what is learnable next. The check is pure, so it needs no key.
- **Commits:** `c1ea200`

### D11. Show accept or reject, and a switch for an LLM outage

- **When:** day 2. **Area:** interface
- **Choice:** five sections. An illegal order leaves the path and prints the rejection. `LLM_FORCE_FAIL` and the page toggle skip Grok and Ollama.
- **Why:** the video can show the failure path with one click. The fallback proposes an illegal order so the refusal is visible without a key.
- **Commits:** `9e10f75`, `d24c3bd`

### D12. Demo learner, async agent calls, and a named fallback

- **When:** day 3. **Area:** interface
- **Choice:** "Load demo learner" sets Ada, goal React, JavaScript already working. Agent calls use `start_async`. The badge says why the fallback was used.
- **Why:** the shot list can start on a full path. Trade-off: loading the demo replaces the current learner.
- **Commits:** `8253614`, `d7e224d`, `fe58cf8`

### D13. Typespecs in CI, not Dialyzer

- **When:** day 3. **Area:** tooling
- **Choice:** no Dialyzer job. `mix format --check-formatted` stays. Public planning and LLM functions keep `@spec`.
- **Why:** a PLT build dominates CI time. Trade-off: a wrong spec can still pass.
- **Commits:** `dcd0d2b`

### D14. Session logs sit next to the decision log

- **When:** day 4. **Area:** agent setup
- **Choice:** `.worklog/sessions/`. A second pass redacts leftover home paths, subscription ids, a numeric user id, and the Phoenix dev signing secrets.
- **Why:** reviewers look beside this file. The transcripts were copied, not rewritten. See `.worklog/sessions/README.md`.
- **Commits:** `b1eb1ca`

### D15. Path weeks follow the hours still left

- **When:** day 4. **Area:** interface
- **Choice:** the path header uses the same `weeks_left/2` as Progress: total hours, hours left, and weeks left at 10 hours a week.
- **Why:** after a step is marked done, total weeks and weeks left were different numbers. Trade-off: the header no longer shows the original full-path week count.
- **Commits:** `a06b69f`

### D16. A held skill with no years omits the year count

- **When:** day 4. **Area:** interface
- **Choice:** the profile line is "HTML · working" when years are 0, and still "JavaScript · working · 3 years" when years are set. It does not say "known (skipped)".
- **Why:** the profile stores level and years. Zero years is omitted, for a skip and for a skill added by hand.
- **Commits:** `a06b69f`
### D17. Default Grok timeout is 20 seconds

- **When:** day 4. **Area:** agent setup
- **Choice:** `XAI_TIMEOUT_MS` defaults to 20000 in runtime config, `.env.example`, and `Pathfinder.LLM.Grok`. Ollama stays at 8 seconds.
- **Why:** a live `grok-4` call takes several seconds, and eight seconds was long enough to time out mid-demo and open the circuit. Trade-off: a dead call waits longer before the fallback answers.
- **Commits:** `700bf4a`

### D18. The advisor must engage, and the graph still decides

- **When:** day 4. **Area:** agent setup
- **Choice:** the suggest prompt includes held skills and asks for skips with a confidence and a reason, plus a full order and `order_reason` even when the order matches. The page shows that argument. `Suggestions` still refuses an illegal order and cites the edge.
- **Why:** live `grok-4` returned only "Current order is logical." The old prompt said to return empty arrays when nothing should change. The new shape is tested with a stub.
- **Commits:** `2263a5a`

### D19. Subtopics sit under the skill, and the DAG still orders skills

- **When:** day 4. **Area:** architecture
- **Choice:** `priv/topics.json`, keyed by skill id. A topic may contain topics. The file is two levels deep, three to six topics, hours summing to the skill. Indexes come from path position. `progress_marks.topic_id` stores a subtopic; blank means the whole skill.
- **Why:** the path was only HTML, CSS, and React. Trade-off: the hours are curated estimates. Skips and prerequisite checks stay at skill level.
- **Commits:** `3d28160`
### D20. Agent sentences use skill names

- **Choice:** prompts say to write names in prose and keep ids in JSON. `Pathfinder.LLM.Names` rewrites a bare catalog id in that prose. A count such as "10 hours" or "3 years" is left alone.
- **Why:** a live Grok summary said "Skips for 21 and 22". Validation still uses the ids.
- **Commits:** `48bfcf5`
### D21. The path is a task sheet with a week schedule

- **Choice:** `Pathfinder.Schedule` sets predecessors and start and finish weeks. The page is one row per step: a status circle, name, hours, predecessors, weeks, and a bar. A skill row rolls its subtopics up.
- **Commits:** `833d15d`
### D22. Deeper outline levels are requested, then cached
- **Choice:** every node has a summary. Demo skills include a third level in `priv/topics.json`. **Go deeper** uses the existing LLM chain and stores the result in `topic_depths` by skill id and node path. The next prompt and breadcrumb read that cache. A child that repeats an ancestor or sibling is dropped. Hours stop at the subtopic.
- **Commits:** `7fb4017`, `9b83c5f`
### D23. The status circle is not the row toggle

- **Choice:** the circle marks the subtopic or the skill and does not open or close the row. The provider badge is shown only when the focused node's text came from the cache. Templated summaries in `priv/topics.json` were rewritten as specific sentences.
- **Commits:** `831622c`
### D24. Wikipedia links sit under each outline node
- **Choice:** each node lists 2–4 English Wikipedia articles, broad first, with a local W mark. Generated titles are resolved with a short timeout and cached; a miss or the fallback is one search link. The REST summary API dropped 404s and disambiguation pages.
- **Commits:** `c072a64`
### D25. A full-width dark project sheet, and a wider demo outline
- **Choice:** the page uses the window width on a near-black theme. The path is a frozen task grid plus a scrolling week timeline, with summary brackets and a link into each bar. HTML is 24 hours and CSS is 24. Those two, plus JavaScript, React.js, and Django, follow book and spec outlines and name their sources. The other skills keep their shorter trees.
- **Commits:** `466dc09`
### D26. Go deeper shows that it is working
- **Choice:** the button says Asking Grok at once, a second click on the same node is ignored, and the call stays off the LiveView process. The children scroll into view. A failure keeps the fallback text and a Retry button.
- **Commits:** `fb921c7`
