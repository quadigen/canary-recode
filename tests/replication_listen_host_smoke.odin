package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

Peer :: struct {
	env:       engine_runtime.Environment,
	script_vm: vm.VM,
}

run_script :: proc(p: ^Peer, source, name: string) {
	ok, err := vm.Run(&p.script_vm, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("replication listen host smoke failed")
	}
}

rep :: proc(p: ^Peer) -> ^services.ReplicatorService {
	return cast(^services.ReplicatorService)services.Ensure_Service(&p.env.services, "ReplicatorService")
}

step :: proc(host, client: ^Peer, count: int) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Render_Step(&host.env, &host.script_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client.env, &client.script_vm, 1.0 / 60.0)
		time.sleep(time.Millisecond)
	}
}

main :: proc() {
	host, client: Peer
	host.script_vm = vm.New()
	client.script_vm = vm.New()
	engine_runtime.Environment_Init(&host.env, &host.script_vm, nil, target.Mode.Singleplayer)
	engine_runtime.Environment_Init(&client.env, &client.script_vm, nil, target.Mode.Client)
	players := cast(^services.Players)services.Ensure_Service(&host.env.services, "Players")
	players.local_player = services.Players_Add(players, host.script_vm.L, 1, "Host")
	run_script(
		&host,
		`
local floor = Instance.new("Part")
floor.Name = "Floor"
floor.Anchored = true
floor.Size = Vector3.new(200, 2, 200)
floor.Position = Vector3.new(0, -1, 0)
floor.Parent = workspace
local remote = Instance.new("RemoteEvent")
remote.Name = "Chat"
remote.Parent = game:GetService("ReplicatedStorage")
heard = {}
remote.OnServerEvent:Connect(function(player, text) table.insert(heard, player.Name .. ":" .. text) end)
joined = {}
game:GetService("Players").PlayerAdded:Connect(function(player) table.insert(joined, player.Name) end)
`,
		"host_scene",
	)
	services.CharacterService_Load_Local_Player(&host.env.services)
	run_script(
		&host,
		`
local rs = game:GetService("ReplicatorService")
assert(rs:StartServer("127.0.0.1", 39481))
assert(game:GetService("RunService"):IsServer() and game:GetService("RunService"):IsClient())
assert(game:GetService("Players").LocalPlayer.Name == "Host")
assert(IsServer and IsClient)
`,
		"host_start",
	)
	run_script(
		&client,
		`
assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39481))
chat = {}
`,
		"client_connect",
	)
	started := time.tick_now()
	for !(rep(&client).replication_finished && rep(&client).handshake_complete) {
		assert(time.tick_since(started) < 20 * time.Second, "the client never joined the listen host")
		step(&host, &client, 1)
	}
	step(&host, &client, 240)
	run_script(
		&host,
		`
local players = game:GetService("Players")
assert(#players:GetPlayers() == 2, "host sees " .. #players:GetPlayers() .. " players")
assert(players.LocalPlayer.Name == "Host" and players.LocalPlayer.UserId == 1)
local guest
for _, p in players:GetPlayers() do if p ~= players.LocalPlayer then guest = p end end
assert(guest and guest.UserId ~= 1, "the guest reused the host's user id")
assert(#joined == 1 and joined[1] == guest.Name)
assert(players.LocalPlayer.Character, "the host lost its character")
guestName = guest.Name
game:GetService("ReplicatedStorage").Chat:FireAllClients("hello from host")
`,
		"host_verify",
	)
	run_script(
		&client,
		`
local players = game:GetService("Players")
assert(players.LocalPlayer and players.LocalPlayer.UserId ~= 1)
local hostPlayer = players:FindFirstChild("Host")
assert(hostPlayer, "the client cannot see the host player")
assert(hostPlayer.UserId == 1)
assert(#players:GetPlayers() == 2)
assert(hostPlayer.Character, "the host's character did not replicate")
game:GetService("ReplicatedStorage").Chat.OnClientEvent:Connect(function(text) table.insert(chat, text) end)
game:GetService("ReplicatedStorage").Chat:FireServer("hi host")
`,
		"client_verify",
	)
	step(&host, &client, 60)
	run_script(&host, `assert(#heard == 1 and heard[1] == guestName .. ":hi host", tostring(heard[1]))`, "host_heard")
	run_script(
		&host,
		`
local character = game:GetService("Players").LocalPlayer.Character
character:PivotTo(CharacterSpawnFrame or CFrame.new(25, 6, 0))
`,
		"host_moves",
	)
	step(&host, &client, 120)
	run_script(
		&client,
		`
local character = game:GetService("Players"):FindFirstChild("Host").Character
local x = character:GetPivot().Position.X
assert(math.abs(x - 25) < 1, "the host's movement did not replicate: " .. x)
`,
		"client_sees_move",
	)
	run_script(&client, `game:GetService("ReplicatorService"):Stop()`, "client_stop")
	step(&host, &client, 60)
	run_script(
		&host,
		`
local players = game:GetService("Players")
assert(#players:GetPlayers() == 1 and players.LocalPlayer.Name == "Host")
assert(players.LocalPlayer.Character)
`,
		"host_after_leave",
	)
	assert(rep(&host).malformed_packets == 0 && rep(&client).malformed_packets == 0)
	run_script(&host, `game:GetService("ReplicatorService"):Stop()`, "host_stop")
	run_script(
		&host,
		`
local players = game:GetService("Players")
assert(players.LocalPlayer and players.LocalPlayer.Parent == players, "stopping the server removed the host")
assert(players.LocalPlayer.Character)
assert(IsServer and IsClient)
`,
		"host_after_stop",
	)
	vm.Close(&host.script_vm)
	vm.Close(&client.script_vm)
	engine_runtime.Environment_Destroy(&host.env)
	engine_runtime.Environment_Destroy(&client.env)
	fmt.println("REPLICATION_LISTEN_HOST_SMOKE_PASSED")
}
