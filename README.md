# Pathfinder

**Stack: Elixir + Phoenix LiveView**

Pathfinder turns a free-text goal into a skill gap, a learning path, and a saved digital book, using the Proxify catalog in `skills.json`. Each signed-in workspace keeps its own learner and library. Anonymous visitors can read published docs at `/docs`. The studio still has five sections, and an agent that can fail without taking the plan down. Section 3 switches between the book reader and the timeline.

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

The badge names who answered. A sentence under it says why the fallback was used (outage, timeout, server error, rate limit, unusable response, open circuit, or no key). Unknown skill ids are dropped from a suggestion when the rest is usable, and rejected entirely when nothing usable remains. A timeout or HTTP 5xx is retried once after `LLM_RETRY_DELAY_MS` (default 200). The circuit records a failure only if that final attempt fails. A 4xx is not retried. Timeouts and HTTP 5xx open a supervised circuit breaker. Bad JSON and HTTP 429 do not. After the cooldown the next call is tried again.

Each Grok or Ollama call logs token usage (`prompt_tokens` / `completion_tokens` / `total_tokens` from Grok, `prompt_eval_count` / `eval_count` from Ollama). The Agent section shows the last call and a session total. The fallback has no token usage. If a provider omits the fields, the page says usage was not reported.

Prompts are versioned: `resolve_goal.v1`, `explain.v1`, `suggest.v1`, `deepen.v1`, `book_outline.v1`, and `book_expand.v4`.

## Wikipedia lookups

After a model **Go deeper** answer, Pathfinder resolves the article titles the model named. The fallback skips those lookups and shows one search link per child.

- Lookups run only after a Grok or Ollama Go deeper answer, once per child title.
- Each child may name at most 4 titles. A deepen answer has at most 5 children, so one call makes at most 20 lookups. `WIKI_MAX_LOOKUPS` (default 20) is the hard cap for that call.
- Each lookup times out at `WIKI_TIMEOUT_MS` (default 1200).
- Lookups do not retry. A miss, timeout, disambiguation, or HTTP error is skipped. If a child has no resolved article, the page shows a search link. A Wikipedia failure does not fail Go deeper.

Curated outline rows already store their Wikipedia links. Opening those rows does not call Wikipedia again.

**Simulate LLM outage** on the Agent section skips Grok and Ollama for that browser session. `LLM_FORCE_FAIL=1` (also `true`, `yes`, or `on`) starts the page in that mode.

## Quick start

Requirements: Elixir 1.18, Erlang/OTP 27, and SQLite.

```bash
mix setup
mix phx.server
```

Open http://localhost:4000, create an account, then open the studio and click **Load demo learner**. Leave `PHX_PATH` unset so the app stays at `/`. Published books appear at `/docs`.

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

To score Grok on the eight goals in `priv/eval_goals.json`:

```bash
export XAI_API_KEY=your-key
mix pathfinder.eval
```

The task writes `tmp/pathfinder-eval.json` with the prompt version, pass or fail for each goal, and token usage. `tmp/` is gitignored. Without a key the task prints instructions and exits non-zero.

To score book expansions against learning criteria:

```bash
mix pathfinder.eval_book --fallback
export XAI_API_KEY=your-key
mix pathfinder.eval_book
```

The book eval writes `tmp/pathfinder-eval-book.json`. `--fallback` scores the deterministic articles. With a key, Grok writes Level 2 and Level 3.

Optional, once per clone: `git config core.hooksPath .githooks` so commits of `.env` files are rejected. Copy `.env.example` to `.env` only on your machine.

A timed recording script is in [docs/DEMO.md](docs/DEMO.md).

## Production release and subpath

`PHX_PATH` sets the public URL prefix. Unset, empty, or `/` keeps local development and root deployments at `/`. `PHX_PATH=/pathfinder` makes `~p` links, static assets, and the LiveSocket path (`/pathfinder/live`) include that prefix. nginx should strip `/pathfinder` and proxy to Phoenix at `/`.

Example nginx location for `https://www.keyne.com.br/pathfinder/`:

```nginx
location = /pathfinder {
  return 301 /pathfinder/;
}

location /pathfinder/ {
  proxy_pass http://127.0.0.1:4000/;
  proxy_http_version 1.1;
  proxy_set_header Host $host;
  proxy_set_header X-Real-IP $remote_addr;
  proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
  proxy_set_header X-Forwarded-Proto $scheme;
  proxy_set_header Upgrade $http_upgrade;
  proxy_set_header Connection "upgrade";
}
```

If Cloudflare terminates TLS in front of nginx, pass Cloudflare's forwarded proto through instead of `$scheme`:

```nginx
proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
```

Production needs `MIX_ENV=prod`, `PHX_SERVER=true`, `PHX_HOST=www.keyne.com.br`, `SECRET_KEY_BASE`, and `DATABASE_PATH`. `PORT` defaults to 4000. `PHX_PATH=/pathfinder` mounts the public URLs under that prefix. `XAI_API_KEY` is optional. `force_ssl` trusts `X-Forwarded-Proto`. LiveView `check_origin` compares the browser Origin host with `PHX_HOST`. Set `PHX_CHECK_ORIGIN` to a comma-separated list to override that check.

Build a release:

```bash
export MIX_ENV=prod
mix deps.get --only prod
mix compile
mix assets.deploy
mix release
```

Then run migrations and start the server. Release start also creates the `DATABASE_PATH` parent directory and runs pending SQLite migrations:

```bash
export PHX_SERVER=true
export PHX_HOST=www.keyne.com.br
export PHX_PATH=/pathfinder
export SECRET_KEY_BASE=...
export DATABASE_PATH=/var/lib/pathfinder/pathfinder.db
_build/prod/rel/pathfinder/bin/migrate
_build/prod/rel/pathfinder/bin/server
```

A systemd unit can set those environment variables and `ExecStart` to `bin/server`. Docker uses the same release:

```bash
docker build -t pathfinder .
docker run --rm -p 4000:4000 \
  -e SECRET_KEY_BASE=... \
  -e PHX_HOST=www.keyne.com.br \
  -e PHX_PATH=/pathfinder \
  -v pathfinder-data:/data \
  pathfinder
```

The image stores SQLite at `/data/pathfinder.db` unless `DATABASE_PATH` is overridden.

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

`Pathfinder.Planning` is the boundary the LiveView uses for the plan. `Pathfinder.Learners` writes learner state. `Pathfinder.Books` writes saved books, expansions, and curation. `Pathfinder.Accounts` owns users and tenants. Private book queries take the current tenant id. Published books are readable at `/docs` and `/t/:tenant_slug/docs`. The LLM modules do not touch Ecto. A suggestion changes the plan only after `Pathfinder.Suggestions` accepts it.

## Agentic tools

Conventions for coding agents are in [AGENTS.md](AGENTS.md). Decisions D1–D35 and why they were made are in [.worklog/README.md](.worklog/README.md). Sanitized session logs for days 1–3 are in [.worklog/sessions/](.worklog/sessions/). Commit messages carry `Decision: Dn` trailers. Do not squash or rebase that history.
