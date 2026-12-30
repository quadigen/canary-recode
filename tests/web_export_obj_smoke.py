#!/usr/bin/env python3
from __future__ import annotations

import json
import re
import shutil
import sys

from support.web_export import ROOT, find_chromium, has_web_client, play, run_fixture

OUTPUT = ROOT / "build" / "web-export-obj-smoke"
MARKER = "KINEMIUM_WEB_OBJ_SMOKE_OK"
TIMEOUT_SECONDS = 60

PROBE = """
const originalGetContext = HTMLCanvasElement.prototype.getContext;
HTMLCanvasElement.prototype.getContext = function (type, attributes) {
  const webgl = String(type).startsWith("webgl");
  return originalGetContext.call(this, type, webgl ? { ...attributes, preserveDrawingBuffer: true } : attributes);
};
const originalLog = console.log;
console.log = (...values) => {
  originalLog(...values);
  if (!String(values[0]).includes("MARKER DONE")) return;
  setTimeout(() => {
    const copy = document.createElement("canvas"), context = copy.getContext("2d");
    const world = document.getElementById("world-canvas");
    copy.width = world.width; copy.height = world.height;
    context.drawImage(world, 0, 0);
    const color = Array.from(context.getImageData(copy.width / 2, copy.height / 2, 1, 1).data).slice(0, 3);
    originalLog("WEBOBJ_PIXEL " + JSON.stringify(color));
  }, 200);
};
"""


def main() -> int:
    browser = find_chromium()
    if not browser:
        print("SKIP web_export_obj_smoke: no Chromium-based browser found")
        return 0
    if not has_web_client():
        print("SKIP web_export_obj_smoke: no web client build (bash tools/build_wasm.sh client)")
        return 0
    if error := run_fixture("web_export_obj_fixture", OUTPUT, "WEB_OBJ_FIXTURE_DONE"):
        print("FAIL: export fixture failed")
        print(error)
        return 1

    console = play(browser, OUTPUT / "WebObjSmoke", "WEBOBJ_PIXEL", TIMEOUT_SECONDS, PROBE.replace("MARKER", MARKER))
    pixel = re.search(r"WEBOBJ_PIXEL (\[.*?\])", "\n".join(console))
    red, green, blue = json.loads(pixel[1]) if pixel else (0, 0, 0)
    print("middle of the model:", (red, green, blue) if pixel else "never drawn")
    if red <= max(green, blue) + 30:
        print("FAIL: the .obj model did not draw the texture its .mtl file names")
        print("--- browser console ---")
        print("\n".join(console[-60:]))
        return 1
    shutil.rmtree(OUTPUT, ignore_errors=True)
    print("web_export_obj_smoke: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
