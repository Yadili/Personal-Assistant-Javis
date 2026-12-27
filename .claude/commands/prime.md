---
description: Orient yourself to the GPT-Live screen agent, its herdr and pi agent modes, the dashboard and the Mini workflow.
---

# Purpose

Understand how a GPT-Live session shares the screen and leads by voice while a backend model runs agent tools in herdr or pi, how the terminal and the display-only dashboard show what happens, and which commands are paid.

## Workflow

1. List the project files with `git ls-files`. Run nothing else, because several just commands start paid sessions.
2. Read README.md, apps/dashboard/README.md, justfile and just/*/mod.just to learn the commands, which ones are paid, and which target a second Mac instead of this one.
3. Read the prompts in prompt_engineering/live-agent/ and prompt_engineering/pi-operator/. Prompts live there and the code loads them.
4. Read agent.py, live.py, console.py, media.py, agents.py, herdr_mode.py and pi_mode.py under apps/screen-agent/. Skim calculator.swift, screen.swift, .claude/skills/steer/SKILL.md, apps/steer/README.md, problem.py, speak.py, review.py, transcribe.py, pyproject.toml and just/mini/mini.sh.
5. Read fold.py and server.py under apps/dashboard/, then the script section of index.html. Skip its embedded base64 icon.
6. Skim the test names in apps/screen-agent/tests/ and apps/dashboard/tests/, with fake_herdr.py and fake_pi.py, to see what `just check` covers offline. Note app_docs/ (the architecture animation with its builder) without opening the SVG, HTML or PDF.
7. Summarize the architecture (GPT-Live over WebRTC, delegation to the backend model, tools run by live.py, agent updates back to GPT-Live), the entry points, the two agent modes and their tools, what events.jsonl holds and who reads it, paid versus offline commands, the defaults (time limit, frame rate, standby, agent limit), and where saved evidence lives.
