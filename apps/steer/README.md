# Steer 0.3.0

A macOS CLI for screenshot, Accessibility, OCR, and input automation. Requires macOS 14+; uses Apple's ScreenCaptureKit `SCScreenshotManager`, Vision, AXUIElement, CGEvent, and NSWorkspace. ArgumentParser 1.8.2 is locked in `Package.resolved`.

## Build and install

`just install` in the repository root builds it. To build and test by hand, from this folder:

```bash
swift build -c release
swift test    # needs Xcode for XCTest
.build/release/steer doctor --json
```

Agents run it from `.build/release/steer`, as `.claude/skills/steer/SKILL.md` describes. Grant Accessibility for controls/input and Screen & System Audio Recording for capture. `doctor --request --json` requests missing permissions; macOS can require interactive authentication. Over SSH, the responsible process may be `sshd-keygen-wrapper`. Re-run diagnostics in the actual execution context after a grant or rebuild. Never modify TCC databases.

## Commands

All commands support `--json`; use `steer help COMMAND` for flags.

| Command | Purpose |
|---|---|
| `doctor` | Identity, OS/version, display layout, permissions, readiness |
| `see` | ScreenCaptureKit screenshot plus available Accessibility tree |
| `see --ax-only` | Explicit Accessibility-only observation, no screenshot |
| `see --ocr` | Add Vision OCR to a screenshot observation |
| `ocr --store` | Live OCR with clickable element IDs and screenshot geometry |
| `ocr --image FILE` | Offline recognition in image pixels; cannot store live targets |
| `click`, `drag` | Input using element IDs, global points, or mapped screenshot pixels |
| `type` | Unicode text into a focused editable control; optional `--into`/`--clear` |
| `hotkey` | Validated key combinations; shortcuts use macOS virtual key codes |
| `scroll` | Positive line counts in up/down/left/right direction at the pointer |
| `apps` | List, launch, activate apps |
| `window` | List, move, resize, minimize, restore, fullscreen, close |
| `focus` | Focused UI element |
| `find` | Search snapshot labels and values |
| `wait` | Bounded polling for apps or Accessibility labels/values |
| `clipboard` | Read/write text or images |

Observe → act once → observe again. A successful input command confirms dispatch, not the app's resulting state. Native/Electron Accessibility completeness varies; use screenshot/OCR evidence as appropriate.

## Coordinate and snapshot contract

Accessibility and stored OCR **elements use global screen points**, origin at the main display's top left. Displays to the left or above have negative origins. `screens` uses that same CoreGraphics coordinate system.

Images and raw OCR `results` use **screenshot pixels**. Every live capture returns a `geometry` object with its global origin, point dimensions, and pixel dimensions. Per-window images exclude shadows.

```bash
steer see --app 'System Settings' --json
steer click --on B3 --snapshot SNAPSHOT_ID --json
steer click --x 200 --y 100 --snapshot SNAPSHOT_ID --json
steer click --x 200 --y 100 --screen 0 --json
```

With `--snapshot`, numeric coordinates are pixels in that original screenshot. With `--screen`, they are full-display pixels. Without either, numeric coordinates are global points. ID targets are already global points; never rescale them. Window move/resize use global points. Resize image-viewer coordinates back to original pixels before calling Steer.

Snapshots live in the target user's temporary `steer` directory. JSON element lists and geometry are written atomically; a `latest` pointer tracks capture order, including empty observations. Explicit missing snapshots never fall back to another snapshot. Label matches search both `label` and `value`; ambiguous targets fail. Fresh observation is still required after window movement or user intervention: snapshots do not track live element identity.

## JSON and errors

Output is serialized with Foundation, including quotes, backslashes, control characters, and Unicode. Runtime/validation failures with `--json` produce one `{"ok":false,"error":"…"}` object on stdout and a nonzero exit status; human-readable diagnostics may appear on stderr. Help and version output remain text.

`see` fails when capture is denied instead of returning wallpaper. `--ax-only` returns `screenshot: null`, `geometry: null`, and `evidence: "accessibility"`. OCR always returns its saved screenshot path. Offline images cannot imply a live screen coordinate mapping.

## Verification

`Tests/SteerTests/RegressionTests.swift` covers serialization, Retina/window and negative-display coordinate mapping, empty snapshot invalidation, explicit snapshot failures, ambiguous labels, and invalid inputs. `Tests/Fixtures/SteerFixture.swift` builds a disposable AppKit window for live input/scroll tests; its state is written to `/tmp/steer-fixture-state.json`. It saves/restores the pasteboard when it starts/quits so clipboard checks do not discard the user's prior contents. Do not change the user's clipboard while the fixture is active if that content should be kept.

## Boundaries

- Capture requires an active, unlocked GUI session and macOS permission; SSH alone is insufficient.
- ScreenCaptureKit (`see`, `ocr`) and app-launch calls enforce a 15-second timeout and explicit process exit (`Foundation.exit`) after flushing stdout/stderr so processes do not linger if `replayd` stalls.
- OCR is Apple's Vision recognition; Accessibility is structured UI metadata. Neither should be described as a model's unaided visual perception.
- Accessibility traversal is limited to depth 16 and 5,000 visited nodes; offscreen controls may be exposed. Verify the target is visible before clicking.
- Stored coordinates can become stale. Snapshot selection prevents accidental cross-snapshot fallback, not app movement.
