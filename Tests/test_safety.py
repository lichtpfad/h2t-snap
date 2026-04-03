"""Tests for --dry-run and --safe-zone safety features."""

from __future__ import annotations

import argparse
import json
import sys
from io import BytesIO
from unittest.mock import MagicMock, patch

import pytest


@pytest.fixture(autouse=True)
def _mock_win32(monkeypatch):
    """Mock win32 modules so snap.interact can import on macOS/Linux."""
    for mod in ("win32gui", "win32api", "win32con"):
        monkeypatch.setitem(sys.modules, mod, MagicMock())
    monkeypatch.delitem(sys.modules, "snap.interact", raising=False)
    monkeypatch.delitem(sys.modules, "snap.windows", raising=False)


class TestParseSafeZone:
    def test_valid_zone(self):
        from snap.__main__ import _parse_safe_zone
        assert _parse_safe_zone("0,50,800,600") == (0, 50, 800, 600)

    def test_with_whitespace(self):
        from snap.__main__ import _parse_safe_zone
        assert _parse_safe_zone("0, 50, 800, 600") == (0, 50, 800, 600)

    def test_too_few_parts(self):
        from snap.__main__ import _parse_safe_zone
        with pytest.raises(SystemExit) as exc:
            _parse_safe_zone("0,50,800")
        assert exc.value.code == 3

    def test_non_numeric(self):
        from snap.__main__ import _parse_safe_zone
        with pytest.raises(SystemExit) as exc:
            _parse_safe_zone("a,b,c,d")
        assert exc.value.code == 3


class TestValidateSafeZone:
    def _make_args(self, x, y, safe_zone=None):
        return argparse.Namespace(x=x, y=y, safe_zone=safe_zone)

    def test_inside_zone(self):
        from snap.__main__ import _validate_safe_zone
        args = self._make_args(100, 100, "0,0,200,200")
        _validate_safe_zone(args)  # should not raise

    def test_on_edge(self):
        from snap.__main__ import _validate_safe_zone
        args = self._make_args(0, 0, "0,0,200,200")
        _validate_safe_zone(args)  # should not raise

    def test_outside_zone(self):
        from snap.__main__ import _validate_safe_zone
        args = self._make_args(300, 100, "0,0,200,200")
        with pytest.raises(SystemExit) as exc:
            _validate_safe_zone(args)
        assert exc.value.code == 3

    def test_no_zone_passes(self):
        from snap.__main__ import _validate_safe_zone
        args = self._make_args(9999, 9999, None)
        _validate_safe_zone(args)  # should not raise


class TestHandleDryRun:
    def test_dry_run_outputs_json(self):
        from snap.__main__ import _handle_dry_run
        args = argparse.Namespace(x=50, y=30, dry_run=True)
        buf = BytesIO()
        with patch("sys.stdout", new=MagicMock(buffer=buf)):
            result = _handle_dry_run(args, "click", 12345, "MyWindow")
        assert result is True
        output = buf.getvalue().decode("utf-8")
        data = json.loads(output)
        assert data["dry_run"] is True
        assert data["action"] == "click"
        assert data["window_relative"] == {"x": 50, "y": 30}
        assert data["hwnd"] == 12345

    def test_no_dry_run_returns_false(self):
        from snap.__main__ import _handle_dry_run
        args = argparse.Namespace(x=50, y=30, dry_run=False)
        result = _handle_dry_run(args, "click", 12345, "MyWindow")
        assert result is False
