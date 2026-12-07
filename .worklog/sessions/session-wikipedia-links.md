# Session: Wikipedia links on the outline

A later coding-agent session on the learning-path sheet. Paths and identifiers from the environment are not included.

## Request

Each outline node should show a few Wikipedia links, with an icon, the way a link-aggregation row does. Broad article first, then the narrower ones. Static nodes come from `priv/topics.json`. Generated nodes come from the deepen call, resolved at runtime, and fall back to one honest search link when Wikipedia cannot be reached.

## What changed

- `links` on every skill and topic in `priv/topics.json`: two to four `https://en.wikipedia.org/wiki/...` URLs, broad article first. Titles were checked against the Wikipedia REST summary API (`/api/rest_v1/page/summary/<title>`). Pages that 404 or are disambiguation pages were not kept.
- The sheet draws a local "W" mark (inline SVG, not a hotlinked favicon) beside each title. Links open in a new tab with `rel="noopener noreferrer"`.
- `Prompt.deepen` asks for Wikipedia article titles. `Topics.Deepen.validate` keeps up to four titles. `Pathfinder.Wikipedia` resolves them with a short timeout and stores the canonical URL, extract, and thumbnail host when it is `upload.wikimedia.org`. The icon on the page stays local, so the CSP header is unchanged.
- The fallback path, and any resolution that returns nothing, shows one "Search Wikipedia for <name>" link (`Special:Search`). Tests stub the HTTP client and do not call Wikipedia.

## Check

`mix test`, `mix credo --strict`, and `mix format --check-formatted`.

## Later the same branch

The demo-path outlines (HTML, CSS, JavaScript, React.js, Django) were widened to match MDN, the HTML living standard, the CSS specifications, react.dev Learn, the JavaScript guide, and the Django tutorial and topics. HTML went from 10 hours to 24, and CSS from 16 to 24, so the hours can cover that scope. Each of those skills lists its sources on the row.

The planner page then dropped the centered max width. The default theme is a near-black sheet. The learning path keeps the task columns fixed and scrolls a week timeline: a two-tier week header, vertical gridlines, the current week highlighted, bracket bars on parent rows, and a connector into each task bar. The status circle still marks a row done.

## Go deeper felt dead

A live click reached the server and Grok answered 15 to 25 seconds later, but the button never changed, so it was clicked again. The button now says Asking Grok immediately, shows a skeleton, and ignores another click on the same node until that call finishes. The work stays in `start_async`. When the children arrive they are scrolled into view. A failure keeps the existing fallback and offers Retry.
