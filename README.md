# h2t-snap

Standalone screenshot & interact utility for AI agents. One .exe, no dependencies.

Captures windows and screens, sends clicks and keystrokes to any desktop application (not browser — use Playwright for that).

## Install

Download `h2t-snap.exe` from [Releases](https://github.com/lichtpfad/h2t-snap/releases) and add to PATH.

Or build from source:

```bash
cd C:/dev/h2t-snap
python -m venv .venv
source .venv/Scripts/activate
pip install -e ".[dev,build]"
python build.py
# Output: dist/h2t-snap.exe (~17 MB)
```

## Usage

### List windows

```bash
h2t-snap list
h2t-snap list --filter "Touch"
```

### Capture

```bash
h2t-snap capture --title "TouchDesigner"
h2t-snap capture --hwnd 12345
h2t-snap capture --screen
h2t-snap capture --screen --monitor 2
h2t-snap capture --title "TD" -o screenshot.png
h2t-snap capture --title "TD" --json
h2t-snap capture --title "TD" --foreground
```

Screenshots save to `%TEMP%/h2t-snap/` by default. Files older than 30 min are auto-deleted (configure with `--ttl N`, disable with `--ttl 0`).

### Interact

```bash
h2t-snap click   --title "TD" --x 450 --y 320
h2t-snap dclick  --title "TD" --x 450 --y 320
h2t-snap rclick  --title "TD" --x 450 --y 320
h2t-snap mclick  --title "TD" --x 450 --y 320
h2t-snap type    --title "TD" --x 450 --y 320 --text "noise1"
h2t-snap hover   --title "TD" --x 450 --y 320
```

Modifier keys: `--ctrl`, `--shift` (combinable with any click command).

### Agent workflow

```bash
# 1. Discover windows
h2t-snap list --filter "Touch"

# 2. Capture
h2t-snap capture --hwnd 12345 --json

# 3. Agent sees screenshot, decides to click

# 4. Click
h2t-snap click --hwnd 12345 --x 450 --y 320

# 5. Verify
h2t-snap capture --hwnd 12345
```

## Exit codes

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | Window not found |
| 2 | Capture failed |
| 3 | Interact failed |
| 4 | Ambiguous title |

## Testing

```bash
source .venv/Scripts/activate
pytest tests/ -v       # 35 tests
ruff check snap/ tests/
```

## License

Private. Part of [Hou2Touch AI](https://github.com/lichtpfad).
