# Session Handoff — h2t-snap v0.1.0

**Date:** 2026-03-28
**Machine:** AUTOMATA (Windows)
**Repos touched:** `h2t-snap` (new), `h2t-vision` (docs only)

## What Was Done

### h2t-snap — new repo, full v0.1.0 (Windows)

Built a standalone 17 MB .exe for AI agents to capture screenshots and interact with desktop applications.

**Design → Plan → Implementation → Release** in one session:
- Brainstorming: scope, CLI contract, exit codes, TTL cleanup, modifier keys, ambiguous title handling
- 4 spec clarifications (type=foreground, --foreground flag, dclick=emulated, ambiguous title → exit 4)
- 9-task TDD implementation plan, executed via subagent-driven development
- 13 commits, 35 tests, 0 lint errors

**Modules:**
- `windows.py` — find_window (title substring, case-insensitive), find_window_by_hwnd, list_windows
- `capture.py` — PrintWindow (background), mss (foreground), screen capture, save_image to %TEMP%/h2t-snap/
- `interact.py` — click, dclick, rclick, mclick, type_text, hover + Ctrl/Shift modifiers
- `cleanup.py` — TTL-based auto-delete of old screenshots (default 30 min)
- `__main__.py` — argparse CLI with 8 subcommands, UTF-8 safe output on Windows

**Shipped:**
- `h2t-snap.exe` in `C:/Users/stani/bin/` (PATH)
- GitHub Release v0.1.0 with .exe asset (repo now **private**: `lichtpfad/h2t-snap`)
- Gist article: https://gist.github.com/lichtpfad/ce55cd6f5c8b6793c3a31fb300c52be6
- Skill `h2t:snap` created in h2t plugin
- CLAUDE.md updated with h2t-snap section

### h2t-vision — docs updates

- README: 10 endpoints, cloud deployment section, VisionClient SDK, 325 tests
- Spec: `docs/superpowers/specs/2026-03-27-h2t-snap-design.md` (Windows)
- Plan: `docs/superpowers/plans/2026-03-27-h2t-snap.md`
- Spec: `docs/superpowers/specs/2026-03-28-h2t-snap-macos-design.md` (macOS)

## macOS Version — Ready for Mac Session

**Spec written and pushed:** `docs/superpowers/specs/2026-03-28-h2t-snap-macos-design.md`

Key decisions:
- **Swift** (not Python) — ScreenCaptureKit is async/await native, ~2 MB binary vs 20 MB
- **macOS 14+** (Sonoma/Sequoia)
- **Same CLI contract** as Windows (same JSON, same exit codes + code 5 for permissions)
- Full Swift code for all modules in the spec

**To start on Mac:**
```bash
git clone https://github.com/lichtpfad/h2t-snap
# Open Claude Code, point to spec:
# docs/superpowers/specs/2026-03-28-h2t-snap-macos-design.md
```

**Key differences from Windows:**
- CGEvent moves real cursor (no background click)
- Screen Recording + Accessibility permissions needed (first-run dialogs)
- `--window-id` instead of `--hwnd`
- Coordinates converted from window-relative to screen-absolute inside CLI

## Open Items

| Item | Priority | Notes |
|------|----------|-------|
| macOS implementation | Next | Spec ready, do on Mac |
| h2t-ai TD skill fallback | Medium | Instruction written, not yet implemented |
| Repo visibility → public | Later | When ready for marketing push |
| Gist → landing page | Later | After macOS version exists |
| Monetization model | Later | Free for now |
| GitHub Actions CI | Low | Tag → build → release (both platforms) |

## Files Created This Session

### h2t-snap repo (C:/dev/h2t-snap)
```
snap/__init__.py, __main__.py, windows.py, capture.py, interact.py, cleanup.py
tests/__init__.py, test_windows.py, test_capture.py, test_interact.py, test_cleanup.py, test_cli.py
pyproject.toml, .gitignore, build.py, README.md
docs/gist-article.md
docs/superpowers/specs/2026-03-28-h2t-snap-macos-design.md
docs/handoff/2026-03-28-h2t-snap-v01-session.md
```

### h2t-vision repo (C:/dev/h2t-vision)
```
docs/superpowers/specs/2026-03-27-h2t-snap-design.md
docs/superpowers/plans/2026-03-27-h2t-snap.md
```

### Other locations
```
C:/Users/stani/bin/h2t-snap.exe  (installed in PATH)
C:/Users/stani/.claude/plugins/marketplaces/lichtpfad/plugins/h2t/skills/snap/SKILL.md
C:/Users/stani/.claude/CLAUDE.md  (h2t-snap section added)
```
