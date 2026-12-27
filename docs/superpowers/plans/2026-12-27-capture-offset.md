---
title: Capture pixels match click coordinates (Windows)
date: 2026-12-27
status: done
issue: 21
---

# Capture pixels match click coordinates (Windows)

Measurements, cause and contract: issue #21.

- [x] Tests on a real window, both modes, normal and maximized -> verify: red before the fix.
- [x] Both capture modes grab the client area -> verify: `python -m pytest Tests`.
- [x] Live -> verify: a click at a position read from the image hits a 6x6 button in both modes (master misses in both); Bitwig is drawn correctly.
- [x] TouchDesigner 2025.33230 -> verify: drawn completely, both modes show the same picture (0.04% of pixels differ, it is animated; 13-15% when shifted as before).
- [x] Callers (`h2t-core:snap`, h2t-dcc, h2t-ai, h2t-daw) -> verify by grep: none corrects the shift itself.
- [x] PR #22 and codex review: both findings were about the tests, both handled.
