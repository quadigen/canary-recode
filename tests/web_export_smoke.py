#!/usr/bin/env python3
from __future__ import annotations

import re
import shutil
import sys

from support.web_export import ROOT, find_chromium, has_web_client, play, run_fixture

OUTPUT = ROOT / "build" / "web-export-smoke"
MARKER = "KINEMIUM_WEB_EXPORT_SMOKE_OK"
TIMEOUT_SECONDS = 180


def main() -> int:
    browser = find_chromium()
    if not browser:
        print("SKIP web_export_smoke: no Chromium-based browser found")
        return 0
    if not has_web_client():
        print("SKIP web_export_smoke: no web client build (bash tools/build_wasm.sh client)")
        return 0

    if error := run_fixture("web_export_fixture", OUTPUT, "WEB_EXPORT_FIXTURE_DONE"):
        print("FAIL: export fixture failed")
        print(error)
        return 1

    site = OUTPUT / "WebSmoke"
    failures: list[str] = []
    page = (site / "index.html").read_text(encoding="utf-8")
    if "<title>Web Smoke &lt;Game&gt;</title>" not in page:
        failures.append("page title was not set to the escaped game name")
    if 'id="startup"' not in page:
        failures.append("the loading screen is missing")
    if "Kinemium Client" in page:
        failures.append("the page still shows the engine's name")
    if '<meta name="kinemium-game" content="game.kinepayload">' not in page:
        failures.append("page does not name the game payload")
    if not (site / "game.kinepayload").read_bytes().startswith(b"KINEPAY1"):
        failures.append("game.kinepayload is missing or malformed")
    if "runtime-badge" in page:
        failures.append("the renderer badge is shown over the game")
    if (site / "client.html").exists():
        failures.append("client.html was left in the export")

    console = play(browser, site, MARKER, TIMEOUT_SECONDS)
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
