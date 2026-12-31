from __future__ import annotations

import argparse
import os
import pathlib
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parents[1]
CALLS = 25
NAMES = ("Ada", "Ben", "Cleo")

MAKE = """
local floor = Instance.new("SpawnLocation")
floor.Name = "Floor"
floor.Size = Vector3.new(60, 1, 60)
floor.Anchored = true
floor.Parent = workspace
local models = Instance.new("Folder")
models.Name = "LargeWorld"
for i = 1, 4000 do
	local part = Instance.new("Part")
	part.Name = "Block" .. i
	part.Anchored = true
	part.Size = Vector3.new(1 + i % 7, 1, 1 + i % 5)
	part.Color = Color3.fromRGB(i % 255, i * 7 % 255, i * 13 % 255)
	part.Position = Vector3.new(i % 60, 20 + i // 60, i * 3 % 60)
	part:SetAttribute("Label", string.rep(tostring(i * 7919), 12))
	part.Parent = models
end
models.Parent = game:GetService("ReplicatedStorage")
task.wait(0.05)
game:GetService("ExportService"):ExportToFileSync((...))
"""

SERVER = """
local Players = game:GetService("Players")
local stores = game:GetService("DataStoreService")
local store = stores:GetDataStore("KineE2E")
local ranks = stores:GetOrderedDataStore("KineE2ERanks")

local function show(name, value)
	print("E2E " .. name .. "=" .. tostring(value))
end

game:GetService("ReplicatorService").ReconnectGracePeriod = 2

show("stored_total", store:GetAsync("total"))
show("stored_spawned", store:GetAsync("spawned"))
show("stored_closed", store:GetAsync("closed"))
show("stored_crash", store:GetAsync("crash"))
local profile = store:GetAsync("profile")
show("stored_profile", profile and (profile.name .. "/" .. profile.items[2] .. "/" .. tostring(profile.nested.ok)))
show("stored_removed", store:GetAsync("removed"))

local folder = Instance.new("Folder")
folder.Name = "KineE2E"
local event = Instance.new("RemoteEvent")
event.Name = "Event"
event.Parent = folder
local call = Instance.new("RemoteFunction")
call.Name = "Call"
call.Parent = folder
local part = Instance.new("Part")
part.Name = "KineE2EPart"
part.Anchored = true
part.Position = Vector3.new(3, 40, -7)
part:SetAttribute("Mark", "first")
part.Parent = workspace

local ready = {}
event.OnServerEvent:Connect(function(player, message)
	if message.kind == "ready" then
		assert(message.list[3] == 30 and message.nested.text == "héllo", "the event payload changed")
		ready[player.Name] = true
		local count = 0
		for _ in ready do count += 1 end
		if count == #EXPECTED then
			part:SetAttribute("Mark", "second")
			part.Position = Vector3.new(9, 41, -7)
			event:FireAllClients("go", count)
		end
	end
end)

call.OnServerInvoke = function(player, action, value)
	if action == "add" then
		local total = store:UpdateAsync("total", function(old) return (old or 0) + value end)
		return total
	elseif action == "visit" then
		local visits = store:IncrementAsync("visits/" .. player.Name, 1)
		ranks:SetAsync(player.Name, visits)
		return visits
	end
	return "pong " .. tostring(value)
end

local function joined(player)
	print("E2E joined " .. player.Name)
end
Players.PlayerAdded:Connect(joined)
for _, player in Players:GetPlayers() do joined(player) end
Players.PlayerRemoving:Connect(function(player)
	print("E2E left " .. player.Name)
end)

game:BindToClose(function()
	task.wait(0.2)
	store:SetAsync("closed", (store:GetAsync("closed") or 0) + 1)
	print("E2E closed")
end)

store:SetAsync("profile", { name = "Zoë", items = { "sword", "lamp" }, nested = { ok = true } })
store:SetAsync("removed", 1)
store:RemoveAsync("removed")
store:SetAsync("crash", RUN)
if RUN == 1 then
	local left = CALLS
	for i = 1, CALLS do
		task.spawn(function()
			store:UpdateAsync("spawned", function(old) return (old or 0) + 1 end)
			left -= 1
		end)
	end
	while left > 0 do task.wait() end
end
show("spawned", store:GetAsync("spawned"))
folder.Parent = game:GetService("ReplicatedStorage")
print("E2E server ready")

while true do
	task.wait(0.5)
	local page = ranks:GetSortedAsync(false, 10):GetCurrentPage()
	local text = {}
	for _, row in page do table.insert(text, row.key .. ":" .. tostring(row.value)) end
	print("E2E ranks " .. table.concat(text, ","))
end
"""

CLIENT = """
local Players = game:GetService("Players")
local folder = game:GetService("ReplicatedStorage"):WaitForChild("KineE2E", 30)
assert(folder, "the server's folder never replicated")
local event = folder:WaitForChild("Event", 10)
local call = folder:WaitForChild("Call", 10)
local part = workspace:WaitForChild("KineE2EPart", 10)
print("E2E connected " .. Players.LocalPlayer.Name)
Players.PlayerAdded:Connect(function(player) print("E2E sees join " .. player.Name) end)
Players.PlayerRemoving:Connect(function(player) print("E2E sees leave " .. player.Name) end)
local started = false
event.OnClientEvent:Connect(function(message, value)
	if message == "go" and value == #EXPECTED then started = true end
end)
print("E2E visits=" .. tostring(call:InvokeServer("visit")))
local waiting, lost = CALLS * 4, 0
for i = 1, CALLS * 4 do
	task.spawn(function()
		if call:InvokeServer("ping", "join" .. i) ~= "pong join" .. i then lost += 1 end
		waiting -= 1
	end)
	task.wait(0.03)
end
while waiting > 0 do task.wait() end
print("E2E lost while joining=" .. lost)

if REJOIN then
	local listed = os.clock() + 5
	while #Players:GetPlayers() < #EXPECTED and os.clock() < listed do task.wait() end
	print("E2E players=" .. #Players:GetPlayers())
	assert(part:GetAttribute("Mark") == "second", "a late join missed an earlier change")
	print("E2E late join")
else
	event:FireServer({ kind = "ready", list = { 10, 20, 30 }, nested = { text = "héllo" } })
	local limit = os.clock() + 30
	while not started and os.clock() < limit do task.wait() end
	assert(started, "the broadcast never arrived")
	while (part:GetAttribute("Mark") ~= "second" or (part.Position - Vector3.new(9, 41, -7)).Magnitude > 0.1) and os.clock() < limit do task.wait() end
	assert(part:GetAttribute("Mark") == "second", "the attribute change never arrived")
	assert((part.Position - Vector3.new(9, 41, -7)).Magnitude <= 0.1, "the move never arrived")
	local listed = os.clock() + 5
	while #Players:GetPlayers() < #EXPECTED and os.clock() < listed do task.wait() end
	print("E2E players=" .. #Players:GetPlayers())
	local left, seen = CALLS, {}
	for i = 1, CALLS do
		task.spawn(function()
			local total = call:InvokeServer("add", 1)
			assert(type(total) == "number" and not seen[total], "an update was lost: " .. tostring(total))
			seen[total] = true
			left -= 1
		end)
	end
	while left > 0 and os.clock() < limit do task.wait() end
	assert(left == 0, left .. " calls never returned")
	print("E2E updates done")
end

local index = 0
while true do
	index += 1
	assert(call:InvokeServer("ping", index) == "pong " .. index, "a ping got the wrong answer")
	print("E2E ping " .. index)
	task.wait(0.25)
end
"""


class Peer:
    def __init__(self, test: "Test", label: str, *args: object):
        self.label = label
        self.path = test.work / f"{label}.log"
        self.file = self.path.open("wb")
        self.process = subprocess.Popen([str(test.binary), *map(str, args)], cwd=test.work, env=test.env,
                                        stdin=subprocess.DEVNULL, stdout=self.file, stderr=subprocess.STDOUT)

    def text(self) -> str:
        return self.path.read_text(errors="replace")

    def wait(self, pattern: str, seconds: float) -> re.Match | None:
        limit = time.monotonic() + seconds
        while True:
            ended = self.process.poll() is not None
            if found := re.search(pattern, self.text(), re.M):
                return found
            if ended or time.monotonic() > limit:
                return None
            time.sleep(0.05)

    def pings(self) -> int:
        return max(map(int, re.findall(r"E2E ping (\d+)", self.text())), default=0)

    def stop(self, how: int, seconds: float = 35) -> int | None:
        if self.process.poll() is None:
            self.process.send_signal(how)
        try:
            return self.process.wait(seconds)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()
            return None
        finally:
            self.file.close()


class Test:
    def __init__(self, binary: pathlib.Path, game: pathlib.Path | None, scene: str, work: pathlib.Path):
        self.binary, self.work, self.scene = binary, work, scene
        self.failures: list[str] = []
        self.peers: list[Peer] = []
        self.runs = 0
        self.env = dict(os.environ, HOME=str(work), XDG_DATA_HOME=str(work / "data"),
                        XDG_CACHE_HOME=str(work / "cache"), XDG_CONFIG_HOME=str(work / "config"),
                        KINEMIUM_SENTRY_DSN="", KINEMIUM_DATASTORE_PATH=str(work / "store"))
        for name in ("KINEMIUM_DATASTORE_BACKEND", "KINEMIUM_DATASTORE_BACKEND_URL"):
            self.env.pop(name, None)
        self.game = work / "game.kine"
        if game:
            shutil.copyfile(game / "autosave.kine" if game.is_dir() else game, self.game)
        else:
            make = self.write("make.luau", MAKE)
            subprocess.run([str(binary), "exec", str(make), "--", str(self.game)], cwd=work, env=self.env,
                           check=True, timeout=60, stdout=subprocess.DEVNULL)

    def write(self, name: str, source: str, **values: str) -> pathlib.Path:
        head = "".join(f"local {key} = {value}\n" for key, value in values.items())
        path = self.work / name
        path.write_text(head + source, encoding="utf-8")
        return path

    def check(self, name: str, passed: object, *peers: Peer) -> bool:
        print(("ok    " if passed else "FAIL  ") + name, flush=True)
        if not passed:
            self.failures.append(name)
            for peer in peers:
                print(f"----- {peer.label}\n" + "\n".join(peer.text().splitlines()[-25:]))
        return bool(passed)

    def expected(self) -> str:
        return "{" + ",".join(f'"{name}"' for name in NAMES) + "}"

    def server(self) -> Peer:
        self.runs += 1
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", 0))
            self.port = probe.getsockname()[1]
        script = self.write(f"server{self.runs}.luau", SERVER, EXPECTED=self.expected(), RUN=str(self.runs),
                            CALLS=str(CALLS))
        scene = ("--scene", self.scene) if self.scene else ()
        peer = Peer(self, f"server{self.runs}", "--server", "--headless", "--map", self.game, *scene,
                    "--address", "127.0.0.1", "--port", self.port, "--no-update", "--script", script)
        self.peers.append(peer)
        self.check(f"server {self.runs} starts", peer.wait(r"E2E server ready", 40), peer)
        return peer

    def client(self, name: str, rejoin: bool = False) -> Peer:
        label = name + ("-again" if rejoin else "")
        script = self.write(f"{label}.luau", CLIENT, EXPECTED=self.expected(), CALLS=str(CALLS),
                            REJOIN=str(rejoin).lower())
        peer = Peer(self, label, "--client", "--headless", "--address", "127.0.0.1", "--port", self.port,
                    "--username", name, "--no-update", "--script", script)
        self.peers.append(peer)
        return peer

    def run(self) -> None:
        server = self.server()
        for key in ("total", "spawned", "closed", "crash", "profile"):
            self.check(f"a new store has no {key}", re.search(rf"E2E stored_{key}=nil$", server.text(), re.M), server)
        clients = [self.client(name) for name in NAMES]
        for client in clients:
            self.check(f"{client.label} replicates and updates", client.wait(r"E2E updates done", 60), client, server)
            self.check(f"{client.label} loses no calls while joining",
                       re.search(r"E2E lost while joining=0$", client.text(), re.M), client)
            self.check(f"{client.label} is on its first visit", re.search(r"E2E visits=1$", client.text(), re.M), client)
            self.check(f"the server saw {client.label} join", server.wait(rf"E2E joined {client.label}$", 5), server)

        self.check("overlapping server updates all count", re.search(rf"E2E spawned={CALLS}$", server.text(), re.M), server)
        for client in clients:
            self.check(f"{client.label} lists every player", re.search(rf"E2E players={len(NAMES)}$", client.text(), re.M), client)

        ada, ben, cleo = clients
        before = (ada.pings(), ben.pings())
        cleo.stop(signal.SIGKILL)
        self.check("the server notices a crashed client", server.wait(r"E2E left Cleo$", 60), server)
        for client, count in zip((ada, ben), before):
            self.check(f"{client.label} keeps playing", client.wait(rf"E2E ping {count + 4}$", 15), client, server)
        again = self.client("Cleo", True)
        self.check("a crashed player can rejoin", again.wait(r"E2E late join$", 45), again, server)
        self.check("a rejoined client lists every player", re.search(r"E2E players=3$", again.text(), re.M), again)
        for client in (ada, ben):
            self.check(f"{client.label} sees the crash and the rejoin",
                       client.wait(r"E2E sees leave Cleo$[\s\S]*E2E sees join Cleo$", 5), client)
        self.check("a rejoin finds the saved visits", re.search(r"E2E visits=2$", again.text(), re.M), again)
        self.check("ordered stores sort by value", server.wait(r"E2E ranks Cleo:2,", 10), server)

        code = server.stop(signal.SIGTERM)
        self.check("the server closes cleanly", code == 0 and "E2E closed" in server.text(), server)
        for client in (ada, ben, again):
            errors = re.findall(r"^.*(?:never |got the wrong|was lost|missed an).*$", client.text(), re.M)
            self.check(f"{client.label} had no errors", not errors, client)
            client.stop(signal.SIGKILL)

        server = self.server()
        for name, key, value in (("concurrent updates", "total", CALLS * len(NAMES)), ("overlapping updates", "spawned", CALLS), ("BindToClose saves", "closed", 1),
                                 ("tables", "profile", "Zoë/lamp/true"), ("removals", "removed", "nil")):
            self.check(f"{name} survive a restart", re.search(rf"E2E stored_{key}={value}$", server.text(), re.M), server)
        server.stop(signal.SIGKILL)
        server = self.server()
        self.check("a finished save survives a server crash",
                   re.search(r"E2E stored_crash=2$", server.text(), re.M), server)
        self.check("a crash keeps older data",
                   re.search(rf"E2E stored_total={CALLS * len(NAMES)}$", server.text(), re.M), server)
        server.stop(signal.SIGKILL)


def isolate(allowed: bool) -> None:
    if allowed or os.environ.get("KINE_E2E_ISOLATED"):
        return
    probe = subprocess.run(["unshare", "-rn", "true"], capture_output=True) if shutil.which("unshare") else None
    if probe is None or probe.returncode != 0:
        sys.exit("Can't cut this game off from the internet here. Add --allow-network to run it anyway.")
    os.environ["KINE_E2E_ISOLATED"] = "1"
    os.execvp("unshare", ["unshare", "-rn", "sh", "-c", 'ip link set lo up && exec "$@"', "sh",
                          sys.executable, *sys.argv])


def main() -> int:
    parser = argparse.ArgumentParser(description="Multiplayer and DataStore test with real processes")
    parser.add_argument("binary", nargs="?", type=pathlib.Path, default=ROOT / "build/kinemium")
    parser.add_argument("--game", type=pathlib.Path, help="a .kine file or project folder to test instead of a small one")
    parser.add_argument("--scene", default="")
    parser.add_argument("--allow-network", action="store_true")
    args = parser.parse_args()
    if os.name == "nt":
        print("This test needs POSIX signals")
        return 0
    if args.game:
        isolate(args.allow_network)
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="kinemium-e2e-") as folder:
        test = Test(args.binary.resolve(), args.game and args.game.resolve(), args.scene, pathlib.Path(folder))
        try:
            test.run()
        finally:
            for peer in test.peers:
                peer.stop(signal.SIGKILL)
    print(f"{len(test.failures)} failures in {time.monotonic() - started:.0f} s")
    if not test.failures:
        print("MULTIPLAYER_DATASTORE_PASSED")
    return 1 if test.failures else 0


if __name__ == "__main__":
    sys.exit(main())
