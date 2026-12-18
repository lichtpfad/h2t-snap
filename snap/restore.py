"""Bring a minimized window back without taking the focus."""

from __future__ import annotations

import sys
import time

import win32gui

SW_SHOWNOACTIVATE = 4
HWND_TOPMOST = -1
HWND_NOTOPMOST = -2
SWP_NOSIZE = 0x0001
SWP_NOMOVE = 0x0002
SWP_NOACTIVATE = 0x0010
GWL_EXSTYLE = -20
WS_EX_TOPMOST = 0x0008
GA_ROOT = 2
RESTORE_TIMEOUT = 2.0
POLL_INTERVAL = 0.05


def _is_on_top(hwnd: int) -> bool:
    """True if the window is what the user sees at its center."""
    left, top, right, bottom = win32gui.GetWindowRect(hwnd)
    seen = win32gui.WindowFromPoint(((left + right) // 2, (top + bottom) // 2))
    return win32gui.GetAncestor(seen, GA_ROOT) == hwnd


def _raise(hwnd: int) -> None:
    """Put the window above the others. A plain restore leaves it at the bottom."""
    if win32gui.GetWindowLong(hwnd, GWL_EXSTYLE) & WS_EX_TOPMOST:
        return
    flags = SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE
    win32gui.SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, flags)
    win32gui.SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0, flags)


def restore_window(hwnd: int) -> dict:
    """Un-minimize and raise a window. Exits 1 on a bad handle, 3 if it stays minimized."""
    if not win32gui.IsWindow(hwnd):
        print(f"Error: invalid window handle {hwnd}", file=sys.stderr)
        sys.exit(1)

    was_minimized = bool(win32gui.IsIconic(hwnd))
    if was_minimized:
        win32gui.ShowWindow(hwnd, SW_SHOWNOACTIVATE)
        for _ in range(int(RESTORE_TIMEOUT / POLL_INTERVAL)):
            if not win32gui.IsIconic(hwnd):
                break
            time.sleep(POLL_INTERVAL)
        else:
            print("Error: window is still minimized after restore", file=sys.stderr)
            sys.exit(3)

    _raise(hwnd)
    time.sleep(POLL_INTERVAL)
    return {
        "was_minimized": was_minimized,
        "minimized": bool(win32gui.IsIconic(hwnd)),
        "on_top": _is_on_top(hwnd),
    }
