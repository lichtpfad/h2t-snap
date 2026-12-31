---
title: --alt, --cmd and --foreground on Windows
date: 2026-12-31
status: done
issue: 27
---

# --alt, --cmd and --foreground on Windows

Contract and owner's decision: issue #27. The macOS part is #26 and #30.

- [x] Tests, red on the old code -> verify: `python -m pytest Tests/test_modifiers.py`.
- [x] `drag --alt/--cmd`; the four clicks refuse `--alt/--cmd` without `--foreground` (exit 3, nothing sent) and use real input with it -> verify: `python -m pytest Tests`.
- [x] Live on a test window with a menu bar -> verify: each click arrives with the key held; keys up, cursor back, no menu and no Start menu opened.
- [x] Windows part of #32: check the window under the cursor before the press, every step and the release -> verify: tests, and live with a topmost window that takes no focus: it got the click with the old code, nothing with the new one.
- [x] Live in Bitwig -> verify by screenshots what `drag --alt` and `drag --cmd` do to a launcher clip.
- [x] README, PR #31, reviews by gpt-5.6-luna and gpt-6.3-astra.
