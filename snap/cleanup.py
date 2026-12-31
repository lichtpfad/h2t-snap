"""TTL-based cleanup of old screenshot files."""

from __future__ import annotations

import stat
import time
from pathlib import Path


def cleanup_old(directory: Path, ttl_minutes: int) -> int:
    """Delete own screenshots (snap_*.png) older than ttl_minutes. Returns the count.

    Does nothing if ttl_minutes is 0, or if the directory does not exist or is a link or a
    junction: the files behind it belong to somebody else. A file that is busy or already
    gone is skipped.
    """
    if ttl_minutes <= 0:
        return 0
    if not directory.exists():
        return 0
    if directory.lstat().st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
        return 0

    cutoff = time.time() - (ttl_minutes * 60)
    deleted = 0

    for f in directory.glob("snap_*.png"):
        try:
            info = f.lstat()
            if stat.S_ISREG(info.st_mode) and info.st_mtime < cutoff:
                f.unlink()
                deleted += 1
        except OSError:
            continue

    return deleted
