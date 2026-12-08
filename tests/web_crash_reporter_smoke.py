#!/usr/bin/env python3
from __future__ import annotations

import http.server
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import threading

ROOT = pathlib.Path(__file__).resolve().parents[1]
EXPECTED_EVENTS = 3
TIMEOUT_SECONDS = 60

                                              
WASM_TRAP = bytes.fromhex(
    "0061736d01000000"                  
    "010401600000"                  
    "03020100"                         
    "070901056372617368" "0000"                               
    "0a05010300000b"                          
)

PAGE = """<!doctype html>
<meta charset="utf-8">
<script src="crash_reporter.js"></script>
<script>
  // Reported before configure(): must be held, then sent.
  KinemiumCrash.report(new Error("queued before configure"), "manual");
  KinemiumCrash.configure({
    dsn: `http://smokekey@${location.host}/42`,
    release: "web-smoke-release",
    environment: "test",
    build_target: "editor",
  });
  WebAssembly.instantiate(new Uint8Array(%s)).then(({ instance }) => {
    // Uncaught WebAssembly trap inside a frame callback, like the engine loop.
    requestAnimationFrame(() => instance.exports.crash());
    Promise.reject(new TypeError("unhandled rejection from smoke test"));
  });
</script>
""" % list(WASM_TRAP)


def find_chromium() -> str | None:
    # Ubuntu's chromium-browser is a snap transition stub, so prefer real Chrome builds.
    for name in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser"):
        path = shutil.which(name)
        if path:
            return path
    return None


def main() -> int:
    browser = find_chromium()
    if not browser:
        print("SKIP web_crash_reporter_smoke: no Chromium-based browser found")
        return 0

    site = pathlib.Path(tempfile.mkdtemp(prefix="kinemium-web-crash-"))
    shutil.copy(ROOT / "web" / "crash_reporter.js", site / "crash_reporter.js")
    (site / "index.html").write_text(PAGE, encoding="utf-8")

    events: list[dict] = []
    raw_bodies: list[str] = []
    request_paths: list[str] = []
    done = threading.Event()

    class Handler(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *args, **kwargs):
            super().__init__(*args, directory=str(site), **kwargs)

        def log_message(self, *args):
            pass

        def do_POST(self):
            body = self.rfile.read(int(self.headers.get("Content-Length", "0"))).decode("utf-8")
            request_paths.append(self.path)
            raw_bodies.append(body)
            lines = body.split("\n")
            if len(lines) >= 3:
                events.append(json.loads(lines[2]))
            self.send_response(200)
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b'{"id":"0"}')
            if len(events) >= EXPECTED_EVENTS:
                done.set()

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    port = server.server_address[1]
    threading.Thread(target=server.serve_forever, daemon=True).start()
    profile = tempfile.mkdtemp(prefix="kinemium-web-crash-profile-")
    browser_log = tempfile.TemporaryFile()
    process = subprocess.Popen(
        [
            browser,
            "--headless=new",
            # CI runners restrict the unprivileged user namespaces Chrome's sandbox needs.
            "--no-sandbox",
            "--no-first-run",
            "--no-default-browser-check",
            "--use-angle=swiftshader",
            "--enable-unsafe-swiftshader",
            f"--user-data-dir={profile}",
            f"http://127.0.0.1:{port}/index.html",
        ],
        stdout=subprocess.DEVNULL,
        stderr=browser_log,
    )
    try:
        done.wait(TIMEOUT_SECONDS)
    finally:
        process.terminate()
        try:
            process.wait(10)
        except subprocess.TimeoutExpired:
            process.kill()
        server.shutdown()
        shutil.rmtree(site, ignore_errors=True)
        shutil.rmtree(profile, ignore_errors=True)

    failures: list[str] = []

    def check(condition: bool, message: str) -> None:
        if not condition:
            failures.append(message)

    check(len(events) == EXPECTED_EVENTS, f"expected {EXPECTED_EVENTS} events, got {len(events)}")
    for path in request_paths:
        check(path.startswith("/api/42/envelope/?sentry_key=smokekey&sentry_version=7"), f"unexpected endpoint {path}")
    by_source = {event.get("tags", {}).get("source"): event for event in events}

    trap = by_source.get("onerror")
    check(trap is not None, "WebAssembly trap was not reported")
    if trap:
        exception = trap["exception"]["values"][0]
        check(exception["type"] == "RuntimeError", f"trap type {exception['type']!r}")
        check("unreachable" in exception["value"], f"trap message {exception['value']!r}")
        frames = exception.get("stacktrace", {}).get("frames", [])
        check(any(f.get("filename") == "kinemium_engine.wasm" and f.get("instruction_addr") for f in frames),
              f"no WebAssembly frame in {frames}")

    rejection = by_source.get("unhandledrejection")
    check(rejection is not None and rejection["exception"]["values"][0]["type"] == "TypeError",
          "unhandled rejection was not reported")
    check(by_source.get("manual") is not None, "error reported before configure() was not sent")

    for event in events:
        tags = event.get("tags", {})
        check(event.get("release") == "web-smoke-release", "release missing")
        check(event.get("environment") == "test", "environment missing")
        check(tags.get("build_target") == "editor", "build_target tag missing")
        check(bool(tags.get("gpu")), f"gpu tag missing: {tags}")
        check(event.get("contexts", {}).get("gpu", {}).get("api_type") == "WebGL", "gpu context missing")
        check(tags.get("cpu_cores", "").isdigit(), f"cpu_cores tag missing: {tags}")
        check("request" not in event and "user" not in event, "page URL or user data included")
    for body in raw_bodies:
        check(f"127.0.0.1:{port}" not in body, "page host leaked into a report")

    browser_log.seek(0)
    browser_output = browser_log.read().decode("utf-8", "replace")
    browser_log.close()

    if failures:
        for failure in failures:
            print("FAIL:", failure)
        print(f"browser: {browser}")
        print(browser_output[-4000:])
        print(json.dumps(events, indent=2)[:4000])
        return 1
    gpu = events[0].get("tags", {}).get("gpu")
    print(f"web_crash_reporter_smoke: OK ({len(events)} events, gpu={gpu!r})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
