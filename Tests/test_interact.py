"""Tests for window interaction functions."""

from __future__ import annotations

from unittest.mock import MagicMock

import pytest


@pytest.fixture(autouse=True)
def _mock_win32(monkeypatch):
    mock_gui = MagicMock()
    mock_api = MagicMock()
    mock_con = MagicMock()
    # Set up constants
    mock_con.WM_LBUTTONDOWN = 0x0201
    mock_con.WM_LBUTTONUP = 0x0202
    mock_con.WM_RBUTTONDOWN = 0x0204
    mock_con.WM_RBUTTONUP = 0x0205
    mock_con.WM_MBUTTONDOWN = 0x0207
    mock_con.WM_MBUTTONUP = 0x0208
    mock_con.WM_LBUTTONDBLCLK = 0x0203
    mock_con.WM_MOUSEMOVE = 0x0200
    mock_con.WM_CHAR = 0x0102
    mock_con.MK_LBUTTON = 0x0001
    mock_con.MK_RBUTTON = 0x0002
    mock_con.MK_MBUTTON = 0x0010
    mock_con.MK_CONTROL = 0x0008
    mock_con.MK_SHIFT = 0x0004
    mock_gui.IsWindow.return_value = True
    mock_gui.error = type("error", (Exception,), {})
    mock_gui.GetClientRect.return_value = (0, 0, 800, 600)
    monkeypatch.setitem(__import__("sys").modules, "win32gui", mock_gui)
    monkeypatch.setitem(__import__("sys").modules, "win32api", mock_api)
    monkeypatch.setitem(__import__("sys").modules, "win32con", mock_con)
    # Clear cached module so it reimports with mocks
    monkeypatch.delitem(__import__("sys").modules, "snap.interact", raising=False)
    return {"gui": mock_gui, "api": mock_api, "con": mock_con}


class TestMakeLparam:
    """_make_lparam is a pure function — test without Win32 mocks."""

    def test_positive_coords(self, _mock_win32):
        from snap.interact import _make_lparam
        assert _make_lparam(100, 200) == (200 << 16) | 100

    def test_negative_y_multi_monitor(self, _mock_win32):
        from snap.interact import _make_lparam
        result = _make_lparam(100, -10)
        # Must produce valid 32-bit MAKELPARAM: (0xFFF6 << 16) | 0x0064
        expected = ((-10 & 0xFFFF) << 16) | 100
        assert result == expected
        assert 0 <= result <= 0xFFFFFFFF

    def test_negative_x(self, _mock_win32):
        from snap.interact import _make_lparam
        result = _make_lparam(-5, 100)
        expected = (100 << 16) | (-5 & 0xFFFF)
        assert result == expected
        assert 0 <= result <= 0xFFFFFFFF

    def test_zero_coords(self, _mock_win32):
        from snap.interact import _make_lparam
        assert _make_lparam(0, 0) == 0


class TestClick:
    def test_left_click_sends_messages(self, _mock_win32):
        from snap.interact import click
        click(100, 50, 30)
        gui = _mock_win32["gui"]
        assert gui.PostMessage.call_count == 2  # down + up

    def test_ctrl_click_includes_modifier(self, _mock_win32):
        from snap.interact import click
        click(100, 50, 30, ctrl=True)
        gui = _mock_win32["gui"]
        con = _mock_win32["con"]
        down_call = gui.PostMessage.call_args_list[0]
        wparam = down_call[0][2]
        assert wparam & con.MK_CONTROL

    def test_shift_click_includes_modifier(self, _mock_win32):
        from snap.interact import click
        click(100, 50, 30, shift=True)
        gui = _mock_win32["gui"]
        con = _mock_win32["con"]
        down_call = gui.PostMessage.call_args_list[0]
        wparam = down_call[0][2]
        assert wparam & con.MK_SHIFT

    def test_invalid_hwnd_exits(self, _mock_win32):
        _mock_win32["gui"].IsWindow.return_value = False
        from snap.interact import click
        with pytest.raises(SystemExit) as exc:
            click(99999, 50, 30)
        assert exc.value.code == 3


class TestRightClick:
    def test_right_click_sends_rb_messages(self, _mock_win32):
        from snap.interact import right_click
        right_click(100, 50, 30)
        gui = _mock_win32["gui"]
        assert gui.PostMessage.call_count == 2


class TestMiddleClick:
    def test_middle_click_sends_mb_messages(self, _mock_win32):
        from snap.interact import middle_click
        middle_click(100, 50, 30)
        gui = _mock_win32["gui"]
        assert gui.PostMessage.call_count == 2


class TestDoubleClick:
    def test_double_click_sends_four_messages(self, _mock_win32):
        from snap.interact import double_click
        double_click(100, 50, 30)
        gui = _mock_win32["gui"]
        con = _mock_win32["con"]
        assert gui.PostMessage.call_count == 4  # down, up, dblclk, up
        msgs = [call[0][1] for call in gui.PostMessage.call_args_list]
        assert msgs == [con.WM_LBUTTONDOWN, con.WM_LBUTTONUP,
                        con.WM_LBUTTONDBLCLK, con.WM_LBUTTONUP]


def sent_codes(mocks):
    return [c.args[2] for c in mocks["gui"].SendMessageTimeout.call_args_list]


class TestTypeText:
    def test_type_sends_chars(self, _mock_win32):
        from snap.interact import type_text
        type_text(100, 50, 30, "aЯ")
        assert sent_codes(_mock_win32) == [0x61, 0x42F]

    def test_emoji_is_sent_as_two_halves(self, _mock_win32):
        from snap.interact import type_text
        type_text(100, 50, 30, "😀")
        assert sent_codes(_mock_win32) == [0xD83D, 0xDE00]

    def test_stops_when_the_window_does_not_answer(self, _mock_win32, capsys):
        from snap.interact import type_text
        gui = _mock_win32["gui"]
        gui.SendMessageTimeout.side_effect = [(1, 0), gui.error("timeout")]
        with pytest.raises(SystemExit) as exc:
            type_text(100, 50, 30, "abc")
        assert exc.value.code == 3
        assert gui.SendMessageTimeout.call_count == 2
        assert "does not answer after 1 of 3 codes" in capsys.readouterr().err

    def test_type_brings_to_front(self, _mock_win32):
        from snap.interact import type_text
        type_text(100, 50, 30, "x")
        gui = _mock_win32["gui"]
        gui.SetForegroundWindow.assert_called_once_with(100)


class TestHover:
    def test_hover_sends_mousemove(self, _mock_win32):
        from snap.interact import hover
        hover(100, 50, 30)
        gui = _mock_win32["gui"]
        assert gui.PostMessage.call_count == 1


OUTSIDE = [(-1, 5), (5, -1), (800, 5), (5, 600), (65537, 5)]


@pytest.mark.parametrize("x, y", OUTSIDE)
@pytest.mark.parametrize("name", ["click", "double_click", "right_click", "middle_click",
                                  "hover", "type_text", "real_click"])
def test_nothing_is_sent_to_a_point_outside_the_window(_mock_win32, capsys, name, x, y):
    from snap import interact
    _mock_win32["gui"].error = type("error", (Exception,), {})
    with pytest.raises(SystemExit) as exc:
        getattr(interact, name)(100, x, y, *(["text"] if name == "type_text" else []))
    assert exc.value.code == 3
    assert "outside the window (800x600)" in capsys.readouterr().err
    _mock_win32["gui"].PostMessage.assert_not_called()
    _mock_win32["gui"].SetForegroundWindow.assert_not_called()
    _mock_win32["api"].mouse_event.assert_not_called()


def test_the_last_pixel_of_the_window_is_inside(_mock_win32):
    from snap.interact import click
    click(100, 799, 599)
    assert _mock_win32["gui"].PostMessage.call_count == 2
