"""Window discovery — find and list visible windows."""

from __future__ import annotations

import sys

import win32gui


def _enum_visible_windows() -> list[tuple[int, str]]:
    """Return (hwnd, title) for all visible windows with non-empty titles."""
    results = []

    def callback(hwnd: int, _: object) -> bool:
        if win32gui.IsWindowVisible(hwnd):
            title = win32gui.GetWindowText(hwnd)
            if title.strip():
                results.append((hwnd, title))
        return True

    win32gui.EnumWindows(callback, None)
    return results


def _printable(title: str) -> str:
    """Escape control characters: titles come from other programs, the terminal obeys them."""
    return "".join(c if c.isprintable() else ascii(c)[1:-1] for c in title)


def _get_rect(hwnd: int) -> list[int]:
    """Return [left, top, width, height] for a window."""
    r = win32gui.GetWindowRect(hwnd)
    return [r[0], r[1], r[2] - r[0], r[3] - r[1]]


def find_window(title: str) -> tuple[int, str, list[int]]:
    """Find a single window by title substring (case-insensitive).

    Returns (hwnd, full_title, [left, top, width, height]).
    Exits with code 1 if not found, code 4 if ambiguous.
    """
    needle = title.lower()
    matches = [(h, t) for h, t in _enum_visible_windows() if needle in t.lower()]

    if not matches:
        print(f"Error: no window matching '{title}'", file=sys.stderr)
        sys.exit(1)

    if len(matches) > 1:
        print(f"Error: multiple windows matched '{title}':", file=sys.stderr)
        for i, (h, t) in enumerate(matches):
            print(f"  [{i}] hwnd={h}  {_printable(t)}", file=sys.stderr)
        print("Use --hwnd or a more specific --title", file=sys.stderr)
        sys.exit(4)

    hwnd, full_title = matches[0]
    return hwnd, full_title, _get_rect(hwnd)


def find_window_by_hwnd(hwnd: int) -> tuple[int, str, list[int]]:
    """Find a window by exact handle.

    Returns (hwnd, title, [left, top, width, height]).
    Exits with code 1 if handle is invalid.
    """
    if not win32gui.IsWindow(hwnd):
        print(f"Error: invalid window handle {hwnd}", file=sys.stderr)
        sys.exit(1)

    title = win32gui.GetWindowText(hwnd)
    return hwnd, title, _get_rect(hwnd)


def list_windows(filter_str: str | None = None) -> list[dict]:
    """List visible windows as dicts. Optionally filter by title substring."""
    windows = _enum_visible_windows()
    if filter_str:
        needle = filter_str.lower()
        windows = [(h, t) for h, t in windows if needle in t.lower()]

    result = []
    for hwnd, title in windows:
        try:
            rect = _get_rect(hwnd)
        except win32gui.error:
            continue  # closed since it was found
        result.append({"index": len(result), "hwnd": hwnd, "title": title, "rect": rect})
    return result
