from __future__ import annotations

import concurrent.futures
import hashlib
import http.server
import io
import json
import os
import pathlib
import pty
import shutil
import subprocess
import sys
import tempfile
import threading
import urllib.parse
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
BINARY = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "build/kinemium").resolve()
TEMPLATES = sys.argv[2] if len(sys.argv) > 2 else ""
ID = "smoke.thing"

failures: list[str] = []


def check(name: str, passed: bool, detail: object = "") -> None:
    print(("ok    " if passed else "FAIL  ") + name, flush=True)
    if not passed:
        failures.append(name)
        print(detail)


class Result:
    def __init__(self, process: subprocess.CompletedProcess):
        self.code = process.returncode
        self.out = process.stdout
        self.all = process.stdout + process.stderr


class Market(http.server.BaseHTTPRequestHandler):
    packages: dict[str, dict] = {}
    requests: list[str] = []

    def log_message(self, *_args: object) -> None:
        pass

    def answer(self, body: bytes, kind: str = "application/json", code: int = 200) -> None:
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        url = urllib.parse.urlparse(self.path)
        Market.requests.append(self.path)
        path = url.path.split("/_kinemium/v1", 1)[-1]
        parts = path.strip("/").split("/")
        if path == "/marketplace":
            text = urllib.parse.parse_qs(url.query).get("q", [""])[0]
            found = [{"namespace": key.split("/")[0], "name": key.split("/")[1], "description": "A smoke test",
                      "tags": value["tags"], "itemType": "", "downloadCount": 3}
                     for key, value in Market.packages.items() if text in key]
            return self.answer(json.dumps({"packages": found}).encode())
        package = Market.packages.get("/".join(parts[1:3])) if parts[0] == "packages" else None
        if package is None:
            return self.answer(b'{"error":"not found"}', code=404)
        if len(parts) == 3:
            versions = []
            for version, (data, digest) in package["versions"].items():
                entry = {"version": version, "yanked": version in package.get("yanked", ())}
                if digest:
                    entry["digest"] = digest
                versions.append(entry)
            return self.answer(json.dumps({"latestVersion": package["latest"], "versions": versions}).encode())
        if len(parts) == 6 and parts[5] == "download" and parts[4] in package["versions"]:
            return self.answer(package["versions"][parts[4]][0], "application/zip")
        return self.answer(b'{"error":"not found"}', code=404)


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


with tempfile.TemporaryDirectory(prefix="kinemium-extension-cli-") as folder:
    work = pathlib.Path(folder)
    library = work / "thing.so"
    subprocess.run(["cc", "-shared", "-fPIC", "-include", "stddef.h", "-Iinclude",
                    "tests/fixtures/native_extension_class_fixture.c", "-o", str(library)], cwd=ROOT, check=True)

    def package(version: str, *, name: str = ID, capabilities: tuple[str, ...] = ("instances",),
                extra: str = "") -> bytes:
        manifest = {
            "schemaVersion": 1, "id": name, "name": "Smoke Thing", "version": version, "description": "Test",
            "author": "Tests", "type": "native-plugin", "execution": "trusted-in-process",
            "libraries": {"linux": "native/p.so"}, "capabilities": list(capabilities), "classes": ["SmokeThing"],
            "settings": [
                {"key": "speed", "label": "Speed", "type": "number", "default": 2, "min": 0, "max": 10},
                {"key": "mode", "label": "Mode", "type": "select", "default": "a", "options": ["a", "b"]},
                {"key": "word", "label": "Word", "type": "string", "default": "hello"},
            ],
        }
        buffer = io.BytesIO()
        with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as archive:
            archive.writestr("extension.json", json.dumps(manifest))
            archive.write(library, "native/p.so")
            if extra:
                archive.writestr("extra.txt", extra)
        return buffer.getvalue()

    def environment(name: str) -> dict[str, str]:
        home = work / name
        home.mkdir(exist_ok=True)
        env = dict(os.environ, KINEMIUM_SENTRY_DSN="", XDG_DATA_HOME=str(home / "data"),
                   XDG_CACHE_HOME=str(home / "cache"), XDG_CONFIG_HOME=str(home / "config"), HOME=str(home))
        if TEMPLATES:
            env["KINEMIUM_TEMPLATE_DIR"] = TEMPLATES
        return env

    def run(*args: object, env: dict[str, str], timeout: float = 90) -> Result:
        return Result(subprocess.run([str(BINARY), *map(str, args)], cwd=work, env=env, stdin=subprocess.DEVNULL,
                                     capture_output=True, text=True, timeout=timeout))

    def ask(answer: str, *args: object, env: dict[str, str]) -> tuple[int, str]:
        master, slave = pty.openpty()
        process = subprocess.Popen([str(BINARY), *map(str, args)], cwd=work, env=env, stdin=slave, stdout=slave,
                                   stderr=slave, close_fds=True)
        os.close(slave)
        text, answered = "", False
        while True:
            try:
                chunk = os.read(master, 4096)
            except OSError:
                break
            if not chunk:
                break
            text += chunk.decode(errors="replace")
            if not answered and "[y/N]" in text:
                answered = True
                os.write(master, (answer + "\n").encode())
        os.close(master)
        return process.wait(timeout=30), text

    def project(name: str) -> pathlib.Path:
        path = work / name
        path.mkdir()
        shutil.copy(seed, path / "autosave.kine")
        return path

    def saved(path: pathlib.Path) -> dict:
        return json.loads((path / ".kinemium/native-extensions.json").read_text())

    one, two, changed = package("1.0.0"), package("1.1.0"), package("1.0.0", extra="changed")
    Market.packages = {
        "tests/thing": {"tags": ["native-plugin"], "latest": "1.0.0", "versions": {"1.0.0": (one, sha(one))}},
        "tests/model": {"tags": ["model"], "latest": "1.0.0", "versions": {"1.0.0": (b"x", sha(b"x"))}},
        "tests/unhashed": {"tags": ["native-plugin"], "latest": "1.0.0", "versions": {"1.0.0": (one, "")}},
        "tests/tampered": {"tags": ["native-plugin"], "latest": "1.0.0", "versions": {"1.0.0": (changed, sha(one))}},
        "tests/yanked": {"tags": ["native-plugin"], "latest": "1.0.0", "yanked": ["1.0.0"],
                         "versions": {"1.0.0": (one, sha(one))}},
    }
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Market)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    market = ("--server", f"http://127.0.0.1:{server.server_port}")

    first = environment("first")
    save = work / "save.luau"
    save.write_text("""
local target, class = ...
if class then
    local thing = Instance.new(class)
    thing.Name = "Thing"
    thing.Parent = workspace
end
local code = Instance.new("Script")
code.Name = "Main"
code.Source = 'local thing = workspace:FindFirstChild("Thing") print("GAME", thing and thing.ClassName)'
code.Parent = game:GetService("ServerScriptService")
task.wait(0.05)
game:GetService("ExportService"):ExportToFileSync(target)
""")
    seed = work / "seed.kine"
    result = run("exec", save, "--", seed, env=first)
    check("make a project", result.code == 0 and seed.is_file(), result.all)
    look = work / "look.luau"
    look.write_text('print("THINGS", pcall(function() '
                    'local t = Instance.new("SmokeThing") t.Charge = 3 return t.Charge end))')
    zip_one = work / "one.zip"
    zip_one.write_bytes(one)

    def ext(*args: object, env: dict[str, str] = first) -> Result:
        return run("extension", *args, env=env)

    def marketplace() -> None:
        online = environment("online")
        result = ext("search", "t", "--json", *market, env=online)
        names = [entry["package"] for entry in json.loads(result.out)]
        check("search lists only extensions", "tests/thing" in names and "tests/model" not in names, result.all)
        check("a package without a hash", ext("install", "tests/unhashed", *market, env=online).code == 1)
        check("a changed download", ext("install", "tests/tampered", *market, env=online).code == 1)
        check("a changed download can't be forced",
              ext("install", "tests/tampered", "--allow-unverified", *market, env=online).code == 1)
        check("a withdrawn package", ext("install", "tests/yanked", *market, env=online).code == 1)
        check("an unknown package", ext("install", "tests/nothing", *market, env=online).code == 1)
        check("nothing refused was installed", json.loads(ext("list", "--json", env=online).out) == [])
        store = project("store")
        result = ext("add", store, "tests/thing", "--yes", *market, env=online)
        check("add from the marketplace", result.code == 0 and run("exec", look, store, env=online).code == 0, result.all)
        listed = json.loads(ext("list", "--json", env=online).out)
        check("the package is remembered", listed and listed[0]["package"] == "tests/thing@1.0.0", listed)
        result = ext("update", *market, env=online)
        check("nothing to update", result.code == 0 and "up to date" in result.out, result.all)
        Market.packages["tests/thing"]["versions"]["1.1.0"] = (two, sha(two))
        Market.packages["tests/thing"]["latest"] = "1.1.0"
        result = ext("update", "--check", "--json", *market, env=online)
        check("update --check", [entry["latest"] for entry in json.loads(result.out)] == ["1.1.0"]
              and json.loads(ext("list", "--json", env=online).out)[0]["version"] == "1.0.0", result.all)
        result = ext("update", ID, *market, env=online)
        check("update", result.code == 0 and json.loads(ext("list", "--json", env=online).out)[0]["version"] == "1.1.0",
              result.all)
        result = run("exec", look, store, env=online)
        check("new files need approval", result.code == 1 and "approval" in result.all, result.all)
        status = json.loads(ext("list", store, "--json", env=online).out)[0]
        check("list shows the difference", status["recordedVersion"] == "1.0.0" and not status["matchesRecorded"], status)
        result = ext("restore", store, "--yes", *market, env=online)
        check("restore returns to the recorded version", result.code == 0
              and json.loads(ext("list", "--json", env=online).out)[0]["version"] == "1.0.0"
              and run("exec", look, store, env=online).code == 0, result.all)
        fresh = environment("fresh")
        result = ext("restore", store, "--yes", *market, env=fresh)
        check("restore from the marketplace", result.code == 0 and run("exec", look, store, env=fresh).code == 0, result.all)
        Market.packages["tests/thing"]["versions"]["1.0.0"] = (changed, sha(changed))
        result = ext("restore", store, "--yes", *market, env=environment("replaced"))
        check("restore refuses a replaced package", result.code == 1 and "recorded" in result.all, result.all)

    pool = concurrent.futures.ThreadPoolExecutor(1)
    marketplace_checks = pool.submit(marketplace)

    result = ext()
    check("no command prints usage", result.code == 2 and "restore PROJECT" in result.out, result.all)
    result = run("help", "extension", env=first)
    check("help extension", result.code == 0 and "approve PROJECT" in result.out, result.all)
    check("unknown command", ext("nonsense").code == 2)
    check("a flag of another command", ext("list", "--yes").code == 2)
    check("missing argument", ext("install").code == 2)
    check("empty list", ext("list").code == 0 and json.loads(ext("list", "--json").out) == [])

    result = ext("info", zip_one, "--json")
    report = json.loads(result.out)
    check("info on a file", report["id"] == ID and report["platforms"] == ["linux"] and report["sha256"] == sha(one),
          result.all)
    result = ext("install", zip_one)
    check("install a file", result.code == 0 and f"Installed {ID} 1.0.0" in result.out, result.all)
    listed = json.loads(ext("list", "--json").out)
    check("list", [entry["id"] for entry in listed] == [ID] and listed[0]["package"] == "", listed)
    result = ext("install", BINARY.parent / "missing.zip")
    check("install a missing file", result.code == 1, result.all)
    not_zip = work / "bad.zip"
    not_zip.write_text("nope")
    check("install a broken file", ext("install", not_zip).code == 1)

    result = ext("settings", ID, "--json")
    check("settings", json.loads(result.out) == {"speed": 2, "mode": "a", "word": "hello"}, result.all)
    check("change a number", ext("settings", ID, "speed", 4).code == 0 and ext("settings", ID, "speed").out.strip() == "4")
    check("change a string", ext("settings", ID, "word", 'say "hi"').code == 0
          and ext("settings", ID, "word").out.strip() == 'say "hi"', ext("settings", ID, "word").all)
    check("refuse a bad option", ext("settings", ID, "mode", "z").code == 1)
    check("refuse a bad number", ext("settings", ID, "speed", "fast").code == 1)
    check("refuse an unknown setting", ext("settings", ID, "nope", "1").code == 1)

    game = project("game")
    result = run("exec", look, game, env=first)
    check("a project without extensions runs", result.code == 0 and "THINGS\tfalse" in result.out, result.all)

    result = ext("add", game, ID)
    check("add without a terminal stops", result.code == 1 and "--yes" in result.all
          and not (game / ".kinemium/native-extensions.json").exists(), result.all)
    code, text = ask("n", "extension", "add", game, ID, env=first)
    check("add asks and takes no", code == 1 and "full access" in text
          and not (game / ".kinemium/native-extensions.json").exists(), text)
    code, text = ask("y", "extension", "add", game, ID, env=first)
    check("add asks and takes yes", code == 0 and "Turned on" in text, text)
    lock = saved(game).get("lock", {}).get(ID, {})
    check("add records version and hash", lock == {"version": "1.0.0", "sha256": sha(one)}, saved(game))
    result = run("exec", look, game, env=first)
    check("the extension runs in the project", result.code == 0 and "THINGS\ttrue\t3" in result.out, result.all)

    other = project("other")
    shutil.copytree(game / ".kinemium", other / ".kinemium", dirs_exist_ok=True)
    result = run("exec", look, other, env=first)
    check("a copied project isn't approved", result.code == 1 and "THINGS" not in result.out
          and "kinemium extension approve" in result.all, result.all)
    result = run("exec", look, other, "--no-native-extensions", env=first)
    check("--no-native-extensions", result.code == 0 and "THINGS\tfalse" in result.out, result.all)
    result = ext("approve", other)
    check("approve without a terminal stops", result.code == 1 and "--yes" in result.all, result.all)
    check("approve", ext("approve", other, "--yes").code == 0 and run("exec", look, other, env=first).code == 0)

    clean = environment("clean")
    result = run("exec", look, game, env=clean)
    check("missing extension names restore", result.code == 1 and "kinemium extension restore" in result.all, result.all)
    result = ext("restore", game, *market, env=clean)
    check("restore can't find a file", result.code == 1 and "--from" in result.all, result.all)
    files = work / "files"
    files.mkdir()
    (files / "thing.zip").write_bytes(changed)
    result = ext("restore", game, "--from", files, env=clean)
    check("restore refuses changed files", result.code == 1 and json.loads(ext("list", "--json", env=clean).out) == [],
          result.all)
    (files / "right.zip").write_bytes(one)
    result = ext("restore", game, "--from", files, env=clean)
    check("restore installs without approving", result.code == 0 and "extension approve" in result.out
          and run("exec", look, game, env=clean).code == 1, result.all)
    result = ext("restore", game, "--from", files, "--yes", env=clean)
    check("restore --yes approves", result.code == 0 and run("exec", look, game, env=clean).code == 0, result.all)

    zip_other = work / "other.zip"
    zip_other.write_bytes(package("2.0.0", name="smoke.other"))
    check("add a second extension", ext("add", game, zip_other, "--yes").code == 0
          and saved(game)["lock"]["smoke.other"]["version"] == "2.0.0" and saved(game)["lock"][ID] == lock, saved(game))
    zip_one.write_bytes(package("1.0.1"))
    check("install another version", ext("install", zip_one).code == 0)
    check("removing one keeps the recorded version of the other", ext("remove", game, "smoke.other").code == 0
          and saved(game)["lock"] == {ID: lock}, saved(game))
    zip_one.write_bytes(one)
    check("the same files are still approved", ext("install", zip_one).code == 0
          and run("exec", look, game, env=first).code == 0)
    result = run("exec", save, game, "--", game / "autosave.kine", "SmokeThing", env=first)
    check("save an extension object", result.code == 0, result.all)
    result = run("exec", look, game, "--no-native-extensions", env=first)
    check("a warning without the extension", result.code == 0 and "plain Folders" in result.all, result.all)
    result = run("playtest", game, "--headless", "--exit-after", 4, env=first)
    check("playtest", result.code == 0 and "GAME\tSmokeThing" in result.all, result.all)
    result = run("export", game, "--platform", "windows", "--output", work / "win", env=first)
    check("export checks the platform first", result.code == 1 and "doesn't support windows" in result.all, result.all)
    if TEMPLATES:
        result = run("export", game, "--platform", "linux", "--output", work / "out", env=first)
        packed = [name for name in (work / "out").rglob("*") if name.is_file()] if (work / "out").is_dir() else []
        check("export", result.code == 0 and packed, result.all)

    result = ext("remove", game, ID)
    check("remove", result.code == 0 and ID not in json.dumps(saved(game)), saved(game))
    check("remove twice", ext("remove", game, ID).code == 1)
    result = ext("uninstall", ID)
    check("uninstall", result.code == 0
          and [entry["id"] for entry in json.loads(ext("list", "--json").out)] == ["smoke.other"], result.all)
    check("uninstall twice", ext("uninstall", ID).code == 1)
    (game / ".kinemium/native-extensions.json").write_text("{broken")
    check("a damaged list stops", ext("list", game).code == 1 and run("exec", look, game, env=first).code == 1)
    marketplace_checks.result()
    server.shutdown()

if failures:
    raise SystemExit(f"\n{len(failures)} failed: " + ", ".join(failures))
print("\nAll extension commands work")
