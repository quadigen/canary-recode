#!/usr/bin/env python3
import os
from pathlib import Path
import shutil
import sys


def main() -> int:
    if sys.platform != "linux":
        print("This launcher requires Linux network namespaces.", file=sys.stderr)
        return 2

    wrapper = shutil.which("bwrap")
    if wrapper is None:
        print("bubblewrap (bwrap) is required to isolate Kinemium's network.", file=sys.stderr)
        return 2

    executable = Path(__file__).resolve().parents[1] / "build" / "kinemium"
    if not executable.is_file() or not os.access(executable, os.X_OK):
        print(f"Kinemium executable is unavailable: {executable}", file=sys.stderr)
        return 2

    env = os.environ.copy()
    env.setdefault("KINE_VULKAN_PRESENT", "fifo")
    command = [
        wrapper,
        "--unshare-net",
        "--die-with-parent",
        "--bind", "/", "/",
        "--dev-bind", "/dev", "/dev",
        "--proc", "/proc",
        "--",
        str(executable),
        "--no-update",
        *sys.argv[1:],
    ]
    os.execvpe(wrapper, command, env)


if __name__ == "__main__":
    raise SystemExit(main())
