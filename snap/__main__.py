"""CLI entry point for h2t-snap."""

from __future__ import annotations

import argparse
import json
import sys
from ctypes import c_void_p, windll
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
    sys.exit(2)


def _print_utf8(text: str) -> None:
    """Print to stdout, safe on Windows cp1252 consoles."""
    # backslashreplace: a broken character in a window title becomes a JSON escape (\ud800).
    sys.stdout.buffer.write(text.encode("utf-8", "backslashreplace") + b"\n")
    sys.stdout.buffer.flush()


def _print_json(data) -> None:
    _print_utf8(json.dumps(data, ensure_ascii=False))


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
        _print_utf8(path)


def _parse_safe_zone(value: str) -> tuple[int, int, int, int]:
    """Parse 'x1,y1,x2,y2' into a rect tuple."""
    parts = [p.strip() for p in value.split(",")]
    if len(parts) != 4:
        print(f"Error: --safe-zone must be x1,y1,x2,y2 (got: {value})", file=sys.stderr)
        sys.exit(3)
    try:
        return tuple(int(p) for p in parts)
    except ValueError:
        print(f"Error: --safe-zone values must be integers (got: {value})", file=sys.stderr)
        sys.exit(3)


def _validate_safe_zone(args) -> None:
    """Exit with code 3 if coordinates are outside safe zone."""
    if not hasattr(args, "safe_zone") or not args.safe_zone:
        return
    x1, y1, x2, y2 = _parse_safe_zone(args.safe_zone)
    if args.x < x1 or args.x > x2 or args.y < y1 or args.y > y2:
        print(
            f"Error: ({args.x},{args.y}) outside safe zone ({x1},{y1})-({x2},{y2})",
            file=sys.stderr,
        )
        sys.exit(3)


def _handle_dry_run(args, action: str, hwnd: int, title: str) -> bool:
    """Print dry-run JSON and return True if --dry-run is active."""
    if not getattr(args, "dry_run", False):
        return False
    data = {
        "dry_run": True,
        "action": action,
        "window_relative": {"x": args.x, "y": args.y},
        "window": title,
        "hwnd": hwnd,
    }
    _print_json(data)
    return True


def _refuse_background_modifiers(args) -> None:
    """Exit with code 3 if a click needs a key that a background message cannot carry."""
    flags = [f"--{name}" for name in ("alt", "cmd") if getattr(args, name)]
    if flags and not args.foreground:
        print(
            f"Error: {' and '.join(flags)} cannot be sent in the background, nothing was clicked.\n"
            "With --foreground the window comes to the front and the real mouse is used. "
            "Ask the user before you add it.",
            file=sys.stderr,
        )
        sys.exit(3)


def _real_click(args, hwnd: int, button: str, count: int = 1) -> None:
    from snap.interact import real_click

    real_click(hwnd, args.x, args.y, button, count,
               ctrl=args.ctrl, shift=args.shift, alt=args.alt, cmd=args.cmd)


def cmd_click(args) -> None:
    from snap.interact import click

    _validate_safe_zone(args)
    _refuse_background_modifiers(args)
    hwnd, title = _resolve_window(args)
    if _handle_dry_run(args, "click", hwnd, title):
        return
    if args.foreground:
        _real_click(args, hwnd, "left")
        return
    click(hwnd, args.x, args.y, ctrl=args.ctrl, shift=args.shift)


def cmd_dclick(args) -> None:
    from snap.interact import double_click

    _validate_safe_zone(args)
    _refuse_background_modifiers(args)
    hwnd, title = _resolve_window(args)
    if _handle_dry_run(args, "dclick", hwnd, title):
        return
    if args.foreground:
        _real_click(args, hwnd, "left", count=2)
        return
    double_click(hwnd, args.x, args.y, ctrl=args.ctrl, shift=args.shift)


def cmd_rclick(args) -> None:
    from snap.interact import right_click

    _validate_safe_zone(args)
    _refuse_background_modifiers(args)
    hwnd, title = _resolve_window(args)
    if _handle_dry_run(args, "rclick", hwnd, title):
        return
    if args.foreground:
        _real_click(args, hwnd, "right")
        return
    right_click(hwnd, args.x, args.y, ctrl=args.ctrl, shift=args.shift)


def cmd_mclick(args) -> None:
    from snap.interact import middle_click

    _validate_safe_zone(args)
    _refuse_background_modifiers(args)
    hwnd, title = _resolve_window(args)
    if _handle_dry_run(args, "mclick", hwnd, title):
        return
    if args.foreground:
        _real_click(args, hwnd, "middle")
        return
    middle_click(hwnd, args.x, args.y, ctrl=args.ctrl, shift=args.shift)


def cmd_type(args) -> None:
    from snap.interact import type_text

    _validate_safe_zone(args)
    hwnd, title = _resolve_window(args)
    if _handle_dry_run(args, "type", hwnd, title):
        return
    type_text(hwnd, args.x, args.y, args.text)


def cmd_hover(args) -> None:
    from snap.interact import hover

    _validate_safe_zone(args)
    hwnd, title = _resolve_window(args)
    if _handle_dry_run(args, "hover", hwnd, title):
        return
    hover(hwnd, args.x, args.y)


def _parse_point(value: str) -> tuple[int, int]:
    """Parse 'x,y' into a point."""
    try:
        x, y = (int(p) for p in value.split(","))
    except ValueError:
        raise argparse.ArgumentTypeError(f"must be x,y (got: {value})") from None
    return x, y


def _positive_int(value: str) -> int:
    number = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError(f"must be 1 or more (got: {value})")
    return number


def cmd_drag(args) -> None:
    from snap.interact import drag

    (x1, y1), (x2, y2) = args.start, args.end
    for x, y in (args.start, args.end):
        _validate_safe_zone(argparse.Namespace(x=x, y=y, safe_zone=args.safe_zone))
    hwnd, title = _resolve_window(args)
    if args.dry_run:
        _print_json({
            "dry_run": True,
            "action": "drag",
            "from": {"x": x1, "y": y1},
            "to": {"x": x2, "y": y2},
            "steps": args.steps,
            "window": title,
            "hwnd": hwnd,
        })
        return
    drag(hwnd, x1, y1, x2, y2, steps=args.steps, hold_ms=args.hold_ms,
         ctrl=args.ctrl, shift=args.shift, alt=args.alt, cmd=args.cmd)


def cmd_restore(args) -> None:
    from snap.restore import restore_window

    hwnd, title = _resolve_window(args)
    _print_json({"window": title, **restore_window(hwnd)})


def _add_window_args(parser: argparse.ArgumentParser):
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--title", "-t", help="Window title substring")
    group.add_argument("--hwnd", type=int, help="Exact window handle")
    return group


def _add_coord_args(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--x", type=int, required=True, help="X coordinate")
    parser.add_argument("--y", type=int, required=True, help="Y coordinate")


def _add_modifier_args(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--ctrl", action="store_true", help="Hold Ctrl")
    parser.add_argument("--shift", action="store_true", help="Hold Shift")
    parser.add_argument("--alt", action="store_true", help="Hold Alt")
    parser.add_argument("--cmd", action="store_true", help="Hold the Windows key")


def _add_foreground_arg(parser: argparse.ArgumentParser) -> None:
    parser.add_argument(
        "--foreground",
        action="store_true",
        help="Bring the window to the front and use the real mouse (needed for --alt and --cmd). "
        "Agents ask the user first: it takes over the mouse",
    )


def _add_safety_args(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--dry-run", action="store_true", help="Print action without executing")
    parser.add_argument(
        "--safe-zone", help="Restrict to zone: x1,y1,x2,y2 (window-relative)"
    )


def main() -> None:
    # Real pixels on every screen. Has to come before the first window call.
    windll.user32.SetProcessDpiAwarenessContext(c_void_p(-4))  # per monitor, v2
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
    target = _add_window_args(p_cap)
    target.add_argument("--screen", action="store_true", help="Capture full screen")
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
    _add_foreground_arg(p_click)
    _add_safety_args(p_click)

    # --- dclick ---
    p_dclick = sub.add_parser("dclick", help="Double click")
    _add_window_args(p_dclick)
    _add_coord_args(p_dclick)
    _add_modifier_args(p_dclick)
    _add_foreground_arg(p_dclick)
    _add_safety_args(p_dclick)

    # --- rclick ---
    p_rclick = sub.add_parser("rclick", help="Right click")
    _add_window_args(p_rclick)
    _add_coord_args(p_rclick)
    _add_modifier_args(p_rclick)
    _add_foreground_arg(p_rclick)
    _add_safety_args(p_rclick)

    # --- mclick ---
    p_mclick = sub.add_parser("mclick", help="Middle click")
    _add_window_args(p_mclick)
    _add_coord_args(p_mclick)
    _add_modifier_args(p_mclick)
    _add_foreground_arg(p_mclick)
    _add_safety_args(p_mclick)

    # --- type ---
    p_type = sub.add_parser("type", help="Type text (foreground)")
    _add_window_args(p_type)
    _add_coord_args(p_type)
    p_type.add_argument("--text", required=True, help="Text to type")
    _add_safety_args(p_type)

    # --- hover ---
    p_hover = sub.add_parser("hover", help="Hover mouse")
    _add_window_args(p_hover)
    _add_coord_args(p_hover)
    _add_safety_args(p_hover)

    # --- drag ---
    p_drag = sub.add_parser("drag", help="Drag with the left button (foreground)")
    _add_window_args(p_drag)
    p_drag.add_argument("--from", dest="start", type=_parse_point, required=True,
                        metavar="X,Y", help="Start point")
    p_drag.add_argument("--to", dest="end", type=_parse_point, required=True,
                        metavar="X,Y", help="End point")
    p_drag.add_argument("--steps", type=_positive_int, default=20,
                        help="Number of moves between press and release (default: 20)")
    p_drag.add_argument("--hold-ms", type=_positive_int, default=100,
                        help="Pause after the press, before the first move (default: 100)")
    _add_modifier_args(p_drag)
    _add_safety_args(p_drag)

    # --- restore ---
    p_restore = sub.add_parser(
        "restore", help="Un-minimize a window and raise it, focus stays (JSON)"
    )
    _add_window_args(p_restore)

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
        "drag": cmd_drag,
        "restore": cmd_restore,
    }
    try:
        commands[args.command](args)
    except SystemExit:
        raise
    except KeyboardInterrupt:
        print("Error: stopped by Ctrl+C", file=sys.stderr)
        sys.exit(130)
    except Exception as e:
        print(f"Error: {type(e).__name__}: {e}", file=sys.stderr)
        sys.exit(2 if args.command in ("list", "capture") else 3)


if __name__ == "__main__":
    main()
