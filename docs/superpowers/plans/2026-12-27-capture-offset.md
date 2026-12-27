---
title: Capture pixels match click coordinates (Windows)
date: 2026-12-27
status: in-progress
issue: 21
---

# Capture pixels match click coordinates (Windows)

Measurements, cause and contract: issue #21.

- [x] Tests on a real window, both modes, normal and maximized -> verify: red before the fix.
- [x] Both capture modes grab the client area -> verify: `python -m pytest Tests`.
- [x] Live -> verify: a click at a position read from the image hits a 6x6 button in both modes (master misses in both); Bitwig is drawn correctly.
- [ ] TouchDesigner is drawn correctly, not black.
- [x] Callers (`h2t-core:snap`, h2t-dcc, h2t-ai, h2t-daw) -> verify by grep: none corrects the shift itself.
- [ ] PR and codex review.
