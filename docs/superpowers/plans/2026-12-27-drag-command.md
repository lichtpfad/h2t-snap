---
title: Drag command
date: 2026-12-27
status: in-progress
issue: 12
---

# Drag command

Contract and reason: issue #12. `--safe-zone` keeps the format of the other commands, `x1,y1,x2,y2`; the issue text says `x,y,w,h`.

## Measured on Windows (Bitwig Studio, 2026-12-27)

- A drag sent with `PostMessage` changes nothing; the same drag with real input changes the value. So `drag` uses real input and needs the window in front.
- Bitwig pulls the cursor back after every move on a knob. Absolute positions add up (60 px took the volume from -6 dB to -inf), so every step is counted from the current cursor position. The Mac code must be checked for the same effect.

## Steps

- [x] Windows command and tests -> verify: `python -m pytest Tests`, 69 passed.
- [x] Windows live in Bitwig -> verify by screenshots: volume -6.0 -> -11.5 dB, `Filter` dropped from the browser on a track, `LFO -> Freq` at 23.40.
- [x] Window checks (owner's request): both points must be in the window, and the drag stops if another window comes to the front -> verify live: exit 3 in both cases, stopped after 0.06 s, nothing stays pressed.
- [ ] Mac code and tests (#19) -> verify: `swift build`, `swift test`.
- [ ] Mac live -> verify: `LFO -> Freq` with a non-zero amount in the Bitwig inspector.
- [ ] Close #12 only after the Mac check.
