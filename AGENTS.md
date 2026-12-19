# Agent notes

Stack: Elixir 1.18 + Erlang/OTP 27 + Phoenix LiveView. The OTP app is `:pathfinder`.
SQLite holds tenants, users, learners, and books. CI is GitHub Actions: format, Credo `--strict`, and `mix test`.

## Run

- `mix setup` then `mix phx.server` (http://localhost:4000)
- `mix test`
- `mix format --check-formatted` and `mix credo --strict`
- `mix pathfinder.smoke` only when `XAI_API_KEY` is set. Do not invent a result, and do not print the key.
- `mix pathfinder.eval` runs the fixed goal set against Grok when `XAI_API_KEY` is set. Results go to `tmp/pathfinder-eval.json`. Without a key the task prints instructions and exits non-zero.
- `mix pathfinder.eval_book` scores Level 2 and Level 3 book articles. Fallback text is scored offline. Grok is used when `XAI_API_KEY` is set. Results go to `tmp/pathfinder-eval-book.json`.
- The recording script is `docs/DEMO.md`.

Tests must pass with no `XAI_API_KEY` and no `OLLAMA_URL`. Do not call a live model or Wikipedia from the suite. `LLM_FORCE_FAIL=1` skips both providers. Wikipedia HTTP is stubbed offline in `config/test.exs`.

## Scope and non-goals

- Email and password accounts. Each user owns one tenant. Anonymous visitors can read published `/docs` and see the landing page.
- The studio keeps five sections: profile, gap, path, progress, agent. The path section switches between the book reader and the timeline.
- Gap, path, hours, and progress stay deterministic. The LLM maps a goal, explains steps, suggests skips/order, writes a deeper outline level, and expands book nodes.
- The LLM does not write Ecto. `Pathfinder.Learners` writes learner state. `Pathfinder.Books` writes saved books. `Pathfinder.Planning` is the LiveView boundary for the plan. Private book reads and writes take the current tenant id.
- Do not treat `skills.json` `parent_id` as a prerequisite. Public docs never include personal notes.

## Decision log and commits

- Log a decision in `.worklog/README.md` as `D1`, `D2`, … in the same commit as the code, or earlier. Keep the log under 200 lines.
- Tag that commit with a trailer: `Decision: Dn`. One trailer line per decision.
- Use conventional commits (`feat`, `fix`, `chore`, `docs`, `refactor`, `test`).
- Do not squash, rebase, or force-push. History is the link between the log and the code.
- Open a pull request against `main` with an itemized summary of the change and the test commands that passed.

## Verification

- `mix test` must pass offline. New LLM, eval, retry, and Wikipedia behaviour needs tests that use stubs.
- `mix format --check-formatted` and `mix credo --strict` must pass.
- UI changes: exercise the affected LiveView flow (goal resolve, Go deeper, fallback, error copy).
- Live Grok checks (`mix pathfinder.smoke`, `mix pathfinder.eval`) run only when the key is already in the environment.

## Provider and grounding invariants

- `Pathfinder.LLM.Router` tries Grok, then Ollama, then the deterministic fallback.
- The page must say whether Grok, Ollama, or the deterministic fallback answered, and why a fallback was used.
- LLM JSON is checked against the catalog. Unknown skill ids are rejected. Explain and suggest ids must stay on the current path.
- Gap, path, and progress stay deterministic. Do not apply a skip or reorder until `Pathfinder.Suggestions` accepts it. A rejected order must name the prerequisite edge.
- Timeouts and HTTP 5xx may open the circuit after the configured retry. Bad JSON does not. A 4xx is not retried.
- Token usage from Grok (`usage`) and Ollama (`prompt_eval_count`, `eval_count`) is logged per call. The page shows last-call and session totals, and says when usage is missing or the fallback answered.
- Prompts carry a version id (`resolve_goal.v1`, `explain.v1`, `suggest.v1`, `deepen.v1`, `book_outline.v1`, `book_expand.v4`). Eval results record that version.
- Go deeper failures show one plain sentence. Raw Elixir terms stay out of the UI.
- After a model Go deeper answer, Wikipedia lookups are bounded (`WIKI_MAX_LOOKUPS`, default 20) and timed (`WIKI_TIMEOUT_MS`, default 1200). A miss becomes a search link. Lookups do not retry.

## Secrets

- Do not commit secrets. `.env` is gitignored. Only `.env.example` is tracked.
- `.githooks/pre-commit` rejects `.env` files. Enable it with `git config core.hooksPath .githooks`.
