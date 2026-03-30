# Session Handoff — h2t-snap macOS Implementation

**Date:** 2026-03-31
**Machine:** MacBook Pro (Apple Silicon, macOS 26.3)
**Repos touched:** `h2t-snap` (macOS port), `h2t` plugin (new skill)

## What Was Done

### h2t-snap — Full macOS port (Swift)

Ported h2t-snap from Windows (Python/PyInstaller) to macOS as a native Swift CLI binary.

**14 commits** on master, all pushed:

1. **Scaffolding** — Package.swift, swift-argument-parser, project structure
2. **Types** — WindowInfo, CaptureResult, SnapError with JSON encoding + 4 tests
3. **WindowManager** — CGWindowListCopyWindowInfo wrapper, find by title/ID + 6 tests
4. **Cleanup** — TTL-based screenshot garbage collector + 4 tests
5. **Permissions** — Screen Recording + Accessibility checks (CGPreflightScreenCaptureAccess, AXIsProcessTrusted)
6. **Capturer** — CGWindowListCreateImage (window) + CGDisplayCreateImage (screen) + NSBitmapImageRep PNG
7. **Interactor** — CGEvent mouse (click, dclick, rclick, mclick, hover) + keyboard (Unicode typing) + coordinate conversion
8. **CLI Commands** — 8 subcommands via ArgumentParser, stderr helper, resolveWindow
9. **Safety flags** — `--dry-run` (preview action as JSON) + `--safe-zone "x1,y1,x2,y2"` (restrict click area)
10. **Bug fix** — Exit codes for interaction commands (SnapError → ExitCode wrapping)

**Binary:** 2.3 MB (release), arm64, no dependencies.
**Tests:** 14 unit tests (Types, WindowManager, Cleanup), all passing.
**Installed:** `~/bin/h2t-snap`

### Xcode Constraint

Xcode 14.3.1 (Swift 5.8) — no macOS 14 SDK, so used `CGWindowListCreateImage` instead of spec's `SCScreenshotManager` (ScreenCaptureKit). Works identically for single-frame capture. Migration to ScreenCaptureKit possible after Xcode update.

### Performance Benchmark

Playwright vs h2t-snap, saved in `docs/benchmark.md`:
- First screenshot: **108 ms** (h2t-snap) vs 2,420 ms (Playwright) — **22x faster**
- Agent loop (capture→click→capture): **307 ms** vs ~2,500 ms cold
- Install: **2.3 MB** vs ~200 MB

### Documentation

README.md fully updated:
- Cross-platform Quick Start (Windows + macOS)
- macOS Architecture section (modules, APIs, design decisions)
- Safety flags (--dry-run, --safe-zone)
- Performance benchmark results
- Claude Code skill section
- Platform differences table
- Updated Comparison with real benchmark numbers

### h2t plugin — new skill `h2t:snap`

- Added `plugins/h2t/skills/snap/SKILL.md` to lichtpfad/h2t
- Bumped plugin to v2.13.0 (marketplace v1.9.0)
- Fixed marketplace source: `claude-agent-skills` → `h2t` (repo was renamed)
- Reinstalled plugin locally — v2.13.0 with snap skill in cache

### User CLAUDE.md

Added h2t-snap instruction section to `~/.claude/CLAUDE.md`:
- When to use, quick reference, rules for agents
- Safety flags, platform differences
- Available to all Claude Code sessions on this machine

## Verified Working

| Feature | Status |
|---------|--------|
| `list` | ✅ JSON output, filter works |
| `list --filter` | ✅ |
| `capture --screen --json` | ✅ 3600x2338 PNG, 1.7 MB |
| `capture --title "Finder" --json` | ✅ Window capture |
| `click` | ✅ Moves cursor, clicks |
| `hover` | ✅ |
| `--dry-run` | ✅ JSON preview without action |
| `--safe-zone` (reject) | ✅ Exit code 3 |
| `--safe-zone` (allow) | ✅ |
| Error: window not found | ✅ Exit code 1 |
| Error: permission denied | ✅ Exit code 5 |
| `--help` | ✅ All 8 subcommands |
| `--version` | ✅ 0.1.0 |
| Release build | ✅ 2.3 MB |
| 14 unit tests | ✅ All pass |

## Not Tested (needs manual interaction)

- `type` — needs a text input field visible
- `dclick`, `rclick`, `mclick` — need appropriate UI context
- `--ctrl`, `--shift` modifiers

## Open Items

| Item | Priority | Notes |
|------|----------|-------|
| Test type/dclick/rclick | Next session | Need visible input field |
| GitHub Release (macOS binary) | Medium | `swift build -c release` → upload asset |
| Universal binary (arm64+x86_64) | Low | `swift build -c release --arch arm64 --arch x86_64` |
| Xcode update → ScreenCaptureKit | Later | When Xcode 15+ installed |
| h2t-snap Windows parity check | Later | Verify identical CLI contract |
| GitHub Actions CI | Low | Tag → build → release (both platforms) |

## Files Changed This Session

### h2t-snap repo
```
Package.swift
Sources/h2t-snap/H2TSnap.swift
Sources/h2t-snap/Models/Types.swift
Sources/h2t-snap/Core/WindowManager.swift
Sources/h2t-snap/Core/Capturer.swift
Sources/h2t-snap/Core/Interactor.swift
Sources/h2t-snap/Core/Cleanup.swift
Sources/h2t-snap/Core/Permissions.swift
Sources/h2t-snap/Commands/ListCommand.swift
Sources/h2t-snap/Commands/CaptureCommand.swift
Sources/h2t-snap/Commands/ClickCommand.swift
Sources/h2t-snap/Commands/TypeCommand.swift
Sources/h2t-snap/Commands/HoverCommand.swift
Tests/H2TSnapTests/TypesTests.swift
Tests/H2TSnapTests/WindowManagerTests.swift
Tests/H2TSnapTests/CleanupTests.swift
README.md
docs/benchmark.md
docs/superpowers/plans/2026-03-30-h2t-snap-macos.md
docs/handoff/2026-03-31-h2t-snap-macos-session.md
.gitignore
```

### h2t plugin repo (lichtpfad/h2t)
```
plugins/h2t/skills/snap/SKILL.md (NEW)
plugins/h2t/.claude-plugin/plugin.json (v2.13.0)
.claude-plugin/marketplace.json (v1.9.0)
.claude-plugin/plugin.json (description updated)
```

### User config
```
~/.claude/CLAUDE.md (h2t-snap section added)
```
