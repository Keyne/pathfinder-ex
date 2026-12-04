# Pathfinder

**Stack: Elixir + Phoenix LiveView**

Pathfinder builds a skill profile, a gap analysis, and a learning path from the Proxify skill catalog (`skills.json`). A free-text goal is turned into target skills by an agent. xAI Grok is tried first, then a local Ollama server, then a deterministic planner if the model is not configured, times out, or returns skill ids that are not in the catalog. The page says which one answered.

`parent_id` in `skills.json` is a taxonomy category. Learning prerequisites and base hour estimates live in `priv/prereqs.json`.

## Run locally from a clean clone

Requirements: Elixir 1.18, Erlang/OTP 27, and SQLite.

```bash
mix setup
mix phx.server
```

Open http://localhost:4000.

`mix setup` fetches dependencies, creates `pathfinder_dev.db`, runs migrations, and builds assets. The database file is gitignored.

The app runs with no API key. Resolving a goal then shows **Fell back to the deterministic planner**. To use a model, copy the env template and export it before starting the server:

```bash
cp .env.example .env
set -a
source .env
set +a
mix phx.server
```

`XAI_API_KEY` selects Grok (`https://api.x.ai/v1/chat/completions`). `OLLAMA_URL` (for example `http://127.0.0.1:11434`) selects Ollama. Leave either one empty to skip that provider. Do not commit `.env`.

`LLM_FORCE_FAIL=1` skips both providers before the server starts. The Agent section also has a **Simulate LLM outage** button.

Optional, once per clone: `git config core.hooksPath .githooks` so commits of `.env` files are rejected.

## Real Grok call

`mix pathfinder.smoke` asks Grok to map "Become a React developer" to catalog skills, then asks for skips and an order. The key is read from the environment only. With no key the task prints instructions and does not invent a result.

```bash
export XAI_API_KEY=your-key
mix pathfinder.smoke
```

## Tests

```bash
mix test
mix format --check-formatted
mix credo --strict
```

Tests do not call Grok or Ollama. Provider failures are stubbed.

## What the page does

1. Save a name, a goal, and skills with a level and years of experience.
2. Ask the agent to turn the goal into target skills, or add a target yourself.
3. The gap is those skills plus prerequisites, minus anything already at a working level. Remove a skill from the gap or add one.
4. The path is a topological order with hours and weeks. Mark a step done to see what is next, and the progress section shows the replan diff.
5. The agent can suggest a skip or a new order. Accept applies it when the prerequisite graph allows it. An illegal order is rejected with the edge that broke.
