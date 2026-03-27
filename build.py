"""Build h2t-snap.exe with PyInstaller."""

import subprocess
import sys
from pathlib import Path


def build():
    dist = Path("dist")
    cmd = [
        sys.executable,
        "-m",
        "PyInstaller",
        "--onefile",
        "--name",
        "h2t-snap",
        "--console",
        "--clean",
        "snap/__main__.py",
    ]
    print(f"Running: {' '.join(cmd)}")
    result = subprocess.run(cmd, check=True)
    exe = dist / "h2t-snap.exe"
    if exe.exists():
        size_mb = exe.stat().st_size / (1024 * 1024)
        print(f"\nBuild successful: {exe} ({size_mb:.1f} MB)")
    else:
        print("Build failed: exe not found", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    build()
