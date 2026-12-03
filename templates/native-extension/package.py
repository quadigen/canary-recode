#!/usr/bin/env python3
"""Package the native extension template into a Kinemium extension ZIP."""

from __future__ import annotations

import argparse
import json
import sys
import zipfile
from pathlib import Path


HERE = Path(__file__).resolve().parent
MANIFEST_PATH = HERE / "extension.json"
DEFAULT_NATIVE_DIR = HERE / "build" / "native"
DEFAULT_OUTPUT = HERE / "dist" / "hello-kinemium-extension.zip"

PLATFORM_SUFFIXES = {
    "windows": ".dll",
    "macos": ".dylib",
    "linux": ".so",
}


def main() -> int:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    if manifest.get("schemaVersion") != 1 or manifest.get("type") != "native-plugin":
        raise SystemExit("extension.json must use schemaVersion=1 and type=native-plugin")

    libraries = manifest.get("libraries")
    if not isinstance(libraries, dict):
        raise SystemExit("extension.json must define a libraries object")

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--windows", type=Path, help="Windows DLL to include")
    parser.add_argument("--macos", type=Path, help="macOS dylib to include")
    parser.add_argument("--linux", type=Path, help="Linux shared library to include")
    parser.add_argument(
        "--allow-missing-platforms",
        action="store_true",
        help="Create a development-only ZIP when some desktop binaries are missing",
    )
    args = parser.parse_args()

    sources = {
        "windows": args.windows,
        "macos": args.macos,
        "linux": args.linux,
    }
    included: list[tuple[str, Path]] = []
    missing: list[str] = []

    for platform, override in sources.items():
        archive_path = libraries.get(platform)
        if not isinstance(archive_path, str) or not archive_path.startswith("native/"):
            raise SystemExit(f"extension.json has an invalid libraries.{platform} path")

        source = override or (DEFAULT_NATIVE_DIR / Path(archive_path).name)
        if not source.is_file():
            missing.append(f"{platform}: {source}")
            continue

        expected_suffix = PLATFORM_SUFFIXES[platform]
        if source.suffix.lower() != expected_suffix:
            raise SystemExit(
                f"{platform} binary must use the {expected_suffix} extension: {source}"
            )
        included.append((archive_path, source))

    if missing and not args.allow_missing_platforms:
        details = "\n".join(f"  - {item}" for item in missing)
        raise SystemExit(
            "Missing desktop platform binaries. Build or pass all three files:\n" + details
        )
    if not included:
        raise SystemExit("No native libraries were found; refusing to create an empty extension")

    for item in missing:
        print(f"WARNING: omitting {item}", file=sys.stderr)

    output = args.output.expanduser().resolve()
    output.parent.mkdir(parents=True, exist_ok=True)

    with zipfile.ZipFile(
        output, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6
    ) as archive:
        archive.write(MANIFEST_PATH, "extension.json")
        for archive_path, source in included:
            archive.write(source, archive_path)

    with zipfile.ZipFile(output, "r") as archive:
        names = set(archive.namelist())
        required = {"extension.json", *(archive_path for archive_path, _ in included)}
        if not required.issubset(names):
            raise SystemExit("ZIP verification failed: an expected entry is missing")

    print(f"Created {output}")
    print("Included libraries:")
    for archive_path, source in included:
        print(f"  {archive_path} <- {source}")
    if missing:
        print("Development-only archive: it is missing one or more desktop platform binaries.")
    else:
        print("All desktop platform binaries are present.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
