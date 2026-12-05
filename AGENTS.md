# Agent notes

Stack: Elixir + Phoenix LiveView. The OTP app is `:pathfinder`.

## Run

- `mix setup` then `mix phx.server` (http://localhost:4000)
- `mix test`
- `mix format` and `mix credo --strict`
- `mix pathfinder.smoke` only when `XAI_API_KEY` is set in the environment. Do not invent a result, and do not print the key.
- The recording script is `docs/DEMO.md`.

Tests must pass with no `XAI_API_KEY` and no `OLLAMA_URL`. Do not call a live model from the suite. `LLM_FORCE_FAIL=1` skips both providers.

## Rules

- Do not commit secrets. `.env` is gitignored. Only `.env.example` is tracked.
- `.githooks/pre-commit` rejects `.env` files. Enable it with `git config core.hooksPath .githooks`.
- Do not squash, rebase, or force-push.
- Log a decision in `.worklog/README.md` as `D1`, `D2`, … in the same commit as the code, or earlier. Keep the log under 200 lines.
- Tag that commit with a trailer: `Decision: Dn`. One trailer line per decision.
- `skills.json` `parent_id` is a taxonomy category, not a prerequisite. Prerequisites and base hours live in `priv/prereqs.json`.
- Gap, path, and progress stay deterministic. LLM output is checked against the catalog. Unknown skill ids are rejected.
- The page must say whether Grok, Ollama, or the deterministic fallback answered.
- Do not apply a skip or reorder until `Pathfinder.Suggestions` accepts it. A rejected order must name the prerequisite edge.
