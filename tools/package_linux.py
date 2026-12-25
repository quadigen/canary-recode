#!/usr/bin/env python3
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import urllib.request

APP_ID = "com.quadigen.Kinemium"
GNOME_VERSION = "51"
TEMPLATES = Path(__file__).resolve().parents[1] / "packaging" / "linux"
FLATPAK_ARCH = {"x86_64": "x86_64", "arm64": "aarch64"}
HOST_LIBRARIES = ("libssl.so", "libcrypto.so", "libvulkan.so", "libatomic.so")
APPIMAGETOOL_URL = "https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-{}.AppImage"
RUNTIME_URL = "https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-{}"
APPIMAGETOOL_SHA256 = {
    "x86_64": "ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0",
    "aarch64": "f0837e7448a0c1e4e650a93bb3e85802546e60654ef287576f46c71c126a9158",
}
RUNTIME_SHA256 = {
    "x86_64": "2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d",
    "aarch64": "00cbdfcf917cc6c0ff6d3347d59e0ca1f7f45a6df1a428a0d6d8a78664d87444",
}
FLATPAK_PERMISSIONS = (
    "--share=network",
    "--share=ipc",
    "--socket=wayland",
    "--socket=fallback-x11",
    "--socket=pulseaudio",
    "--device=all",
    "--allow=devel",
    "--filesystem=home",
    "--filesystem=xdg-run/discord-ipc-0",
    "--filesystem=xdg-run/app/com.discordapp.Discord:create",
    "--talk-name=org.freedesktop.Flatpak",
    f"--env=SDL_APP_ID={APP_ID}",
)


def run(*args: str | Path, env: dict[str, str] | None = None) -> None:
    subprocess.run([str(arg) for arg in args], check=True, env=env)


def render(name: str, target: Path, **values: str) -> None:
    text = (TEMPLATES / name).read_text()
    for key, value in values.items():
        text = text.replace(f"@{key}@", value)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text)


def copy(source: Path, target: Path, mode: int = 0o644) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)
    target.chmod(mode)


def is_library(path: Path) -> bool:
    return path.is_file() and (path.suffix == ".so" or ".so." in path.name)


def stage(source: Path, prefix: Path, version: str, date: str, wm_class: str) -> None:
    if not (source / "kinemium").is_file():
        raise SystemExit(f"no kinemium executable in {source}")
    engine = prefix / "lib" / "kinemium"
    copy(source / "kinemium", engine / "kinemium", 0o755)
    libraries = [
        path for path in sorted(source.iterdir())
        if is_library(path) and not path.name.startswith(HOST_LIBRARIES)
    ]
    if not libraries:
        raise SystemExit(f"no runtime libraries in {source}")
    for library in libraries:
        copy(library, engine / library.name, 0o755)
    (prefix / "bin").mkdir(parents=True, exist_ok=True)
    (prefix / "bin" / "kinemium").symlink_to("../lib/kinemium/kinemium")
    share = prefix / "share"
    render("kinemium.desktop.in", share / "applications" / f"{APP_ID}.desktop",
           ID=APP_ID, WMCLASS=wm_class)
    render("metainfo.xml.in", share / "metainfo" / f"{APP_ID}.metainfo.xml",
           VERSION=version, DATE=date)
    copy(TEMPLATES / "kinemium.png",
         share / "icons" / "hicolor" / "512x512" / "apps" / f"{APP_ID}.png")


def download(url: str, sha256: str, target: Path) -> Path:
    if not target.is_file() or hashlib.sha256(target.read_bytes()).hexdigest() != sha256:
        target.parent.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(url, timeout=60) as response:
            data = response.read()
        digest = hashlib.sha256(data).hexdigest()
        if digest != sha256:
            raise SystemExit(f"{url} has checksum {digest}, expected {sha256}")
        target.write_bytes(data)
    target.chmod(0o755)
    return target


def build_appimage(source: Path, output: Path, work: Path, cache: Path,
                   arch: str, version: str, date: str) -> Path:
    machine = FLATPAK_ARCH[arch]
    tool = download(APPIMAGETOOL_URL.format(machine), APPIMAGETOOL_SHA256[machine],
                    cache / f"appimagetool-1.9.1-{machine}")
    runtime = download(RUNTIME_URL.format(machine), RUNTIME_SHA256[machine],
                       cache / f"runtime-20251108-{machine}")
    appdir = work / "Kinemium.AppDir"
    stage(source, appdir / "usr", version, date, "kinemium")
    copy(TEMPLATES / "AppRun", appdir / "AppRun", 0o755)
    shutil.copyfile(appdir / "usr/share/applications" / f"{APP_ID}.desktop",
                    appdir / f"{APP_ID}.desktop")
    copy(TEMPLATES / "kinemium.png", appdir / f"{APP_ID}.png")
    (appdir / ".DirIcon").symlink_to(f"{APP_ID}.png")
    target = output / f"kinemium-linux-{arch}.AppImage"
    env = os.environ | {"ARCH": machine, "VERSION": version, "APPIMAGE_EXTRACT_AND_RUN": "1"}
    run(tool, "--no-appstream", "--runtime-file", runtime, appdir, target, env=env)
    target.chmod(0o755)
    return target


def build_flatpak(source: Path, output: Path, work: Path,
                  arch: str, version: str, date: str) -> Path:
    machine = FLATPAK_ARCH[arch]
    build = work / "flatpak"
    repo = work / "repo"
    run("flatpak", "build-init", f"--arch={machine}", build, APP_ID,
        "org.gnome.Platform", "org.gnome.Platform", GNOME_VERSION)
    stage(source, build / "files", version, date, APP_ID)
    copy(TEMPLATES / "flatpak-git", build / "files" / "bin" / "git", 0o755)
    run("flatpak", "build-finish", "--command=kinemium", *FLATPAK_PERMISSIONS, build)
    run("flatpak", "build-export", f"--arch={machine}", "--disable-sandbox", repo, build, "stable")
    target = output / f"kinemium-linux-{arch}.flatpak"
    run("flatpak", "build-bundle", f"--arch={machine}",
        "--runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo",
        repo, target, APP_ID, "stable")
    return target


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--arch", choices=sorted(FLATPAK_ARCH), required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--date", default=datetime.now(timezone.utc).strftime("%Y-%m-%d"))
    parser.add_argument("--format", choices=("appimage", "flatpak", "all"), default="all")
    parser.add_argument("--cache", type=Path, default=Path(".cache/linux-packaging"))
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    source = args.source.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix=".package-", dir=output) as folder:
        work = Path(folder)
        if args.format in ("appimage", "all"):
            print("Built", build_appimage(source, output, work, args.cache.resolve(),
                                          args.arch, args.version, args.date))
        if args.format in ("flatpak", "all"):
            print("Built", build_flatpak(source, output, work,
                                         args.arch, args.version, args.date))


if __name__ == "__main__":
    main()
