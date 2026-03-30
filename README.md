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

Requires macOS 13+ (Ventura or later). Build from source:

```bash
git clone https://github.com/lichtpfad/h2t-snap
cd h2t-snap
swift build -c release
# → .build/release/h2t-snap (2.3 MB)
cp .build/release/h2t-snap /usr/local/bin/
```

**First run:** macOS will prompt for Screen Recording and Accessibility permissions. Grant them in System Settings > Privacy & Security.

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
[{"index": 0, "hwnd": 12345, "title": "TouchDesigner - project.toe", "rect": [0, 0, 1920, 1080]}]
```

**interact** commands (click, type, etc.) produce no output on success. Errors go to stderr.

## CLI Reference

### Capture

```bash
h2t-snap capture --title "App Name"        # by title substring
h2t-snap capture --hwnd 12345              # by exact window handle
h2t-snap capture --screen                  # full primary screen
h2t-snap capture --screen --monitor 2      # specific monitor
h2t-snap capture --title "App" --foreground  # fast mss capture (needs visible window)
h2t-snap capture --title "App" -o out.png  # custom output path
h2t-snap capture --title "App" --json      # JSON metadata
h2t-snap capture --title "App" --ttl 0     # disable auto-cleanup
```

Default: saves to `%TEMP%/h2t-snap/`, auto-deletes after 30 minutes.

### Interact

```bash
h2t-snap click   --title "App" --x 450 --y 320          # left click
h2t-snap dclick  --title "App" --x 450 --y 320          # double click
h2t-snap rclick  --title "App" --x 450 --y 320          # right click
h2t-snap mclick  --title "App" --x 450 --y 320          # middle click
h2t-snap type    --title "App" --x 450 --y 320 --text "hello"  # type text
h2t-snap hover   --title "App" --x 450 --y 320          # hover
```

Modifier keys: `--ctrl`, `--shift` (combinable with any click).

Click, hover, and mouse buttons work in background (window can be behind others). Type brings the window to foreground.

### List

```bash
h2t-snap list                    # all visible windows (JSON)
h2t-snap list --filter "Touch"   # filter by title
```

### Window targeting

All commands accept `--title` (substring match) or `--hwnd`/`--window-id` (exact handle).

| Flag | Platform | Description |
|------|----------|-------------|
| `--hwnd` | Windows | Window handle (integer) |
| `--window-id` | macOS | CGWindowID (integer) |

If `--title` matches multiple windows, h2t-snap exits with code 4 and prints matches to stderr. Use `list` to find exact handles.

## Comparison

| | h2t-snap | Playwright | Computer Use (Anthropic) |
|---|---|---|---|
| **Target** | Desktop apps | Browsers | Full desktop |
| **Install** | Download 17 MB .exe | npm + browsers (~200 MB) | Cloud API |
| **Latency** | <100ms | ~500ms | seconds |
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
| 3 | Interact failed |
| 4 | Ambiguous title — multiple windows matched |
| 5 | Permission denied (macOS only) |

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
