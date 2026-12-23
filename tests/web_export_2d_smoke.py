#!/usr/bin/env python3
from __future__ import annotations

import json
import re
import shutil
import sys

from support.web_export import ROOT, find_chromium, has_web_client, play, run_fixture

OUTPUT = ROOT / "build" / "web-export-2d-smoke"
MARKER = "KINEMIUM_WEB_2D_SMOKE_OK"
TIMEOUT_SECONDS = 60
TOLERANCE = 12

WORLD_PIXELS = {
    "floor": ((400, 315), (0, 255, 0)),
    "ball on the floor": ((116, 284), (255, 0, 0)),
    "tinted sprite frame, red half": ((216, 72), (128, 0, 0)),
    "tinted sprite frame, white half": ((248, 72), (128, 255, 255)),
    "translucent CanvasGroup": ((316, 72), (128, 128, 255)),
    "CanvasGroup parent": ((348, 72), (0, 0, 255)),
    "UISquircle part": ((432, 72), (255, 255, 0)),
    "2D particles": ((532, 72), (255, 0, 255)),
    "Shape2D triangle": ((632, 90), (0, 255, 255)),
    "character": ((216, 216), (255, 128, 0)),
}

PROBE = """
const originalGetContext = HTMLCanvasElement.prototype.getContext;
HTMLCanvasElement.prototype.getContext = function (type, attributes) {
  const webgl = String(type).startsWith("webgl");
  return originalGetContext.call(this, type, webgl ? { ...attributes, preserveDrawingBuffer: true } : attributes);
};
const sample = (name, points) => setTimeout(() => {
  const copy = document.createElement("canvas"), context = copy.getContext("2d");
  const base = document.getElementById("skia-base");
  copy.width = base.width; copy.height = base.height;
  for (const id of ["world-canvas", "skia-base", "skia-overlay"]) context.drawImage(document.getElementById(id), 0, 0);
  const colors = points.map(([x, y]) => Array.from(context.getImageData(x, y, 1, 1).data).slice(0, 3));
  console.log("WEB2D_PIXELS " + name + " " + JSON.stringify({ size: [copy.width, copy.height], colors }));
  if (name === "world") dispatchEvent(new KeyboardEvent("keydown", { code: "KeyD", key: "d" }));
}, 200);
const originalLog = console.log;
console.log = (...values) => {
  originalLog(...values);
  const text = String(values[0]);
  if (text.includes("MARKER DONE")) sample("world", POINTS);
  if (text.includes("MARKER CAMERA")) sample("camera", [[innerWidth / 2, innerHeight / 2], [innerWidth / 2, innerHeight / 2 + 50]]);
};
"""


def near(actual: list[int], expected: tuple[int, int, int]) -> bool:
    return all(abs(a - b) <= TOLERANCE for a, b in zip(actual, expected))


def main() -> int:
    browser = find_chromium()
    if not browser:
        print("SKIP web_export_2d_smoke: no Chromium-based browser found")
        return 0
    if not has_web_client():
        print("SKIP web_export_2d_smoke: no web client build (bash tools/build_wasm.sh client)")
        return 0
    if error := run_fixture("web_export_2d_fixture", OUTPUT, "WEB2D_FIXTURE_DONE"):
        print("FAIL: export fixture failed")
        print(error)
        return 1

    points = json.dumps([point for point, _ in WORLD_PIXELS.values()])
    probe = PROBE.replace("MARKER", MARKER).replace("POINTS", points)
    console = play(browser, OUTPUT / "Web2DSmoke", "WEB2D_PIXELS camera", TIMEOUT_SECONDS, probe)
    text = "\n".join(console)

    failures: list[str] = []
    if not re.search(MARKER + r" DONE\s+268(\.\d+)?\s+\d+\s+Enum\.Dimension\.D2", text):
        failures.append("the ball did not fall and come to rest on the floor in the D2 world")
    world = re.search(r'WEB2D_PIXELS world (\{.*?\})"', text)
    if world:
        colors = json.loads(world[1])["colors"]
        for (name, (_, expected)), actual in zip(WORLD_PIXELS.items(), colors):
            if not near(actual, expected):
                failures.append(f"{name}: drew {tuple(actual)}, expected {expected}")
    else:
        failures.append("the 2D world was never drawn")
    camera = re.search(r'WEB2D_PIXELS camera (\{.*?\})"', text)
    if camera:
        ball, floor = json.loads(camera[1])["colors"]
        if not near(ball, (255, 0, 0)) or not near(floor, (0, 255, 0)):
            failures.append(f"Camera2D did not center and zoom on the ball: {ball}, {floor}")
        walked = re.search(MARKER + r" CAMERA\s+([\d.]+)", text)
        if not walked or not 300 <= float(walked[1]) <= 330:
            failures.append(f"the character did not walk 120 pixels on key input: {walked and walked[1]}")
    else:
        failures.append("key input did not reach the game")

    if failures:
        for failure in failures:
            print("FAIL:", failure)
        print("--- browser console ---")
        print("\n".join(console[-60:]))
        return 1
    shutil.rmtree(OUTPUT, ignore_errors=True)
    print("web_export_2d_smoke: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
