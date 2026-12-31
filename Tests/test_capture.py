"""Tests for screenshot capture functions."""

from __future__ import annotations

import os
import tempfile
from pathlib import Path
from unittest.mock import MagicMock, patch

import pytest
from PIL import Image


def _make_test_image(w: int = 100, h: int = 50) -> Image.Image:
    return Image.new("RGB", (w, h), color=(255, 0, 0))


class TestCaptureWindow:
    @patch("snap.capture.win32ui")
    @patch("snap.capture.win32gui")
    @patch("snap.capture.windll")
    def test_printwindow_returns_image(self, mock_windll, mock_win32gui, mock_win32ui):
        mock_win32gui.IsIconic.return_value = False
        mock_win32gui.GetClientRect.return_value = (0, 0, 100, 50)
        mock_win32gui.GetWindowDC.return_value = 1

        mock_dc = MagicMock()
        mock_win32ui.CreateDCFromHandle.return_value = mock_dc
        mock_save_dc = MagicMock()
        mock_dc.CreateCompatibleDC.return_value = mock_save_dc

        mock_bitmap = MagicMock()
        mock_win32ui.CreateBitmap.return_value = mock_bitmap
        mock_bitmap.GetInfo.return_value = {"bmWidth": 100, "bmHeight": 50}
        mock_bitmap.GetBitmapBits.return_value = b"\xff\x00\x00\xff" * (100 * 50)

        from snap.capture import capture_window
        img = capture_window(12345, foreground=False)
        assert isinstance(img, Image.Image)
        assert img.size == (100, 50)

    @patch("snap.capture.win32gui")
    def test_minimized_window_exits_2(self, mock_win32gui, capsys):
        from snap.capture import capture_window

        mock_win32gui.IsIconic.return_value = True
        with pytest.raises(SystemExit) as e:
            capture_window(123)
        assert e.value.code == 2
        assert "h2t-snap restore" in capsys.readouterr().err


class TestCaptureScreen:
    @patch("snap.capture.mss")
    def test_screen_capture_returns_image(self, mock_mss_module):
        mock_sct = MagicMock()
        mock_mss_module.mss.return_value.__enter__ = MagicMock(return_value=mock_sct)
        mock_mss_module.mss.return_value.__exit__ = MagicMock(return_value=False)
        mock_sct.monitors = [
            {},  # virtual screen
            {"left": 0, "top": 0, "width": 1920, "height": 1080},
        ]
        mock_shot = MagicMock()
        mock_shot.size = (1920, 1080)
        mock_shot.bgra = b"\xff\x00\x00\xff" * (1920 * 1080)
        mock_sct.grab.return_value = mock_shot

        from snap.capture import capture_screen
        img = capture_screen(monitor=1)
        assert isinstance(img, Image.Image)


class TestSaveImage:
    def test_saves_to_custom_path(self):
        from snap.capture import save_image
        img = _make_test_image()
        with tempfile.TemporaryDirectory() as tmpdir:
            out = Path(tmpdir) / "test.png"
            result = save_image(img, output=str(out))
            assert Path(result).exists()
            # Compare resolved paths: Windows may give the temp dir as an 8.3 short name.
            assert Path(result) == out.resolve()

    def test_saves_to_default_temp_dir(self):
        from snap.capture import save_image
        img = _make_test_image()
        result = save_image(img)
        assert Path(result).exists()
        assert "h2t-snap" in result
        # Cleanup
        os.unlink(result)

    def test_filename_contains_timestamp(self):
        from snap.capture import save_image
        img = _make_test_image()
        result = save_image(img)
        assert "snap_" in Path(result).name
        os.unlink(result)
