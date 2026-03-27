"""Tests for TTL-based file cleanup."""

from __future__ import annotations

import os
import time
from pathlib import Path

import pytest


class TestCleanup:
    def test_deletes_old_files(self, tmp_path):
        old_file = tmp_path / "old.png"
        old_file.write_text("old")
        old_time = time.time() - 3600
        os.utime(old_file, (old_time, old_time))

        from snap.cleanup import cleanup_old
        deleted = cleanup_old(tmp_path, ttl_minutes=30)
        assert deleted == 1
        assert not old_file.exists()

    def test_keeps_recent_files(self, tmp_path):
        new_file = tmp_path / "new.png"
        new_file.write_text("new")

        from snap.cleanup import cleanup_old
        deleted = cleanup_old(tmp_path, ttl_minutes=30)
        assert deleted == 0
        assert new_file.exists()

    def test_ttl_zero_skips_cleanup(self, tmp_path):
        old_file = tmp_path / "old.png"
        old_file.write_text("old")
        old_time = time.time() - 3600
        os.utime(old_file, (old_time, old_time))

        from snap.cleanup import cleanup_old
        deleted = cleanup_old(tmp_path, ttl_minutes=0)
        assert deleted == 0
        assert old_file.exists()

    def test_nonexistent_dir_no_error(self):
        from snap.cleanup import cleanup_old
        deleted = cleanup_old(Path("/nonexistent/path"), ttl_minutes=30)
        assert deleted == 0

    def test_only_deletes_image_files(self, tmp_path):
        old_png = tmp_path / "old.png"
        old_txt = tmp_path / "notes.txt"
        old_png.write_text("img")
        old_txt.write_text("notes")
        old_time = time.time() - 3600
        os.utime(old_png, (old_time, old_time))
        os.utime(old_txt, (old_time, old_time))

        from snap.cleanup import cleanup_old
        deleted = cleanup_old(tmp_path, ttl_minutes=30)
        assert deleted == 1
        assert not old_png.exists()
        assert old_txt.exists()
