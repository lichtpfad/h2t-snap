"""Image pixels must be the coordinates that click uses. Checked on a real window."""

from __future__ import annotations

import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from ctypes import windll
from types import SimpleNamespace

import pytest
import win32api
import win32con
import win32gui

from snap.capture import capture_window

RED, GREEN, BLUE = (255, 0, 0), (0, 255, 0), (0, 0, 255)
SIZE = 20
BUTTON = (200, 150, 206, 156)
CLASS_NAME = "SnapOffsetTest"


def _pump(seconds: float) -> None:
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        win32gui.PumpWaitingMessages()
        time.sleep(0.01)


def capture(hwnd: int, foreground: bool = False):
    """Capture a window of this thread. It has to answer meanwhile, like a window of another app."""
    with ThreadPoolExecutor(1) as pool:
        image = pool.submit(capture_window, hwnd, foreground=foreground)
        while not image.done():
            _pump(0.01)
        return image.result()


@pytest.fixture
def window():
    """Blue window with a title bar: red corner top-left, green bottom-right, red 6x6 button."""
    clicks = []

    def proc(hwnd, msg, wparam, lparam):
        if msg == win32con.WM_PAINT:
            _, _, w, h = win32gui.GetClientRect(hwnd)
            dc, paint = win32gui.BeginPaint(hwnd)
            for rect, color in (((0, 0, w, h), BLUE), ((0, 0, SIZE, SIZE), RED),
                                ((w - SIZE, h - SIZE, w, h), GREEN), (BUTTON, RED)):
                brush = win32gui.CreateSolidBrush(win32api.RGB(*color))
                win32gui.FillRect(dc, rect, brush)
                win32gui.DeleteObject(brush)
            win32gui.EndPaint(hwnd, paint)
            return 0
        if msg == win32con.WM_LBUTTONDOWN:
            clicks.append((win32api.LOWORD(lparam), win32api.HIWORD(lparam)))
            return 0
        return win32gui.DefWindowProc(hwnd, msg, wparam, lparam)

    wc = win32gui.WNDCLASS()
    wc.lpszClassName = CLASS_NAME
    wc.lpfnWndProc = proc
    win32gui.RegisterClass(wc)
    hwnd = win32gui.CreateWindowEx(
        win32con.WS_EX_TOPMOST, CLASS_NAME, "h2t-snap-offset-test",
        win32con.WS_OVERLAPPEDWINDOW, 200, 200, 500, 400, 0, 0, 0, None)

    def show(state):
        win32gui.ShowWindow(hwnd, state)
        _pump(0.4)
        return hwnd, clicks

    yield show
    win32gui.DestroyWindow(hwnd)
    win32gui.UnregisterClass(CLASS_NAME, 0)


@pytest.mark.parametrize("foreground", [False, True])
@pytest.mark.parametrize("state", [win32con.SW_SHOWNORMAL, win32con.SW_SHOWMAXIMIZED])
def test_image_is_exactly_the_client_area(window, state, foreground):
    hwnd, _ = window(state)
    _, _, w, h = win32gui.GetClientRect(hwnd)
    img = capture(hwnd, foreground)
    assert img.size == (w, h)
    # Edges next to the corners: Windows 11 rounds the corners themselves on the screen.
    near = SIZE - 1
    assert img.getpixel((0, near)) == img.getpixel((near, 0)) == RED
    assert img.getpixel((SIZE + 1, SIZE + 1)) == BLUE
    assert img.getpixel((w - 1, h - near)) == img.getpixel((w - near, h - 1)) == GREEN


@pytest.mark.parametrize("foreground", [False, True])
def test_click_at_a_position_read_from_the_image_hits_the_button(window, foreground, monkeypatch):
    monkeypatch.delitem(sys.modules, "snap.interact", raising=False)  # other tests mock it
    from snap.interact import click

    hwnd, clicks = window(win32con.SW_SHOWNORMAL)
    img = capture(hwnd, foreground)
    x, y = next((x, y) for y in range(SIZE + 1, img.height) for x in range(img.width)
                if img.getpixel((x, y)) == RED)
    click(hwnd, x, y)
    _pump(0.1)
    assert clicks == [BUTTON[:2]]


@pytest.mark.parametrize("foreground", [False, True])
def test_window_with_empty_client_area_is_refused(window, foreground):
    hwnd, _ = window(win32con.SW_SHOWMINNOACTIVE)
    assert win32gui.GetClientRect(hwnd) == (0, 0, 0, 0)
    with pytest.raises(SystemExit) as exc:
        capture_window(hwnd, foreground=foreground)
    assert exc.value.code == 2


# The drawing thread is left behind and fails when the window is destroyed.
@pytest.mark.filterwarnings("ignore::pytest.PytestUnhandledThreadExceptionWarning")
def test_window_that_does_not_answer_is_an_error(monkeypatch, capsys):
    """The window belongs to a thread that never reads its messages."""
    monkeypatch.setattr("snap.capture.DRAW_TIMEOUT", 0.3)
    created, done, handles = threading.Event(), threading.Event(), []

    def own_window():
        handles.append(win32gui.CreateWindowEx(
            win32con.WS_EX_NOACTIVATE, "STATIC", "h2t-snap-hung-test",
            win32con.WS_POPUP | win32con.WS_VISIBLE, 0, 0, 50, 50, 0, 0, 0, None))
        created.set()
        done.wait(10)
        win32gui.DestroyWindow(handles[0])

    thread = threading.Thread(target=own_window)
    thread.start()
    try:
        assert created.wait(5)
        start = time.monotonic()
        with pytest.raises(SystemExit) as exc:
            capture_window(handles[0])
        assert exc.value.code == 2 and time.monotonic() - start < 3
        assert "does not answer" in capsys.readouterr().err
    finally:
        done.set()
        thread.join()


def test_window_that_is_not_drawn_is_an_error(window, monkeypatch, capsys):
    hwnd, _ = window(win32con.SW_SHOWNORMAL)

    class User32:
        PrintWindow = staticmethod(lambda *_: 0)

        def __getattr__(self, name):
            return getattr(windll.user32, name)

    monkeypatch.setattr("snap.capture.windll", SimpleNamespace(user32=User32()))
    with pytest.raises(SystemExit) as exc:
        capture(hwnd)
    assert exc.value.code == 2
    assert "could not be drawn" in capsys.readouterr().err
