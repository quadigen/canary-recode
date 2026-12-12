package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

@(private = "file")
expect_ok :: proc(err: serializer.Error, what: string) {
	if serializer.Error_Is_None(err) {return}
	copy := err
	message := serializer.Error_String(copy)
	serializer.Error_Delete(&copy)
	panic(fmt.tprintf("%s: %s", what, message))
}

@(private = "file")
add_part :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM, name: string) -> ^classes.Object {
	part, ok := classes.Push_New(&environment.classes, script_vm, "Part")
	assert(ok && part != nil)
	classes.Set_Name(part, name)
	classes.Set_Parent(part, services.Ensure_Service(&environment.services, "Workspace"))
	vm.Pop(script_vm.L)
	return part
}

@(private = "file")
run :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	assert(ok, err)
}

@(private = "file")
step_pair :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	frames: int,
) {
	for _ in 0 ..< frames {
		engine_runtime.Environment_Render_Step(server, server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(client, client_vm, 1.0 / 60.0)
		engine_runtime.Environment_Update_Step(server, server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Update_Step(client, client_vm, 1.0 / 60.0)
	}
}

@(private = "file")
workspace_has :: proc(environment: ^engine_runtime.Environment, name: string) -> bool {
	workspace := services.Ensure_Service(&environment.services, "Workspace")
	return classes.Find_First_Child(workspace, name) != nil
}

@(private = "file")
wait_for_client_scene :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	client_rep: ^services.ReplicatorService,
	marker: string,
) -> bool {
	started := time.tick_now()
	for time.tick_since(started) < 20 * time.Second {
		step_pair(server, server_vm, client, client_vm, 10)
		if client_rep.scene_ready &&
		   client_rep.replication_finished &&
		   workspace_has(client, marker) {return true}
		time.sleep(2 * time.Millisecond)
	}
	return false
}

main :: proc() {
	source_vm := vm.New()
	source: engine_runtime.Environment
	engine_runtime.Environment_Init(&source, &source_vm)
	lobby_marker := add_part(&source, &source_vm, "LobbyMarker")
	lobby_data, lobby_err := serializer.Serialize(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
	)
	expect_ok(lobby_err, "serialize the lobby scene")
	classes.Destroy_Hierarchy(lobby_marker)
	add_part(&source, &source_vm, "MainMarker")

	scenes := []serializer.Kine_Scene{{name = "lobby", data = lobby_data}}
	file_data, file_err := serializer.Serialize(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
		scenes = scenes,
	)
	expect_ok(file_err, "serialize the main scene with its scenes")
	delete(lobby_data)
	engine_runtime.Environment_Destroy(&source)
	vm.Close(&source_vm)

	server_vm := vm.New()
	client_vm := vm.New()
	server: engine_runtime.Environment
	client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)
	assert(engine_runtime.Load_Map_From_Data(&server, &server_vm, file_data, "scenes.kine"))
	assert(workspace_has(&server, "MainMarker"))

	run(&server_vm, `assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39931))`, "server start")
	run(&client_vm, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39931))`, "client connect")

	server_rep := cast(^services.ReplicatorService)services.Find_Service(&server.services, "ReplicatorService").object
	client_rep := cast(^services.ReplicatorService)services.Find_Service(&client.services, "ReplicatorService").object
	assert(server_rep != nil && client_rep != nil)

	assert(
		wait_for_client_scene(&server, &server_vm, &client, &client_vm, client_rep, "MainMarker"),
		"the client should receive the main scene",
	)
	run(
		&client_vm,
		`
assert(type(game.PlaceId) == "number" and game.PlaceId == 0)
assert(game.CurrentScene == "main", tostring(game.CurrentScene))
local player = game:GetService("Players").LocalPlayer
assert(player and player.Character, "the client should have a character in the main scene")
`,
		"client in main",
	)

	run(
		&server_vm,
		`
local players = game:GetService("Players"):GetPlayers()
assert(#players == 1, "expected one player on the server")
assert(players[1].CurrentScene == "main", tostring(players[1].CurrentScene))
assert(players[1]:Teleport("lobby", { coins = 7 }))
`,
		"server teleports the player",
	)

	assert(
		wait_for_client_scene(&server, &server_vm, &client, &client_vm, client_rep, "LobbyMarker"),
		"the client should receive the lobby scene after Player:Teleport(scene)",
	)
	assert(!workspace_has(&client, "MainMarker"), "the main scene markers should leave the client")
	assert(workspace_has(&server, "LobbyMarker"), "the server should be running the lobby scene")
	assert(!workspace_has(&server, "MainMarker"))
	run(
		&client_vm,
		`
assert(type(game.PlaceId) == "number" and game.PlaceId == 0)
assert(game.CurrentScene == "lobby", tostring(game.CurrentScene))
local player = game:GetService("Players").LocalPlayer
assert(player and player.Character, "the client should have a character in the lobby scene")
assert(player.CurrentScene == "lobby", tostring(player.CurrentScene))
local data = game:GetService("TeleportService"):GetLocalPlayerTeleportData()
assert(data and data.coins == 7, "teleport data should arrive with the player")
`,
		"client in lobby",
	)
	run(
		&server_vm,
		`
local players = game:GetService("Players"):GetPlayers()
assert(#players == 1 and players[1].CurrentScene == "lobby", tostring(players[1].CurrentScene))
assert(game.CurrentScene == "lobby")
assert(players[1]:Teleport("main"))
`,
		"server teleports back",
	)

	assert(
		wait_for_client_scene(&server, &server_vm, &client, &client_vm, client_rep, "MainMarker"),
		"the client should receive the main scene after teleporting back",
	)
	assert(!workspace_has(&client, "LobbyMarker"))
	run(
		&client_vm,
		`
assert(game.CurrentScene == "main", tostring(game.CurrentScene))
assert(game:GetService("TeleportService"):GetLocalPlayerTeleportData() == nil)
local player = game:GetService("Players").LocalPlayer
assert(player and player.Character, "the client should have a character back in the main scene")
`,
		"client back in main",
	)

	run(&client_vm, `game:GetService("ReplicatorService"):Stop()`, "client stop")
	step_pair(&server, &server_vm, &client, &client_vm, 30)
	run(&server_vm, `game:GetService("ReplicatorService"):Stop()`, "server stop")
	vm.Close(&client_vm)
	vm.Close(&server_vm)
	engine_runtime.Environment_Destroy(&client)
	engine_runtime.Environment_Destroy(&server)
	delete(file_data)
	fmt.println("SCENE_MULTIPLAYER_SMOKE_PASSED")
}
