# Demo script

Screen recording only. Aim for under 3 minutes. Record at 1280×800. Start the app with no API key so the fallback is honest, unless you have just run `mix pathfinder.smoke` and want one Grok shot first.

```bash
mix phx.server
```

Open http://localhost:4000. Click **Load demo learner** before you hit record if you want the timer to start on a full path. The script below includes that click.

| Time | Click | Voiceover |
|---|---|---|
| 0:00–0:15 | Click **Load demo learner**. Point at Ada, the goal, and JavaScript at working level. | "This is Ada. She wants React, and she already works in JavaScript." |
| 0:15–0:35 | Scroll to **2. Gap analysis**. Show HTML, CSS, and React.js. JavaScript is absent. | "The gap is the goal plus prerequisites, minus skills she already holds." |
| 0:35–0:55 | Scroll to **3. Learning path**. Point at HTML open, the summary under it, then expand `PF-1.1` so `PF-1.1.1` and its one-line summary appear. CSS and React stay collapsed. | "Each row opens into a shorter, more concrete summary, and the index keeps going: 1, 1.1, 1.1.1." |
| 0:55–1:15 | Click the circle on `PF-1.1`. Point at **Up next** and the half-filled circle on the next row. Then click the circle on HTML. | "The circle marks one step done. The skill circle finishes every subtopic, and up next moves to CSS." |
| 1:15–1:35 | Change the goal to "Learn Django", save, and click **Find skills for this goal**. Point at Added and Removed. | "A new goal replans. The diff lists what was added and what left the path." |
| 1:35–2:05 | Click **Load demo learner** again to restore the React path. In **5. Agent**, click **Ask for skips and order**. | "The agent suggests a skip and a new order. No model is configured, so the deterministic planner answers." |
| 2:05–2:25 | Click **Accept order**. Leave the path where it is. Point at the Rejected line that names the edge. | "That order puts a skill before its prerequisite. The planner refuses it and cites the edge." |
| 2:25–2:40 | Click **Accept** on the skip card. Point at the skill moving to the profile as working, and at the dropped order. | "A skip marks the skill as known and recomputes the gap. The old order no longer applies." |
| 2:40–3:00 | Click **Simulate LLM outage**, then **Ask for skips and order** again. Point at the warning badge and the sentence that the outage is on. | "If the model is down, the same page falls back and says why. The plan still works." |

Stop the recording on the fallback badge. If you have a key and want Grok in the video, turn the outage off, export `XAI_API_KEY`, restart the server, and replace the 1:35 shot with a resolve that shows **Answered by Grok**. Keep the outage shot. Do not show the key on screen.
