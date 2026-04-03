"""Window interaction — click, type, hover via Win32 PostMessage."""

from __future__ import annotations

import sys
import time

import win32api
import win32con
import win32gui

CLICK_DELAY = 0.05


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
