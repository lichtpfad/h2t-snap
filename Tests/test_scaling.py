"""Display scaling: all commands must use real pixels."""

from __future__ import annotations

import subprocess
import sys
from unittest.mock import patch

from PIL import Image

PROBE = """
import sys
from ctypes import c_void_p, windll
import win32gui

def enum(*_):
    user32 = windll.user32
    user32.GetThreadDpiAwarenessContext.restype = c_void_p
    user32.GetAwarenessFromDpiAwarenessContext.argtypes = [c_void_p]
    context = user32.GetThreadDpiAwarenessContext()
    print("awareness", user32.GetAwarenessFromDpiAwarenessContext(context))

win32gui.EnumWindows = enum
sys.argv = ["h2t-snap", "list"]
from snap.__main__ import main
main()
"""


def test_scaling_support_is_on_before_the_first_window_call():
    out = subprocess.run([sys.executable, "-c", PROBE], capture_output=True, text=True)
    assert "awareness 2" in out.stdout, out.stdout + out.stderr  # 2 = per monitor


def test_image_of_a_stretched_window_gets_the_size_on_the_screen():
    """An app without scaling support draws 100x50, Windows shows it as 150x75."""
    with patch("snap.capture._client_size", return_value=(150, 75)), \
            patch("snap.capture._own_client_size", return_value=(100, 50)), \
            patch("snap.capture.windll"), patch("snap.capture.win32gui") as win32gui, \
            patch("snap.capture.win32ui") as win32ui:
        win32gui.IsIconic.return_value = False
        bitmap = win32ui.CreateBitmap.return_value
        bitmap.GetInfo.return_value = {"bmWidth": 100, "bmHeight": 50}
        bitmap.GetBitmapBits.return_value = b"\x00\x00\xff\x00" * (100 * 50)
        from snap.capture import capture_window

        img = capture_window(1)
    assert img.size == (150, 75)
    assert img.getpixel((149, 74)) == Image.new("RGB", (1, 1), "red").getpixel((0, 0))
