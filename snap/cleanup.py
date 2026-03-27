"""TTL-based cleanup of old screenshot files."""

from __future__ import annotations

import time
from pathlib import Path

IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".bmp"}


def cleanup_old(directory: Path, ttl_minutes: int) -> int:
    """Delete image files older than ttl_minutes. Returns count of deleted files.

    If ttl_minutes is 0 or directory doesn't exist, does nothing.
    """
    if ttl_minutes <= 0:
        return 0
    if not directory.exists():
        return 0

    cutoff = time.time() - (ttl_minutes * 60)
    deleted = 0

    for f in directory.iterdir():
        if f.is_file() and f.suffix.lower() in IMAGE_EXTENSIONS:
            if f.stat().st_mtime < cutoff:
                f.unlink()
                deleted += 1

    return deleted
