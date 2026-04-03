# h2t-snap — Positioning

## One-Liner

Give your AI agent eyes and hands on any desktop app.

## For Whom

Developers and AI power-users who automate workflows involving native desktop software — Houdini, TouchDesigner, Photoshop, Excel, 1C — and need their AI agent to see, click, and type without a Python environment, a browser, or a cloud service.

## Problem

AI agents are great at reasoning but useless in front of a native app. You open TouchDesigner, Photoshop, or Excel — the agent goes blind. Every workaround (pyautogui, accessibility APIs, remote desktop hacks) drags in a runtime, a dependency chain, or an OS lock-in. You end up maintaining infrastructure just to move a mouse.

## Solution

A single binary that gives any AI agent a complete desktop interaction loop: capture a screenshot, send it to the LLM, click or type based on the response, verify with another capture. No Python. No Node. No cloud. Drop the exe (17 MB Windows) or the native binary (2.4 MB macOS) and the agent is live. Same CLI contract, same JSON output on both platforms — write the agent logic once, run it anywhere.

## Why Now

LLM vision (GPT-4o, Claude) is cheap and fast enough to make screenshot-driven UI loops practical. Browser automation is mature; native desktop automation is still a gap. The moment AI coding assistants start managing GUI workflows, zero-dep desktop control becomes table stakes.

## Competitive Landscape

| Tool | Gap |
|---|---|
| Playwright / Puppeteer | Browsers only — blind to native apps |
| pyautogui | Needs full Python runtime, no macOS parity |
| Apple Accessibility API | macOS only, 200+ lines of setup code |
| Sikuli / PyAutoGUI wrappers | Runtime dependencies, no clean CLI/JSON contract |

h2t-snap is the only zero-dependency, cross-platform CLI with a stable JSON contract designed specifically for AI agent pipelines.

## Key Metrics

- Time-to-first-automation: target under 5 minutes from download
- Agent integration adoption: h2t-ai, h2t-dcc as internal anchors; external repos as signal
- Cross-platform parity: feature gap Windows ↔ macOS stays at zero
- Binary size discipline: macOS stays under 5 MB, Windows under 25 MB

## MVP Scope

### In

- Capture, click, type, hover, dry-run mode, safe-zone guard
- JSON output, exit codes, cross-platform CLI parity
- Windows exe (v0.1.0) + macOS arm64 binary (v0.2.0)

### Out (for now)

- Video recording, drag-and-drop gestures
- Multi-monitor routing logic
- GUI configurator, cloud relay

## Definition of Done

- [x] v0.1.0 Windows released
- [x] v0.2.0 macOS released
- [x] Same CLI contract on both platforms
- [x] Landing page live (Netlify + GitHub Pages)
- [ ] Integration examples for h2t-ai and h2t-dcc
- [ ] GitHub Actions CI (matrix: Windows + macOS)
