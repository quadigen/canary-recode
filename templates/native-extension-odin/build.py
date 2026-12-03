#!/usr/bin/env python3
"""Build the Odin native extension as a Kinemium-loadable shared library."""

from __future__ import annotations

import argparse
import platform
import shutil
import subprocess
import sys
from pathlib import Path


HERE = Path(__file__).resolve().parent
SOURCE = HERE / "src" / "extension.odin"
DEFAULT_OUTPUT_DIR = HERE / "build" / "native"

PLATFORM_PREFIXES = {
    "Windows": "windows",
    "Darwin": "darwin",
    "Linux": "linux",
}
ARCHITECTURES = {
    "x86_64": "amd64",
    "amd64": "amd64",
    "aarch64": "arm64",
    "arm64": "arm64",
}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--odin", default="odin", help="Odin compiler executable")
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR)
    parser.add_argument(
        "--target",
        help="Odin target triple (defaults to the current host architecture and OS)",
    )
    parser.add_argument(
        "--kinemium-library",
        type=Path,
        help="Kinemium SDK import library; required for Windows DLL builds",
    )
    parser.add_argument(
        "--extra-linker-flags",
        default="",
        help="Additional linker arguments passed through to Odin",
    )
    args = parser.parse_args()

    odin = shutil.which(args.odin)
    if odin is None:
        raise SystemExit(f"Odin compiler not found: {args.odin}")

    host = platform.system()
    machine = platform.machine().lower()
    if host not in PLATFORM_PREFIXES and not args.target:
        raise SystemExit(f"Unsupported build host: {host}")
    if machine not in ARCHITECTURES and not args.target:
        raise SystemExit(f"Unsupported build architecture: {machine}")

    default_target = f"{PLATFORM_PREFIXES[host]}_{ARCHITECTURES[machine]}" if host in PLATFORM_PREFIXES and machine in ARCHITECTURES else ""
    target = args.target or default_target
    output_dir = args.output_dir.expanduser().resolve()
    output_dir.mkdir(parents=True, exist_ok=True)

    if target.startswith("windows_"):
        output_name = "kinemium_odin_extension_template.dll"
    elif target.startswith("darwin_"):
        output_name = "libkinemium_odin_extension_template.dylib"
    else:
        output_name = "libkinemium_odin_extension_template.so"

    output_path = output_dir / output_name
    command = [
        odin,
        "build",
        str(SOURCE),
        "-file",
        "-build-mode:shared",
        "-no-entry-point",
        f"-target:{target}",
        f"-out:{output_path}",
    ]

    linker_flags = args.extra_linker_flags.strip()
    if target.startswith("windows_"):
        if args.kinemium_library is None:
            raise SystemExit(
                "Windows builds need --kinemium-library pointing to the "
                "Kinemium SDK import library (.lib)."
            )
        library = args.kinemium_library.expanduser().resolve()
        if not library.is_file():
            raise SystemExit(f"Kinemium import library does not exist: {library}")
        linker_flags = (linker_flags + " " + str(library)).strip()
    elif target.startswith("darwin_"):
        linker_flags = (linker_flags + " -undefined dynamic_lookup").strip()

    if linker_flags:
        command.append(f"-extra-linker-flags:{linker_flags}")

    print("Building:", output_path)
    print("Target:", target)
    subprocess.run(command, cwd=HERE, check=True)

    if not output_path.is_file():
        raise SystemExit(f"Odin reported success but did not create {output_path}")

    print(f"Built {output_path}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except subprocess.CalledProcessError as exc:
        raise SystemExit(exc.returncode)
