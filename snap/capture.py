"""Screenshot capture — window (PrintWindow/mss) and full screen."""

from __future__ import annotations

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
    """Capture the client area of a window (no frame, no title bar).

    Image pixels are the coordinates that click and the other input commands use.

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


def _client_size(hwnd: int) -> tuple[int, int]:
    """Return (width, height) of the client area. Exits with code 2 if it is empty."""
    _, _, w, h = win32gui.GetClientRect(hwnd)
    if w <= 0 or h <= 0:
        print("Error: window has zero size (is it minimized?)", file=sys.stderr)
        sys.exit(2)
    return w, h


def _grab_printwindow(hwnd: int) -> Image.Image:
    """Capture via PrintWindow API — works for background windows."""
    w, h = _client_size(hwnd)

    hwnd_dc = win32gui.GetWindowDC(hwnd)
    mfc_dc = win32ui.CreateDCFromHandle(hwnd_dc)
    save_dc = mfc_dc.CreateCompatibleDC()
    bitmap = win32ui.CreateBitmap()
    bitmap.CreateCompatibleBitmap(mfc_dc, w, h)
    save_dc.SelectObject(bitmap)

    try:
        # PW_CLIENTONLY = 1, PW_RENDERFULLCONTENT = 2
        windll.user32.PrintWindow(hwnd, save_dc.GetSafeHdc(), 1 | 2)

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


def _grab_screen_region(hwnd: int) -> Image.Image:
    """Capture screen region where window is (fast, needs visible window)."""
    w, h = _client_size(hwnd)
    left, top = win32gui.ClientToScreen(hwnd, (0, 0))
    monitor = {"left": left, "top": top, "width": w, "height": h}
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
