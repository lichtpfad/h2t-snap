"""Tests for --alt, --cmd and --foreground: real clicks and the refusal without --foreground."""

from __future__ import annotations

import sys
from unittest.mock import MagicMock, patch

import pytest

HWND = 100
POPUP = 101  # another window of the same app, for example its menu
ORIGIN = (1920, 0)
FLAGS = {"left": (0x0002, 0x0004), "right": (0x0008, 0x0010), "middle": (0x0020, 0x0040)}
KEY_UP = 0x0002
CTRL, SHIFT, ALT, WIN, MASK = 0x11, 0x10, 0x12, 0x5B, 0xE8
COMMANDS = {"click": ("left", 1), "dclick": ("left", 2), "rclick": ("right", 1), "mclick": ("middle", 1)}


@pytest.fixture(autouse=True)
def desktop(monkeypatch):
    gui, api, con = MagicMock(), MagicMock(), MagicMock()
    d = MagicMock(gui=gui, api=api, log=[], pos=(5, 5))
    for button, (down, up) in FLAGS.items():
        setattr(con, f"MOUSEEVENTF_{button.upper()}DOWN", down)
        setattr(con, f"MOUSEEVENTF_{button.upper()}UP", up)
    con.KEYEVENTF_KEYUP = KEY_UP
    con.VK_CONTROL, con.VK_SHIFT, con.VK_MENU, con.VK_LWIN = CTRL, SHIFT, ALT, WIN
    con.MK_LBUTTON, con.MK_RBUTTON, con.MK_MBUTTON, con.MK_CONTROL, con.MK_SHIFT = 1, 2, 16, 8, 4
    gui.GetClientRect.return_value = (0, 0, 800, 600)
    gui.WindowFromPoint.return_value = HWND
    gui.GetForegroundWindow.return_value = HWND
    gui.error = type("error", (Exception,), {})
    gui.GetAncestor.side_effect = lambda h, _: h
    gui.ClientToScreen.side_effect = lambda _, p: (p[0] + ORIGIN[0], p[1] + ORIGIN[1])
    gui.GetCursorPos.side_effect = lambda: d.pos
    gui.GetWindowText.return_value = "App"
    gui.GetWindowRect.return_value = (1920, 0, 2720, 600)
    api.GetAsyncKeyState.return_value = 0
    proc = MagicMock()
    proc.GetWindowThreadProcessId.side_effect = lambda h: (1, 7 if h in (HWND, POPUP) else 8)

    def move(p):
        d.pos = p
        d.log.append(("move", p))

    names = {f: (f"{b}-{k}") for b, pair in FLAGS.items() for f, k in zip(pair, ("down", "up"))}
    api.SetCursorPos.side_effect = move
    api.mouse_event.side_effect = lambda f, *_: d.log.append((names[f], d.pos))
    api.keybd_event.side_effect = lambda vk, _s, f, *_: d.log.append(
        ("keyup" if f == KEY_UP else "keydown", vk))
    for name, mod in (("win32gui", gui), ("win32api", api), ("win32con", con),
                      ("win32process", proc)):
        monkeypatch.setitem(sys.modules, name, mod)
    for name in ("snap.interact", "snap.windows"):
        monkeypatch.delitem(sys.modules, name, raising=False)
    monkeypatch.setattr("time.sleep", lambda _: None)
    return d


def run_cli(command, *args):
    from snap.__main__ import main

    where = ("--from", "10,20", "--to", "30,40") if command == "drag" else ("--x", "10", "--y", "20")
    with patch("sys.argv", ["h2t-snap", command, "--hwnd", str(HWND), *where, *args]):
        main()


def released(log):
    down = [v for k, v in log if k == "keydown"]
    return sorted(down) == sorted(v for k, v in log if k == "keyup")


@pytest.mark.parametrize("command", COMMANDS)
@pytest.mark.parametrize("flags", [("--alt",), ("--cmd",), ("--alt", "--cmd"), ("--alt", "--dry-run")])
def test_clicks_refuse_without_foreground(desktop, capsys, command, flags):
    with pytest.raises(SystemExit) as exc:
        run_cli(command, *flags)
    assert exc.value.code == 3
    assert desktop.log == []
    desktop.gui.PostMessage.assert_not_called()
    err = capsys.readouterr().err
    assert flags[0] in err and "--foreground" in err and "Ask the user" in err


@pytest.mark.parametrize("command", COMMANDS)
def test_foreground_click_holds_the_key_around_real_input(desktop, command):
    button, count = COMMANDS[command]
    run_cli(command, "--alt", "--foreground")
    at = (1930, 20)
    assert desktop.log == [
        ("move", at), ("keydown", ALT), ("keydown", MASK), ("keyup", MASK),
        *[(f"{button}-down", at), (f"{button}-up", at)] * count,
        ("keyup", ALT), ("move", (5, 5)),
    ]
    desktop.gui.PostMessage.assert_not_called()


def test_foreground_without_modifiers_is_a_plain_real_click(desktop):
    run_cli("click", "--foreground")
    assert [k for k, _ in desktop.log] == ["move", "left-down", "left-up", "move"]


def test_all_modifiers_combine(desktop):
    run_cli("click", "--ctrl", "--shift", "--alt", "--cmd", "--foreground")
    assert {v for k, v in desktop.log if k == "keydown"} == {CTRL, SHIFT, ALT, WIN, MASK}
    assert released(desktop.log)


@pytest.mark.parametrize("command", COMMANDS)
def test_clicks_stay_in_the_background_without_the_new_flags(desktop, command):
    run_cli(command, "--ctrl", "--shift")
    assert desktop.log == []
    assert desktop.gui.PostMessage.called


@pytest.mark.parametrize("flag,vk", [("--alt", ALT), ("--cmd", WIN)])
def test_drag_holds_the_key(desktop, flag, vk):
    run_cli("drag", flag, "--steps", "1")
    log = desktop.log
    assert log.index(("keydown", vk)) < log.index(("left-down", (1930, 20)))
    assert log.index(("left-up", (1950, 40))) < log.index(("keyup", vk))
    assert released(log)


def test_foreground_click_refuses_a_covered_point(desktop):
    desktop.gui.WindowFromPoint.return_value = 999
    with pytest.raises(SystemExit) as exc:
        run_cli("click", "--alt", "--foreground")
    assert exc.value.code == 3
    assert desktop.log == []


def test_foreground_click_does_not_press_when_another_window_is_in_front(desktop):
    desktop.gui.GetForegroundWindow.return_value = 999
    with pytest.raises(SystemExit) as exc:
        run_cli("click", "--alt", "--foreground")
    assert exc.value.code == 3
    assert [k for k, _ in desktop.log] == ["move", "move"]
    assert desktop.pos == (5, 5)


def test_double_click_stops_when_another_window_comes_to_front(desktop):
    desktop.gui.GetForegroundWindow.side_effect = (
        lambda: 999 if any(k == "left-up" for k, _ in desktop.log) else HWND)
    with pytest.raises(SystemExit) as exc:
        run_cli("dclick", "--alt", "--foreground")
    assert exc.value.code == 3
    assert [k for k, _ in desktop.log].count("left-down") == 1
    assert released(desktop.log)
    assert desktop.pos == (5, 5)


def test_key_is_released_when_the_button_fails(desktop):
    desktop.api.mouse_event.side_effect = RuntimeError("boom")
    with pytest.raises(SystemExit):
        run_cli("click", "--alt", "--foreground")
    desktop.api.mouse_event.assert_called()
    assert ("keydown", ALT) in desktop.log
    assert released(desktop.log)
    assert desktop.pos == (5, 5)


@pytest.mark.parametrize("command", ["click", "drag"])
def test_does_not_press_when_a_window_comes_to_front_with_the_key(desktop, command):
    desktop.gui.GetForegroundWindow.side_effect = (
        lambda: 999 if any(k == "keydown" for k, _ in desktop.log) else HWND)
    with pytest.raises(SystemExit) as exc:
        run_cli(command, "--cmd", *(["--foreground"] if command == "click" else []))
    assert exc.value.code == 3
    assert not any(k.startswith("left") for k, _ in desktop.log)
    assert released(desktop.log)


def ups(log):
    return [k for k, _ in log].count("left-up")


def test_click_does_not_press_on_a_window_that_slips_under_the_cursor(desktop):
    desktop.gui.WindowFromPoint.side_effect = lambda _: 999 if desktop.log else HWND
    with pytest.raises(SystemExit) as exc:
        run_cli("click", "--foreground")
    assert exc.value.code == 3
    assert [k for k, _ in desktop.log] == ["move", "move"]


def test_double_click_does_not_press_on_a_popup_of_the_first_click(desktop):
    desktop.gui.WindowFromPoint.side_effect = lambda _: POPUP if ups(desktop.log) else HWND
    with pytest.raises(SystemExit) as exc:
        run_cli("dclick", "--foreground")
    assert exc.value.code == 3
    assert [k for k, _ in desktop.log].count("left-down") == 1


@pytest.mark.parametrize("front,code", [(999, 3), (POPUP, None)])
def test_focus_lost_while_the_button_is_down(desktop, front, code):
    """A menu of the same app may open on the press. Another app in front is an error."""
    desktop.gui.GetForegroundWindow.side_effect = (
        lambda: front if any(k == "left-down" for k, _ in desktop.log) else HWND)
    if code:
        with pytest.raises(SystemExit) as exc:
            run_cli("click", "--foreground")
        assert exc.value.code == code
    else:
        run_cli("click", "--foreground")
    assert ups(desktop.log) == 1


def test_click_does_not_press_when_the_mouse_was_moved_away(desktop):
    """The same window, but maybe another button in it."""
    desktop.gui.GetCursorPos.side_effect = (
        lambda: (desktop.pos[0] + 30, desktop.pos[1]) if len(desktop.log) == 1 else desktop.pos)
    with pytest.raises(SystemExit) as exc:
        run_cli("click", "--foreground")
    assert exc.value.code == 3
    assert [k for k, _ in desktop.log] == ["move", "move"]
