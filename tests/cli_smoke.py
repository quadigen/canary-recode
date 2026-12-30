from __future__ import annotations

import hashlib
import json
import os
import pathlib
import re
import signal
import subprocess
import sys
import tempfile
import threading
import time

ROOT = pathlib.Path(__file__).resolve().parents[1]
BINARY = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "build/kinemium").resolve()
TEMPLATES = sys.argv[2] if len(sys.argv) > 2 else ""

VALUES = {
    "--backend": "vulkan", "--quality": "low", "--aa": "fxaa", "--shadows": "low",
    "--present-mode": "fifo", "--window-size": "640x480", "--swapchain-images": "3",
    "--physics-max-dt": "0.1", "--scene": "Main", "--username": "Ada", "--max-fps": "30",
}

failures: list[str] = []


def check(name: str, passed: bool, detail: object = "") -> None:
    print(("ok    " if passed else "FAIL  ") + name)
    if not passed:
        failures.append(name)
        print(detail)


class Result:
    def __init__(self, process: subprocess.CompletedProcess):
        self.code = process.returncode
        self.out = process.stdout
        self.all = process.stdout + process.stderr


with tempfile.TemporaryDirectory(prefix="kinemium-cli-") as folder:
    work = pathlib.Path(folder)
    env = dict(os.environ, KINEMIUM_SENTRY_DSN="", XDG_DATA_HOME=str(work / "data"),
               XDG_CACHE_HOME=str(work / "cache"), HOME=str(work))
    if TEMPLATES:
        env["KINEMIUM_TEMPLATE_DIR"] = TEMPLATES

    def run(*args: object, timeout: float = 60) -> Result:
        return Result(subprocess.run([str(BINARY), *map(str, args)], cwd=work, env=env,
                                     capture_output=True, text=True, timeout=timeout))

    def write(name: str, text: str) -> pathlib.Path:
        path = work / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    help_text = run("--help")
    check("help", help_text.code == 0 and "serve GAME " in help_text.out, help_text.all)
    for command in ("run", "serve", "playtest", "connect", "edit", "export", "exec", "info"):
        result = run("help", command)
        check(f"help {command}", result.code == 0 and f"kinemium {command}" in result.out, result.all)
    check("unknown flag", run("--nonsense").code != 0)
    check("version", run("version").out == run("--version").out != "")

    make = write("make.luau", """
local folder, broken = ...
local part = Instance.new("Part")
part.Name = "Floor"
part.Parent = workspace
local code = Instance.new("Script")
code.Name = "Main"
code.Source = 'print("GAME STARTED") workspace:SetAttribute("Ran", true) game:BindToClose(function() task.wait(0.1) print("GAME SAVED") end)'
if broken == "broken" then code.Source = 'error("GAME BROKE")' end
code.Parent = game:GetService("ServerScriptService")
task.wait(0.05)
game:GetService("ExportService"):ExportToFileSync(folder)
""")
    game, broken = work / "game.kine", work / "broken.kine"
    result = run("exec", make, "--", game)
    check("exec makes a game", result.code == 0 and game.is_file(), result.all)
    result = run("exec", make, "--", broken, "broken")
    check("exec passes arguments", result.code == 0 and broken.is_file(), result.all)

    result = run("info", game, "--json")
    try:
        report = json.loads(result.out)
    except ValueError:
        report = {}
    check("info --json prints only JSON", report.get("scripts") == 1 and report.get("classes", {}).get("Part") == 1
          and report.get("name") == "game", result.all)
    check("info", "Scripts:    1" in run("info", game).out)
    check("info rejects a broken file", run("info", write("bad.kine", "not a game")).code == 1)
    check("info rejects a missing file", run("info", "missing.kine").code == 2)

    look = write("look.luau", """
task.wait(0.3)
print("RAN", workspace:GetAttribute("Ran"), workspace:FindFirstChild("Floor") ~= nil)
return 7
""")
    result = run("exec", look, game)
    check("exec leaves game scripts off", result.code == 7 and "RAN\tnil\ttrue" in result.out, result.all)
    result = run("exec", look, game, "--play")
    check("exec --play", result.code == 7 and "RAN\ttrue\ttrue" in result.out and "GAME SAVED" in result.out, result.all)
    result = run("exec", write("fail.luau", "task.wait()\nerror('SCRIPT BROKE')"))
    check("exec reports errors", result.code == 1 and "fail.luau:2: SCRIPT BROKE" in result.all, result.all)
    check("exec reports syntax errors", run("exec", write("syntax.luau", "local = 1")).code == 1)
    check("exec return false", run("exec", write("no.luau", "return false")).code == 1)
    result = run("exec", write("loop.luau", "while true do end"), "--timeout", 1)
    check("exec --timeout", result.code == 124, result.all)
    check("exec keeps --version for the script",
          "GOT\t--version" in run("exec", write("args.luau", "print('GOT', ...)"), "--", "--version").out)

    project = work / "project"
    project.mkdir()
    (project / "autosave.kine").write_bytes(game.read_bytes())
    before = (project / "autosave.kine").stat().st_mtime_ns
    result = run("info", project, "--json")
    check("info on a project", result.code == 0 and '"scripts":1' in result.out.replace(" ", ""), result.all)
    check("a project is left alone", (project / "autosave.kine").stat().st_mtime_ns == before
          and sorted(p.name for p in project.iterdir()) == ["autosave.kine"], list(project.rglob("*")))

    result = run("run", game, "--headless", "--exit-after", 1, "--fail-on-error")
    check("run", result.code == 0 and "GAME STARTED" in result.out and "GAME SAVED" in result.out, result.all)
    result = run("run", broken, "--headless", "--exit-after", 1, "--fail-on-error")
    check("--fail-on-error", result.code == 1 and "GAME BROKE" in result.all, result.all)
    check("--exit-after needs --headless", run("run", game, "--exit-after", 1).code != 0)

    synced = work / "My Game"
    seed = write("seed.luau", """
local output = ...
local function script(name, parent, source)
	local object = Instance.new("Script")
	object.Name = name
	object.Source = source
	object.Parent = parent
end
local server = game:GetService("ServerScriptService")
local scenes = game:GetService("SceneService")
script("Main", server, 'print("OLD MAIN")')
script("Deleted", server, 'print("DELETED RAN")')
script("Unsaved", server, 'print("UNSAVED RAN")')
scenes:CreateScene("Arena")
scenes:OpenScene("Arena")
script("Arena", server, 'print("OLD ARENA")')
scenes:OpenScene("main")
game:GetService("ExportService"):ExportToFileSync(output)
""")
    synced.mkdir()
    result = run("exec", seed, "--", synced / "autosave.kine")
    check("make a project with two scenes", result.code == 0, result.all)

    def manifest(folder: str, **paths: str) -> None:
        tree: dict = {"$className": "DataModel"}
        for service, path in paths.items():
            tree[service] = {"$path": path}
        write(f"{folder}/default.project.json", json.dumps({"name": "My Game", "tree": tree}))

    manifest("My Game")
    for scene in ("main", "Arena"):
        manifest(f"My Game/scenes/{scene}", ServerScriptService=f"scenes/{scene}/server",
                 ReplicatedStorage=f"scenes/{scene}/replicated")
        (synced / f"scenes/{scene}/replicated").mkdir()
    write("My Game/scenes/main/server/Main.server.luau",
          'print("NEW MAIN", require(game:GetService("ReplicatedStorage").Util.Text))')
    write("My Game/scenes/main/server/Boot/init.server.luau", 'print("BOOT", require(script.Part))')
    write("My Game/scenes/main/server/Boot/Part.luau", 'return "PART"')
    write("My Game/scenes/main/replicated/Util/Text.luau", 'return "SHARED"')
    write("My Game/scenes/Arena/server/Arena.server.luau", 'print("NEW ARENA")')
    journal = {"formatVersion": 4, "paused": False, "disabled": False, "scenes": {}, "mappings": {
        "main|/ServerScriptService|scenes/main/server": {"deleted": {
            "names": ["Deleted"], "class": "Script",
            "hash": hashlib.sha256(b'print("DELETED RAN")').hexdigest()}}}}
    write("My Game/.kinemium-sync.json", json.dumps(journal))

    def contents(folder: pathlib.Path) -> dict:
        return {str(path.relative_to(folder)): (path.read_bytes() if path.is_file() else None, path.stat().st_mtime_ns)
                for path in folder.rglob("*")}

    def has_new(output: str) -> bool:
        return all(text in output for text in ("NEW MAIN\tSHARED", "BOOT\tPART", "UNSAVED RAN")) \
            and "OLD MAIN" not in output and "DELETED RAN" not in output

    untouched = contents(synced)
    result = run("playtest", synced, "--headless", "--exit-after", 1, "--fail-on-error")
    check("playtest syncs a project", result.code == 0 and has_new(result.out) and "Synced 6 scripts" in result.out, result.all)
    result = run("playtest", synced, "--headless", "--exit-after", 1, "--no-sync")
    check("--no-sync uses the saved scripts", result.code == 0 and "OLD MAIN" in result.out and "DELETED RAN" in result.out, result.all)
    result = run("run", synced, "--headless", "--exit-after", 1, "--scene", "Arena")
    check("run syncs the other scene", result.code == 0 and "NEW ARENA" in result.out and "OLD ARENA" not in result.out, result.all)
    result = run("exec", write("see.luau", "task.wait(0.3) print('SEEN') return 5"), synced, "--play")
    check("exec --play on a project", result.code == 5 and has_new(result.out) and "SEEN" in result.out, result.all)
    result = run("info", synced, "--json")
    check("info syncs and prints only JSON", result.out.startswith("{") and json.loads(result.out).get("scripts") == 5, result.all)

    result = run("playtest", synced, "--clients", 2, "--headless", "--port", 42320, "--exit-after", 6, "--script",
                 write("count.luau", """
local players = game:GetService("Players")
while #players:GetPlayers() < 2 do task.wait() end
print("BOTH JOINED")
"""))
    check("playtest with two clients", result.code == 0 and result.out.count("BOTH JOINED") == 1
          and has_new(result.out), (result.code, result.all))
    test = subprocess.Popen([str(BINARY), "playtest", str(synced), "--clients", "1", "--headless", "--port", "42321"],
                            cwd=work, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    time.sleep(4)
    test.send_signal(signal.SIGTERM)
    output, _ = test.communicate(timeout=40)
    children = subprocess.run(["pgrep", "-f", "--", "--port 42321"], capture_output=True, text=True).stdout
    check("stopping a playtest stops everything", has_new(output) and not children, (test.returncode, children, output))
    saved = work / "saved"
    saved.mkdir()
    (saved / "autosave.kine").write_bytes(game.read_bytes())
    hosts = {command: subprocess.Popen([str(BINARY), command, str(saved), *more], cwd=work, env=env,
                                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, start_new_session=True)
             for command, more in (("serve", ["--port", "42322"]),
                                   ("playtest", ["--clients", "1", "--headless", "--port", "42323"]))}
    time.sleep(4)
    for command, host in hosts.items():
        os.killpg(host.pid, signal.SIGINT)
    for command, host in hosts.items():
        output, _ = host.communicate(timeout=40)
        check(f"Ctrl+C lets {command} finish", "GAME STARTED" in output and "GAME SAVED" in output,
              (host.returncode, output))
        print("      exit", host.returncode)
    result = run("playtest", game, "--headless", "--exit-after", 1)
    check("playtest a .kine file", result.code == 0 and "GAME STARTED" in result.out, result.all)
    check("playtest reports errors", run("playtest", broken, "--headless", "--exit-after", 1, "--fail-on-error").code == 1)
    check("playtest rejects bad flags", run("playtest", synced, "--nonsense").code == 2
          and run("playtest", synced, "--clients", 9).code == 2)
    check("syncing left the project alone", contents(synced) == untouched)
    leftovers = [path.name for path in pathlib.Path(tempfile.gettempdir()).glob("kinemium-play-*")]
    check("no temporary games are left", not leftovers, leftovers)

    write("My Game/.kinemium-sync.json", json.dumps({**journal, "paused": True}))
    result = run("playtest", synced, "--headless", "--exit-after", 1)
    check("paused sync is respected", result.code == 0 and "OLD MAIN" in result.out and "paused" in result.all, result.all)
    write("My Game/.kinemium-sync.json", json.dumps(journal))
    manifest_path = synced / "scenes/main/default.project.json"
    good = manifest_path.read_text()
    manifest_path.write_text("{")
    result = run("playtest", synced, "--headless", "--exit-after", 1)
    check("a broken project file stops the playtest", result.code == 1 and "default.project.json" in result.all
          and "OLD MAIN" not in result.out, result.all)
    manifest_path.write_text(good)

    old = work / "old"
    old.mkdir()
    (old / "autosave.kine").write_bytes((synced / "autosave.kine").read_bytes())
    manifest("old", ServerScriptService="scripts/server")
    write("old/scripts/server/Main.server.luau", 'print("OLD LAYOUT")')
    result = run("playtest", old, "--headless", "--exit-after", 1)
    check("the old folder layout works", result.code == 0 and "OLD LAYOUT" in result.out and "OLD MAIN" not in result.out, result.all)
    (old / "autosave.kine").unlink()
    result = run("playtest", old, "--headless", "--exit-after", 1)
    check("a project without a save works", result.code == 0 and "OLD LAYOUT" in result.out and "UNSAVED" not in result.out, result.all)

    flags = re.findall(r"^  (--.+?)(?:  |$)", help_text.out, re.M)
    accepted = ["run", game, "--headless", "--exit-after", "0.5"]
    covered = 0
    mode_flags = {"--map", "--address", "--port", "--server", "--client", "--singleplayer", "--editor",
                  "--project", "--headless", "--window", "--script", "--exit-after", "--native-extension-dir",
                  "--no-sync", "--game-library", "--update", "--version", "--help"}
    for line in flags:
        words = line.replace(",", "").split()
        names = [word for word in words if word.startswith("--")]
        value = next((word for word in words if not word.startswith("--")), "")
        if names[0] in mode_flags:
            continue
        for name in names:
            covered += 1
            accepted.append(name)
            if value:
                accepted.append(VALUES.get(name, "1"))
    result = run(*accepted)
    check(f"{covered} flags work together", result.code == 0 and covered > 30, result.all)

    entrypoint = ROOT / "docker/entrypoint.sh"
    fake = write("bin/kinemium", "#!/bin/sh\nfor arg in \"$@\"; do echo \"$arg\"; done\n")
    fake.chmod(0o755)

    def container(arguments: list[str], **variables: str) -> list[str]:
        process = subprocess.run(["sh", str(entrypoint), *arguments], capture_output=True, text=True,
                                 env={"PATH": f"{fake.parent}:{os.environ['PATH']}", **variables})
        return process.stdout.split("\n")[:-1] if process.returncode == 0 else [f"exit {process.returncode}"]

    check("entrypoint: variables", container([], KINEMIUM_MAP="/a b.kine", KINEMIUM_ADDRESS="::", KINEMIUM_PORT="99")
          == ["--server", "--map", "/a b.kine", "--address", "::", "--port", "99"])
    check("entrypoint: arguments win", container(["x.kine", "--port", "5"], KINEMIUM_MAP="/a.kine", KINEMIUM_PORT="99")
          == ["--server", "--port", "99", "x.kine", "--port", "5"])
    check("entrypoint: commands", container(["info", "x.kine"]) == ["info", "x.kine"])
    check("entrypoint: singleplayer", container(["--singleplayer", "--map", "x.kine"])
          == ["--headless", "--singleplayer", "--map", "x.kine"])
    check("entrypoint: no game", container([]) == ["exit 2"])
    check("entrypoint: bad switch", container(["x.kine"], KINEMIUM_VSYNC="maybe") == ["exit 2"])
    missing = []
    for line in flags:
        words = line.replace(",", "").split()
        names = [word for word in words if word.startswith("--")]
        if names[0] in {"--map", "--server", "--client", "--singleplayer", "--editor", "--headless", "--version", "--help"}:
            continue
        variable = "KINEMIUM_" + names[0][2:].upper().replace("-", "_")
        takes_value = len(words) > len(names)
        for value, expected in ([("1", [names[0], "1"])] if takes_value else
                                [("true", [names[0]]), ("false", names[1:])]):
            arguments = container(["x.kine"], **{variable: value})
            if arguments != ["--server", *expected, "x.kine"]:
                missing.append((variable, value, arguments))
    check("entrypoint: every flag has a variable", not missing, missing)

    server = subprocess.Popen([str(BINARY), "serve", str(game), "--address", "127.0.0.1", "--port", "42319",
                               "--script", str(write("joined.luau", """
local player = game:GetService("Players").PlayerAdded:Wait()
print("JOINED", player.Name)
"""))], cwd=work, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    lines: list[str] = []
    reader = threading.Thread(target=lambda: lines.extend(server.stdout), daemon=True)
    reader.start()

    def wait_for(text: str, seconds: float) -> bool:
        deadline = time.time() + seconds
        while time.time() < deadline:
            if any(text in line for line in lines):
                return True
            time.sleep(0.05)
        return False

    check("serve listens", wait_for("listening on 127.0.0.1:42319", 20), "".join(lines))
    client = run("connect", "127.0.0.1:42319", "--username", "Ada", "--headless", "--exit-after", 4)
    check("connect joins", client.code == 0 and wait_for("JOINED\tAda", 5), "".join(lines) + client.all)
    server.send_signal(signal.SIGTERM)
    code = server.wait(40)
    reader.join(5)
    check("serve stops cleanly", code == 0 and any("GAME SAVED" in line for line in lines), (code, "".join(lines)))

    if TEMPLATES:
        result = run("export", game, "--output", "out", "--name", "MyGame", "--max-fps", 30, timeout=120)
        built = work / "out" / "MyGame"
        check("export", result.code == 0 and built.is_file(), result.all)
        if built.is_file():
            played = subprocess.Popen([str(built), "--headless"], cwd=work, env=env, stdout=subprocess.PIPE,
                                      stderr=subprocess.STDOUT, text=True)
            time.sleep(4)
            played.send_signal(signal.SIGTERM)
            output, _ = played.communicate(timeout=40)
            check("the exported game runs", played.returncode == 0 and "GAME STARTED" in output, output)
        result = run("export", project, "--output", "both", "--target", "both", "--address", "127.0.0.1", timeout=120)
        check("export a project", result.code == 0 and (work / "both/KinemiumServer").is_file()
              and (work / "both/KinemiumClient").is_file(), result.all)
        result = run("export", synced, "--output", "synced", "--name", "My Game", timeout=120)
        built = work / "synced" / "My Game"
        check("export syncs a project", result.code == 0 and built.is_file() and "Synced 6 scripts" in result.all,
              (result.all, list((work / "synced").glob("*"))))
        if built.is_file():
            played = subprocess.Popen([str(built), "--headless"], cwd=work, env=env, stdout=subprocess.PIPE,
                                      stderr=subprocess.STDOUT, text=True)
            time.sleep(4)
            played.send_signal(signal.SIGTERM)
            output, _ = played.communicate(timeout=40)
            check("the export has the new scripts", has_new(output), output)
        check("exporting left the synced project alone", contents(synced) == untouched or
              {k: v[0] for k, v in contents(synced).items()} == {k: v[0] for k, v in untouched.items()})
        check("the export left the project alone", sorted(p.name for p in project.iterdir()) == ["autosave.kine"])
    else:
        print("skip  export (pass a template folder as the second argument)")
    check("export needs an address", run("export", game, "--target", "client").code == 2)

if failures:
    sys.exit("cli_smoke: failed: " + ", ".join(failures))
print("cli_smoke: OK")
