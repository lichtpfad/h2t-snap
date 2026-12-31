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
# Download h2t-snap-macos-arm64 from Releases or build from source, install to PATH, then:

# See what's running
h2t-snap list
# → [{"index": 0, "window_id": 12345, "title": "TouchDesigner", "owner": "TouchDesigner", ...}]

# Screenshot a window
h2t-snap capture --title "TouchDesigner" --json
# → {"path": "/var/folders/.../T/h2t-snap/snap_20260328.png", "width": 1920, "height": 1080, ...}

# Click somewhere (coordinates are window-relative; h2t-snap converts to screen coords)
h2t-snap click --title "TouchDesigner" --x 450 --y 320

# Verify
h2t-snap capture --title "TouchDesigner"
```

On macOS `--title` also matches the name of the app. If TouchDesigner has a second window open, such as the Textport, `--title "TouchDesigner"` finds both and exits with code 4. Take the `window_id` from `list` then.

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

Requires macOS 13 or later on Apple silicon. The release has a ready binary, `h2t-snap-macos-arm64`:

```bash
chmod +x h2t-snap-macos-arm64
xattr -d com.apple.quarantine h2t-snap-macos-arm64  # only after a browser download
cp h2t-snap-macos-arm64 /usr/local/bin/h2t-snap
```

The binary is not notarized by Apple. macOS blocks a copy that a browser downloaded until you remove the quarantine mark with `xattr`. `gh release download` and `curl` give a file without this mark.

Or build from source:

```bash
git clone https://github.com/lichtpfad/h2t-snap
cd h2t-snap
swift build -c release
# → .build/release/h2t-snap (2.3 MB)
cp .build/release/h2t-snap /usr/local/bin/
```

**Permissions:** macOS requires two grants before h2t-snap can work:
- **Screen Recording** — needed for `capture`, and for the window titles in `list`. Grant in System Settings > Privacy & Security > Screen Recording.
- **Accessibility** — needed for all clicks, `type`, `hover`, `drag` and `restore`. Grant in System Settings > Privacy & Security > Accessibility.

On first run, h2t-snap triggers the system permission dialog automatically. If denied, it exits with code 5 and prints instructions. Re-run after granting.

## Integration

### Claude Code

Add to `.claude/settings.json`:

```json
{
  "permissions": {
    "allow": ["Bash(h2t-snap list:*)", "Bash(h2t-snap capture:*)"]
  }
}
```

The agent can then look without permission prompts. Claude Code still asks before a click, a drag or typed text. Keep it so for `--foreground`: it takes over the user's mouse.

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
    capture_output=True, encoding="utf-8", check=True
)
data = json.loads(result.stdout)
screenshot_path = data["path"]  # pass to vision model

# Act
subprocess.run(["h2t-snap", "click", "--title", "Photoshop", "--x", "450", "--y", "320"], check=True)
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

**interact** commands (click, type, etc.) produce no output on success. Errors go to stderr. Output is UTF-8.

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

Default folder: `h2t-snap` in the user's temporary folder (`%TEMP%` on Windows, `/var/folders/.../T/` on macOS).

**Screenshots may show private data.** Each `capture` deletes `snap_*.png` files older than 30 minutes from the default folder. Nothing deletes them if `capture` does not run again. Files saved with `-o` in another folder are never deleted. `-o` overwrites an existing file.

`capture --foreground` is for Windows only. It copies the screen where the window is, so the image also shows any window that covers it. Without the flag the image shows only the window itself, also when it is covered.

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

`drag` takes `--steps` (moves between press and release, default 20) and `--hold-ms` (pause after the press, default 100). With `--safe-zone`, both points must be inside the zone. Both points must be inside the window and not covered by another one.

`drag` stops with code 3 if:
- another window comes to the front;
- the mouse was moved before the press;
- the cursor leaves the window;
- another app covers the end point.

The button is then released at the last place that is still over the app, so what you drag may land there. If other apps cover every such place, the button is released at the start point, and a message on stderr says so.

A point outside the window is refused with code 3 on Windows, for all clicks, `type`, `hover` and `drag`. The title bar and the menu bar are outside.

#### Safety flags

```bash
h2t-snap click --title "App" --x 450 --y 320 --dry-run
# Prints JSON with action, window-relative coordinates and window info, without executing (macOS adds screen_absolute)

h2t-snap click --title "App" --x 450 --y 320 --safe-zone "0,0,800,600"
# Restricts clicks to the given window-relative rectangle. Exits with code 3 if outside.
```

`--dry-run` is useful for agent verification before acting. It does not show the modifier keys or `--foreground`. `--safe-zone "x1,y1,x2,y2"` prevents clicks outside a known-safe region.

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

## Known limits

**Both platforms**
- The window is checked just before the input. It can still change in the moment between the check and the press.
- Ctrl+C lets the button and the keys go. A killed process does not: a button or a key may stay down. The same is true for Ctrl+Break on Windows. On macOS SIGTERM and SIGHUP let them go too.

**Windows**
- `type` sends the text to the window itself. If the text field is a window of its own, as in many classic programs, nothing is typed and the exit code is still 0 ([#69](https://github.com/lichtpfad/h2t-snap/issues/69)). Give the `--hwnd` of the field, if you know it.
- `type` exits with code 3 if the window does not take a character within 10 seconds.
- Windows does not let a normal program control a window that runs as administrator.
- Ctrl, Shift, Alt or Win that is already down is neither pressed nor released.
- Display scaling was checked at 100% and 150%.

**macOS**
- `type` checks the focus before every character. If another window takes the focus, the last character may still reach that window.
- `type` stops if the click opens a field in a window of its own, such as a popover, or if the click moves the window.
- A visible Dock or notification over the point is not noticed by clicks, `type` and `drag`.
- `hover` does not check what is at the point.
- Several `capture` runs at the same moment may fail with exit code 2 ([#73](https://github.com/lichtpfad/h2t-snap/issues/73)). Run them one after another.
- `restore` gives the focus back to the previous app, but not to the previous window of the same app.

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
| 2 | Capture failed, also when the file cannot be written. On Windows also wrong arguments |
| 3 | Interact failed (includes a wrong or violated safe zone) |
| 4 | Ambiguous title — multiple windows matched |
| 5 | Permission denied (macOS only) |
| 64 | Wrong arguments (macOS only) |
| 130 | Stopped by Ctrl+C |

On macOS a stop by another signal gives 128 + its number, for example 143 for SIGTERM.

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
pytest Tests -v
ruff check snap Tests
```

### macOS (Swift)

```bash
swift build            # debug build
swift test             # needs Xcode
swift build -c release # optimized binary
```

## License

MIT. Part of [Hou2Touch AI](https://github.com/lichtpfad) platform.
