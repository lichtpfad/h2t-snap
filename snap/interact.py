"""Window interaction — click, type, hover via Win32 PostMessage; drag via real input."""

from __future__ import annotations

import sys
import time

import win32api
import win32con
import win32gui

CLICK_DELAY = 0.05
DRAG_STEP_DELAY = 0.02


def _make_lparam(x: int, y: int) -> int:
    """Pack (x, y) into lParam for mouse messages."""
    return ((y & 0xFFFF) << 16) | (x & 0xFFFF)


def _check_hwnd(hwnd: int) -> None:
    """Exit with code 3 if hwnd is invalid."""
    if not win32gui.IsWindow(hwnd):
        print(f"Error: invalid window handle {hwnd}", file=sys.stderr)
        sys.exit(3)


def _post_click(
    hwnd: int,
    x: int,
    y: int,
    down_msg: int,
    up_msg: int,
    wparam: int,
) -> None:
    """Send mouse down/up messages."""
    lparam = _make_lparam(x, y)
    win32gui.PostMessage(hwnd, down_msg, wparam, lparam)
    time.sleep(CLICK_DELAY)
    win32gui.PostMessage(hwnd, up_msg, 0, lparam)


def _modifier_flags(ctrl: bool = False, shift: bool = False) -> int:
    """Build wParam modifier flags."""
    flags = 0
    if ctrl:
        flags |= win32con.MK_CONTROL
    if shift:
        flags |= win32con.MK_SHIFT
    return flags


def click(
    hwnd: int, x: int, y: int,
    ctrl: bool = False, shift: bool = False,
) -> None:
    """Left click at (x, y). Background-safe."""
    _check_hwnd(hwnd)
    wparam = win32con.MK_LBUTTON | _modifier_flags(ctrl, shift)
    _post_click(hwnd, x, y, win32con.WM_LBUTTONDOWN, win32con.WM_LBUTTONUP, wparam)


def double_click(
    hwnd: int, x: int, y: int,
    ctrl: bool = False, shift: bool = False,
) -> None:
    """True double click via WM_LBUTTONDBLCLK. Background-safe."""
    _check_hwnd(hwnd)
    lparam = _make_lparam(x, y)
    wparam = win32con.MK_LBUTTON | _modifier_flags(ctrl, shift)
    win32gui.PostMessage(hwnd, win32con.WM_LBUTTONDOWN, wparam, lparam)
    time.sleep(CLICK_DELAY)
    win32gui.PostMessage(hwnd, win32con.WM_LBUTTONUP, 0, lparam)
    time.sleep(CLICK_DELAY)
    win32gui.PostMessage(hwnd, win32con.WM_LBUTTONDBLCLK, wparam, lparam)
    time.sleep(CLICK_DELAY)
    win32gui.PostMessage(hwnd, win32con.WM_LBUTTONUP, 0, lparam)


def right_click(
    hwnd: int, x: int, y: int,
    ctrl: bool = False, shift: bool = False,
) -> None:
    """Right click at (x, y). Background-safe."""
    _check_hwnd(hwnd)
    wparam = win32con.MK_RBUTTON | _modifier_flags(ctrl, shift)
    _post_click(hwnd, x, y, win32con.WM_RBUTTONDOWN, win32con.WM_RBUTTONUP, wparam)


def middle_click(
    hwnd: int, x: int, y: int,
    ctrl: bool = False, shift: bool = False,
) -> None:
    """Middle click at (x, y). Background-safe."""
    _check_hwnd(hwnd)
    wparam = win32con.MK_MBUTTON | _modifier_flags(ctrl, shift)
    _post_click(hwnd, x, y, win32con.WM_MBUTTONDOWN, win32con.WM_MBUTTONUP, wparam)


def type_text(hwnd: int, x: int, y: int, text: str) -> None:
    """Type text at (x, y). Foreground-only — brings window to front."""
    _check_hwnd(hwnd)
    win32gui.SetForegroundWindow(hwnd)
    time.sleep(0.1)
    click(hwnd, x, y)
    time.sleep(CLICK_DELAY * 2)
    for char in text:
        win32api.SendMessage(hwnd, win32con.WM_CHAR, ord(char), 0)
        time.sleep(0.01)


def hover(hwnd: int, x: int, y: int) -> None:
    """Hover at (x, y). Background-safe."""
    _check_hwnd(hwnd)
    lparam = _make_lparam(x, y)
    win32gui.PostMessage(hwnd, win32con.WM_MOUSEMOVE, 0, lparam)


def _is_window(found: int, hwnd: int) -> bool:
    """True if found is hwnd or shares its top-level window."""
    root = win32con.GA_ROOT
    return bool(found) and win32gui.GetAncestor(found, root) == win32gui.GetAncestor(hwnd, root)


def _check_in_front(hwnd: int) -> None:
    """Exit with code 3 if another window has come to the front."""
    if not _is_window(win32gui.GetForegroundWindow(), hwnd):
        print("Error: another window is in front, drag stopped", file=sys.stderr)
        sys.exit(3)


def drag(
    hwnd: int, x1: int, y1: int, x2: int, y2: int,
    steps: int = 20, hold_ms: int = 100,
    ctrl: bool = False, shift: bool = False,
) -> None:
    """Left drag from (x1, y1) to (x2, y2). Foreground-only — moves the real cursor.

    Real input, because Bitwig ignores a drag sent with PostMessage. Real input goes to
    whatever is on the screen, so the window is checked before and during the drag.
    """
    _check_hwnd(hwnd)
    try:
        win32gui.SetForegroundWindow(hwnd)
    except win32gui.error as e:
        print(f"Error: cannot bring the window to the front: {e}", file=sys.stderr)
        sys.exit(3)
    time.sleep(0.2)
    for x, y in ((x1, y1), (x2, y2)):
        if not _is_window(win32gui.WindowFromPoint(win32gui.ClientToScreen(hwnd, (x, y))), hwnd):
            print(f"Error: ({x},{y}) is outside the window or covered by another one",
                  file=sys.stderr)
            sys.exit(3)

    keys = [vk for vk, held in ((win32con.VK_CONTROL, ctrl), (win32con.VK_SHIFT, shift)) if held]
    cursor = win32gui.GetCursorPos()
    try:
        win32api.SetCursorPos(win32gui.ClientToScreen(hwnd, (x1, y1)))
        time.sleep(CLICK_DELAY)
        _check_in_front(hwnd)
        try:
            for vk in keys:
                win32api.keybd_event(vk, 0, 0, 0)
            win32api.mouse_event(win32con.MOUSEEVENTF_LEFTDOWN, 0, 0)
            for waited in range(0, hold_ms, 20):
                _check_in_front(hwnd)
                time.sleep(min(20, hold_ms - waited) / 1000)
            done_x = done_y = 0
            for i in range(1, steps + 1):
                _check_in_front(hwnd)
                next_x = round((x2 - x1) * i / steps)
                next_y = round((y2 - y1) * i / steps)
                # Step from the current position: some apps (Bitwig knobs) pull the cursor
                # back after every move, and absolute positions would then add up.
                x, y = win32gui.GetCursorPos()
                win32api.SetCursorPos((x + next_x - done_x, y + next_y - done_y))
                done_x, done_y = next_x, next_y
                time.sleep(DRAG_STEP_DELAY)
        finally:
            try:
                win32api.mouse_event(win32con.MOUSEEVENTF_LEFTUP, 0, 0)
            finally:
                for vk in keys:
                    win32api.keybd_event(vk, 0, win32con.KEYEVENTF_KEYUP, 0)
    finally:
        time.sleep(CLICK_DELAY)
        win32api.SetCursorPos(cursor)
