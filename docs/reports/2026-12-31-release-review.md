---
title: Review of the whole program before 0.3.0
date: 2026-12-31
status: done
issue: 44
---

# Review of the whole program before 0.3.0

Commit `fd0f0cb`. The macOS code was reviewed by the Windows session, the Windows code by the macOS session, both by a second engine (`gpt-6.3-astra`, medium). No code was changed. Details, commands and output are in the comments of #44; numbers M.. (macOS) and W.. (Windows, workflows) are from there.

**Result: no critical finding, two high ones, both on macOS and both confirmed by a run. They have to be fixed before the release (#48, #49).**

## Findings

| Issue | What | Severity | Proof |
|---|---|---|---|
| #48 | macOS: `type` goes on when another window takes the focus. 109 of 150 letters went to the other window, exit 0 | high | run |
| #49 | macOS: `drag` ended by SIGTERM leaves the button and Option down | high | run |
| #49 | macOS: `drag --alt` that stops before the press leaves Option down | medium | run |
| #50 | Clean-up deletes images that are not its own; on Windows a busy or already deleted file makes `capture` fail | medium | run |
| #51 | Windows: `capture` waits without end for a window that does not answer | medium | run |
| #51 | Windows: a failed `PrintWindow` gives a one-colour picture, exit 0 | medium | test with a replaced call |
| #52 | Windows: one broken window title makes `list` fail. Both: control characters from titles reach the terminal | medium, low | run |
| #53 | Wrong arguments are accepted: `--safe-zone 0,0,x,800,600`, `--screen` with a window, modifiers on `type` and `hover`, a point far outside the window | medium, low | run |
| #54 | Release workflow: the build jobs may write to the repository, versions are not fixed, the tag check compares only a part | medium, low | reading, tag check run |
| #55 | macOS: `drag` and `restore` do not work with floating windows; `restore --window-id` may restore another window | medium | run |
| #56 | README is wrong in several places, limits are not stated | docs | reading, partly run |
| #57 | Small findings | low | mixed |

## Where the second engine was stricter

It rated 7 findings high on each platform. The severities above were proposed by the Windows session, which also wrote much of the Windows code, so the differences are listed for the owner.

| Its high finding | Here | Reason |
|---|---|---|
| Clean-up deletes images that are not its own (both), also behind a junction (Windows) | medium, #50 | Only in the program's own folder, and the junction has to be made by somebody. **But the runs confirmed it and it destroys files: recommended as a release blocker** |
| `drag`: no safe place left, release over another app (both) | low, #57 | Another app has to cover the whole window within a second; the button has to be released somewhere |
| `drag` passes over another app and goes on (Windows) | not taken | Only the release drops something, and that place is checked |
| Keys: second Ctrl+C, a key the user holds (Windows) | low, #57 | Needs a second Ctrl+C within milliseconds, or a held key |
| `type` goes on after a focus change (Windows) | limit, #56 | The text still goes to the asked window |
| `--output` overwrites a file (Windows; medium on macOS) | docs, #56 | The caller names the file; usual for such tools |
| Keys stay down after a stop before the press (macOS) | medium, #49 | Fixed together with the high one |
| Release event cannot be created (macOS) | not taken | No known way to make this happen |
| A visible Dock over the point (macOS) | limit, #56 | Known since #40: the Dock keeps a transparent window over the whole screen |

`type` and the signals on macOS are high in both lists. Also not taken: other windows of the same app count as safe during `drag` (needed for the drag picture in Bitwig); clicks at 150% scaling (measured in #37, they hit).

## Checks of #44

**The whole**

| Check | Result |
|---|---|
| One contract on both platforms | Commands and JSON fields agree. Not listed in README: `screen_absolute` in `--dry-run` only on macOS, exit code for wrong arguments (2 and 64), unexpected errors on stdout on Windows, `capture --foreground` refused on macOS is listed (#53, #56, #57) |
| The window is checked before every press | Yes for clicks, `type` and `drag` on both, by reading. Background clicks on Windows go to the window itself, without a check of the point (#53) |
| No button or key stays down | Windows: yes after one Ctrl+C (mouse and keys replaced), not after a second one (#57) and not after a forced end of the process, for example by an agent's timeout (reading, limit, #56). macOS: no (#49) |
| README, `--help`, `CLAUDE.md` match | README and one help text: no (#56). `CLAUDE.md` is corrected in PR #36 |

**Security**

| Check | Result |
|---|---|
| Input goes only to the asked window | Yes at the press. Not for the text of `type` on macOS (#48). Limits go to README (#56) |
| `type`, focus change during typing | macOS: check during typing (#48). Windows: the text is sent to the window itself, a focus change cannot redirect it (reading) |
| `--output` and clean-up | #50. A link to a folder: on Windows its images are deleted (run), on macOS not (run). `--output` overwrites a file, usual for such tools (#56) |
| Private data in screenshots | In the user's own temporary folder on both platforms. Deleted only when `capture` runs again (#56) |
| Window titles from other programs | JSON is not broken by quotes and control characters. A lone surrogate breaks `list` on Windows, stderr is not escaped (#52) |
| Releases | #54. The tag text cannot run as a command. GitHub shows a SHA-256 for every release file |
| Secrets and private data | `gitleaks` over 78 commits: none. 39 commits have a private e-mail address as author; removing it means rewriting the history, the owner decides. The built files were not searched |
| macOS permissions in README | Named, but `drag` and `list` are missing (#56) |

## Not checked

- macOS: `on_top` when a floating window covers the target; the visible Dock over a click point.
- Windows: clicks on a window with administrator rights; closing the console during `drag`; a window that closes during `list`.
- The built binaries. The final ones are checked by the release list in #35.
