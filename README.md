# h2t-snap

Eyes and hands for AI agents on the desktop.

One executable. No dependencies, no cloud API.

| Platform | Binary | Size |
|----------|--------|------|
| Windows | `h2t-snap.exe` (PyInstaller) | 17 MB |
| macOS | `h2t-snap` (native Swift) | 2.3 MB |

## The Problem

AI agents can see browsers (Playwright, Puppeteer) and talk to APIs. But they're **blind to desktop applications** — Photoshop, Houdini, TouchDesigner, Excel, 1C, any native software.

h2t-snap fixes this. Capture any window, click anywhere, type text — all from the command line. The agent sees a screenshot, decides what to do, acts, and verifies the result.

## How It Works

```
┌──────────┐  h2t-snap capture  ┌───────────┐  Read image  ┌───────────┐
│ Desktop  │ ────────────────→ │ Screenshot │ ──────────→ │ AI Agent  │
│ App      │                    │   (.png)   │              │ (Claude)  │
└──────────┘ ←──────────────── └───────────┘              └───────────┘
              h2t-snap click                    "click (450, 320)"
```

The loop: **capture → model sees → click/type → capture again (verify)**

Works with any desktop application. Not for browsers — use Playwright for those.

## Quick Start

### Windows

```bash
# Download h2t-snap.exe from Releases, add to PATH, then:

# See what's running
h2t-snap list

# Screenshot a window
h2t-snap capture --title "TouchDesigner" --json
# → {"path": "C:\\...\\snap_20260328.png", "width": 1920, "height": 1080, ...}

# Click somewhere
h2t-snap click --title "TouchDesigner" --x 450 --y 320

# Verify
h2t-snap capture --title "TouchDesigner"
```

### macOS

```bash
# Build from source, install to PATH, then:

# See what's running
h2t-snap list
# → [{"index": 0, "window_id": 12345, "title": "TouchDesigner", "owner": "TouchDesigner", ...}]

# Screenshot a window
h2t-snap capture --title "TouchDesigner" --json
# → {"path": "/tmp/h2t-snap/snap_20260328.png", "width": 1920, "height": 1080, ...}

# Click somewhere (coordinates are window-relative; h2t-snap converts to screen coords)
h2t-snap click --title "TouchDesigner" --x 450 --y 320

# Verify
h2t-snap capture --title "TouchDesigner"
```

30 seconds from download to first screenshot.

## Install

Download from [Releases](https://github.com/lichtpfad/h2t-snap/releases) and place in PATH.

### Windows

```bash
# Download h2t-snap.exe, place in PATH, or build from source:
git clone https://github.com/lichtpfad/h2t-snap
cd h2t-snap
python -m venv .venv && source .venv/Scripts/activate
pip install -e ".[dev,build]"
python build.py
# → dist/h2t-snap.exe (17 MB)
```

### macOS

Requires macOS 14+ (Sonoma or later). Build from source:

```bash
git clone https://github.com/lichtpfad/h2t-snap
cd h2t-snap
swift build -c release
# → .build/release/h2t-snap (2.3 MB)
cp .build/release/h2t-snap /usr/local/bin/
```

**Permissions:** macOS requires two grants before h2t-snap can work:
- **Screen Recording** — needed for `capture`. Grant in System Settings > Privacy & Security > Screen Recording.
- **Accessibility** — needed for `click`, `type`, `hover`, `restore`. Grant in System Settings > Privacy & Security > Accessibility.

On first run, h2t-snap triggers the system permission dialog automatically. If denied, it exits with code 5 and prints instructions. Re-run after granting.

## Integration

### Claude Code

Add to `allowedTools` in `.claude/settings.json`:

```json
{
  "permissions": {
    "allowedTools": ["Bash(h2t-snap*)"]
  }
}
```

The agent can then use `h2t-snap` in Bash calls without permission prompts.

For guided usage, add a skill or a line in CLAUDE.md:

```
For screenshots and clicks in desktop apps, use h2t-snap. See: h2t-snap --help
```

### Other agent frameworks

h2t-snap is a standard CLI tool with JSON output and structured exit codes. Any agent that can shell out can use it:

```python
import subprocess, json

# Capture
result = subprocess.run(
    ["h2t-snap", "capture", "--title", "Photoshop", "--json"],
    capture_output=True, text=True
)
data = json.loads(result.stdout)
screenshot_path = data["path"]  # pass to vision model

# Act
subprocess.run(["h2t-snap", "click", "--title", "Photoshop", "--x", "450", "--y", "320"])
```

### Output contract

**capture** prints the file path (or `--json` for metadata):
```json
{"path": "...", "width": 1920, "height": 1080, "window": "TouchDesigner", "timestamp": "..."}
```

**list** prints a JSON array of visible windows:
```json
[
  {"index": 0, "hwnd": 12345, "title": "TouchDesigner - project.toe", "rect": [0, 0, 1920, 1080]},
  {"index": 0, "window_id": 12345, "title": "TouchDesigner - project.toe", "owner": "TouchDesigner", "rect": [0, 0, 1920, 1080]}
]
```

(`hwnd` on Windows, `window_id` on macOS)

**interact** commands (click, type, etc.) produce no output on success. Errors go to stderr.

## CLI Reference

### Capture

```bash
h2t-snap capture --title "App Name"        # by title substring
h2t-snap capture --hwnd 12345              # by exact handle (Windows)
h2t-snap capture --window-id 12345        # by exact handle (macOS)
h2t-snap capture --screen                  # full primary screen
h2t-snap capture --screen --monitor 2      # specific monitor (macOS also takes --display)
h2t-snap capture --title "App" -o out.png  # custom output path
h2t-snap capture --title "App" --json      # JSON metadata
h2t-snap capture --title "App" --ttl 0     # disable auto-cleanup
```

Default: saves to `%TEMP%/h2t-snap/` (Windows) or `/tmp/h2t-snap/` (macOS), auto-deletes after 30 minutes.

Note: `--foreground` (fast mss capture) is Windows-only and not available on macOS. CGWindowListCreateImage captures any window regardless of occlusion.

### Interact

```bash
h2t-snap click   --title "App" --x 450 --y 320          # left click
h2t-snap dclick  --title "App" --x 450 --y 320          # double click
h2t-snap rclick  --title "App" --x 450 --y 320          # right click
h2t-snap mclick  --title "App" --x 450 --y 320          # middle click
h2t-snap type    --title "App" --x 450 --y 320 --text "hello"  # type text
h2t-snap hover   --title "App" --x 450 --y 320          # hover
h2t-snap drag    --title "App" --from 120,840 --to 510,600  # left drag
```

Modifier keys: `--ctrl`, `--shift`, `--alt` (Option on macOS), `--cmd` (Command on macOS, the Windows key on Windows). They combine, on any click and on `drag`.
- On Windows, a click with `--alt` or `--cmd` needs `--foreground`: a background click cannot carry these keys. Without it the command clicks nothing and exits with code 3. `drag` does not need it, and macOS never does.
- `--foreground` on a click: on Windows it brings the window to the front and uses the real mouse, then puts the cursor back. **Agents: ask the user before you add it**, it takes over their mouse. It also helps with apps that ignore background clicks. On macOS the four clicks accept it and it changes nothing: they always use the real mouse, and the window check before the press stays. The same command line runs on both.
- On macOS, Ctrl with a press is a right click: `click --ctrl` and `drag --ctrl` open the app's context menu.
- To copy a Bitwig launcher clip by dragging: `drag --ctrl` on Windows, `drag --alt` on macOS. A copy that shares its content with the original: `drag --alt` on Windows, `drag --cmd` on macOS. On Windows `drag --cmd` just moves the clip.

Coordinates are always **window-relative**. h2t-snap converts to screen coordinates internally.
- Windows: `0,0` is the top-left corner of the window's content, below the title bar. A `capture` image shows the same area, so a pixel in the image is the coordinate to click. This holds with display scaling (150% and so on) too.
- macOS: `0,0` is the top-left corner of the window, title bar included. A window `capture` image is in points on every screen, Retina too, so a pixel in the image is the coordinate to click. `capture --screen` is not: on Retina it is twice the size in points.

**Background behavior:**
- Windows: click, hover, and mouse buttons work in background (window can be behind others), unless a click has `--foreground`. Type brings the window to foreground. Drag does too, and it moves the real cursor, then puts it back.
- macOS: CGEvent always moves the real cursor, and the press goes to whatever window is at the point. Clicks and `type` do not bring the window to the front: if another window covers the point, they send nothing and exit with code 3. This is checked before every press, also the second one of `dclick`. Drag brings the window to the front.

`drag` takes `--steps` (moves between press and release, default 20) and `--hold-ms` (pause after the press, default 100). With `--safe-zone`, both points must be inside the zone. Both points must be inside the window and not covered by another one. If another window comes to the front during the drag, the drag stops and the button is released. Both cases exit with code 3. It also stops if the mouse was moved before the press, if the cursor leaves the window or if another app covers the end point; the button is then released at the last safe place inside the window, so what you drag may land there.

#### Safety flags

```bash
h2t-snap click --title "App" --x 450 --y 320 --dry-run
# Prints JSON with action, coordinates (window-relative + screen-absolute), window info — without executing

h2t-snap click --title "App" --x 450 --y 320 --safe-zone "0,0,800,600"
# Restricts clicks to the given window-relative rectangle. Exits with code 3 if outside.
```

`--dry-run` is useful for agent verification before acting. `--safe-zone "x1,y1,x2,y2"` prevents clicks outside a known-safe region.

### Restore

```bash
h2t-snap restore --title "App"             # un-minimize and raise, the focus stays where it was
h2t-snap restore --hwnd 12345              # by exact handle (Windows)
h2t-snap restore --window-id 12345         # by exact handle (macOS)
```

Prints JSON: `{"window": "...", "was_minimized": true, "minimized": false, "on_top": true}`.
Some apps stop working while minimized (TouchDesigner does by default). `capture` on a minimized window exits with code 2.
macOS needs the Accessibility permission for this command.

### List

```bash
h2t-snap list                    # all visible windows (JSON)
h2t-snap list --filter "Touch"   # filter by title
```

### Window targeting

All commands accept `--title` (substring match) or a platform-specific handle flag.

| Flag | Platform | Description |
|------|----------|-------------|
| `--hwnd` | Windows | Window handle (integer) |
| `--window-id` | macOS | CGWindowID (integer) |

If `--title` matches multiple windows, h2t-snap exits with code 4 and prints matches to stderr. Use `list` to find exact handles.

## Comparison

| | h2t-snap | Playwright | Computer Use (Anthropic) |
|---|---|---|---|
| **Target** | Desktop apps | Browsers | Full desktop |
| **Install** | 17 MB .exe (Win) / 2.3 MB binary (macOS) | npm + browsers (~200 MB) | Cloud API |
| **First action** | 108 ms | 2,420 ms (browser launch) | seconds |
| **Warm latency** | ~120 ms | ~16 ms (in-process) | seconds |
| **Cost** | Free | Free | API tokens per action |
| **Background capture** | Yes (PrintWindow/CGWindowList) | N/A | No |
| **OS** | Windows + macOS | Cross-platform | Linux VM |
| **Dependencies** | None | Node.js | API key |

## Exit codes

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | Window not found |
| 2 | Capture failed |
| 3 | Interact failed (includes safe-zone violation) |
| 4 | Ambiguous title — multiple windows matched |
| 5 | Permission denied (macOS only) |

## Performance

Benchmarked on MacBook Pro (Apple Silicon, macOS 26). Full results: [`docs/benchmark.md`](docs/benchmark.md).

| Metric | h2t-snap | Playwright |
|--------|----------|-----------|
| First screenshot (from zero) | **108 ms** | 2,420 ms |
| Agent loop (capture → click → capture) | **307 ms** | ~2,500 ms (cold) / 42 ms (warm) |
| Install size | **2.3 MB** | ~200 MB |
| Desktop apps | **Yes** | No |

h2t-snap is **22x faster to first screenshot** because there's no browser to launch. Playwright is faster for repeated warm operations (in-process API vs separate process per call), but agents spend 1–5 seconds thinking between actions, making the per-call overhead irrelevant.

## macOS Architecture

Native Swift implementation using Apple system frameworks. No external dependencies beyond [swift-argument-parser](https://github.com/apple/swift-argument-parser).

```
Sources/h2t-snap/
├── H2TSnap.swift              # @main entry, subcommand registry
├── Models/Types.swift         # WindowInfo, CaptureResult, SnapError
├── Core/
│   ├── WindowManager.swift    # CGWindowListCopyWindowInfo — list/find windows
│   ├── Capturer.swift         # CGWindowListCreateImage — window/screen capture
│   ├── Interactor.swift       # CGEvent — mouse clicks, keyboard, hover
│   ├── Cleanup.swift          # TTL-based screenshot garbage collector
│   └── Permissions.swift      # Screen Recording + Accessibility checks
└── Commands/                  # ArgumentParser subcommands (list, capture, click, etc.)
```

| Component | API | Notes |
|-----------|-----|-------|
| Window listing | `CGWindowListCopyWindowInfo` | App windows only: layers below the Dock (normal, floating, modal and utility windows); the Dock, menu bar and cursor are left out |
| Window capture | `CGWindowListCreateImage` | Works even for partially occluded windows; nominal resolution, 1 pixel = 1 point |
| Screen capture | `CGDisplayCreateImage` | Retina-aware (returns 2x on HiDPI) |
| Mouse events | `CGEvent` | Moves real cursor (no background click on macOS) |
| Keyboard | `CGEvent` + `keyboardSetUnicodeString` | Full Unicode support |
| PNG encoding | `NSBitmapImageRep` | Lossless, no external image libraries |

**Why not ScreenCaptureKit?** `SCScreenshotManager` (macOS 14+) requires Xcode 15+ SDK. `CGWindowListCreateImage` works with any Xcode version and provides equivalent functionality for single-frame capture. Migration to ScreenCaptureKit is possible after Xcode update.

## Claude Code Skill

h2t-snap is available as the `h2t:snap` skill in the [lichtpfad/h2t](https://github.com/lichtpfad/h2t) plugin for Claude Code.

```bash
# Install the plugin (one-time)
claude plugins marketplace add lichtpfad/h2t
claude plugins install h2t@lichtpfad
```

The skill provides agents with guided instructions for the capture → act → verify workflow, safety flags usage, and platform-specific details. It triggers on keywords like "screenshot desktop", "capture window", "click in app".

## Development

### Windows (Python)

```bash
python -m venv .venv && source .venv/Scripts/activate
pip install -e ".[dev]"
pytest tests/ -v       # 35 tests
ruff check snap/ tests/
```

### macOS (Swift)

```bash
swift build            # debug build
swift test             # 14 tests
swift build -c release # optimized binary
```

## License

MIT. Part of [Hou2Touch AI](https://github.com/lichtpfad) platform.
