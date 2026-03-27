"""CLI entry point for h2t-snap."""

from __future__ import annotations

import argparse
import json
import sys
from datetime import datetime

from snap import __version__


def _resolve_window(args) -> tuple[int, str]:
    """Resolve --title or --hwnd to (hwnd, title). Exits on error."""
    from snap.windows import find_window, find_window_by_hwnd

    if hasattr(args, "hwnd") and args.hwnd:
        hwnd, title, _ = find_window_by_hwnd(args.hwnd)
        return hwnd, title
    if hasattr(args, "title") and args.title:
        hwnd, title, _ = find_window(args.title)
        return hwnd, title
    print("Error: --title or --hwnd required", file=sys.stderr)
    sys.exit(1)


def _print_json(data) -> None:
    """Print JSON to stdout, safe on Windows cp1252 consoles."""
    encoded = json.dumps(data, ensure_ascii=False)
    sys.stdout.buffer.write(encoded.encode("utf-8") + b"\n")
    sys.stdout.buffer.flush()


def cmd_list(args) -> None:
    from snap.windows import list_windows

    result = list_windows(filter_str=args.filter)
    _print_json(result)


def cmd_capture(args) -> None:
    from snap.capture import TEMP_DIR, capture_screen, capture_window, save_image
    from snap.cleanup import cleanup_old

    cleanup_old(TEMP_DIR, ttl_minutes=args.ttl)

    if args.screen:
        img = capture_screen(monitor=args.monitor)
        window_title = f"screen:{args.monitor}"
    else:
        hwnd, window_title = _resolve_window(args)
        img = capture_window(hwnd, foreground=args.foreground)

    path = save_image(img, output=args.output)

    if args.json:
        data = {
            "path": path,
            "width": img.width,
            "height": img.height,
            "window": window_title,
            "timestamp": datetime.now().isoformat(timespec="seconds"),
        }
        _print_json(data)
    else:
        print(path)


def cmd_click(args) -> None:
    from snap.interact import click

    hwnd, _ = _resolve_window(args)
    click(hwnd, args.x, args.y, ctrl=args.ctrl, shift=args.shift)


def cmd_dclick(args) -> None:
    from snap.interact import double_click

    hwnd, _ = _resolve_window(args)
    double_click(hwnd, args.x, args.y, ctrl=args.ctrl, shift=args.shift)


def cmd_rclick(args) -> None:
    from snap.interact import right_click

    hwnd, _ = _resolve_window(args)
    right_click(hwnd, args.x, args.y, ctrl=args.ctrl, shift=args.shift)


def cmd_mclick(args) -> None:
    from snap.interact import middle_click

    hwnd, _ = _resolve_window(args)
    middle_click(hwnd, args.x, args.y, ctrl=args.ctrl, shift=args.shift)


def cmd_type(args) -> None:
    from snap.interact import type_text

    hwnd, _ = _resolve_window(args)
    type_text(hwnd, args.x, args.y, args.text)


def cmd_hover(args) -> None:
    from snap.interact import hover

    hwnd, _ = _resolve_window(args)
    hover(hwnd, args.x, args.y)


def _add_window_args(parser: argparse.ArgumentParser) -> None:
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--title", "-t", help="Window title substring")
    group.add_argument("--hwnd", type=int, help="Exact window handle")


def _add_coord_args(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--x", type=int, required=True, help="X coordinate")
    parser.add_argument("--y", type=int, required=True, help="Y coordinate")


def _add_modifier_args(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--ctrl", action="store_true", help="Hold Ctrl")
    parser.add_argument("--shift", action="store_true", help="Hold Shift")


def main() -> None:
    parser = argparse.ArgumentParser(
        prog="h2t-snap",
        description="Standalone screenshot & interact utility for AI agents",
    )
    parser.add_argument("--version", action="version", version=f"h2t-snap {__version__}")
    sub = parser.add_subparsers(dest="command")

    # --- list ---
    p_list = sub.add_parser("list", help="List visible windows (JSON)")
    p_list.add_argument("--filter", "-f", help="Filter by title substring")

    # --- capture ---
    p_cap = sub.add_parser("capture", help="Capture screenshot")
    _add_window_args(p_cap)
    p_cap.add_argument("--screen", action="store_true", help="Capture full screen")
    p_cap.add_argument("--monitor", type=int, default=1, help="Monitor index (default: 1)")
    p_cap.add_argument(
        "--foreground",
        action="store_true",
        help="Use mss screen region instead of PrintWindow",
    )
    p_cap.add_argument("-o", "--output", help="Output file path")
    p_cap.add_argument("--json", action="store_true", help="JSON output")
    p_cap.add_argument(
        "--ttl",
        type=int,
        default=30,
        help="Delete screenshots older than N minutes (0=off, default=30)",
    )

    # --- click ---
    p_click = sub.add_parser("click", help="Left click")
    _add_window_args(p_click)
    _add_coord_args(p_click)
    _add_modifier_args(p_click)

    # --- dclick ---
    p_dclick = sub.add_parser("dclick", help="Double click")
    _add_window_args(p_dclick)
    _add_coord_args(p_dclick)
    _add_modifier_args(p_dclick)

    # --- rclick ---
    p_rclick = sub.add_parser("rclick", help="Right click")
    _add_window_args(p_rclick)
    _add_coord_args(p_rclick)
    _add_modifier_args(p_rclick)

    # --- mclick ---
    p_mclick = sub.add_parser("mclick", help="Middle click")
    _add_window_args(p_mclick)
    _add_coord_args(p_mclick)
    _add_modifier_args(p_mclick)

    # --- type ---
    p_type = sub.add_parser("type", help="Type text (foreground)")
    _add_window_args(p_type)
    _add_coord_args(p_type)
    p_type.add_argument("--text", required=True, help="Text to type")

    # --- hover ---
    p_hover = sub.add_parser("hover", help="Hover mouse")
    _add_window_args(p_hover)
    _add_coord_args(p_hover)

    args = parser.parse_args()

    if not args.command:
        parser.print_help()
        sys.exit(2)

    commands = {
        "list": cmd_list,
        "capture": cmd_capture,
        "click": cmd_click,
        "dclick": cmd_dclick,
        "rclick": cmd_rclick,
        "mclick": cmd_mclick,
        "type": cmd_type,
        "hover": cmd_hover,
    }
    commands[args.command](args)


if __name__ == "__main__":
    main()
