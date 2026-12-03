#!/usr/bin/env python3
"""Package the Native GUI example as a NativePluginLoader extension ZIP."""

from __future__ import annotations

import argparse
import json
import sys
import zipfile
from pathlib import Path


HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parents[2]
MANIFEST_PATH = HERE / "extension.json"
DEFAULT_NATIVE_DIR = REPO_ROOT / "build" / "sdk-example" / "native"


def main() -> int:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    if manifest.get("schemaVersion") != 1 or manifest.get("type") != "native-plugin":
        raise SystemExit("extension.json must use schemaVersion=1 and type=native-plugin")

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path,
                        default=REPO_ROOT / "build" / "kinemium-native-gui-example.zip")
    parser.add_argument("--windows", type=Path)
    parser.add_argument("--macos", type=Path)
    parser.add_argument("--linux", type=Path)
    parser.add_argument("--allow-missing-platforms", action="store_true",
                        help="Create a development ZIP even if some platform libraries are absent")
    args = parser.parse_args()

    platform_args = {
        "windows": args.windows,
        "macos": args.macos,
        "linux": args.linux,
    }
    included: list[tuple[str, Path]] = []
    missing: list[str] = []

    for platform, source in platform_args.items():
        archive_path = manifest["libraries"][platform]
        if source is None:
            source = DEFAULT_NATIVE_DIR / Path(archive_path).name
        if not source.is_file():
            missing.append(f"{platform}: {source}")
            continue
        expected_suffix = {
            "windows": ".dll",
            "macos": ".dylib",
            "linux": ".so",
        }[platform]
        if source.suffix.lower() != expected_suffix:
            raise SystemExit(
                f"{platform} library must end in {expected_suffix}: {source}"
            )
        included.append((archive_path, source))

    if missing and not args.allow_missing_platforms:
        details = "\n".join(f"  - {item}" for item in missing)
        raise SystemExit(
            "Missing platform libraries; build or pass all three binaries:\n" + details
        )
    if not included:
        raise SystemExit("No native libraries were found; refusing to create an empty extension")

    for item in missing:
        print(f"WARNING: omitting {item}", file=sys.stderr)

    output = args.output.expanduser().resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED,
                         compresslevel=6) as archive:
        archive.write(MANIFEST_PATH, "extension.json")
        for archive_name, source in included:
            archive.write(source, archive_name)

    with zipfile.ZipFile(output, "r") as archive:
        names = set(archive.namelist())
        required = {"extension.json", *(path for path, _ in included)}
        if not required.issubset(names):
            raise SystemExit("ZIP verification failed: one or more entries are missing")

    print(f"Created {output}")
    print("Included libraries:")
    for archive_name, source in included:
        print(f"  {archive_name} <- {source}")
    if missing:
        print("This is a development-only archive, not a complete Marketplace release.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
