package main

// Roblox-style instance streaming over a real server/client connection:
// StreamingEnabled, StreamingTargetRadius, ModelStreamingMode (Atomic,
// Nonatomic, Persistent, PersistentPerPlayer), Player.ReplicationFocus,
// Player:RequestStreamAroundAsync and turning streaming off.

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(v: ^vm.VM, source, name: string) {
	ok, err := vm.Run(v, source, name)
	if !ok {fmt.eprintln(name); fmt.eprintln(err); panic("instance streaming smoke failed")}
}

settle :: proc(s: ^engine_runtime.Environment, sv: ^vm.VM, c: ^engine_runtime.Environment, cv: ^vm.VM, n: int) {
	for _ in 0 ..< n {
		for pair in ([2]struct {
				e: ^engine_runtime.Environment,
				v: ^vm.VM,
			}{{s, sv}, {c, cv}}) {
			d := services.Find_Service(&pair.e.services, "ReplicatorService")
			services.Replication_Step(cast(^services.ReplicatorService)d.object, pair.v.L, 1.0 / 60.0)
		}
	}
}

main :: proc() {
	sv, cv := vm.New(), vm.New()
	server, client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &sv)
	engine_runtime.Environment_Init(&client, &cv)

	run(&sv, `
assert(workspace.StreamingEnabled and workspace.StreamingTargetRadius == 1024 and workspace.StreamingMinRadius == 64)
assert(not pcall(function() workspace.StreamingTargetRadius = -1 end))
workspace.StreamingTargetRadius = 400
assert(game:GetService("ReplicatorService").RelevancyDistance == 400, "the radius drives the replicator")
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39341))

local function part(name, x, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = Vector3.new(2, 2, 2)
	p.CFrame = CFrame.new(x, 0, 0)
	p.Parent = parent or workspace
	return p
end
local function model(name, mode)
	local m = Instance.new("Model", workspace)
	m.Name = name
	m.ModelStreamingMode = mode
	assert(m.ModelStreamingMode == mode)
	return m
end
local floor = part("Spawn", 0)
floor.Size = Vector3.new(60, 1, 60)
part("Near", 40)
part("Island", 8000)
part("Beacon", 3000)
part("BeaconNeighbor", 3100)
part("Faraway", 9500)
local atomic = model("AtomicModel", Enum.ModelStreamingMode.Atomic)
part("AtomicNear", 100, atomic)
part("AtomicFar", 2000, atomic)
local split = model("SplitModel", Enum.ModelStreamingMode.Nonatomic)
part("SplitNear", 100, split)
part("SplitFar", 2000, split)
part("PersistentPart", 5000, model("PersistentModel", Enum.ModelStreamingMode.Persistent))
perPlayer = model("PerPlayerModel", Enum.ModelStreamingMode.PersistentPerPlayer)
part("PerPlayerPart", 6000, perPlayer)
`, "server")
	run(&cv, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39341))`, "client")
	settle(&server, &sv, &client, &cv, 400)

	run(&cv, `
local function has(name) return workspace:FindFirstChild(name, true) ~= nil end
assert(has("Near"), "parts inside the radius stream in")
assert(not has("Island") and not has("Beacon") and not has("Faraway"), "parts outside the radius stay out")
assert(has("AtomicNear") and has("AtomicFar"), "an Atomic model streams whole")
assert(has("SplitNear") and not has("SplitFar"), "a Nonatomic model streams per part")
assert(has("PersistentPart"), "a Persistent model always streams")
assert(not has("PerPlayerPart"), "PersistentPerPlayer streams only to listed players")
`, "first look")

	run(&sv, `
player = game:GetService("Players"):GetPlayers()[1]
assert(player, "no player joined")
perPlayer:AddPersistentPlayer(player)
assert(perPlayer:GetPersistentPlayers()[1] == player)
player:RequestStreamAroundAsync(Vector3.new(8000, 0, 0))
player.ReplicationFocus = workspace.Beacon
assert(player.ReplicationFocus == workspace.Beacon)
`, "focus")
	settle(&server, &sv, &client, &cv, 300)
	run(&cv, `
local function has(name) return workspace:FindFirstChild(name, true) ~= nil end
assert(has("PerPlayerPart"), "AddPersistentPlayer streams the model to that player")
assert(has("Island"), "RequestStreamAroundAsync streams the requested area")
assert(has("Beacon") and has("BeaconNeighbor"), "ReplicationFocus moves the streaming center")
assert(not has("Near"), "content near the old center streams out")
`, "second look")

	run(&sv, `
perPlayer:RemovePersistentPlayer(player)
player.ReplicationFocus = nil
player:RequestStreamAroundAsync(Vector3.new(8000, 0, 0), 0)
`, "reset")
	settle(&server, &sv, &client, &cv, 300)
	run(&cv, `
local function has(name) return workspace:FindFirstChild(name, true) ~= nil end
assert(not has("PerPlayerPart") and not has("Island") and not has("Beacon"), "removed focus streams out")
assert(has("Near"), "the character center applies again")
`, "third look")

	run(&sv, `workspace.StreamingEnabled = false`, "disable")
	settle(&server, &sv, &client, &cv, 300)
	run(&cv, `
local function has(name) return workspace:FindFirstChild(name, true) ~= nil end
for _, name in {"Near", "Island", "Beacon", "Faraway", "SplitFar", "PerPlayerPart"} do
	assert(has(name), name .. " must replicate when streaming is off")
end
`, "streaming off")

	run(&cv, `game:GetService("ReplicatorService"):Stop()`, "client stop")
	run(&sv, `game:GetService("ReplicatorService"):Stop()`, "server stop")
	fmt.println("INSTANCE_STREAMING_SMOKE_PASSED")
	engine_runtime.Environment_Destroy(&client)
	engine_runtime.Environment_Destroy(&server)
}
