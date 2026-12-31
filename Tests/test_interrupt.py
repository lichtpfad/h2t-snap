"""Ctrl+C, also a second one, never leaves a button or a key down."""

from __future__ import annotations

import signal
import sys

import pytest

from Tests.test_modifiers import ALT, CTRL, HWND, SHIFT, desktop, released, run_cli  # noqa: F401


def ctrl_c():
    signal.raise_signal(signal.SIGINT)


def interrupt_at(desktop, *events):  # noqa: F811
    """Press Ctrl+C right after each of these events reached Windows."""
    for name in ("mouse_event", "keybd_event", "SetCursorPos"):
        call = getattr(desktop.api, name)

        def wrapped(*args, _real=call.side_effect):
            _real(*args)
            if desktop.log[-1][0] in events:
                ctrl_c()

        call.side_effect = wrapped


@pytest.mark.parametrize("command", ["click", "dclick", "drag"])
@pytest.mark.parametrize("events", [
    ("keydown",), ("keyup",), ("left-down",), ("left-up",), ("left-down", "left-up", "keyup")])
def test_real_input_is_released(desktop, command, events):  # noqa: F811
    interrupt_at(desktop, *events)
    extra = ["--foreground"] if command != "drag" else []
    before = signal.getsignal(signal.SIGINT)
    with pytest.raises(SystemExit, match="130"):
        run_cli(command, "--ctrl", "--shift", "--alt", *extra)
    kinds = [k for k, _ in desktop.log]
    assert released(desktop.log)
    assert kinds.count("left-down") == kinds.count("left-up")
    assert desktop.pos == (5, 5)
    assert signal.getsignal(signal.SIGINT) is before


def test_drag_stops_at_the_next_step(desktop):  # noqa: F811
    interrupt_at(desktop, "left-down")
    with pytest.raises(SystemExit, match="130"):
        run_cli("drag")
    assert [k for k, _ in desktop.log] == ["move", "left-down", "left-up", "move"]


def test_no_press_after_ctrl_c(desktop):  # noqa: F811
    interrupt_at(desktop, "keydown")
    with pytest.raises(SystemExit, match="130"):
        run_cli("drag", "--ctrl")
    assert "left-down" not in [k for k, _ in desktop.log]


@pytest.mark.parametrize("command,button", [
    ("click", "L"), ("dclick", "L"), ("rclick", "R"), ("mclick", "M")])
def test_background_click_is_released(desktop, command, button):  # noqa: F811
    desktop.gui.PostMessage.side_effect = lambda *_: ctrl_c()
    with pytest.raises(SystemExit, match="130"):
        run_cli(command)
    con = sys.modules["win32con"]
    assert [c.args[1] for c in desktop.gui.PostMessage.call_args_list] == [
        getattr(con, f"WM_{button}BUTTONDOWN"), getattr(con, f"WM_{button}BUTTONUP")]


@pytest.mark.parametrize("command", ["click", "drag"])
def test_a_key_the_user_holds_is_left_alone(desktop, command):  # noqa: F811
    desktop.api.GetAsyncKeyState.side_effect = lambda vk: -32768 if vk == CTRL else 0
    run_cli(command, "--ctrl", "--shift", *(["--foreground"] if command == "click" else []))
    assert [v for k, v in desktop.log if k.startswith("key")] == [SHIFT, SHIFT]
