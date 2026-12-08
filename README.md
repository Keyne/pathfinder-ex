# Pathfinder

**Stack: Elixir + Phoenix LiveView**

Pathfinder turns a free-text goal into a skill gap and a learning path, using the Proxify catalog in `skills.json`. The page is one learner, five sections, and an agent that can fail without taking the plan down.

## Five capabilities

| Capability | What you see | Where it lives |
|---|---|---|
| Skill profile | Name, goal, skills with level and years | `Pathfinder.Learners`, `Pathfinder.Profile` |
| Gap analysis | Missing skills, including prerequisites, editable | `Pathfinder.Gap` |
| Learning path | WBS sheet: index, status, hours, predecessors, weeks, and a bar | `Pathfinder.Schedule`, `Pathfinder.Path` |
| Progress and re-plan | Mark done, up next, added/removed diff | `Pathfinder.Progress`, `Pathfinder.Planning` |
| Agent | Goal to skills, explanations, skips and order | `Pathfinder.LLM`, `Pathfinder.Suggestions` |

`parent_id` in `skills.json` is a taxonomy category. Learning edges and base hours are in `priv/prereqs.json`. Subtopics are in `priv/topics.json`. A skill has between three and sixteen direct subtopics, and those hours sum to the skill. HTML is 24 hours and CSS is 24 hours so the outline can cover a book-sized first pass. The file is recursive. The path still orders skills by prerequisite edges. Section 3 is a task sheet: one row per step, with a WBS index (`PF-1`, `PF-1.1`), a status circle, hours, predecessors, start and finish weeks, and a compact bar. Inside a skill each subtopic follows the previous one. The first subtopic of a skill starts after the last subtopic of each prerequisite still on the path. A known prerequisite is omitted. Weeks assume 10 hours a week. Indexes renumber when the path changes. Clicking the circle marks that step done or undoes it. A skill is done when every subtopic is. **Up next** names the next subtopic. Opening a row shows its summary and its children. HTML, CSS, React.js, Python, SQL, and Django include a third level. **Go deeper** asks the same LLM chain for the next level and caches it by skill id and node path. Deeper rows have no hours. Without a key, the fallback says it is a template, not an LLM answer.

## LLM chain and failure

`Pathfinder.LLM.Router` tries providers in order:

1. **Grok** when `XAI_API_KEY` is set (OpenAI-compatible `https://api.x.ai/v1/chat/completions`). The default timeout is 20 seconds (`XAI_TIMEOUT_MS` in `.env.example`). A live `grok-4` reply often takes several seconds, and a shorter timeout was tripping the circuit during the demo.
2. **Ollama** when `OLLAMA_URL` is set. The default timeout is 60 seconds (`OLLAMA_TIMEOUT_MS`). A live check with `llama3.2` 3B on CPU answered Go deeper in 10–37 seconds, so 8 seconds was too short.
3. **Deterministic fallback** when both are skipped, time out, return HTTP 5xx, return JSON the catalog cannot use, or the circuit is open.

The advisor prompt includes skills the learner already holds. It asks for skips that profile likely covers, each with a confidence and a reason, and for a preferred order with a justification even when that order matches the current path. `Pathfinder.Suggestions` still refuses an order that breaks a prerequisite and cites the edge. The tests cover that JSON shape with a stub. A live `grok-4` check still needs `XAI_API_KEY` locally.

The badge names who answered. A sentence under it says why the fallback was used (outage, timeout, server error, unusable response, open circuit, or no key). Unknown skill ids are dropped from a suggestion when the rest is usable, and rejected entirely when nothing usable remains. Timeouts and HTTP 5xx open a supervised circuit breaker. Bad JSON does not. After the cooldown the next call is tried again.

**Simulate LLM outage** on the Agent section skips Grok and Ollama for that browser session. `LLM_FORCE_FAIL=1` (also `true`, `yes`, or `on`) starts the page in that mode.

## Quick start

Requirements: Elixir 1.18, Erlang/OTP 27, and SQLite.

```bash
mix setup
mix phx.server
```

Open http://localhost:4000 and click **Load demo learner**.

`mix setup` fetches dependencies, creates `pathfinder_dev.db`, migrates, and builds assets. The database file is gitignored.

```bash
mix test
mix format --check-formatted
mix credo --strict
```

Tests do not call Grok or Ollama.

To call Grok for real, from a shell that has your key (do not commit it):

```bash
export XAI_API_KEY=your-key
mix pathfinder.smoke
```

With no key the task prints instructions and exits non-zero. It does not invent a result.

Optional, once per clone: `git config core.hooksPath .githooks` so commits of `.env` files are rejected. Copy `.env.example` to `.env` only on your machine.

A timed recording script is in [docs/DEMO.md](docs/DEMO.md).

## Architecture

```mermaid
flowchart LR
  LiveView[PlannerLive] --> Planning
  Planning --> Gap
  Planning --> Path
  Planning --> Progress
  LiveView --> Learners
  LiveView --> Router[LLM.Router]
  Router --> Grok
  Router --> Ollama
  Router --> Fallback
  Router --> Breaker[CircuitBreaker]
  Suggestions --> Graph
  Path --> Graph
  Gap --> Graph
```

`Pathfinder.Planning` is the boundary the LiveView uses for the plan. `Pathfinder.Learners` is the only module that writes the database. The LLM modules do not touch Ecto. A suggestion changes the plan only after `Pathfinder.Suggestions` accepts it.

## Agentic tools

Conventions for coding agents are in [AGENTS.md](AGENTS.md). Decisions D1–D27 and why they were made are in [.worklog/README.md](.worklog/README.md). Sanitized session logs for days 1–3 are in [.worklog/sessions/](.worklog/sessions/). Commit messages carry `Decision: Dn` trailers. Do not squash or rebase that history.
