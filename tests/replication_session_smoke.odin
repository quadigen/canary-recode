package main

import engine_runtime "../src/engine/runtime"
import target "../src/engine/target"
import services "../src/engine/services"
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
		panic("replication session smoke failed")
	}
}

rep :: proc(p: ^Peer) -> ^services.ReplicatorService {
	return cast(^services.ReplicatorService)services.Ensure_Service(&p.env.services, "ReplicatorService")
}

players_of :: proc(p: ^Peer) -> ^services.Players {
	return cast(^services.Players)services.Ensure_Service(&p.env.services, "Players")
}

step :: proc(server, client: ^Peer, count: int) {
	for _ in 0 ..< count {
		services.Replication_Step(rep(server), server.script_vm.L, 1.0 / 60.0)
		services.Replication_Step(rep(client), client.script_vm.L, 1.0 / 60.0)
		time.sleep(time.Millisecond)
	}
}

Condition :: proc(server, client: ^Peer) -> bool

step_until :: proc(server, client: ^Peer, done: Condition, label: string, extra := 30) {
	started := time.tick_now()
	for !done(server, client) {
		if time.tick_since(started) > 15 * time.Second {
			fmt.eprintln("timed out waiting for", label)
			panic("replication session smoke timed out")
		}
		step(server, client, 1)
	}
	step(server, client, extra)
}

joined :: proc(server, client: ^Peer) -> bool {
	s := rep(server)
	c := rep(client)
	return len(s.peers) == 1 && s.peers[0].handshake_complete && c.handshake_complete && c.replication_finished
}

held :: proc(server, client: ^Peer) -> bool {
	s := rep(server)
	return len(s.peers) == 1 && s.peers[0].detached
}

resumed :: proc(server, client: ^Peer) -> bool {
	s := rep(server)
	c := rep(client)
	return s.sessions_resumed > 0 && c.handshake_complete && !c.reconnecting
}

expired :: proc(server, client: ^Peer) -> bool {
	return len(rep(server).peers) == 0
}

client_ended :: proc(server, client: ^Peer) -> bool {
	return rep(client).session_ended
}

new_peer :: proc(p: ^Peer, mode: target.Mode) {
	p.script_vm = vm.New()
	engine_runtime.Environment_Init(&p.env, &p.script_vm, nil, mode)
}

free_peer :: proc(p: ^Peer) {
	vm.Close(&p.script_vm)
	engine_runtime.Environment_Destroy(&p.env)
}

CLIENT_HOOKS :: `
local rs = game:GetService("ReplicatorService")
events = {}
rs.Disconnected:Connect(function(code, reason) table.insert(events, "disconnected:" .. code .. ":" .. reason) end)
rs.Reconnecting:Connect(function(attempt) reconnectAttempts = attempt end)
rs.Reconnected:Connect(function() table.insert(events, "reconnected") end)
`

kick_flow :: proc() {
	server, client: Peer
	new_peer(&server, .Server)
	new_peer(&client, .Client)
	run_script(
		&server,
		`
game:GetService("CharacterService").CharacterAutoLoads = false
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39411))
`,
		"kick_server",
	)
	run_script(&client, CLIENT_HOOKS, "kick_hooks")
	run_script(&client, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39411))`, "kick_connect")
	step_until(&server, &client, joined, "kick join")
	assert(len(rep(&server).peers[0].session_token) == 48, "the server issued no session token")
	assert(rep(&client).session_token == rep(&server).peers[0].session_token)
	run_script(
		&server,
		`
local players = game:GetService("Players"):GetPlayers()
assert(#players == 1)
players[1]:Kick("bye now")
assert(#game:GetService("Players"):GetPlayers() == 0)
`,
		"kick",
	)
	step_until(&server, &client, client_ended, "kick delivery")
	run_script(
		&client,
		`
local rs = game:GetService("ReplicatorService")
assert(#events == 1 and events[1] == "disconnected:Kicked:bye now", tostring(events[1]))
assert(rs.DisconnectCode == "Kicked" and rs.DisconnectReason == "bye now")
assert(not rs.Connected and not rs.IsReconnecting)
`,
		"kick_verify",
	)
	step(&server, &client, 60)
	assert(len(rep(&server).peers) == 0, "the kicked peer was kept")
	assert(rep(&server).players_kicked == 1)
	assert(rep(&client).reconnect_attempts == 0, "a kicked client tried to reconnect")
	run_script(&client, `game:GetService("ReplicatorService"):Stop()`, "kick_stop_client")
	run_script(&server, `game:GetService("ReplicatorService"):Stop()`, "kick_stop_server")
	free_peer(&server)
	free_peer(&client)
}

resume_flow :: proc() {
	server, client: Peer
	new_peer(&server, .Server)
	new_peer(&client, .Client)
	run_script(
		&server,
		`
game:GetService("CharacterService").CharacterAutoLoads = false
local function part(name)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Position = Vector3.new(0, 5, 0)
	p.Parent = workspace
	return p
end
marker = part("Marker")
doomed = part("Doomed")
removed = 0
game:GetService("Players").PlayerRemoving:Connect(function() removed += 1 end)
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39412))
`,
		"resume_server",
	)
	run_script(&client, CLIENT_HOOKS, "resume_hooks")
	run_script(&client, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39412))`, "resume_connect")
	step_until(&server, &client, joined, "resume join")
	run_script(
		&client,
		`
markerBefore = workspace:FindFirstChild("Marker")
assert(markerBefore and workspace:FindFirstChild("Doomed"))
localBefore = game:GetService("Players").LocalPlayer
assert(localBefore)
`,
		"resume_capture",
	)
	user_id := players_of(&client).local_player.user_id
	services.transport_peer_disconnect_now(rep(&server).peers[0].peer)
	step_until(&server, &client, held, "server holds the session", 0)
	run_script(
		&server,
		`
assert(#game:GetService("Players"):GetPlayers() == 1, "a held player was removed")
assert(removed == 0)
doomed:Destroy()
local late = Instance.new("Part")
late.Name = "Late"
late.Anchored = true
late.Parent = workspace
marker.Transparency = 0.5
`,
		"resume_change_while_held",
	)
	step_until(&server, &client, resumed, "resume")
	step(&server, &client, 120)
	assert(players_of(&client).local_player != nil)
	assert(players_of(&client).local_player.user_id == user_id, "the resumed session changed user id")
	run_script(
		&client,
		`
local rs = game:GetService("ReplicatorService")
assert(rs.Connected and not rs.IsReconnecting)
assert(reconnectAttempts and reconnectAttempts >= 1)
assert(events[#events] == "reconnected", tostring(events[#events]))
assert(workspace:FindFirstChild("Marker") == markerBefore, "the resumed world was rebuilt")
assert(game:GetService("Players").LocalPlayer == localBefore)
assert(workspace:FindFirstChild("Doomed") == nil, "a part destroyed while held survived")
assert(workspace:FindFirstChild("Late"), "a part created while held never arrived")
assert(math.abs(markerBefore.Transparency - 0.5) < 1e-3, "a change made while held was lost")
`,
		"resume_verify",
	)
	run_script(&server, `assert(removed == 0)`, "resume_no_remove")
	assert(rep(&server).sessions_resumed == 1)
	assert(rep(&client).malformed_packets == 0 && rep(&server).malformed_packets == 0)

	rep(&client).auto_reconnect = false
	rep(&server).reconnect_grace_period = 0.5
	services.transport_peer_disconnect_now(rep(&server).peers[0].peer)
	step_until(&server, &client, expired, "grace expiry")
	run_script(&server, `assert(removed == 1 and #game:GetService("Players"):GetPlayers() == 0)`, "expired_verify")
	step_until(&server, &client, client_ended, "client notices the loss")
	run_script(
		&client,
		`
assert(events[#events] == "disconnected:ConnectionLost:", tostring(events[#events]))
`,
		"expired_client_verify",
	)
	run_script(&client, `game:GetService("ReplicatorService"):Stop()`, "resume_stop_client")
	run_script(&server, `game:GetService("ReplicatorService"):Stop()`, "resume_stop_server")
	free_peer(&server)
	free_peer(&client)
}

fresh_after_restart_flow :: proc() {
	server, client: Peer
	new_peer(&server, .Server)
	new_peer(&client, .Client)
	run_script(
		&server,
		`
game:GetService("CharacterService").CharacterAutoLoads = false
local p = Instance.new("Part")
p.Name = "Old"
p.Anchored = true
p.Parent = workspace
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39413))
`,
		"restart_server",
	)
	run_script(&client, CLIENT_HOOKS, "restart_hooks")
	run_script(&client, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39413))`, "restart_connect")
	step_until(&server, &client, joined, "restart join")
	run_script(&client, `assert(workspace:FindFirstChild("Old"))`, "restart_has_old")
	rep(&server).reconnect_grace_period = 0
	services.transport_peer_disconnect_now(rep(&server).peers[0].peer)
	step_until(&server, &client, expired, "server forgets the client", 0)
	run_script(
		&server,
		`
workspace.Old:Destroy()
local p = Instance.new("Part")
p.Name = "New"
p.Anchored = true
p.Parent = workspace
`,
		"restart_replace",
	)
	rebuilt :: proc(server, client: ^Peer) -> bool {
		c := rep(client)
		return c.handshake_complete && c.replication_finished && !c.reconnecting
	}
	step_until(&server, &client, rebuilt, "fresh session")
	step(&server, &client, 60)
	run_script(
		&client,
		`
assert(workspace:FindFirstChild("Old") == nil, "a stale part survived a fresh session")
assert(workspace:FindFirstChild("New"))
assert(game:GetService("Players").LocalPlayer)
`,
		"restart_verify",
	)
	assert(players_of(&client).local_player.user_id == 2, "a fresh session should be a new user")
	run_script(&client, `game:GetService("ReplicatorService"):Stop()`, "restart_stop_client")
	run_script(&server, `game:GetService("ReplicatorService"):Stop()`, "restart_stop_server")
	free_peer(&server)
	free_peer(&client)
}

shutdown_flow :: proc() {
	server, client: Peer
	new_peer(&server, .Server)
	new_peer(&client, .Client)
	run_script(
		&server,
		`
game:GetService("CharacterService").CharacterAutoLoads = false
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39414))
`,
		"shutdown_server",
	)
	run_script(&client, CLIENT_HOOKS, "shutdown_hooks")
	run_script(&client, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39414))`, "shutdown_connect")
	step_until(&server, &client, joined, "shutdown join")
	stats_ready :: proc(server, client: ^Peer) -> bool {
		_, ok := services.transport_peer_status(rep(client).remote)
		return ok && rep(server).peers[0].ping_ms >= 0
	}
	step_until(&server, &client, stats_ready, "connection stats", 60)
	run_script(
		&server,
		`
local rs = game:GetService("ReplicatorService")
local player = game:GetService("Players"):GetPlayers()[1]
local stats = rs:GetConnectionStats(player)
assert(stats and stats.measured and stats.transport == "SteamNetworkingSockets", tostring(stats and stats.transport))
assert(stats.userId == player.UserId, tostring(stats.userId))
assert(stats.ping >= 0 and stats.pingMs < 1000, tostring(stats.ping))
assert(stats.quality >= -1 and stats.quality <= 1, tostring(stats.quality))
assert(stats.encrypted and not stats.relayed and not stats.held)
assert(type(player:GetNetworkPing()) == "number")
local all = rs:GetStats()
assert(#all.connections == 1 and all.connections[1].userId == player.UserId)
assert(all.heldSessions == 0)
`,
		"server_stats",
	)
	run_script(
		&client,
		`
local stats = game:GetService("ReplicatorService"):GetConnectionStats()
assert(stats and stats.measured and stats.transport == "SteamNetworkingSockets")
`,
		"client_stats",
	)
	run_script(&server, `game:GetService("ReplicatorService"):Shutdown("maintenance")`, "shutdown")
	step_until(&server, &client, client_ended, "shutdown delivery")
	step(&server, &client, 30)
	run_script(
		&client,
		`
assert(events[#events] == "disconnected:ServerShutdown:maintenance", tostring(events[#events]))
assert(not game:GetService("ReplicatorService").IsReconnecting)
`,
		"shutdown_verify",
	)
	assert(len(rep(&server).peers) == 0)
	run_script(&client, `game:GetService("ReplicatorService"):Stop()`, "shutdown_stop_client")
	run_script(&server, `game:GetService("ReplicatorService"):Stop()`, "shutdown_stop_server")
	free_peer(&server)
	free_peer(&client)
}

bind_to_close_flow :: proc() {
	p: Peer
	new_peer(&p, .Server)
	run_script(
		&p,
		`
closeOrder = {}
game:BindToClose(function()
	table.insert(closeOrder, "a-start")
	task.wait(0.1)
	table.insert(closeOrder, "a-end")
end)
game:BindToClose(function() table.insert(closeOrder, "b") end)
`,
		"bind",
	)
	threads := services.DataModel_Begin_Close(p.script_vm.L, p.env.services.data_model)
	defer services.DataModel_Close_Release(p.script_vm.L, &threads)
	run_script(&p, `assert(#closeOrder == 2 and closeOrder[1] == "a-start" and closeOrder[2] == "b")`, "bind_started")
	assert(services.DataModel_Close_Pending(p.script_vm.L, &threads), "a yielding close handler was not tracked")
	started := time.tick_now()
	for services.DataModel_Close_Pending(p.script_vm.L, &threads) {
		assert(time.tick_since(started) < 5 * time.Second, "a close handler never finished")
		engine_runtime.Environment_Update_Step(&p.env, &p.script_vm, 1.0 / 60.0)
		time.sleep(5 * time.Millisecond)
	}
	run_script(&p, `assert(#closeOrder == 3 and closeOrder[3] == "a-end")`, "bind_finished")
	free_peer(&p)
}

main :: proc() {
	kick_flow()
	resume_flow()
	fresh_after_restart_flow()
	shutdown_flow()
	bind_to_close_flow()
	fmt.println("REPLICATION_SESSION_SMOKE_PASSED")
}
