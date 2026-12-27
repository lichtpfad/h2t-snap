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


def drag(
    hwnd: int, x1: int, y1: int, x2: int, y2: int,
    steps: int = 20, hold_ms: int = 100,
    ctrl: bool = False, shift: bool = False,
) -> None:
    """Left drag from (x1, y1) to (x2, y2). Foreground-only — moves the real cursor.

    Real input, because Bitwig ignores a drag sent with PostMessage.
    """
    _check_hwnd(hwnd)
    win32gui.SetForegroundWindow(hwnd)
    time.sleep(0.2)
    start = win32gui.ClientToScreen(hwnd, (x1, y1))
    under = win32gui.WindowFromPoint(start)
    root = win32con.GA_ROOT
    if not under or win32gui.GetAncestor(under, root) != win32gui.GetAncestor(hwnd, root):
        print(f"Error: ({x1},{y1}) is covered by another window or off screen", file=sys.stderr)
        sys.exit(3)

    keys = [vk for vk, held in ((win32con.VK_CONTROL, ctrl), (win32con.VK_SHIFT, shift)) if held]
    cursor = win32gui.GetCursorPos()
    win32api.SetCursorPos(start)
    time.sleep(CLICK_DELAY)
    try:
        for vk in keys:
            win32api.keybd_event(vk, 0, 0, 0)
        win32api.mouse_event(win32con.MOUSEEVENTF_LEFTDOWN, 0, 0)
        time.sleep(hold_ms / 1000)
        done_x = done_y = 0
        for i in range(1, steps + 1):
            next_x = round((x2 - x1) * i / steps)
            next_y = round((y2 - y1) * i / steps)
            # Step from the current position: some apps (Bitwig knobs) pull the cursor
            # back after every move, and absolute positions would then add up.
            x, y = win32gui.GetCursorPos()
            win32api.SetCursorPos((x + next_x - done_x, y + next_y - done_y))
            done_x, done_y = next_x, next_y
            time.sleep(DRAG_STEP_DELAY)
    finally:
        win32api.mouse_event(win32con.MOUSEEVENTF_LEFTUP, 0, 0)
        for vk in keys:
            win32api.keybd_event(vk, 0, win32con.KEYEVENTF_KEYUP, 0)
        time.sleep(CLICK_DELAY)
        win32api.SetCursorPos(cursor)
