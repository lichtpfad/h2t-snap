---
title: Fixes from the review before 0.3.0
date: 2026-12-31
status: in-progress
issue: 44
---

# Fixes from the review before 0.3.0

Findings: `docs/reports/2026-12-31-release-review.md`. The Windows session writes Python, the workflows and `README.md`, the Mac session writes Swift. Each side reviews the other's pull request, the owner merges.

Windows session:
- [x] #50: clean-up deletes only its own files, a busy file does not stop `capture` -> verify: tests, 4 captures at once.
- [x] #51: `capture` ends when the window does not answer or is not drawn -> verify: tests, a real window that hangs, all windows open now are still captured.
- [x] #52: broken titles, control characters, a window that closes during `list` -> verify: tests, a real window with such a title.
- [x] #53: `--screen` with a window, a point outside the window -> verify: tests.
- [x] #57, Windows part: `type` with a time limit and emoji, Ctrl+C during a release, a key the user holds, exit code and stderr of unexpected errors, Cyrillic path, `drag` without a safe place -> verify: tests, own real windows (one that hangs), a real Ctrl+C.
- [ ] #54: rights and versions in the release workflow -> verify: the workflow run by hand on a test tag is the owner's decision; the build steps run in CI.
- [ ] #56: README and limits, last, when the code of both sides is merged -> verify: each line against the code or a run.

Mac session: #49, #48, and the macOS parts of #50, #52, #53.

Out of scope here: changes of the git history.
