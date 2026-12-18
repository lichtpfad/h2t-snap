"""Tests for restoring minimized windows."""

from __future__ import annotations

import sys
from unittest.mock import MagicMock

import pytest

HWND = 100


@pytest.fixture(autouse=True)
def gui(monkeypatch):
    mock = MagicMock()
    mock.IsWindow.return_value = True
    mock.GetWindowRect.return_value = (0, 0, 800, 600)
    mock.GetWindowLong.return_value = 0
    mock.GetAncestor.return_value = HWND
    monkeypatch.setitem(sys.modules, "win32gui", mock)
    monkeypatch.delitem(sys.modules, "snap.restore", raising=False)
    monkeypatch.setattr("time.sleep", lambda _: None)
    return mock


def test_minimized_window_is_restored_and_raised(gui):
    from snap.restore import HWND_NOTOPMOST, HWND_TOPMOST, SW_SHOWNOACTIVATE, restore_window

    gui.IsIconic.side_effect = [True, False, False]
    assert restore_window(HWND) == {"was_minimized": True, "minimized": False, "on_top": True}
    gui.ShowWindow.assert_called_once_with(HWND, SW_SHOWNOACTIVATE)
    assert [c.args[1] for c in gui.SetWindowPos.call_args_list] == [HWND_TOPMOST, HWND_NOTOPMOST]


def test_open_window_is_only_raised(gui):
    from snap.restore import restore_window

    gui.IsIconic.return_value = False
    assert restore_window(HWND)["was_minimized"] is False
    gui.ShowWindow.assert_not_called()
    assert gui.SetWindowPos.call_count == 2


def test_always_on_top_window_keeps_its_flag(gui):
    from snap.restore import WS_EX_TOPMOST, restore_window

    gui.IsIconic.return_value = False
    gui.GetWindowLong.return_value = WS_EX_TOPMOST
    restore_window(HWND)
    gui.SetWindowPos.assert_not_called()


def test_focus_is_never_taken(gui):
    from snap.restore import SWP_NOACTIVATE, restore_window

    gui.IsIconic.side_effect = [True, False, False]
    restore_window(HWND)
    gui.SetForegroundWindow.assert_not_called()
    assert all(c.args[6] & SWP_NOACTIVATE for c in gui.SetWindowPos.call_args_list)


def test_window_that_stays_minimized_exits_3(gui, capsys):
    from snap.restore import restore_window

    gui.IsIconic.return_value = True
    with pytest.raises(SystemExit) as e:
        restore_window(HWND)
    assert e.value.code == 3
    assert "still minimized" in capsys.readouterr().err


def test_covered_window_reports_not_on_top(gui):
    from snap.restore import restore_window

    gui.IsIconic.return_value = False
    gui.GetAncestor.return_value = 999
    assert restore_window(HWND)["on_top"] is False


def test_invalid_handle_exits_1(gui):
    from snap.restore import restore_window

    gui.IsWindow.return_value = False
    with pytest.raises(SystemExit) as e:
        restore_window(HWND)
    assert e.value.code == 1
