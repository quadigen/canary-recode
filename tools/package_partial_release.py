#!/usr/bin/env python3
import argparse
import os
from pathlib import Path
import shutil
import sys
import tempfile
import zipfile

PLATFORMS = (
    ("windows_x86-64", "windows", "x86_64", ".exe", ".dll"),
    ("linux_x86-64", "linux", "x86_64", "", ".so"),
    ("linux_arm64", "linux", "arm64", "", ".so"),
    ("macos_arm64", "macos", "arm64", "", ".dylib"),
    ("macos_x86-64", "macos", "x86_64", "", ".dylib"),
)


def add_platform(src: Path, destination: Path, os_name: str, arch: str, extension: str, library_ext: str):
    executable = "kinemium" + extension
    variants = (
        ("", executable),
        ("-server", f"kinemium-server-{os_name}-{arch}{extension}"),
        ("-client", f"kinemium-client-{os_name}-{arch}{extension}"),
    )
    libraries = [p for p in src.iterdir() if p.is_file() and
                 (p.suffix == library_ext or (library_ext == ".so" and ".so." in p.name))]
    if not src.joinpath(executable).is_file() or not libraries:
        return []
    for _, name in variants:
        if not src.joinpath(name).is_file() or src.joinpath(name).stat().st_size == 0:
            return []
    output = []
    for variant, name in variants:
        asset_extension = extension if variant else ""
        target = destination / f"kinemium{variant}-{os_name}-{arch}{asset_extension}.zip"
        with zipfile.ZipFile(target, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
            archive.write(src / name, name)
            for library in libraries:
                archive.write(library, library.name)
        output.append(target)
    return output


def package(source: Path, output: Path, commit: str, ref: str):
    output.mkdir(parents=True, exist_ok=True)
    produced = []
    available = []
    for folder, os_name, arch, extension, library_ext in PLATFORMS:
        src = source / folder
        if not src.is_dir():
            print(f"Skipping {folder}: no successful artifact")
            continue
        platform_files = add_platform(src, output, os_name, arch, extension, library_ext)
        if not platform_files:
            print(f"Skipping {folder}: incomplete executable/runtime bundle")
            continue
        produced.extend(platform_files)
        available.append(folder)
    for arch, folder in (("x86_64", "linux_x86-64-packages"), ("arm64", "linux_arm64-packages")):
        for extension, label in (("AppImage", "AppImage"), ("flatpak", "Flatpak")):
            package_file = source / folder / f"kinemium-linux-{arch}.{extension}"
            if package_file.is_file() and package_file.stat().st_size:
                produced.append(Path(shutil.copy2(package_file, output / package_file.name)))
                available.append(f"Linux {arch} {label}")
    web = source / "web"
    if web.is_dir() and (web / "kinemium_engine.wasm").is_file():
        target = output / "kinemium-web.zip"
        with zipfile.ZipFile(target, "w", compression=zipfile.ZIP_DEFLATED) as z:
            for item in web.rglob("*"):
                if item.is_file():
                    z.write(item, item.relative_to(web))
        produced.append(target)
        available.append("web")
                                                                             
                                                         
    web_client = source / "web-client"
    if web_client.is_dir() and (web_client / "kinemium_engine.wasm").is_file():
        folder = "kinemium-client-web-wasm32"
        target = output / f"{folder}.zip"
        with zipfile.ZipFile(target, "w", compression=zipfile.ZIP_DEFLATED) as z:
            for item in sorted(web_client.rglob("*")):
                if item.is_file():
                    z.write(item, f"{folder}/{item.relative_to(web_client).as_posix()}")
        produced.append(target)
        available.append("web export template")
    apk = source / "android" / "app-debug.apk"
    if apk.is_file() and apk.stat().st_size:
        target = output / "kinemium-android.apk"
        shutil.copy2(apk, target)
        produced.append(target)
        available.append("android")
                                                                                
        template = output / "kinemium-client-android-universal.apk"
        shutil.copy2(apk, template)
        produced.append(template)
    lines = [
        f"Build from commit `{commit}`.",
        "",
        f"Workflow: https://github.com/quadigen/canary-recode/actions/runs/{os.environ.get('GITHUB_RUN_ID', 'unknown')}",
        "",
        "This release includes only platforms that produced valid binaries.",
        "",
    ]
    lines += [f"- {platform}" for platform in available]
    (output / "notes.md").write_text("\n".join(lines) + "\n")
    print("Prepared", len(produced), "assets for", len(available), "platforms")
    return produced


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=Path("release"))
    parser.add_argument("--output", type=Path, default=Path("release/archives"))
    parser.add_argument("--commit", required=True)
    parser.add_argument("--ref", default="master")
    args = parser.parse_args()
    output = package(args.source, args.output, args.commit, args.ref)
    if not output:
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
