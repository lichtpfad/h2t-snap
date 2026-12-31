"""Window interaction — click, type, hover via Win32 PostMessage; drag and real_click via real input."""

from __future__ import annotations

import signal
import sys
import time
from contextlib import contextmanager

import win32api
import win32con
import win32gui
import win32process

CLICK_DELAY = 0.05
DRAG_STEP_DELAY = 0.02
CURSOR_TOLERANCE = 2  # px, display scaling may round the position
VK_MASK = 0xE8  # assigned to nothing
TYPE_TIMEOUT_MS = 10_000  # for one character

_ctrl_c = []  # filled by Ctrl+C inside _ctrl_c_waits


@contextmanager
def _ctrl_c_waits():
    """Let Ctrl+C end the command only in _check_in_front or at the end.

    Anywhere else it could cut off a release and leave a button or a key down.
    """
    _ctrl_c.clear()
    before = signal.signal(signal.SIGINT, lambda *_: _ctrl_c.append(True))
    try:
        yield
    finally:
        signal.signal(signal.SIGINT, before)
    if _ctrl_c:
        raise KeyboardInterrupt


def _make_lparam(x: int, y: int) -> int:
    """Pack (x, y) into lParam for mouse messages."""
    return ((y & 0xFFFF) << 16) | (x & 0xFFFF)


def _check_hwnd(hwnd: int) -> None:
    """Exit with code 3 if hwnd is invalid."""
    if not win32gui.IsWindow(hwnd):
        print(f"Error: invalid window handle {hwnd}", file=sys.stderr)
        sys.exit(3)


def _check_point(hwnd: int, x: int, y: int) -> None:
    """Exit with code 3 if hwnd is invalid or (x, y) is outside the content of the window."""
    _check_hwnd(hwnd)
    _, _, w, h = win32gui.GetClientRect(hwnd)
    if not (0 <= x < w and 0 <= y < h):
        print(f"Error: ({x},{y}) is outside the window ({w}x{h})", file=sys.stderr)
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
    with _ctrl_c_waits():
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
    _check_point(hwnd, x, y)
    wparam = win32con.MK_LBUTTON | _modifier_flags(ctrl, shift)
    _post_click(hwnd, x, y, win32con.WM_LBUTTONDOWN, win32con.WM_LBUTTONUP, wparam)


def double_click(
    hwnd: int, x: int, y: int,
    ctrl: bool = False, shift: bool = False,
) -> None:
    """True double click via WM_LBUTTONDBLCLK. Background-safe."""
    _check_point(hwnd, x, y)
    wparam = win32con.MK_LBUTTON | _modifier_flags(ctrl, shift)
    _post_click(hwnd, x, y, win32con.WM_LBUTTONDOWN, win32con.WM_LBUTTONUP, wparam)
    time.sleep(CLICK_DELAY)
    _post_click(hwnd, x, y, win32con.WM_LBUTTONDBLCLK, win32con.WM_LBUTTONUP, wparam)


def right_click(
    hwnd: int, x: int, y: int,
    ctrl: bool = False, shift: bool = False,
) -> None:
    """Right click at (x, y). Background-safe."""
    _check_point(hwnd, x, y)
    wparam = win32con.MK_RBUTTON | _modifier_flags(ctrl, shift)
    _post_click(hwnd, x, y, win32con.WM_RBUTTONDOWN, win32con.WM_RBUTTONUP, wparam)


def middle_click(
    hwnd: int, x: int, y: int,
    ctrl: bool = False, shift: bool = False,
) -> None:
    """Middle click at (x, y). Background-safe."""
    _check_point(hwnd, x, y)
    wparam = win32con.MK_MBUTTON | _modifier_flags(ctrl, shift)
    _post_click(hwnd, x, y, win32con.WM_MBUTTONDOWN, win32con.WM_MBUTTONUP, wparam)


def type_text(hwnd: int, x: int, y: int, text: str) -> None:
    """Type text at (x, y). Foreground-only — brings window to front."""
    _check_point(hwnd, x, y)
    win32gui.SetForegroundWindow(hwnd)
    time.sleep(0.1)
    click(hwnd, x, y)
    time.sleep(CLICK_DELAY * 2)
    # WM_CHAR carries 16 bits: an emoji goes as two codes.
    codes = memoryview(text.encode("utf-16-le", "surrogatepass")).cast("H")
    for typed, code in enumerate(codes):
        try:
            win32gui.SendMessageTimeout(
                hwnd, win32con.WM_CHAR, code, 0, win32con.SMTO_NORMAL, TYPE_TIMEOUT_MS)
        except win32gui.error:
            _stop(f"the window does not answer after {typed} of {len(codes)} codes")
        time.sleep(0.01)


def hover(hwnd: int, x: int, y: int) -> None:
    """Hover at (x, y). Background-safe."""
    _check_point(hwnd, x, y)
    lparam = _make_lparam(x, y)
    win32gui.PostMessage(hwnd, win32con.WM_MOUSEMOVE, 0, lparam)


def _is_window(found: int, hwnd: int) -> bool:
    """True if found is hwnd or shares its top-level window."""
    root = win32con.GA_ROOT
    return bool(found) and win32gui.GetAncestor(found, root) == win32gui.GetAncestor(hwnd, root)


def _check_in_front(hwnd: int) -> None:
    """Exit with code 3 if another window has come to the front. Obeys a waiting Ctrl+C."""
    if _ctrl_c:
        raise KeyboardInterrupt
    if not _is_window(win32gui.GetForegroundWindow(), hwnd):
        print("Error: another window is in front, stopped", file=sys.stderr)
        sys.exit(3)


def _is_app(found: int, hwnd: int) -> bool:
    """True if found is hwnd or another window of the same app, like its menu or drag image."""
    pid = win32process.GetWindowThreadProcessId
    return _is_window(found, hwnd) or (bool(found) and pid(found)[1] == pid(hwnd)[1])


def _stop(reason: str) -> None:
    print(f"Error: {reason}, stopped", file=sys.stderr)
    sys.exit(3)


@contextmanager
def _button_held(hwnd: int, x: int, y: int, down: int, up: int):
    """Hold a mouse button down at (x, y). Yields a function that notes the cursor as a safe place.

    The button is released where the cursor is, or in the last safe place if another app
    is under the cursor: a release there could drop something into it.
    """
    _check_in_front(hwnd)
    start = win32gui.ClientToScreen(hwnd, (x, y))
    pos = win32gui.GetCursorPos()
    if max(abs(pos[0] - start[0]), abs(pos[1] - start[1])) > CURSOR_TOLERANCE:
        _stop("the mouse was moved")
    if not _is_window(win32gui.WindowFromPoint(pos), hwnd):
        _stop("another window is under the cursor")
    places = [pos]

    def is_safe(place: tuple[int, int]) -> bool:
        return _is_app(win32gui.WindowFromPoint(place), hwnd)

    def over_app() -> bool:
        pos = win32gui.GetCursorPos()
        if not is_safe(pos):
            return False
        places.append(pos)
        return True

    try:
        win32api.mouse_event(down, 0, 0)
        yield over_app
        if not over_app():
            _stop("another app is under the cursor")
    finally:
        try:
            if not over_app():
                safe = next((p for p in reversed(places) if is_safe(p)), None)
                if not safe:
                    print("Warning: no safe place left, the button is released over another app",
                          file=sys.stderr)
                win32api.SetCursorPos(safe or places[0])
                time.sleep(DRAG_STEP_DELAY)
        finally:
            win32api.mouse_event(up, 0, 0)


def _bring_to_front(hwnd: int, *points: tuple[int, int]) -> None:
    """Bring the window to the front. Exit with code 3 if a point is not in it or is covered."""
    for x, y in points:
        _check_point(hwnd, x, y)
    try:
        win32gui.SetForegroundWindow(hwnd)
    except win32gui.error as e:
        print(f"Error: cannot bring the window to the front: {e}", file=sys.stderr)
        sys.exit(3)
    time.sleep(0.2)
    for x, y in points:
        if not _is_window(win32gui.WindowFromPoint(win32gui.ClientToScreen(hwnd, (x, y))), hwnd):
            print(f"Error: ({x},{y}) is covered by another window", file=sys.stderr)
            sys.exit(3)


@contextmanager
def _cursor_at(hwnd: int, x: int, y: int):
    """Move the real cursor to (x, y), put it back afterwards."""
    cursor = win32gui.GetCursorPos()
    try:
        win32api.SetCursorPos(win32gui.ClientToScreen(hwnd, (x, y)))
        time.sleep(CLICK_DELAY)
        _check_in_front(hwnd)
        yield
    finally:
        time.sleep(CLICK_DELAY)
        win32api.SetCursorPos(cursor)


@contextmanager
def _keys_held(ctrl: bool, shift: bool, alt: bool, cmd: bool):
    """Hold the modifier keys down, release them afterwards. Keys the user holds are left alone."""
    keys = [vk for vk, held in (
        (win32con.VK_CONTROL, ctrl), (win32con.VK_SHIFT, shift),
        (win32con.VK_MENU, alt), (win32con.VK_LWIN, cmd),
    ) if held and not win32api.GetAsyncKeyState(vk) & 0x8000]
    try:
        for vk in keys:
            win32api.keybd_event(vk, 0, 0, 0)
        if alt or cmd:
            # Alt or Win pressed and released alone opens a menu: put another key between.
            win32api.keybd_event(VK_MASK, 0, 0, 0)
            win32api.keybd_event(VK_MASK, 0, win32con.KEYEVENTF_KEYUP, 0)
        yield
    finally:
        for vk in keys:
            win32api.keybd_event(vk, 0, win32con.KEYEVENTF_KEYUP, 0)


def real_click(
    hwnd: int, x: int, y: int, button: str = "left", count: int = 1,
    ctrl: bool = False, shift: bool = False, alt: bool = False, cmd: bool = False,
) -> None:
    """Click at (x, y) with the real mouse. Foreground-only — moves the real cursor."""
    down, up = {
        "left": (win32con.MOUSEEVENTF_LEFTDOWN, win32con.MOUSEEVENTF_LEFTUP),
        "right": (win32con.MOUSEEVENTF_RIGHTDOWN, win32con.MOUSEEVENTF_RIGHTUP),
        "middle": (win32con.MOUSEEVENTF_MIDDLEDOWN, win32con.MOUSEEVENTF_MIDDLEUP),
    }[button]
    _bring_to_front(hwnd, (x, y))
    with _ctrl_c_waits(), _cursor_at(hwnd, x, y), _keys_held(ctrl, shift, alt, cmd):
        for _ in range(count):
            with _button_held(hwnd, x, y, down, up):
                time.sleep(CLICK_DELAY)
                if not _is_app(win32gui.GetForegroundWindow(), hwnd):
                    _stop("another app came to the front during the click")
            time.sleep(CLICK_DELAY)


def drag(
    hwnd: int, x1: int, y1: int, x2: int, y2: int,
    steps: int = 20, hold_ms: int = 100,
    ctrl: bool = False, shift: bool = False, alt: bool = False, cmd: bool = False,
) -> None:
    """Left drag from (x1, y1) to (x2, y2). Foreground-only — moves the real cursor.

    Real input, because Bitwig ignores a drag sent with PostMessage. Real input goes to
    whatever is on the screen, so the window is checked before and during the drag.
    """
    _bring_to_front(hwnd, (x1, y1), (x2, y2))
    with _ctrl_c_waits(), _cursor_at(hwnd, x1, y1), _keys_held(ctrl, shift, alt, cmd):
        with _button_held(
            hwnd, x1, y1, win32con.MOUSEEVENTF_LEFTDOWN, win32con.MOUSEEVENTF_LEFTUP
        ) as over_app:
            for waited in range(0, hold_ms, 20):
                _check_in_front(hwnd)
                time.sleep(min(20, hold_ms - waited) / 1000)
            done_x = done_y = 0
            for i in range(1, steps + 1):
                _check_in_front(hwnd)
                over_app()
                next_x = round((x2 - x1) * i / steps)
                next_y = round((y2 - y1) * i / steps)
                # Step from the current position: some apps (Bitwig knobs) pull the cursor
                # back after every move, and absolute positions would then add up.
                x, y = win32gui.GetCursorPos()
                x, y = x + next_x - done_x, y + next_y - done_y
                left, top, right, bottom = win32gui.GetWindowRect(hwnd)
                if not (left <= x < right and top <= y < bottom):
                    _stop("the cursor left the window")
                win32api.SetCursorPos((x, y))
                done_x, done_y = next_x, next_y
                time.sleep(DRAG_STEP_DELAY)
            _check_in_front(hwnd)
        time.sleep(CLICK_DELAY)  # the app may read the keys only when it handles the release
