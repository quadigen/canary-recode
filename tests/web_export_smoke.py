#!/usr/bin/env python3
from __future__ import annotations

import functools
import http.server
import pathlib
import re
import shlex
import shutil
import subprocess
import sys
import os
import tempfile
import threading

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "build" / "web-export-smoke"
MARKER = "KINEMIUM_WEB_EXPORT_SMOKE_OK"
TIMEOUT_SECONDS = 180


def find_chromium() -> str | None:
    for name in ("chromium", "chromium-browser", "google-chrome", "google-chrome-stable"):
        if path := shutil.which(name):
            return path
    return None


def main() -> int:
    browser = find_chromium()
    if not browser:
        print("SKIP web_export_smoke: no Chromium-based browser found")
        return 0
    if not (ROOT / "build" / "web-client" / "kinemium_engine.wasm").is_file():
        print("SKIP web_export_smoke: no web client build (bash tools/build_wasm.sh client)")
        return 0

    shutil.rmtree(OUTPUT, ignore_errors=True)
    linker = subprocess.run(["just", "--evaluate", "gns_linker"], cwd=ROOT, capture_output=True, text=True, check=True).stdout
    linker = linker.replace("${PWD}", str(ROOT))
    fixture_bin = ROOT / "build" / "test-runners" / "web_export_fixture"
    try:
        fixture = subprocess.run(
            ["odin", "run", "tests/web_export_fixture.odin", "-file", "-out:build/test-runners/web_export_fixture",
             *shlex.split(linker), "--", str(OUTPUT)],
            cwd=ROOT, capture_output=True, text=True, env=dict(os.environ, KINEMIUM_LOCAL_TEMPLATES="1"))
        if "WEB_EXPORT_FIXTURE_DONE" not in fixture.stdout:
            print("FAIL: export fixture failed")
            print(fixture.stdout[-3000:], fixture.stderr[-3000:])
            return 1
    finally:
        fixture_bin.unlink(missing_ok=True)

    site = OUTPUT / "WebSmoke"
    failures: list[str] = []
    page = (site / "index.html").read_text(encoding="utf-8")
    if "<title>Web Smoke &lt;Game&gt;</title>" not in page:
        failures.append("page title was not set to the escaped game name")
    if "<strong>Web Smoke &lt;Game&gt;</strong>" not in page:
        failures.append("loading screen does not show the game's name")
    if '<meta name="kinemium-game" content="game.kinepayload">' not in page:
        failures.append("page does not name the game payload")
    if not (site / "game.kinepayload").read_bytes().startswith(b"KINEPAY1"):
        failures.append("game.kinepayload is missing or malformed")
    if (site / "client.html").exists():
        failures.append("client.html was left in the export")

    class QuietHandler(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *args):
            pass

    handler = functools.partial(QuietHandler, directory=str(site))
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    profile = tempfile.mkdtemp(prefix="kinemium-web-export-")
    process = subprocess.Popen(
        [browser, "--headless=new", "--no-first-run", "--no-default-browser-check",
         "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--enable-logging=stderr", "--v=0",
         f"--user-data-dir={profile}", f"http://127.0.0.1:{server.server_address[1]}/index.html"],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, errors="replace")
    console: list[str] = []
    found = threading.Event()

    def read_console() -> None:
        for line in process.stderr:
            if "CONSOLE" in line:
                console.append(line.rstrip())
                if MARKER in line:
                    found.set()

    threading.Thread(target=read_console, daemon=True).start()
    try:
        found.wait(TIMEOUT_SECONDS)
    finally:
        process.terminate()
        try:
            process.wait(10)
        except subprocess.TimeoutExpired:
            process.kill()
        server.shutdown()
        shutil.rmtree(profile, ignore_errors=True)

    marker_lines = [line for line in console if MARKER in line]
    if not marker_lines:
        failures.append(f"the game's server script did not run within {TIMEOUT_SECONDS}s")
    elif not re.search(MARKER + r"\s+17\b", marker_lines[0]):
        failures.append(f"the game's map was not loaded: {marker_lines[0]}")

    if failures:
        for failure in failures:
            print("FAIL:", failure)
        print("--- browser console ---")
        print("\n".join(console[-60:]))
        return 1
    shutil.rmtree(OUTPUT, ignore_errors=True)
    print("web_export_smoke: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
