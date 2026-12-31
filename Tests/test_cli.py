"""CLI integration tests via subprocess."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

PYTHON = sys.executable


def run_snap(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [PYTHON, "-m", "snap", *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=10,
    )


def test_broken_character_in_a_title_stays_valid_json(capfdbinary):
    from snap.__main__ import _print_json

    _print_json([{"title": "Окно \ud800"}])
    out = capfdbinary.readouterr().out
    assert "Окно".encode() in out
    assert json.loads(out) == [{"title": "Окно \ud800"}]


class TestListCommand:
    def test_list_returns_json_array(self):
        result = run_snap("list")
        assert result.returncode == 0
        data = json.loads(result.stdout)
        assert isinstance(data, list)
        assert len(data) > 0
        assert "hwnd" in data[0]
        assert "title" in data[0]
        assert "rect" in data[0]

    def test_list_filter_narrows_results(self):
        result = run_snap("list", "--filter", "zzz_nonexistent_window_zzz")
        assert result.returncode == 0
        data = json.loads(result.stdout)
        assert len(data) == 0


class TestCaptureCommand:
    def test_capture_screen_saves_file(self, tmp_path):
        out = str(tmp_path / "test.png")
        result = run_snap("capture", "--screen", "-o", out, "--ttl", "0")
        assert result.returncode == 0
        assert Path(out).exists()
        assert out in result.stdout

    def test_capture_screen_json_output(self, tmp_path):
        out = str(tmp_path / "test.png")
        result = run_snap("capture", "--screen", "-o", out, "--json", "--ttl", "0")
        assert result.returncode == 0
        data = json.loads(result.stdout)
        assert "path" in data
        assert "width" in data
        assert "height" in data

    def test_capture_window_not_found(self):
        result = run_snap("capture", "--title", "zzz_nonexistent_window_zzz")
        assert result.returncode == 1


class TestNoArgs:
    def test_no_subcommand_shows_help(self):
        result = run_snap()
        has_usage = "usage" in result.stdout.lower() or "usage" in result.stderr.lower()
        assert result.returncode != 0 or has_usage

    def test_capture_refuses_screen_together_with_a_window(self, tmp_path):
        out = tmp_path / "test.png"
        for window in (["--title", "App"], ["--hwnd", "1"]):
            result = run_snap("capture", "--screen", *window, "-o", str(out))
            assert result.returncode == 2
            assert "not allowed with" in result.stderr
        assert not out.exists()
