---
title: Restore command for minimized windows
date: 2026-12-19
status: in-progress
issue: 15
---

# Restore command for minimized windows

Contract and reason: issue #15.

- [x] Windows command and tests -> verify: `pytest`, 57 passed.
- [x] Windows live on TouchDesigner 2025.33230 -> verify: screenshots before and after, bridge silent while minimized and `ok` after `restore`, 181 ms, focus kept.
- [x] Mac code and tests written on Windows, NOT compiled.
- [x] Master merged in (drag, capture fix, CI), 2026-12-31 -> verify: `pytest`, 88 passed; live on a test window, normal and maximized: visible on a screenshot, same place, focus stays on the other window.
- [ ] Mac -> verify: `swift build`, `swift test`, then the live check with TouchDesigner minimized and with the app hidden.
- [ ] Merge and release 0.3.0 only after the Mac check.
