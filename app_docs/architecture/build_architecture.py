"""Build the animated architecture diagram shown at the start of the video.

    python3 app_docs/architecture/build_architecture.py app_docs/architecture/live-agent-architecture.svg

The output is one SVG with CSS animation and no scripts. Every card and label is
always visible. Only the light on the connectors, the glow on the active cards,
the step caption and the progress track animate, so a screen-watching model can
read the whole system from any frame. Text is sized to stay readable when a full
display is scaled to the 1280 by 720 screen feed.

Add --at SECONDS to freeze the loop at one moment for a still.
"""

import base64
import os
import re
import sys

ICONS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "icons")


def embed_png(name, x, y, w, h, extra=""):
    path = os.path.join(ICONS_DIR, name)
    with open(path, "rb") as f:
        data = base64.b64encode(f.read()).decode("ascii")
    return f'<image x="{x}" y="{y}" width="{w}" height="{h}" href="data:image/png;base64,{data}"{extra}/>'


def embed_png_ref(ref_id, x, y, w, h):
    return f'<use href="#{ref_id}" x="{x}" y="{y}" width="{w}" height="{h}"/>'


def embed_svg(name, x, y, w, h):
    path = os.path.join(ICONS_DIR, name)
    with open(path, "r", encoding="utf-8") as f:
        raw = f.read().strip()
    m = re.search(r'viewBox="([^"]+)"', raw)
    viewbox = m.group(1) if m else f"0 0 {w} {h}"
    inner = re.sub(r"^<svg[^>]*>", "", raw, count=1)
    inner = re.sub(r"</svg>\s*$", "", inner, count=1)
    inner = re.sub(r"\s*\n\s*", "", inner).strip()
    return f'<svg x="{x}" y="{y}" width="{w}" height="{h}" viewBox="{viewbox}">{inner}</svg>'

T = 21.0  # seconds per loop
STEP = T / 6
HOP = STEP / 3

INK, INK2, MUTED = "#f5f5f7", "#c9c9d1", "#9a9aa6"
PERSON, MODEL, BACKEND, TOOL = "#5aa8ff", "#ff7a45", "#30d49a", "#ffb629"
SANS = "-apple-system, 'SF Pro Display', 'Inter', 'Helvetica Neue', Arial, sans-serif"
MONO = "'SF Mono', 'JetBrains Mono', Menlo, Consolas, monospace"
EASE = "cubic-bezier(0.4, 0, 0.2, 1)"

css, defs, layers = [], [], {"back": [], "lines": [], "chips": [], "cards": [], "top": []}


def step(k):
    return ((k - 1) * STEP, k * STEP)


def pct(t):
    return f"{max(0.0, min(T, t)) / T * 100:.3f}%"


def windows_css(name, windows, on, off, fade=0.35):
    """Keyframes that hold the `on` declarations inside each window and `off` outside."""
    merged = []
    for a, b in sorted(windows):
        if merged and a <= merged[-1][1] + 1e-6:
            merged[-1][1] = max(merged[-1][1], b)
        else:
            merged.append([max(0.0, a), min(T, b)])
    wraps = merged[0][0] <= 0 and merged[-1][1] >= T
    points = []
    for a, b in merged:
        points += [(a, on)] if a <= 0 and wraps else [(a, off), (a + fade, on)]
        points += [(b, on)] if b >= T and wraps else [(b - fade, on), (b, off)]
    if points[0][0] > 0:
        points.insert(0, (0, off))
    if points[-1][0] < T:
        points.append((T, off))
    rows = " ".join(f"{pct(t)} {{ {decl} }}" for t, decl in points)
    css.append(f"@keyframes {name} {{ {rows} }}")
    return f"animation: {name} {T}s {EASE} infinite"


def fade(name, windows):
    return windows_css(name, windows, "opacity: 1", "opacity: 0")


def text(x, y, s, size=27, fill=INK2, weight=400, anchor="start", mono=False, extra=""):
    family = MONO if mono else SANS
    return (
        f'<text x="{x}" y="{y}" font-family="{family}" font-size="{size}" font-weight="{weight}" '
        f'fill="{fill}" text-anchor="{anchor}"{extra}>{s}</text>'
    )


def bezier_length(p0, p1, p2, p3, n=200):
    total, last = 0.0, p0
    for i in range(1, n + 1):
        t = i / n
        u = 1 - t
        x = u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0]
        y = u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]
        total += ((x - last[0]) ** 2 + (y - last[1]) ** 2) ** 0.5
        last = (x, y)
    return total


def connector(name, pts, color, windows, passes=2, glow_filter="soft"):
    """A soft curve with an arrowhead, and a streak of light that runs along it while active."""
    p0, p1, p2, p3 = pts
    d = f"M {p0[0]} {p0[1]} C {p1[0]} {p1[1]}, {p2[0]} {p2[1]}, {p3[0]} {p3[1]}"
    length = bezier_length(*pts)
    seg = min(150, max(46, length * 0.34))
    out = [
        f'<path d="{d}" fill="none" stroke="{color}" stroke-opacity="0.34" stroke-width="3" '
        f'stroke-linecap="round" marker-end="url(#tip-{color[1:]})"/>'
    ]
    count = 0
    for a, b in windows:
        span = (b - a) / passes
        for i in range(passes):
            count += 1
            start, end = a + i * span, a + (i + 1) * span
            key = f"run-{name}-{count}"
            css.append(
                f"@keyframes {key} {{ 0% {{ stroke-dashoffset: {seg:.0f}; opacity: 0 }} "
                f"{pct(start)} {{ stroke-dashoffset: {seg:.0f}; opacity: 0; animation-timing-function: {EASE} }} "
                f"{pct(start + 0.12)} {{ opacity: 1 }} {pct(end - 0.12)} {{ opacity: 1 }} "
                f"{pct(end)} {{ stroke-dashoffset: {-length:.0f}; opacity: 0 }} "
                f"100% {{ stroke-dashoffset: {-length:.0f}; opacity: 0 }} }}"
            )
            dash = f'stroke-dasharray="{seg:.0f} {length + seg + 40:.0f}" stroke-linecap="round" fill="none"'
            run = f'style="animation: {key} {T}s linear infinite" opacity="0"'
            out.append(f'<path d="{d}" stroke="{color}" stroke-width="20" stroke-opacity="0.9" filter="url(#{glow_filter})" {dash} {run}/>')
            out.append(f'<path d="{d}" stroke="#ffffff" stroke-width="5" {dash} {run}/>')
    layers["lines"].append("\n".join(out))


def chip(cx, cy, label, color, sub=None):
    """A pill that names a connector. `sub` adds a second line in code type."""
    width = max(len(label) * 15.2, len(sub or "") * 14.2) + 44
    height = 84 if sub else 46
    x, y = cx - width / 2, cy - height / 2
    out = [
        f'<rect x="{x:.0f}" y="{y:.0f}" width="{width:.0f}" height="{height}" rx="{23 if not sub else 20}" '
        f'fill="#0c0c10" stroke="{color}" stroke-opacity="0.5" stroke-width="1.5"/>',
        text(cx, y + 32, label, 26, color, 650, "middle"),
    ]
    if sub:
        out.append(text(cx, y + 66, sub, 23, INK2, 400, "middle", mono=True))
    layers["chips"].append("\n".join(out))


def card(name, x, y, w, h, color, active, radius=28):
    """The glass panel of a card: a glow that breathes in while active, then the panel."""
    glow = fade(f"glow-{name}", active)
    edge = fade(f"edge-{name}", active)
    return (
        f'<rect x="{x - 6}" y="{y - 6}" width="{w + 12}" height="{h + 12}" rx="{radius + 6}" fill="{color}" '
        f'fill-opacity="0.55" filter="url(#bloom)" opacity="0" style="{glow}"/>'
        f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{radius}" fill="url(#glass)" stroke="url(#rim)" stroke-width="1.5"/>'
        f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{radius}" fill="{color}" fill-opacity="0.07" '
        f'stroke="{color}" stroke-width="2.5" opacity="0" style="{edge}"/>'
    )


def badge(x, y, color, glyph):
    """The icon tile at the top left of a card."""
    return (
        f'<rect x="{x}" y="{y}" width="60" height="60" rx="18" fill="{color}" fill-opacity="0.16" '
        f'stroke="{color}" stroke-opacity="0.45" stroke-width="1.5"/>{glyph}'
    )


def main():
    out = sys.argv[1]
    at = float(sys.argv[sys.argv.index("--at") + 1]) if "--at" in sys.argv else None
    s6 = step(6)[0]

    css.append("@keyframes ring { 0% { transform: scale(0.6); opacity: 0.8 } 100% { transform: scale(1.9); opacity: 0 } }")
    css.append("@keyframes wave { 0%, 100% { transform: scaleY(0.35) } 50% { transform: scaleY(1) } }")
    css.append("@keyframes blink { 0%, 100% { opacity: 0.25 } 50% { opacity: 1 } }")
    css.append(f"@keyframes progress {{ from {{ stroke-dashoffset: 1640 }} to {{ stroke-dashoffset: 0 }} }}")
    css.append(".pulse { transform-box: fill-box; transform-origin: center; }")

    # ---- defs ----
    defs.append(
        '<linearGradient id="glass" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="#22222b"/><stop offset="1" stop-color="#121217"/></linearGradient>'
        '<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="#ffffff" stop-opacity="0.26"/><stop offset="1" stop-color="#ffffff" stop-opacity="0.05"/></linearGradient>'
        '<linearGradient id="title" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#a9b4d0"/></linearGradient>'
        '<linearGradient id="track" gradientUnits="userSpaceOnUse" x1="140" y1="0" x2="1780" y2="0">'
        f'<stop offset="0" stop-color="{PERSON}"/><stop offset="0.35" stop-color="{MODEL}"/>'
        f'<stop offset="0.6" stop-color="{BACKEND}"/><stop offset="1" stop-color="{TOOL}"/></linearGradient>'
        '<filter id="bloom" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="22"/></filter>'
        '<filter id="soft" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="7"/></filter>'
        '<filter id="soft-delegate" filterUnits="userSpaceOnUse" x="972" y="214" width="352" height="126"><feGaussianBlur stdDeviation="7"/></filter>'
        '<pattern id="dots" width="44" height="44" patternUnits="userSpaceOnUse"><circle cx="2" cy="2" r="1.6" fill="#ffffff" fill-opacity="0.07"/></pattern>'
        '<radialGradient id="vignette" cx="0.5" cy="0.45" r="0.75"><stop offset="0.55" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.75"/></radialGradient>'
    )
    for label, color in (("a", PERSON), ("b", MODEL), ("c", BACKEND), ("d", TOOL)):
        defs.append(
            f'<radialGradient id="aura-{label}"><stop offset="0" stop-color="{color}" stop-opacity="0.24"/>'
            f'<stop offset="1" stop-color="{color}" stop-opacity="0"/></radialGradient>'
        )
    for color in (PERSON, MODEL, BACKEND, TOOL, INK2, MUTED):
        defs.append(
            f'<marker id="tip-{color[1:]}" viewBox="0 0 14 14" refX="10" refY="7" markerWidth="5.5" markerHeight="5.5" orient="auto-start-reverse">'
            f'<path d="M 2 2 L 11 7 L 2 12" fill="none" stroke="{color}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></marker>'
        )
    with open(os.path.join(ICONS_DIR, "openai.png"), "rb") as f:
        openai_b64 = base64.b64encode(f.read()).decode("ascii")
    defs.append(f'<image id="logo-openai" width="38.2" height="38.2" href="data:image/png;base64,{openai_b64}"/>')

    # ---- background ----
    back = layers["back"]
    back.append('<rect width="1920" height="1080" fill="#000000"/>')
    back.append('<circle cx="330" cy="760" r="560" fill="url(#aura-a)"/>')
    back.append('<circle cx="760" cy="230" r="520" fill="url(#aura-b)"/>')
    back.append('<circle cx="1560" cy="250" r="520" fill="url(#aura-c)"/>')
    back.append('<circle cx="1500" cy="800" r="520" fill="url(#aura-d)"/>')
    back.append('<rect width="1920" height="1080" fill="url(#dots)"/>')
    back.append('<rect width="1920" height="1080" fill="url(#vignette)"/>')
    # zones
    back.append('<rect x="450" y="178" width="1410" height="268" rx="40" fill="#ffffff" fill-opacity="0.028" stroke="#ffffff" stroke-opacity="0.10" stroke-width="1.5"/>')
    back.append(text(1155, 424, "OPENAI CLOUD", 22, MUTED, 600, "middle", extra=' letter-spacing="4"'))
    back.append('<rect x="60" y="570" width="1800" height="350" rx="40" fill="#ffffff" fill-opacity="0.028" stroke="#ffffff" stroke-opacity="0.10" stroke-width="1.5"/>')
    back.append(text(94, 900, "YOUR MAC", 22, MUTED, 600, extra=' letter-spacing="4"'))

    # ---- connectors ----
    connector("up", [(200, 640), (200, 430), (330, 300), (486, 300)], PERSON, [step(1)])
    connector("down", [(500, 360), (390, 360), (285, 480), (285, 626)], MODEL, [(s6 + 2 * HOP, T)], passes=1)
    connector("delegate", [(1020, 292), (1110, 262), (1200, 262), (1276, 292)], MODEL, [step(2)], glow_filter="soft-delegate")
    connector("tool", [(1500, 426), (1500, 550), (1070, 520), (1070, 626)], BACKEND, [step(3)])
    connector("update", [(880, 640), (880, 525), (760, 548), (760, 440)], TOOL, [(s6 + HOP, s6 + 2 * HOP)], passes=1)
    connector("socket", [(1170, 715), (1205, 715), (1235, 715), (1266, 715)], TOOL, [step(4)], passes=3)
    connector("state", [(1280, 790), (1245, 790), (1215, 790), (1184, 790)], INK2, [step(5), (s6, s6 + HOP)], passes=3)
    connector("events", [(770, 770), (748, 770), (732, 770), (714, 770)], MUTED, [step(3), step(4), step(5), step(6)], passes=4)

    chip(214, 452, "voice + screen video", PERSON)
    chip(356, 524, "spoken reply", MODEL)
    chip(1148, 240, "delegate", MODEL)
    chip(1300, 510, "tool call", BACKEND, "create_agent")
    chip(832, 512, "agent update", TOOL, "session.commentary.append")
    layers["chips"].append(text(1225, 690, "socket", 23, TOOL, 600, "middle", mono=True))
    layers["chips"].append(text(1232, 826, "state", 23, INK2, 600, "middle", mono=True))

    cards = layers["cards"]

    # ---- GPT-Live ----
    x, y = 500, 200
    cards.append(
        '<g id="gpt-live">' + card("gpt", x, y, 520, 226, MODEL, [step(1), step(2), (s6 + HOP, T)])
        + badge(x + 28, y + 28, MODEL, embed_png_ref("logo-openai", x + 38.9, y + 38.9, 38.2, 38.2))
        + text(x + 108, y + 70, "GPT-Live 1.2", 42, INK, 700)
        + text(x + 30, y + 122, "audio + video in, voice out", 27)
        + text(x + 30, y + 160, "one tool:", 27)
        + text(x + 148, y + 160, "delegate", 26, MODEL, 600, mono=True)
        + text(x + 30, y + 198, "$0.05 audio + $0.02 video per minute", 25, MUTED)
        + "</g>"
    )

    # ---- backend ----
    x, y = 1290, 200
    cards.append(
        '<g id="backend">' + card("backend", x, y, 520, 226, BACKEND, [step(2), step(3)])
        + badge(x + 28, y + 28, BACKEND, embed_png_ref("logo-openai", x + 38.9, y + 38.9, 38.2, 38.2))
        + text(x + 108, y + 70, "gpt-6.3-astra", 42, INK, 700)
        + text(x + 30, y + 122, "backend model, low reasoning", 27)
        + text(x + 30, y + 160, "8 tools:", 27)
        + text(x + 136, y + 160, "agents, terminals, notes", 27, BACKEND, 500)
        + text(x + 30, y + 198, "$8 in / $40 out per 1M tokens", 25, MUTED)
        + "</g>"
    )

    # ---- you ----
    x, y = 100, 640
    bars = "".join(
        f'<rect class="pulse" x="{x + 39.5 + i * 8}" y="{y + 40}" width="5" height="36" rx="2.5" fill="{PERSON}" '
        f'style="animation: wave 1.1s ease-in-out {i * 0.14:.2f}s infinite"/>'
        for i in range(5)
    )
    cards.append(
        '<g id="you">' + card("you", x, y, 270, 220, PERSON, [step(1), (s6 + 2 * HOP, T)])
        + badge(x + 28, y + 28, PERSON, bars)
        + text(x + 108, y + 70, "You", 42, INK, 700)
        + text(x + 30, y + 122, "microphone", 27)
        + text(x + 30, y + 160, "screen @ 2 fps", 27)
        + text(x + 30, y + 198, "headphones", 27)
        + "</g>"
    )

    # ---- dashboard ----
    x, y = 440, 690
    cards.append(
        '<g id="dashboard">' + card("dash", x, y, 260, 150, INK2, [step(3), step(4), step(5), step(6)], 24)
        + embed_svg("chrome.svg", x + 25.4, y + 20.4, 37.2, 37.2)
        + text(x + 74, y + 50, "dashboard", 31, INK, 700)
        + text(x + 26, y + 94, "reads events.jsonl", 24)
        + text(x + 26, y + 126, "cost, timing, tools", 24)
        + "</g>"
    )

    # ---- live.py ----
    x, y = 770, 640
    cards.append(
        '<g id="app">' + card("app", x, y, 400, 220, TOOL, [step(3), step(4), (s6, s6 + 2 * HOP)])
        + badge(x + 28, y + 28, TOOL, embed_svg("python.svg", x + 35.75, y + 35.75, 44.5, 44.5))
        + text(x + 108, y + 70, "live.py", 42, INK, 700)
        + text(x + 30, y + 122, "this app, on your Mac", 27)
        + text(x + 30, y + 160, "runs every tool call", 27)
        + text(x + 30, y + 198, "herdr mode or pi mode", 27)
        + "</g>"
    )

    # ---- herdr ----
    x, y = 1280, 605
    h = ['<g id="herdr">' + card("herdr", x, y, 540, 295, INK, [step(4), step(5), (s6, s6 + HOP)])]
    for i, color in enumerate(("#ff5f57", "#febc2e", "#28c840")):
        h.append(f'<circle cx="{x + 30 + i * 21}" cy="{y + 36}" r="6.5" fill="{color}"/>')
    h.append(embed_png("herdr.png", x + 92, y + 13.5, 45, 45))
    h.append(text(x + 146, y + 48, "herdr", 38, INK, 700))
    h.append(text(x + 514, y + 46, "panes you can see", 24, MUTED, 400, "end"))
    # pane 1: the pi agent
    row = y + 68
    lit = fade("row-pi", [step(4), step(5)])
    h.append(f'<rect x="{x + 18}" y="{row}" width="504" height="56" rx="16" fill="#ffffff" fill-opacity="0.05" stroke="#ffffff" stroke-opacity="0.10"/>')
    h.append(f'<rect x="{x + 18}" y="{row}" width="504" height="56" rx="16" fill="{TOOL}" fill-opacity="0.12" stroke="{TOOL}" stroke-width="2" opacity="0" style="{lit}"/>')
    h.append(embed_png("pi.png", x + 32.3, row + 9.3, 37.4, 37.4))
    h.append(text(x + 72, row + 37, "pi agent", 26, INK, 600))
    h.append(text(x + 200, row + 37, "scout", 26, TOOL, 600, mono=True))
    for label, color, wins in (
        ("idle", MUTED, [step(1), step(2), step(3)]),
        ("working", TOOL, [step(4), step(5)]),
        ("done", BACKEND, [step(6)]),
    ):
        show = fade(f"status-{label}", wins)
        dots = ""
        if label == "working":
            dots = "".join(
                f'<circle cx="{x + 345.5 + i * 12}" cy="{row + 28}" r="3.5" fill="{TOOL}" style="animation: blink 1s ease-in-out {i * 0.2:.1f}s infinite"/>'
                for i in range(3)
            )
        h.append(
            f'<g opacity="0" style="{show}">'
            f'<rect x="{x + 322}" y="{row + 10}" width="186" height="36" rx="18" fill="{color}" fill-opacity="0.16" stroke="{color}" stroke-opacity="0.6"/>'
            + dots
            + text(x + (436.5 if label == "working" else 415), row + 36, label, 24, color, 700, "middle", mono=True)
            + "</g>"
        )
    steer = fade("steer", [step(5)])
    line = "↳ steer: clicks and types in your apps"
    h.append(text(x + 46, row + 92, line, 25, INK2))
    h.append(text(x + 46, row + 92, line, 25, TOOL, extra=f' opacity="0" style="{steer}"'))
    # pane 2 and 3
    for offset, left, name, right in ((108, "terminal", "tests", "just check"), (168, "your agents", "", "claude, codex")):
        r = row + offset
        h.append(f'<rect x="{x + 18}" y="{r}" width="504" height="52" rx="16" fill="#ffffff" fill-opacity="0.05" stroke="#ffffff" stroke-opacity="0.10"/>')
        h.append(text(x + 40, r + 35, left, 26, INK, 600))
        if name:
            h.append(text(x + 168, r + 35, name, 26, INK2, 600, mono=True))
        h.append(text(x + 500, r + 35, right, 24, MUTED, 400, "end", mono=True))
    h.append("</g>")
    cards.append("\n".join(h))

    # ---- header ----
    top = layers["top"]
    top.append(
        '<rect x="60" y="34" width="212" height="38" rx="19" fill="#ffffff" fill-opacity="0.06" stroke="#ffffff" stroke-opacity="0.16"/>'
        + text(166, 61, "ARCHITECTURE", 20, INK2, 600, "middle", extra=' letter-spacing="3.5"')
    )
    top.append(text(60, 124, "Live screen agent", 58, "url(#title)", 750, extra=' letter-spacing="-1"'))
    top.append(text(60, 162, "Voice leads. Agents work in herdr. GPT-Live watches the screen.", 26, MUTED))
    captions = [
        ("You speak. Your screen streams as video.", PERSON),
        ("GPT-Live hands the request to the backend.", MODEL),
        ("The backend model calls a tool.", BACKEND),
        ("The app opens a pane in herdr.", TOOL),
        ("The pi agent works. herdr tracks its state.", TOOL),
        ("The result comes back and is spoken.", MODEL),
    ]
    for k, (sentence, color) in enumerate(captions, 1):
        show = windows_css(
            f"caption-{k}", [step(k)], "opacity: 1; transform: translateY(0)", "opacity: 0; transform: translateY(14px)"
        )
        top.append(
            f'<g opacity="0" style="{show}">'
            f'<rect x="1668" y="34" width="192" height="38" rx="19" fill="{color}" fill-opacity="0.16" stroke="{color}" stroke-opacity="0.6"/>'
            + text(1764, 61, f"STEP {k} OF 6", 20, color, 700, "middle", extra=' letter-spacing="2.5"')
            + text(1860, 124, sentence, 36, INK, 650, "end")
            + "</g>"
        )

    # ---- progress track ----
    legend = [
        ("You speak,", "screen streams", PERSON),
        ("GPT-Live", "delegates", MODEL),
        ("Backend", "calls a tool", BACKEND),
        ("herdr opens", "a pane", TOOL),
        ("pi agent", "does the work", TOOL),
        ("GPT-Live says", "the result", MODEL),
    ]
    top.append('<path d="M 140 968 H 1780" stroke="#ffffff" stroke-opacity="0.14" stroke-width="4" stroke-linecap="round"/>')
    top.append(
        f'<path d="M 140 968 H 1780" stroke="url(#track)" stroke-width="4" stroke-linecap="round" '
        f'stroke-dasharray="1640" style="animation: progress {T}s linear infinite"/>'
    )
    for k, (one, two, color) in enumerate(legend, 1):
        cx = 140 + (k - 1) * 328
        on = fade(f"node-{k}", [step(k)])
        top.append(
            f'<g id="step-{k}">'
            f'<circle cx="{cx}" cy="968" r="30" fill="{color}" fill-opacity="0.5" filter="url(#soft)" opacity="0" style="{on}"/>'
            f'<circle cx="{cx}" cy="968" r="21" fill="#0c0c10" stroke="{color}" stroke-width="2.5"/>'
            f'<circle cx="{cx}" cy="968" r="21" fill="{color}" opacity="0" style="{on}"/>'
            + text(cx, 977, str(k), 25, INK, 700, "middle")
            + text(cx, 1024, one, 25, INK, 600, "middle")
            + text(cx, 1056, two, 25, INK2, 400, "middle")
            + "</g>"
        )

    freeze = (
        f"\n* {{ animation-delay: -{at}s !important; animation-play-state: paused !important; }}"
        if at is not None
        else ""
    )
    parts = "\n".join("\n".join(layers[name]) for name in ("back", "lines", "chips", "cards", "top"))
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1920 1080" width="100%" height="100%" preserveAspectRatio="xMidYMid meet" style="background: #000000">
<title>Live screen agent architecture</title>
<desc>A looping diagram of the live screen agent in herdr mode. You speak and share your screen with GPT-Live 1.2. GPT-Live delegates to the backend model gpt-6.3-astra, which calls a tool. The app live.py runs the tool through herdr's socket, herdr opens a pane with a pi agent, and the result returns as an agent update that GPT-Live speaks. One loop is {T:.0f} seconds in six steps. CSS animation only, no scripts.</desc>
<style>
{chr(10).join(css)}{freeze}
</style>
<defs>{"".join(defs)}</defs>
{parts}
</svg>
"""
    with open(out, "w") as f:
        f.write(svg)
    print(out, len(svg), "bytes")


main()
