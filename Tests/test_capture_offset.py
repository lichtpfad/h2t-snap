"""Image pixels must be the coordinates that click uses. Checked on a real window."""

from __future__ import annotations

import ctypes
import time
import tkinter as tk

import pytest

from snap.capture import capture_window

RED, GREEN, BLUE = (255, 0, 0), (0, 255, 0), (0, 0, 255)
SIZE = 20


def _hex(color):
    return "#%02x%02x%02x" % color


@pytest.fixture(scope="module")
def window():
    """A window with a title bar: red square top-left, green square bottom-right.

    One for the module: Tk on Windows sometimes fails to start a second time in a process.
    """
    root = tk.Tk()
    root.title("h2t-snap-offset-test")
    root.geometry("400x300+200+200")
    root.attributes("-topmost", True)
    canvas = tk.Canvas(root, bg=_hex(BLUE), highlightthickness=0)
    canvas.pack(fill="both", expand=True)

    def show(state):
        root.state(state)
        for _ in range(6):
            root.update()
            time.sleep(0.05)
        w, h = canvas.winfo_width(), canvas.winfo_height()
        canvas.delete("all")
        canvas.create_rectangle(0, 0, SIZE, SIZE, fill=_hex(RED), width=0)
        canvas.create_rectangle(w - SIZE, h - SIZE, w, h, fill=_hex(GREEN), width=0)
        for _ in range(6):
            root.update()
            time.sleep(0.05)
        return ctypes.windll.user32.GetAncestor(root.winfo_id(), 2), (w, h)

    yield show
    root.destroy()


@pytest.mark.parametrize("foreground", [False, True])
@pytest.mark.parametrize("state", ["normal", "zoomed"])
def test_image_is_exactly_the_client_area(window, state, foreground):
    hwnd, (w, h) = window(state)
    img = capture_window(hwnd, foreground=foreground)
    assert img.size == (w, h)
    # Edges next to the corners: Windows 11 rounds the corners themselves on the screen.
    near = SIZE - 1
    assert img.getpixel((0, near)) == img.getpixel((near, 0)) == RED
    assert img.getpixel((SIZE + 1, SIZE + 1)) == BLUE
    assert img.getpixel((w - 1, h - near)) == img.getpixel((w - near, h - 1)) == GREEN


@pytest.mark.parametrize("foreground", [False, True])
def test_window_without_client_area_is_refused(window, foreground):
    hwnd, _ = window("iconic")
    with pytest.raises(SystemExit) as exc:
        capture_window(hwnd, foreground=foreground)
    assert exc.value.code == 2
