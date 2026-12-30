# Personal Assistant Javis dashboard

A compact, display-only view of a GPT-Live session while it runs: events, tools, response times, modes, cost and the backend reasoning model. It runs on Linux, Mac and Windows.

It reads the `events.jsonl` file each run already writes. It has no path into the session, so it cannot change or break a live call, and it works the same on a recorded run.

## Run

| Command | What it does |
|---|---|
| `just dash` | Serve the page, open the browser, follow the newest run |
| `just dash replay` | Play the newest recorded run again at its recorded pace. No paid call |
| `just dash replay 20261220-195120 4` | Play one run at 4x |
| `just dash replay 20261220-195120 4 gpt-6.3-astra` | The same, and state the backend model for a run recorded without one |
| `just dash sample` | Play the bundled herdr mode run: a pi agent created, steered, viewed and deleted by voice |
| `just dash check` | Offline tests |

Without `just` or `uv`, from this folder: `python server.py`. It needs Python 3.9 or newer and nothing else.

Options for `server.py`: `--runs <folder>` (default `../screen-agent/.data/runs`), `--port` (default 8765, the next free port is used if taken), `--no-open`, `--replay <run id, latest, or path>`, `--speed`, `--backend-model`.

Start it before or after `just agent live`. It switches to a new run when one starts.

## What it shows

| Panel | Content |
|---|---|
| Header | Run state (connecting, live, closed, failed, stalled), clock, and one lamp each for the person, GPT-Live, the backend model and tools |
| Last 90 seconds | Who was active and when, one lane per actor. Hover a block for its text |
| Session | Live model, start time, time limit, screen frames sent, audio received, share of GPT-Live's context window in use |
| Modes | Agent mode (herdr or pi), delegation type, voice or typed input, share target, backend tools |
| Response times | Voice reply (a lower bound), backend delegation and tool run: last, average, longest and recent values |
| Event stream | Newest events. Transcript deltas are joined into lines of speech. A backend response shows what the backend wrote, or the tool it asked for with its arguments, followed by its tokens and cost. A Server row shows the model that started a response and the text it wrote |
| Cost | Total, split into GPT-Live and backend, and the rate per minute |
| Reasoning model | Backend model, effort, responses and token counts |
| Agents | Every agent the tools reported: name, kind (pi, terminal, claude, codex), a `voice` tag on the ones started by voice, and the last status. Agents started by voice also show their last message and cost when a tool reported one |
| Events by type | A count of every event name, including raw server events |
| Tools | Every tool under its own title, as a TypeScript function definition in a code block with its parameters and return type: GPT-Live's built-in `delegate` first, then the backend model's tools, then the named return types. Hover a name or a parameter for its description. OpenAI does not document `delegate`'s arguments, and the section says so |
| Tool calls | Each call the backend made: time, tool, arguments, result and how long it took |

The event stream shows whole messages and wraps them onto as many lines as they need. An agent that was deleted leaves the Agents panel. Its call stays in Tool calls.

`standby` means GPT-Live is paused and waiting for speech. `stalled` means the run has no close event and has gone quiet: 15 seconds for runs that log `stats`, 5 minutes for older runs.

Click a section's title to collapse or expand it. The other sections in the column take the space, and the choice is kept for the next visit. `icon.svg` is the tab icon and the mark left of the title.

## How the numbers are worked out

**Cost.** Prices live in one table at the top of `fold.py`.

- GPT-Live per minute: $0.05 active audio, $0.07 active audio and video, $0.02 standby. The Cost panel says which one is being billed right now, and lists active and standby time with their own cost. A session only goes to standby when it was started with `--standby`.
- Billed time comes from the server: `session.usage.updated` about every 15 seconds, counted on from there at the current rate while the run is live, then the final figure in `session.closed`. The server counts active time in real seconds and standby at 0.4 of real time, which is the standby price over the audio price. Measured in run `20261221-114117`: 28.5 seconds of standby came back as `paused_seconds` 11. The fold turns it back into real seconds and prices those at $0.02 a minute.
- Backend, per response: (input - cached - cache write) at the input price, cached at the cached price, cache write at the cache write price, output at the output price.
- A backend model that is not in the table shows "price unknown" and is left out of the total. Nothing is guessed.

**Response times.**

- Voice reply: last transcribed word from the person to the model's first word. The API sends no end of speech event and the person's transcript can trail the audio, so this is a lower bound. Short turns can read near zero.
- Backend delegation: `session.delegation.created` to the final backend response. A response that asked for a tool is not final. Responses are paired with their delegation by id. Runs without ids pair each response with the oldest delegation still waiting.
- Tool run: `tool_call` to `tool`. Runs recorded before `tool_call` existed have no tool durations.

## Events it reads

One JSON object per line: `{"t": seconds, "event": name, ...}`.

| Event | Used for |
|---|---|
| `config` | Modes, backend model and effort, time limit, start time, and `tool_specs` with `types` for the Tools section. Older runs lack it, and those panels say so |
| `session.started`, `session.closed`, `stopped`, `error` | Run state, billed time |
| `session.input_transcript.delta`, `session.output_transcript.delta` | Speech lines, lamps, voice reply time |
| `session.delegation.created` {id}, `response.completed` or `response.done` {usage, delegation, text, calls[{name, arguments}]} | Delegation time, tokens, backend cost, and what the backend wrote or asked for. Runs recorded before 21 Dec 2026 lack `text` and `calls` and show `backend response` |
| `session.usage.updated` | Billed seconds while live, context window use |
| `session.paused`, `session.resumed` | Standby: the state pill, which rate is billed, stream lines |
| `tool_call`, `tool` | Tools table, tool time, agents |
| `agent_update` | Agents. Its status is the outcome of the work: finished, failed or needs input |
| `stats` | Frames sent, audio received, stall detection |
| `raw` {type, detail} | Event counts and the stream. A burst is joined into one stream row, `response.event:<type>` is shown as `<type>`, and an event with a `detail` gets its own line in that row. The other steps of a backend response are counted but not shown. Runs recorded before 21 Dec 2026 have no `detail` |

Any other event is counted and shown in the stream as it is.

## Layout

| File | Purpose |
|---|---|
| `fold.py` | Turns events into the state the page shows. No file access and no clock, so it is unit tested |
| `server.py` | Finds runs, tails the newest log, sends one full snapshot per update over server-sent events, and replays recorded runs. When `server.py` or `fold.py` is edited it restarts itself in place on the same port, and the open page reconnects |
| `index.html` | The page. No build step, no external requests |
| `fixtures/` | Three real runs with home folder paths removed. `standby-run.jsonl` is a short run with standby on. `herdr-voice-agent.jsonl` is a herdr mode run with every current event and feeds `just dash sample`. `recorded-voice-agents.jsonl` is an older pi mode run without a config event |
| `tests/` | Offline tests |

A replay writes a temporary copy under `.data/replays/` and removes it on exit.
