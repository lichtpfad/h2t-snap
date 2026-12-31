"""CLI integration tests via subprocess."""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

import pytest

PYTHON = sys.executable


def run_snap(*args: str, **env: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [PYTHON, "-m", "snap", *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=10,
        env={**os.environ, **env},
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


    def test_path_with_cyrillic_letters_is_printed(self, tmp_path):
        out = tmp_path / "Снимок.png"
        result = run_snap("capture", "--screen", "-o", str(out), "--ttl", "0",
                          PYTHONIOENCODING="cp1252")
        assert result.returncode == 0
        assert result.stdout.strip() == str(out.resolve())

    def test_error_while_saving_is_a_failed_capture(self, tmp_path):
        result = run_snap("capture", "--screen", "-o", str(tmp_path), "--ttl", "0", "--json")
        assert result.returncode == 2
        assert result.stdout == ""
        assert result.stderr.startswith("Error: ")


def test_unexpected_error_of_an_input_command(monkeypatch, capsys):
    from snap import __main__ as cli

    monkeypatch.setattr(cli, "cmd_hover", lambda _: 1 / 0)
    monkeypatch.setattr("sys.argv", ["h2t-snap", "hover", "--hwnd", "1", "--x", "1", "--y", "1"])
    with pytest.raises(SystemExit) as exc:
        cli.main()
    out, err = capsys.readouterr()
    assert exc.value.code == 3
    assert (out, err) == ("", "Error: ZeroDivisionError: division by zero\n")


class TestNoArgs:
    def test_no_window_is_a_wrong_argument(self):
        result = run_snap("click", "--x", "1", "--y", "1")
        assert result.returncode == 2
        assert "--title or --hwnd required" in result.stderr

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
