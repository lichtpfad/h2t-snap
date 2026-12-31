"""Screenshot capture — window (PrintWindow/mss) and full screen."""

from __future__ import annotations

import sys
import tempfile
import threading
from datetime import datetime
from pathlib import Path

import mss
from PIL import Image

try:
    from ctypes import c_void_p, windll

    import win32gui
    import win32ui
except ImportError:
    print("Error: pywin32 required. Install with: pip install pywin32", file=sys.stderr)
    sys.exit(2)

TEMP_DIR = Path(tempfile.gettempdir()) / "h2t-snap"
DRAW_TIMEOUT = 10.0  # seconds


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


def _own_client_size(hwnd: int) -> tuple[int, int]:
    """Return the client size as the window itself sees it.

    Windows stretches an app that does not support display scaling. PrintWindow gives
    its image before the stretching.
    """
    user32 = windll.user32
    user32.GetWindowDpiAwarenessContext.argtypes = [c_void_p]
    user32.GetWindowDpiAwarenessContext.restype = c_void_p
    user32.SetThreadDpiAwarenessContext.argtypes = [c_void_p]
    user32.SetThreadDpiAwarenessContext.restype = c_void_p
    ours = user32.SetThreadDpiAwarenessContext(user32.GetWindowDpiAwarenessContext(hwnd))
    try:
        return _client_size(hwnd)
    finally:
        user32.SetThreadDpiAwarenessContext(ours)


def _grab_printwindow(hwnd: int) -> Image.Image:
    """Capture via PrintWindow API — works for background windows."""
    size = _client_size(hwnd)
    w, h = _own_client_size(hwnd)

    # In a thread: PrintWindow waits without end for an app that hangs. Asking the window first
    # does not help, a suspended Windows app never answers but can be drawn.
    images = []
    thread = threading.Thread(target=lambda: images.append(_draw(hwnd, w, h)), daemon=True)
    thread.start()
    thread.join(DRAW_TIMEOUT)
    if thread.is_alive():
        print("Error: the window does not answer, nothing was captured", file=sys.stderr)
        sys.exit(2)
    if not images or images[0] is None:
        print("Error: the window could not be drawn, nothing was captured", file=sys.stderr)
        sys.exit(2)
    img = images[0]
    return img if img.size == size else img.resize(size)


def _draw(hwnd: int, w: int, h: int) -> Image.Image | None:
    """Let the window draw its content into an image. None if it did not."""
    hwnd_dc = win32gui.GetWindowDC(hwnd)
    mfc_dc = win32ui.CreateDCFromHandle(hwnd_dc)
    save_dc = mfc_dc.CreateCompatibleDC()
    bitmap = win32ui.CreateBitmap()
    bitmap.CreateCompatibleBitmap(mfc_dc, w, h)
    save_dc.SelectObject(bitmap)

    try:
        # PW_CLIENTONLY = 1, PW_RENDERFULLCONTENT = 2
        if not windll.user32.PrintWindow(hwnd, save_dc.GetSafeHdc(), 1 | 2):
            return None

        bmp_info = bitmap.GetInfo()
        bmp_bits = bitmap.GetBitmapBits(True)

        return Image.frombuffer(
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
