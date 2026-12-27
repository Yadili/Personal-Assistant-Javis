"""A stand-in for `pi --mode rpc` that speaks the same JSON lines protocol.

Tasks steer its behaviour: "crash" exits with an error, "dialog" asks for a
confirmation first, and "slow" keeps a run open until it is aborted.
"""

import json
import sys
import threading

lock = threading.Lock()
state = {"timer": None, "running": False, "steering": [], "task": ""}


def emit(**record):
    with lock:
        sys.stdout.write(json.dumps(record) + "\n")
        sys.stdout.flush()


def finish():
    text = f"Done: {state['task']}"
    if state["steering"]:
        text += " | steered: " + "; ".join(state["steering"])
        state["steering"] = []
    emit(type="tool_execution_end", toolCallId="c1", toolName="bash", isError=False)
    emit(
        type="message_end",
        message={
            "role": "assistant",
            "content": [{"type": "text", "text": text}],
            "stopReason": "stop",
        },
    )
    emit(type="agent_end", messages=[], willRetry=False)
    state["running"] = False
    emit(type="agent_settled", aborted=False)


def start(task):
    state.update(running=True, task=task)
    emit(type="agent_start")
    emit(
        type="tool_execution_start",
        toolCallId="c1",
        toolName="bash",
        args={"command": f"echo {task}"},
    )
    delay = 60 if "slow" in task else 0.15
    state["timer"] = threading.Timer(delay, finish)
    state["timer"].start()


for line in sys.stdin:
    command = json.loads(line)
    kind, rid = command["type"], command.get("id")

    def reply(data=None, error=None, kind=kind, rid=rid):
        record = {
            "id": rid,
            "type": "response",
            "command": kind,
            "success": error is None,
        }
        if error:
            record["error"] = error
        elif data is not None:
            record["data"] = data
        emit(**record)

    if kind == "extension_ui_response":
        state["steering"].append(
            "dialog cancelled" if command.get("cancelled") else "ok"
        )
        start(state["task"])
    elif kind == "prompt":
        message = command["message"]
        if "crash" in message:
            sys.stderr.write("fake pi: model not found\n")
            sys.exit(3)
        if state["running"]:
            if command.get("streamingBehavior") != "steer":
                reply(error="Agent is streaming. Specify streamingBehavior.")
                continue
            state["steering"].append(message)
            reply({"disposition": "queued"})
        elif "dialog" in message:
            state["task"] = message
            reply({"disposition": "started"})
            emit(
                type="extension_ui_request", id="ui-1", method="confirm", title="Allow?"
            )
        else:
            reply({"disposition": "started"})
            start(message)
    elif kind == "clear_queue":
        queued, state["steering"] = state["steering"], []
        reply({"steering": queued, "followUp": []})
    elif kind == "abort":
        if state["running"]:
            state["timer"].cancel()
            state["running"] = False
            emit(type="agent_settled", aborted=True)
        reply()
    elif kind == "get_session_stats":
        reply({"cost": 0.0123, "contextUsage": {"percent": 7}})
    elif kind == "get_state":
        reply(
            {
                "pendingMessageCount": len(state["steering"]),
                "model": {"id": "fake-model"},
            }
        )
    else:
        reply(error=f"Unknown command {kind}")

if state["timer"]:
    state["timer"].cancel()
