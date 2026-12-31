---
title: Coordinates on a scaled Windows display
date: 2026-12-31
status: done
issue: 37
---

# Coordinates on a scaled Windows display

- [x] Measure on a screen at 150% before any change -> verify: own test window, a point read from the image is clicked.
- [x] Turn scaling support on at the start of `main()` -> verify: the same measurement, 100% and 150%.
- [x] Resize the background image of apps that Windows stretches -> verify: both capture modes give the same size and positions.
- [x] Tests, red on the old code -> verify: `python -m pytest Tests/test_scaling.py`.
- [x] The built exe -> verify: the same measurement with `dist/h2t-snap.exe`.
- [x] Review by another engine (gpt-6.3-astra).
