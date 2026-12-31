"""Tests for TTL-based file cleanup."""

from __future__ import annotations

import _winapi
import os
import time
from pathlib import Path

from snap.cleanup import cleanup_old


def _old(path: Path) -> Path:
    path.write_text("x")
    os.utime(path, (time.time() - 3600,) * 2)
    return path


class TestCleanup:
    def test_deletes_old_files(self, tmp_path):
        old_file = tmp_path / "snap_old.png"
        old_file.write_text("old")
        old_time = time.time() - 3600
        os.utime(old_file, (old_time, old_time))

        deleted = cleanup_old(tmp_path, ttl_minutes=30)
        assert deleted == 1
        assert not old_file.exists()

    def test_keeps_recent_files(self, tmp_path):
        new_file = tmp_path / "snap_new.png"
        new_file.write_text("new")

        deleted = cleanup_old(tmp_path, ttl_minutes=30)
        assert deleted == 0
        assert new_file.exists()

    def test_ttl_zero_skips_cleanup(self, tmp_path):
        old_file = tmp_path / "snap_old.png"
        old_file.write_text("old")
        old_time = time.time() - 3600
        os.utime(old_file, (old_time, old_time))

        deleted = cleanup_old(tmp_path, ttl_minutes=0)
        assert deleted == 0
        assert old_file.exists()

    def test_nonexistent_dir_no_error(self):
        deleted = cleanup_old(Path("/nonexistent/path"), ttl_minutes=30)
        assert deleted == 0

    def test_only_deletes_pictures(self, tmp_path):
        old_png = tmp_path / "snap_old.png"
        old_txt = tmp_path / "snap_notes.txt"
        old_png.write_text("img")
        old_txt.write_text("notes")
        old_time = time.time() - 3600
        os.utime(old_png, (old_time, old_time))
        os.utime(old_txt, (old_time, old_time))

        deleted = cleanup_old(tmp_path, ttl_minutes=30)
        assert deleted == 1
        assert not old_png.exists()
        assert old_txt.exists()

    def test_keeps_pictures_that_are_not_its_own(self, tmp_path):
        kept = [_old(tmp_path / name) for name in ("mine.png", "snap_1.jpg", "photo.bmp")]
        (tmp_path / "snap_folder.png").mkdir()
        os.utime(tmp_path / "snap_folder.png", (time.time() - 3600,) * 2)
        assert cleanup_old(tmp_path, ttl_minutes=30) == 0
        assert all(f.exists() for f in kept) and (tmp_path / "snap_folder.png").exists()

    def test_does_not_follow_a_junction(self, tmp_path):
        target = tmp_path / "photos"
        target.mkdir()
        photo = _old(target / "snap_holiday.png")
        _winapi.CreateJunction(str(target), str(tmp_path / "h2t-snap"))
        assert cleanup_old(tmp_path / "h2t-snap", ttl_minutes=30) == 0
        assert photo.exists()

    def test_skips_a_busy_file(self, tmp_path):
        busy, other = _old(tmp_path / "snap_1.png"), _old(tmp_path / "snap_2.png")
        with busy.open():  # Python opens files without delete sharing
            assert cleanup_old(tmp_path, ttl_minutes=30) == 1
        assert busy.exists() and not other.exists()

    def test_skips_a_file_that_another_capture_has_deleted(self, tmp_path, monkeypatch):
        gone, other = tmp_path / "snap_0.png", _old(tmp_path / "snap_1.png")
        monkeypatch.setattr(Path, "glob", lambda *_: iter([gone, other]))
        assert cleanup_old(tmp_path, ttl_minutes=30) == 1
