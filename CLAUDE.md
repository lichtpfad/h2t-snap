# h2t-snap

> Cross-platform desktop capture & interaction CLI (Windows + macOS)

## Quick Context
- **Type:** CLI tool / library
- **Status:** v0.3.0 — stable, dual-platform
- **Ecosystem:** h2t platform — serves h2t-ai, development-workflow
- **Repos:** `C:/dev/h2t-snap` (Windows), `Sources/h2t-snap/` (macOS Swift)

## What This Does
Provides screenshot capture, window listing, click, drag, window restore and text-input automation for desktop apps.
Windows uses Python + PyInstaller (17 MB exe); macOS uses Swift native binary (2.4 MB, arm64).
Both platforms share one CLI contract. Differences (`--hwnd` / `--window-id`, background clicks, exit code 2 / 64 for wrong arguments) and known limits are in `README.md`.

## Architecture
```
Windows: snap/__main__.py → capture.py / interact.py / windows.py / cleanup.py
macOS:   Sources/h2t-snap/Core/ → Capturer.swift / Interactor.swift / WindowManager.swift
```
Screenshots land in `%TEMP%/h2t-snap/` (Windows) with auto-cleanup after 30 min.
JSON output has the same fields, except the window id: `hwnd` (Windows), `window_id` (macOS).

## Key Files
| File | Purpose |
|------|---------|
| `snap/__main__.py` | Windows entry point, CLI routing |
| `snap/capture.py` | Screenshot logic (win32) |
| `snap/interact.py` | Click / type automation |
| `snap/windows.py` | Window enumeration (win32gui) |
| `Sources/h2t-snap/Core/Capturer.swift` | macOS screen capture (CGWindowListCreateImage) |
| `Sources/h2t-snap/Core/WindowManager.swift` | macOS window listing |

## CLI / API
```bash
h2t-snap list [--filter "TouchDesigner"]         # enumerate windows → JSON
h2t-snap capture --hwnd 12345 --json             # screenshot by HWND (Windows)
h2t-snap capture --title "App" --json            # screenshot by title (both platforms)
h2t-snap click --hwnd 12345 --x 450 --y 320     # click
h2t-snap type --hwnd 12345 --x 450 --y 320 --text "hello"
h2t-snap drag --hwnd 12345 --from 120,840 --to 510,600   # real cursor, both platforms
h2t-snap restore --title "App"                   # un-minimize, the focus stays
h2t-snap click --title "App" --x 450 --y 320 --dry-run --safe-zone 0,0,800,600   # safety flags, input commands only
```

## Dependencies
- **Hard (Win):** Python 3.x, pywin32 (win32gui), PyInstaller for distribution
- **Hard (mac):** Swift 5.8+, macOS 13+
- **Enables:** h2t-ai (agent visual feedback), h2t-dcc (TD automation)

## Current Focus
- Refactor Windows library code to remove top-level `win32gui` import and `sys.exit()` calls
- Add integration examples for h2t-ai / h2t-dcc callers

## Agent Notes
- **sys.exit() in Windows library code** — prevents use as imported module; call only via subprocess or the exe
- **Window identity differs per platform:** Windows uses HWND (integer), macOS uses `--window-id`; `--title` works on both
- **win32gui imported at top level** in Windows modules — importing `snap` on non-Windows will crash
- macOS binary is arm64-only; no x86_64 or universal build yet
- Tests: `python -m pytest Tests` (Windows), `swift test` (macOS, needs Xcode); CI runs both on every PR. They send no real input to other apps: check input changes live
