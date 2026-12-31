"""Tests for the drag command. A fake cursor stands in for the real one."""

from __future__ import annotations

import json
import sys
from io import BytesIO
from unittest.mock import MagicMock, patch

import pytest

HWND = 100
POPUP = 101  # another window of the same app, for example its drag image
ORIGIN = (1920, 0)
DOWN, UP, KEY_UP = 0x0002, 0x0004, 0x0002


class FakeDesktop:
    """Cursor plus event log. With warp=True the app pulls the cursor back after every move."""

    def __init__(self):
        self.pos = (5, 5)
        self.log = []
        self.warp = False
        self.pressed_at = None
        self.travel = [0, 0]

    def set_pos(self, p):
        if self.pressed_at:
            self.travel[0] += p[0] - self.pos[0]
            self.travel[1] += p[1] - self.pos[1]
        self.pos = p
        self.log.append(("move", p))
        if self.warp and self.pressed_at:
            self.pos = self.pressed_at

    def mouse_event(self, flag, *_):
        kind = {DOWN: "down", UP: "up"}[flag]
        self.pressed_at = self.pos if kind == "down" else None
        self.log.append((kind, self.pos))

    def keybd_event(self, vk, _scan, flags, *_):
        self.log.append(("keyup" if flags == KEY_UP else "keydown", vk))


@pytest.fixture(autouse=True)
def desktop(monkeypatch):
    d = FakeDesktop()
    gui, api, con = MagicMock(), MagicMock(), MagicMock()
    con.MOUSEEVENTF_LEFTDOWN, con.MOUSEEVENTF_LEFTUP = DOWN, UP
    con.KEYEVENTF_KEYUP, con.VK_CONTROL, con.VK_SHIFT = KEY_UP, 0x11, 0x10
    gui.IsWindow.return_value = True
    gui.GetClientRect.return_value = (0, 0, 800, 600)
    gui.WindowFromPoint.return_value = HWND
    gui.GetForegroundWindow.return_value = HWND
    gui.error = type("error", (Exception,), {})
    gui.GetAncestor.side_effect = lambda h, _: h
    gui.ClientToScreen.side_effect = lambda _, p: (p[0] + ORIGIN[0], p[1] + ORIGIN[1])
    gui.GetCursorPos.side_effect = lambda: d.pos
    gui.GetWindowText.return_value = "App"
    gui.GetWindowRect.return_value = (1920, -100, 2720, 600)
    api.GetAsyncKeyState.return_value = 0
    proc = MagicMock()
    proc.GetWindowThreadProcessId.side_effect = lambda h: (1, 7 if h in (HWND, POPUP) else 8)
    api.SetCursorPos.side_effect = d.set_pos
    api.mouse_event.side_effect = d.mouse_event
    api.keybd_event.side_effect = d.keybd_event
    for name, mod in (("win32gui", gui), ("win32api", api), ("win32con", con),
                      ("win32process", proc)):
        monkeypatch.setitem(sys.modules, name, mod)
    for name in ("snap.interact", "snap.windows"):
        monkeypatch.delitem(sys.modules, name, raising=False)
    monkeypatch.setattr("time.sleep", lambda _: None)
    d.gui = gui
    return d


def run_cli(*args):
    from snap.__main__ import main

    buf = BytesIO()
    with patch("sys.argv", ["h2t-snap", "drag", "--hwnd", str(HWND), *args]), \
            patch("sys.stdout", new=MagicMock(buffer=buf)):
        main()
    return buf.getvalue().decode("utf-8")


class TestDrag:
    def test_presses_at_start_moves_in_steps_releases_at_end(self, desktop):
        from snap.interact import drag
        drag(HWND, 10, 20, 110, 70, steps=5)
        kinds = [k for k, _ in desktop.log]
        assert kinds == ["move", "down"] + ["move"] * 5 + ["up", "move"]
        assert desktop.log[1] == ("down", (1930, 20))
        assert desktop.log[-2] == ("up", (2030, 70))

    def test_uneven_steps_still_end_exactly_on_target(self, desktop):
        from snap.interact import drag
        drag(HWND, 0, 31, 100, 0, steps=7)
        assert desktop.log[-2] == ("up", (2020, 0))

    def test_travel_is_exact_when_app_pulls_cursor_back(self, desktop):
        """Bitwig knobs do this; absolute positions would add up to a far longer drag."""
        from snap.interact import drag
        desktop.warp = True
        drag(HWND, 10, 20, 10, 80, steps=20)
        assert desktop.travel == [0, 60]

    def test_cursor_returns_to_where_it_was(self, desktop):
        from snap.interact import drag
        drag(HWND, 10, 20, 110, 70)
        assert desktop.pos == (5, 5)

    def test_modifiers_are_held_around_the_drag(self, desktop):
        from snap.interact import drag
        drag(HWND, 10, 20, 110, 70, steps=1, ctrl=True, shift=True)
        kinds = [k for k, _ in desktop.log]
        assert kinds == ["move", "keydown", "keydown", "down", "move",
                         "up", "keyup", "keyup", "move"]

    def test_button_and_keys_are_released_on_error(self, desktop):
        from snap.interact import drag
        moves = iter([None, RuntimeError("boom")])

        def failing(p):
            err = next(moves, None)
            if err:
                raise err
            desktop.set_pos(p)

        sys.modules["win32api"].SetCursorPos.side_effect = failing
        with pytest.raises(RuntimeError):
            drag(HWND, 10, 20, 110, 70, ctrl=True)
        kinds = [k for k, _ in desktop.log]
        assert "up" in kinds and "keyup" in kinds

    @pytest.mark.parametrize("under", [0, 999])
    def test_refuses_when_start_point_is_covered_or_off_screen(self, desktop, under):
        from snap.interact import drag
        desktop.gui.WindowFromPoint.return_value = under
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70)
        assert exc.value.code == 3
        assert desktop.log == []

    def test_refuses_when_end_point_is_covered(self, desktop):
        """A drop there would land in another app."""
        from snap.interact import drag
        end = (110 + ORIGIN[0], 70 + ORIGIN[1])
        desktop.gui.WindowFromPoint.side_effect = lambda p: 999 if p == end else HWND
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70)
        assert exc.value.code == 3
        assert desktop.log == []

    def test_does_not_press_when_window_is_not_in_front(self, desktop):
        from snap.interact import drag
        desktop.gui.GetForegroundWindow.return_value = 999
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70, ctrl=True)
        assert exc.value.code == 3
        assert {k for k, _ in desktop.log} == {"move"}
        assert desktop.pos == (5, 5)

    def test_stops_and_releases_when_another_window_comes_to_front(self, desktop):
        from snap.interact import drag
        moves = lambda: [k for k, _ in desktop.log].count("move")  # noqa: E731
        desktop.gui.GetForegroundWindow.side_effect = lambda: 999 if moves() >= 4 else HWND
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70, steps=20, shift=True)
        assert exc.value.code == 3
        kinds = [k for k, _ in desktop.log]
        assert kinds == ["move", "keydown", "down", "move", "move", "move",
                         "up", "keyup", "move"]
        assert desktop.pos == (5, 5)

    def test_stops_during_the_hold_when_another_window_comes_to_front(self, desktop, monkeypatch):
        from snap.interact import drag
        slept = []
        monkeypatch.setattr("time.sleep", slept.append)
        desktop.gui.GetForegroundWindow.side_effect = (
            lambda: 999 if desktop.pressed_at and len(slept) >= 5 else HWND)
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70, hold_ms=60_000)
        assert exc.value.code == 3
        assert [k for k, _ in desktop.log] == ["move", "down", "up", "move"]
        assert sum(slept) < 1

    def test_hold_lasts_as_long_as_asked(self, desktop, monkeypatch):
        from snap.interact import drag
        slept = []
        monkeypatch.setattr("time.sleep", lambda s: slept.append(s) if desktop.pressed_at else None)
        drag(HWND, 10, 20, 110, 70, steps=1, hold_ms=250)
        assert sum(slept) == pytest.approx(0.250 + 0.02)

    def test_refuses_when_window_cannot_come_to_front(self, desktop):
        from snap.interact import drag
        desktop.gui.SetForegroundWindow.side_effect = desktop.gui.error("denied")
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70)
        assert exc.value.code == 3
        assert desktop.log == []

    def test_keys_and_cursor_are_restored_when_button_release_fails(self, desktop):
        from snap.interact import drag

        def failing(flag, *_):
            if flag == UP:
                raise RuntimeError("boom")
            desktop.mouse_event(flag)

        sys.modules["win32api"].mouse_event.side_effect = failing
        with pytest.raises(RuntimeError):
            drag(HWND, 10, 20, 110, 70, ctrl=True)
        assert "keyup" in [k for k, _ in desktop.log]
        assert desktop.pos == (5, 5)


class TestDragCli:
    def test_drags_between_the_given_points(self, desktop):
        run_cli("--from", "10,20", "--to", "110,70", "--steps", "3")
        assert ("down", (1930, 20)) in desktop.log
        assert ("up", (2030, 70)) in desktop.log
        assert [k for k, _ in desktop.log].count("move") == 1 + 3 + 1

    def test_dry_run_prints_path_and_sends_nothing(self, desktop):
        data = json.loads(run_cli("--from", "10,20", "--to", "110,70", "--dry-run"))
        assert data == {
            "dry_run": True,
            "action": "drag",
            "from": {"x": 10, "y": 20},
            "to": {"x": 110, "y": 70},
            "steps": 20,
            "window": "App",
            "hwnd": HWND,
        }
        assert desktop.log == []

    @pytest.mark.parametrize("start,end", [("300,10", "10,10"), ("10,10", "300,10")])
    def test_both_points_must_be_in_safe_zone(self, desktop, start, end):
        with pytest.raises(SystemExit) as exc:
            run_cli("--from", start, "--to", end, "--safe-zone", "0,0,200,200")
        assert exc.value.code == 3
        assert desktop.log == []

    def test_inside_safe_zone_passes(self, desktop):
        run_cli("--from", "0,0", "--to", "200,200", "--safe-zone", "0,0,200,200")
        assert ("up", (2120, 200)) in desktop.log

    @pytest.mark.parametrize("args", [
        ("--from", "10", "--to", "1,2"),
        ("--from", "a,b", "--to", "1,2"),
        ("--from", "1,2", "--to", "3,4", "--steps", "0"),
    ])
    def test_bad_arguments_are_refused(self, desktop, args):
        with pytest.raises(SystemExit) as exc:
            run_cli(*args)
        assert exc.value.code == 2
        assert desktop.log == []


class TestDragStaysInTheWindow:
    def test_does_not_press_when_another_window_slips_under_the_cursor(self, desktop):
        """It stays on top without taking the focus, so the front check does not see it."""
        from snap.interact import drag
        desktop.gui.WindowFromPoint.side_effect = lambda p: 999 if desktop.log else HWND
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70)
        assert exc.value.code == 3
        assert [k for k, _ in desktop.log] == ["move", "move"]

    def test_stops_when_the_user_moves_the_mouse_out(self, desktop):
        from snap.interact import drag

        def under(p):
            return HWND if 1920 <= p[0] < 2720 else 999

        def nudged(p):
            desktop.set_pos(p)
            if [k for k, _ in desktop.log].count("move") == 4:
                desktop.pos = (3000, 50)

        desktop.gui.WindowFromPoint.side_effect = under
        sys.modules["win32api"].SetCursorPos.side_effect = nudged
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 0, 0, 100, 0, steps=10)
        assert exc.value.code == 3
        released_at = next(p for k, p in desktop.log if k == "up")
        assert under(released_at) == HWND
        assert desktop.pos == (5, 5)

    def test_does_not_drop_on_a_window_that_covers_the_end(self, desktop):
        from snap.interact import drag
        end = (110 + ORIGIN[0], 70 + ORIGIN[1])
        desktop.gui.WindowFromPoint.side_effect = (
            lambda p: 999 if p == end and desktop.pressed_at else HWND)
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70, steps=5)
        assert exc.value.code == 3
        assert next(p for k, p in desktop.log if k == "up") == (2010, 60)

    def test_the_apps_own_drag_image_does_not_stop_the_drag(self, desktop):
        from snap.interact import drag
        desktop.gui.WindowFromPoint.side_effect = lambda _: POPUP if desktop.pressed_at else HWND
        drag(HWND, 10, 20, 110, 70, steps=5)
        assert ("up", (2030, 70)) in desktop.log

    def test_focus_lost_after_the_last_step_is_an_error(self, desktop):
        from snap.interact import drag
        end = (110 + ORIGIN[0], 70 + ORIGIN[1])
        desktop.gui.GetForegroundWindow.side_effect = lambda: 999 if desktop.pos == end else HWND
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70, steps=5)
        assert exc.value.code == 3
        assert "up" in [k for k, _ in desktop.log]

    def test_button_is_released_when_the_way_back_fails(self, desktop):
        from snap.interact import drag
        desktop.gui.WindowFromPoint.side_effect = lambda _: 999 if desktop.pressed_at else HWND

        def failing(p):
            if [k for k, _ in desktop.log].count("move") >= 2 and desktop.pressed_at:
                raise RuntimeError("boom")
            desktop.set_pos(p)

        sys.modules["win32api"].SetCursorPos.side_effect = failing
        with pytest.raises(RuntimeError):
            drag(HWND, 10, 20, 110, 70, steps=1)
        assert "up" in [k for k, _ in desktop.log]

    def test_goes_back_past_places_that_are_covered_by_now(self, desktop):
        from snap.interact import drag
        end_x = 110 + ORIGIN[0]
        covered = lambda: desktop.pressed_at and desktop.pos[0] == end_x  # noqa: E731
        late = []

        def under(p):
            if covered():
                late.append(1)
            return 999 if late and p[0] > 1960 else HWND

        desktop.gui.WindowFromPoint.side_effect = under
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 20, steps=5)
        assert exc.value.code == 3
        assert next(p for k, p in desktop.log if k == "up") == (1950, 20)

    def test_says_so_when_no_safe_place_is_left(self, desktop, capsys):
        from snap.interact import drag
        desktop.gui.WindowFromPoint.side_effect = lambda _: 999 if desktop.pressed_at else HWND
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70)
        assert exc.value.code == 3
        assert next(p for k, p in desktop.log if k == "up") == (1930, 20)
        assert "released over another app" in capsys.readouterr().err

    def test_uses_the_place_the_window_has_now(self, desktop):
        from snap.interact import drag
        desktop.gui.GetWindowRect.side_effect = (
            lambda _: (1920, -100, 1980 if desktop.pos[0] >= 1950 else 2720, 600))
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 20, steps=5)
        assert exc.value.code == 3
        assert max(p[0] for k, p in desktop.log if k == "move") < 1980

    def test_does_not_press_when_the_mouse_was_moved_away(self, desktop):
        from snap.interact import drag

        def nudged(p):
            desktop.set_pos(p)
            if p != (5, 5):
                desktop.pos = (p[0] + 30, p[1])

        sys.modules["win32api"].SetCursorPos.side_effect = nudged
        with pytest.raises(SystemExit) as exc:
            drag(HWND, 10, 20, 110, 70)
        assert exc.value.code == 3
        assert [k for k, _ in desktop.log] == ["move", "move"]
