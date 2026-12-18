"""Screenshot capture — window (PrintWindow/mss) and full screen."""

from __future__ import annotations

import ctypes
import sys
import tempfile
from datetime import datetime
from pathlib import Path

import mss
from PIL import Image

try:
    from ctypes import windll

    import win32gui
    import win32ui
except ImportError:
    print("Error: pywin32 required. Install with: pip install pywin32", file=sys.stderr)
    sys.exit(2)

TEMP_DIR = Path(tempfile.gettempdir()) / "h2t-snap"


def capture_window(hwnd: int, foreground: bool = False) -> Image.Image:
    """Capture a window screenshot.

    Args:
        hwnd: Window handle.
        foreground: If False (default), use PrintWindow API (background capture).
                    If True, use mss screen region (faster, needs visible window).
    """
    if win32gui.IsIconic(hwnd):
        print(
            "Error: window is minimized, nothing to capture. Run: h2t-snap restore",
            file=sys.stderr,
        )
        sys.exit(2)
    if foreground:
        return _grab_screen_region(hwnd)
    return _grab_printwindow(hwnd)


def _grab_printwindow(hwnd: int) -> Image.Image:
    """Capture via PrintWindow API — works for background windows."""
    rect = win32gui.GetClientRect(hwnd)
    w = rect[2] - rect[0]
    h = rect[3] - rect[1]

    if w <= 0 or h <= 0:
        rect = win32gui.GetWindowRect(hwnd)
        w = rect[2] - rect[0]
        h = rect[3] - rect[1]
        if w <= 0 or h <= 0:
            print("Error: window has zero size", file=sys.stderr)
            sys.exit(2)

    hwnd_dc = win32gui.GetWindowDC(hwnd)
    mfc_dc = win32ui.CreateDCFromHandle(hwnd_dc)
    save_dc = mfc_dc.CreateCompatibleDC()
    bitmap = win32ui.CreateBitmap()
    bitmap.CreateCompatibleBitmap(mfc_dc, w, h)
    save_dc.SelectObject(bitmap)

    try:
        # PW_RENDERFULLCONTENT = 2
        windll.user32.PrintWindow(hwnd, save_dc.GetSafeHdc(), 2)

        bmp_info = bitmap.GetInfo()
        bmp_bits = bitmap.GetBitmapBits(True)

        img = Image.frombuffer(
            "RGB",
            (bmp_info["bmWidth"], bmp_info["bmHeight"]),
            bmp_bits,
            "raw",
            "BGRX",
            0,
            1,
        )
    finally:
        save_dc.DeleteDC()
        mfc_dc.DeleteDC()
        win32gui.ReleaseDC(hwnd, hwnd_dc)
        win32gui.DeleteObject(bitmap.GetHandle())

    return img


def _get_true_rect(hwnd: int) -> tuple[int, int, int, int]:
    """Get window rect excluding DWM shadow (Windows 10/11)."""
    import ctypes.wintypes as wt

    rect = wt.RECT()
    hr = ctypes.windll.dwmapi.DwmGetWindowAttribute(
        hwnd, 9, ctypes.byref(rect), ctypes.sizeof(rect)
    )
    if hr == 0:
        return (rect.left, rect.top, rect.right, rect.bottom)
    r = win32gui.GetWindowRect(hwnd)
    return (r[0], r[1], r[2], r[3])


def _grab_screen_region(hwnd: int) -> Image.Image:
    """Capture screen region where window is (fast, needs visible window)."""
    left, top, right, bottom = _get_true_rect(hwnd)
    monitor = {
        "left": left,
        "top": top,
        "width": right - left,
        "height": bottom - top,
    }
    with mss.mss() as sct:
        shot = sct.grab(monitor)
        return Image.frombytes("RGB", shot.size, shot.bgra, "raw", "BGRX")


def capture_screen(monitor: int = 1) -> Image.Image:
    """Capture full screen (primary monitor by default)."""
    with mss.mss() as sct:
        if monitor < 1 or monitor >= len(sct.monitors):
            print(f"Error: monitor {monitor} not found (have {len(sct.monitors) - 1})",
                  file=sys.stderr)
            sys.exit(2)
        shot = sct.grab(sct.monitors[monitor])
        return Image.frombytes("RGB", shot.size, shot.bgra, "raw", "BGRX")


def save_image(img: Image.Image, output: str | None = None) -> str:
    """Save image to disk. Returns absolute path.

    If output is None, saves to %TEMP%/h2t-snap/ with timestamp filename.
    """
    if output:
        path = Path(output)
        path.parent.mkdir(parents=True, exist_ok=True)
    else:
        TEMP_DIR.mkdir(parents=True, exist_ok=True)
        ts = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
        path = TEMP_DIR / f"snap_{ts}.png"

    img.save(str(path))
    return str(path.resolve())
