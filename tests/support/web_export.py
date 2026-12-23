from __future__ import annotations

import functools
import http.server
import os
import pathlib
import shlex
import shutil
import subprocess
import tempfile
import threading

ROOT = pathlib.Path(__file__).resolve().parents[2]


def find_chromium() -> str | None:
    for name in ("chromium", "chromium-browser", "google-chrome", "google-chrome-stable"):
        if path := shutil.which(name):
            return path
    return None


def has_web_client() -> bool:
    return (ROOT / "build" / "web-client" / "kinemium_engine.wasm").is_file()


def run_fixture(name: str, output: pathlib.Path, done_marker: str) -> str | None:
    shutil.rmtree(output, ignore_errors=True)
    linker = subprocess.run(["just", "--evaluate", "gns_linker"], cwd=ROOT, capture_output=True, text=True, check=True).stdout
    linker = linker.replace("${PWD}", str(ROOT))
    fixture_bin = ROOT / "build" / "test-runners" / name
    fixture_bin.parent.mkdir(parents=True, exist_ok=True)
    try:
        fixture = subprocess.run(
            ["odin", "run", f"tests/{name}.odin", "-file", f"-out:build/test-runners/{name}",
             *shlex.split(linker), "--", str(output)],
            cwd=ROOT, capture_output=True, text=True, env=dict(os.environ, KINEMIUM_LOCAL_TEMPLATES="1"))
    finally:
        fixture_bin.unlink(missing_ok=True)
    if done_marker in fixture.stdout:
        return None
    return fixture.stdout[-3000:] + fixture.stderr[-3000:]


def play(browser: str, site: pathlib.Path, last_marker: str, timeout: float, probe: str = "") -> list[str]:
    class Handler(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            if not probe or self.path != "/index.html":
                super().do_GET()
                return
            page = (site / "index.html").read_text(encoding="utf-8")
            body = page.replace("<head>", f"<head><script>{probe}</script>", 1).encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/html")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Handler, directory=str(site)))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    profile = tempfile.mkdtemp(prefix="kinemium-web-export-")
    process = subprocess.Popen(
        [browser, "--headless=new", "--no-first-run", "--no-default-browser-check", "--window-size=1280,900",
         "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--enable-logging=stderr", "--v=0",
         f"--user-data-dir={profile}", f"http://127.0.0.1:{server.server_address[1]}/index.html"],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, errors="replace")
    console: list[str] = []
    found = threading.Event()

    def read_console() -> None:
        for line in process.stderr:
            if "CONSOLE" in line:
                console.append(line.rstrip())
                if last_marker in line or "Kinemium frame trap" in line:
                    found.set()

    threading.Thread(target=read_console, daemon=True).start()
    try:
        found.wait(timeout)
    finally:
        process.terminate()
        try:
            process.wait(10)
        except subprocess.TimeoutExpired:
            process.kill()
        server.shutdown()
        shutil.rmtree(profile, ignore_errors=True)
    return console
