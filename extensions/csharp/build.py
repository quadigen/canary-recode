#!/usr/bin/env python3
"""Build the C# extension and package it as a Kinemium extension ZIP."""

from __future__ import annotations

import argparse
import json
import os
import platform
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
DOTNET_VERSION = "10.0.14"
RIDS = {"windows": "win-x64", "macos": "osx-arm64", "linux": "linux-x64"}
HOST = {"Windows": "windows", "Darwin": "macos", "Linux": "linux"}[platform.system()]
UNUSED = ("createdump", "libclrgc", "clrgc",
          "libclrgcexp", "clrgcexp", "Microsoft.DiaSymReader", "libcoreclrtraceptprovider")


def run(*command: str, env: dict[str, str] | None = None) -> str:
    result = subprocess.run(command, text=True, capture_output=True, env=env)
    if result.returncode != 0:
        raise SystemExit(f"{' '.join(command)}\n{result.stdout}{result.stderr}")
    return result.stdout


def replace_folder(folder: Path) -> Path:
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    return folder


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work", type=Path, default=HERE / "build", help="Folder for build results")
    parser.add_argument("--output", type=Path, help="ZIP to write")
    parser.add_argument("--platform", action="append", choices=sorted(RIDS), help="Platform to include; repeat for more. All by default")
    parser.add_argument("--library", action="append", default=[], metavar="PLATFORM=PATH", help="Prebuilt native library for another platform")
    parser.add_argument("--no-zip", action="store_true", help="Only prepare the folder")
    args = parser.parse_args()

    work = args.work.resolve()
    stage = work / "extension"
    artifacts = work / "artifacts"
    platforms = args.platform or sorted(RIDS)
    manifest = json.loads((HERE / "extension.json").read_text(encoding="utf-8"))
    libraries = dict(item.split("=", 1) for item in args.library)
    missing = [name for name in platforms if name != HOST and name not in libraries]
    if missing:
        raise SystemExit("Pass --library for: " + ", ".join(missing) + ", or choose platforms with --platform.")

    environment = {**os.environ, "DOTNET_CLI_TELEMETRY_OPTOUT": "1", "DOTNET_NOLOGO": "1"}
    run("dotnet", "build", str(HERE / "managed" / "Kinemium.Compiler"), "-c", "Release", "--artifacts-path", str(artifacts), env=environment)
    run("dotnet", "restore", str(HERE / "managed" / "runtimes.csproj"), "--artifacts-path", str(artifacts),
        f"-p:DotnetVersion={DOTNET_VERSION}", "-p:Rids=" + "%3B".join(RIDS[name] for name in platforms), env=environment)
    packages = Path(run("dotnet", "nuget", "locals", "global-packages", "--list", env=environment).split(":", 1)[1].strip())

    replace_folder(stage)
    shutil.copy2(HERE / "extension.json", stage)
    managed = replace_folder(stage / "managed")
    host = artifacts / "bin" / "Kinemium.Host" / "release"
    for name in ("Kinemium.dll", "Kinemium.xml", "Kinemium.Host.dll", "Kinemium.Host.deps.json", "Kinemium.Host.runtimeconfig.json"):
        shutil.copy2(host / name, managed)
    compiler = replace_folder(stage / "compiler")
    for file in (artifacts / "bin" / "Kinemium.Compiler" / "release").glob("*.dll"):
        if file.name not in ("Kinemium.dll", "Kinemium.Host.dll"):
            shutil.copy2(file, compiler)

    native = stage / "native"
    native.mkdir()
    for name in platforms:
        rid = RIDS[name]
        root = replace_folder(stage / "dotnet" / rid)
        shared = root / "shared" / "Microsoft.NETCore.App" / DOTNET_VERSION
        shared.mkdir(parents=True)
        pack = packages / f"microsoft.netcore.app.runtime.{rid}" / DOTNET_VERSION
        for folder in (pack / "runtimes" / rid / "lib" / "net10.0", pack / "runtimes" / rid / "native"):
            for file in folder.iterdir():
                if not file.is_file() or file.name.split(".so")[0].split(".dylib")[0].removesuffix(".dll").startswith(UNUSED):
                    continue
                if file.suffix in (".a", ".lib", ".h", ".dbg", ".pdb", ".o"):
                    continue
                shutil.copy2(file, root if "hostfxr" in file.name else shared)
        for name_ in ("LICENSE.TXT", "THIRD-PARTY-NOTICES.TXT"):
            if (pack / name_).is_file():
                shutil.copy2(pack / name_, root)
        library = Path(manifest["libraries"][name]).name
        if name in libraries:
            shutil.copy2(libraries[name], native / library)
        else:
            run("cmake", "-S", str(HERE / "native"), "-B", str(work / "native"), "-DCMAKE_BUILD_TYPE=Release")
            run("cmake", "--build", str(work / "native"), "--config", "Release")
            found = [file for file in (work / "native").rglob(library) if file.is_file()]
            shutil.copy2(found[0], native / library)

    print(f"Prepared {stage}")
    if args.no_zip:
        return 0
    output = args.output or work / f"csharp-{manifest['version']}.zip"
    output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for file in sorted(stage.rglob("*")):
            if file.is_file():
                archive.write(file, file.relative_to(stage).as_posix())
    print(f"Created {output} ({output.stat().st_size / 1e6:.0f} MB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
