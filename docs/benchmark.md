# h2t-snap vs Playwright — Performance Benchmark

**Date:** 2026-03-31
**Machine:** MacBook Pro, macOS 26.3, Apple Silicon
**h2t-snap:** v0.1.0 (Swift, release build, 2.3 MB)
**Playwright:** v1.58.2, Chromium, headless, Node 18

## Methodology

Both tools perform the same agent workflow: **screenshot → click → screenshot**.

- **Playwright:** launches headless Chromium → navigates to example.com → screenshots → clicks h1 → screenshots again.
- **h2t-snap:** captures a Finder window → clicks at (100,100) → captures again. Each invocation is a separate process (same as real agent usage).

Warm = repeated operations after initial setup.

## Results

| Metric | Playwright | h2t-snap | Winner |
|--------|-----------|----------|--------|
| Cold start | 1,572 ms (browser launch) | 0 ms | **h2t-snap 🏆** |
| Navigate to page | 824 ms | N/A | **h2t-snap** (already sees desktop) |
| First screenshot (from zero) | 2,420 ms | **108 ms** | **h2t-snap 22x** |
| Warm screenshot | **16 ms** | 116 ms | Playwright 7x |
| Warm click | **37 ms** | 130 ms | Playwright 3.5x |
| Agent loop — warm (capture+click+capture) | **42 ms** | 307 ms | Playwright 7x |
| Agent loop — from zero | ~2,500 ms | **307 ms** | **h2t-snap 8x** |

## Non-performance comparison

| | h2t-snap | Playwright |
|---|---|---|
| Install size | **2.3 MB** | ~200 MB |
| Dependencies | **None** | Node.js + Chromium |
| Desktop apps | **Yes** (any app) | No (browsers only) |
| Background capture | **Yes** | N/A |
| Setup time | **0 sec** | npm install + browser download |

## Why warm Playwright is faster

Playwright's warm screenshot (16 ms) beats h2t-snap (116 ms) because Playwright is an **in-process API** — the screenshot data never leaves the process. h2t-snap spawns a fresh process each time:

```
fork → exec → load Swift runtime → load frameworks → CGWindowListCreateImage → PNG encode → write file → exit
```

This ~100 ms overhead is the cost of being a standalone CLI tool.

## Why it doesn't matter for agents

1. **Agents think between actions.** The AI model takes 1–5 seconds to decide what to do next. 100 ms per action is noise.
2. **Cold start dominates.** First useful action: 108 ms (h2t-snap) vs 2,420 ms (Playwright). That's **22x faster**.
3. **h2t-snap sees everything.** Playwright can only see browsers. h2t-snap sees Photoshop, Houdini, TouchDesigner, Excel — any native app.
4. **Zero install friction.** One 2.3 MB binary. No Node.js, no browser download, no npm.

## Raw data

### Playwright

```json
{
  "browser_launch_ms": 1572,
  "navigate_ms": 824,
  "screenshot_1_ms": 24,
  "click_ms": 37,
  "screenshot_2_ms": 17,
  "warm_screenshot_avg_ms": 16,
  "warm_screenshot_times": [16, 16, 16, 17, 16],
  "agent_loop_ms": 42,
  "total_with_launch_ms": 2474
}
```

### h2t-snap

```
screenshot_1: 108ms
click: 130ms
screenshot_2: 127ms
warm_avg: 116ms (124, 126, 119, 110, 105)
agent_loop (capture+click+capture): 307ms
```
