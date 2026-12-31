"""Tests for window discovery functions."""

from __future__ import annotations

from unittest.mock import MagicMock

import pytest


# Mock win32gui before importing snap.windows
@pytest.fixture(autouse=True)
def _mock_win32(monkeypatch):
    """Provide mock win32gui for all tests in this module."""
    import sys

    mock_win32gui = MagicMock()
    monkeypatch.setitem(sys.modules, "win32gui", mock_win32gui)
    monkeypatch.setitem(sys.modules, "win32process", MagicMock())
    # Force re-import of snap.windows so it picks up the fresh mock each test
    monkeypatch.delitem(sys.modules, "snap.windows", raising=False)
    return mock_win32gui


def _setup_enum_windows(mock_win32gui, windows: list[tuple[int, str, bool]]):
    """Configure EnumWindows to yield the given (hwnd, title, visible) triples."""
    def enum_side_effect(callback, _):
        for hwnd, title, visible in windows:
            mock_win32gui.IsWindowVisible.return_value = visible
            mock_win32gui.GetWindowText.return_value = title
            callback(hwnd, None)
    mock_win32gui.EnumWindows.side_effect = enum_side_effect


class TestFindWindow:
    def test_finds_window_by_title_substring(self, _mock_win32):
        _setup_enum_windows(_mock_win32, [(100, "TouchDesigner - project.toe", True)])
        _mock_win32.GetWindowRect.return_value = (0, 0, 1920, 1080)

        from snap.windows import find_window
        hwnd, title, rect = find_window("TouchDesigner")
        assert hwnd == 100
        assert "TouchDesigner" in title

    def test_case_insensitive_match(self, _mock_win32):
        _setup_enum_windows(_mock_win32, [(100, "HOUDINI 20.5", True)])
        _mock_win32.GetWindowRect.return_value = (0, 0, 1920, 1080)

        from snap.windows import find_window
        hwnd, title, rect = find_window("houdini")
        assert hwnd == 100

    def test_no_match_raises(self, _mock_win32):
        _setup_enum_windows(_mock_win32, [(100, "Notepad", True)])

        from snap.windows import find_window
        with pytest.raises(SystemExit) as exc_info:
            find_window("TouchDesigner")
        assert exc_info.value.code == 1

    def test_multiple_matches_raises(self, _mock_win32):
        _setup_enum_windows(_mock_win32, [
            (100, "TouchDesigner - p1.toe", True),
            (200, "TouchDesigner - p2.toe", True),
        ])

        from snap.windows import find_window
        with pytest.raises(SystemExit) as exc_info:
            find_window("TouchDesigner")
        assert exc_info.value.code == 4

    def test_ignores_invisible_windows(self, _mock_win32):
        def enum_side_effect(callback, _):
            # First window: invisible
            _mock_win32.IsWindowVisible.return_value = False
            _mock_win32.GetWindowText.return_value = "TouchDesigner - hidden"
            callback(100, None)
            # Second window: visible
            _mock_win32.IsWindowVisible.return_value = True
            _mock_win32.GetWindowText.return_value = "TouchDesigner - visible"
            callback(200, None)
        _mock_win32.EnumWindows.side_effect = enum_side_effect
        _mock_win32.GetWindowRect.return_value = (0, 0, 1920, 1080)

        from snap.windows import find_window
        hwnd, title, rect = find_window("TouchDesigner")
        assert hwnd == 200


class TestFindWindowByHwnd:
    def test_valid_hwnd(self, _mock_win32):
        _mock_win32.IsWindow.return_value = True
        _mock_win32.GetWindowText.return_value = "TouchDesigner"
        _mock_win32.GetWindowRect.return_value = (0, 0, 1920, 1080)

        from snap.windows import find_window_by_hwnd
        hwnd, title, rect = find_window_by_hwnd(12345)
        assert hwnd == 12345
        assert title == "TouchDesigner"

    def test_invalid_hwnd_raises(self, _mock_win32):
        _mock_win32.IsWindow.return_value = False

        from snap.windows import find_window_by_hwnd
        with pytest.raises(SystemExit) as exc_info:
            find_window_by_hwnd(99999)
        assert exc_info.value.code == 1


class TestListWindows:
    def test_list_all(self, _mock_win32):
        _setup_enum_windows(_mock_win32, [
            (100, "TouchDesigner - p1.toe", True),
            (200, "Houdini 20.5", True),
        ])
        _mock_win32.GetWindowRect.return_value = (0, 0, 1920, 1080)

        from snap.windows import list_windows
        result = list_windows()
        assert len(result) == 2
        assert result[0]["hwnd"] == 100
        assert result[1]["hwnd"] == 200

    def test_list_with_filter(self, _mock_win32):
        _setup_enum_windows(_mock_win32, [
            (100, "TouchDesigner - p1.toe", True),
            (200, "Houdini 20.5", True),
        ])
        _mock_win32.GetWindowRect.return_value = (0, 0, 1920, 1080)

        from snap.windows import list_windows
        result = list_windows(filter_str="Touch")
        assert len(result) == 1
        assert result[0]["hwnd"] == 100

    def test_skips_a_window_that_closed_meanwhile(self, _mock_win32):
        _mock_win32.error = type("error", (Exception,), {})
        _setup_enum_windows(_mock_win32, [(100, "Popup", True), (200, "Houdini", True)])
        _mock_win32.GetWindowRect.side_effect = [_mock_win32.error(), (0, 0, 10, 10)]

        from snap.windows import list_windows
        assert [(w["index"], w["hwnd"]) for w in list_windows()] == [(0, 200)]


def test_control_characters_of_a_title_do_not_reach_the_terminal(_mock_win32, capsys):
    _setup_enum_windows(_mock_win32, [
        (100, "Проект\x1b[31m\n  [9] hwnd=1", True), (200, "Проект \u202e2", True)])

    from snap.windows import find_window
    with pytest.raises(SystemExit):
        find_window("проект")
    err = capsys.readouterr().err
    assert "Проект\\x1b[31m\\n  [9] hwnd=1\n" in err and "\\u202e2" in err
    assert "\x1b" not in err and "\u202e" not in err
