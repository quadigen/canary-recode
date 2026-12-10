#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MANIFEST = HERE / "extension.json"
DEFAULT_NATIVE = ROOT / "build" / "roblox-porter-extension" / "native"


def main() -> int:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    parser = argparse.ArgumentParser(description="Package the Kinemium Roblox Porter extension.")
    parser.add_argument("--output", type=Path, default=ROOT / "build" / "kinemium-roblox-porter.zip")
    parser.add_argument("--windows", type=Path)
    parser.add_argument("--macos", type=Path)
    parser.add_argument("--linux", type=Path)
    parser.add_argument("--allow-missing-platforms", action="store_true")
    args = parser.parse_args()
    sources = {"windows": args.windows, "macos": args.macos, "linux": args.linux}
    suffixes = {"windows": ".dll", "macos": ".dylib", "linux": ".so"}
    included = []
    missing = []
    for platform, source in sources.items():
        archive_path = manifest["libraries"][platform]
        source = source or DEFAULT_NATIVE / Path(archive_path).name
        if not source.is_file():
            missing.append(f"{platform}: {source}")
            continue
        if source.suffix.lower() != suffixes[platform]:
            raise SystemExit(f"{platform} library must end in {suffixes[platform]}: {source}")
        included.append((archive_path, source))
    if missing and not args.allow_missing_platforms:
        raise SystemExit("Missing platform libraries:\n" + "\n".join(f"  - {item}" for item in missing))
    if not included:
        raise SystemExit("No native extension libraries found.")
    output = args.output.expanduser().resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        archive.write(MANIFEST, "extension.json")
        for name, source in included:
            archive.write(source, name)
    with zipfile.ZipFile(output) as archive:
        names = set(archive.namelist())
        if "extension.json" not in names or any(name not in names for name, _ in included):
            raise SystemExit("ZIP verification failed.")
    print(f"Created {output}")
    for name, source in included:
        print(f"  {name} <- {source}")
    for item in missing:
        print(f"WARNING: omitted {item}")
    if missing:
        print("Development-only archive; not a complete cross-platform release.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
