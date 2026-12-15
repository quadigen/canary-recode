package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

@(private = "file")
expect_ok :: proc(err: serializer.Error, what: string) {
	if serializer.Error_Is_None(err) {return}
	copy := err
	message := serializer.Error_String(copy)
	serializer.Error_Delete(&copy)
	panic(fmt.tprintf("%s: %s", what, message))
}

@(private = "file")
add_part :: proc(
	environment: ^engine_runtime.Environment,
	script_vm: ^vm.VM,
	name: string,
) -> ^classes.Object {
	part, ok := classes.Push_New(&environment.classes, script_vm, "Part")
	assert(ok && part != nil)
	classes.Set_Name(part, name)
	classes.Set_Parent(part, services.Ensure_Service(&environment.services, "Workspace"))
	vm.Pop(script_vm.L)
	return part
}

@(private = "file")
run :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	assert(ok, err)
}

@(private = "file")
workspace_has :: proc(environment: ^engine_runtime.Environment, name: string) -> bool {
	workspace := services.Ensure_Service(&environment.services, "Workspace")
	return classes.Find_First_Child(workspace, name) != nil
}

@(private = "file")
skip_teams :: proc(parent, object: ^classes.Object) -> bool {
	return parent != nil && classes.Is_A(parent, "DataModel") && object.name == "Teams"
}

main :: proc() {
	assert(serializer.Scene_Name_Is_Valid("subplace-1"))
	assert(!serializer.Scene_Name_Is_Valid("two words"))
	assert(!serializer.Scene_Name_Is_Valid(""))
	name, ok := serializer.Scene_Name_From_Id("kinescene://subplace-1")
	assert(ok && name == "subplace-1")
	_, ok = serializer.Scene_Name_From_Id("rbxassetid://1")
	assert(!ok)

	source_vm := vm.New()
	source: engine_runtime.Environment
	engine_runtime.Environment_Init(&source, &source_vm)
	lobby := add_part(&source, &source_vm, "LobbyMarker")
	project_dir := "build/scene-smoke-project"
	os.make_directory(project_dir)
	assert(
		os.write_entire_file(
			"build/scene-smoke-project/notes.txt",
			transmute([]u8)string("scene notes"),
		) ==
		nil,
	)
	lobby_data, lobby_err := serializer.Serialize(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
		skip_teams,
		nil,
		project_dir,
		"build/scene-smoke-export.kine",
	)
	expect_ok(lobby_err, "serialize the lobby scene")
	assert(
		serializer.Has_Path_Assets(lobby_data),
		"the lobby stream should carry the bundled project file",
	)
	classes.Destroy_Hierarchy(lobby)
	add_part(&source, &source_vm, "MainMarker")

	scenes := []serializer.Kine_Scene{{name = "subplace-1", data = lobby_data}}
	main_only, main_only_err := serializer.Serialize(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
	)
	expect_ok(main_only_err, "serialize the main scene alone")
	assert(
		!serializer.Has_Path_Assets(main_only),
		"the main stream has no project files of its own",
	)
	delete(main_only)
	file_data, file_err := serializer.Serialize(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
		scenes = scenes,
	)
	expect_ok(file_err, "serialize the main scene with its scenes")
	assert(file_data[4] == serializer.KINE_VERSION)
	assert(
		serializer.Has_Path_Assets(file_data),
		"project files inside a scene stream must be found",
	)

	read_back: [dynamic]serializer.Kine_Scene
	start_back: string
	expect_ok(serializer.Read_Scenes(file_data, &read_back, &start_back), "read the scene table")
	assert(len(read_back) == 1 && read_back[0].name == "subplace-1")
	assert(start_back == "", "no start scene was set")
	delete(start_back)
	assert(len(read_back[0].data) == len(lobby_data))
	serializer.Kine_Scenes_Destroy(&read_back)

	renamed := []serializer.Kine_Scene{{name = "lobby", data = lobby_data}, {name = "empty"}}
	replaced, replace_err := serializer.Replace_Scenes(file_data, renamed)
	expect_ok(replace_err, "replace the scene table")
	expect_ok(serializer.Read_Scenes(replaced, &read_back), "read the replaced table")
	assert(len(read_back) == 2 && read_back[0].name == "lobby" && read_back[1].name == "empty")
	assert(len(read_back[1].data) == 0)
	serializer.Kine_Scenes_Destroy(&read_back)
	delete(replaced)

	_, missing_start_err := serializer.Replace_Scenes(file_data, renamed, "nowhere")
	assert(!serializer.Error_Is_None(missing_start_err), "an unknown start scene must be rejected")
	serializer.Error_Delete(&missing_start_err)

	started, started_err := serializer.Replace_Scenes(file_data, scenes, "subplace-1")
	expect_ok(started_err, "set the start scene")
	start_back = ""
	expect_ok(serializer.Read_Scenes(started, &read_back, &start_back), "read the start scene")
	assert(start_back == "subplace-1")
	delete(start_back)
	serializer.Kine_Scenes_Destroy(&read_back)

	duplicate := []serializer.Kine_Scene{{name = "a"}, {name = "A"}}
	_, duplicate_err := serializer.Replace_Scenes(file_data, duplicate)
	assert(!serializer.Error_Is_None(duplicate_err), "duplicate scene names must be rejected")
	serializer.Error_Delete(&duplicate_err)

	legacy, legacy_err := serializer.Serialize(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
		format_version = serializer.KINE_SYMBOL_VERSION,
	)
	expect_ok(legacy_err, "serialize a version 11 stream")
	legacy_root, legacy_load_err := serializer.Deserialize(
		&source.classes,
		source_vm.L,
		nil,
		legacy,
	)
	expect_ok(legacy_load_err, "load a version 11 stream")
	classes.Destroy_Hierarchy(legacy_root)
	delete(legacy)

	game_vm := vm.New()
	game: engine_runtime.Environment
	engine_runtime.Environment_Init(&game, &game_vm)
	engine_runtime.Environment_Set_Mode(&game, target.Mode.Standalone)
	assert(engine_runtime.Load_Map_From_Data(&game, &game_vm, file_data, "scenes.kine"))
	assert(workspace_has(&game, "MainMarker"))
	assert(!workspace_has(&game, "LobbyMarker"))
	assert(services.Scene_Start_Name(&game.services) == "main")
	teams := services.Ensure_Service(&game.services, "Teams")
	stale, stale_ok := classes.Push_New(&game.classes, &game_vm, "Folder")
	assert(stale_ok && stale != nil)
	classes.Set_Name(stale, "StaleTeamFolder")
	classes.Set_Parent(stale, teams)
	vm.Pop(game_vm.L)
	run(
		&game_vm,
		`
assert(type(game.PlaceId) == "number" and game.PlaceId == 0, tostring(game.PlaceId))
assert(game.CurrentScene == "main", tostring(game.CurrentScene))
local scenes = game:GetService("SceneService"):GetScenes()
assert(#scenes == 2 and scenes[1].Main and scenes[2].Id == "kinescene://subplace-1" and scenes[2].Name == "subplace-1")
assert(not pcall(function() game:GetService("TeleportService"):TeleportAsync("kinescene://missing") end))
assert(not pcall(function() game:GetService("TeleportService"):TeleportAsync("missing") end))
assert(not pcall(function() game:GetService("TeleportService"):TeleportAsync(12345) end))
game:GetService("TeleportService"):TeleportAsync("kinescene://subplace-1", nil, { TeleportData = { coins = 5 } })
`,
		"request teleport",
	)
	services.Scene_Process_Pending(&game.services, game_vm.L)
	assert(workspace_has(&game, "LobbyMarker"), "the lobby scene should be loaded")
	assert(!workspace_has(&game, "MainMarker"), "the main scene should be gone")
	assert(
		classes.Find_First_Child(teams, "StaleTeamFolder") == nil,
		"content of services missing from the target scene must be cleared",
	)
	run(
		&game_vm,
		`
assert(type(game.PlaceId) == "number" and game.PlaceId == 0, tostring(game.PlaceId))
assert(game.CurrentScene == "subplace-1", tostring(game.CurrentScene))
assert(game:GetService("TeleportService"):GetLocalPlayerTeleportData().coins == 5)
game:GetService("TeleportService"):Teleport("main")
`,
		"teleport back",
	)
	services.Scene_Process_Pending(&game.services, game_vm.L)
	assert(workspace_has(&game, "MainMarker"), "the main scene should be loaded again")
	assert(!workspace_has(&game, "LobbyMarker"))
	run(
		&game_vm,
		`
assert(game.PlaceId == 0 and game.CurrentScene == "main")
assert(game:GetService("TeleportService"):GetLocalPlayerTeleportData() == nil)
`,
		"arrived at main",
	)

	players_obj := services.Ensure_Service(&game.services, "Players")
	players := cast(^services.Players)players_obj
	if players.local_player == nil {
		players.local_player = services.Players_Add(players, game_vm.L, 1, "Tester")
	}
	run(
		&game_vm,
		`
local p = game:GetService("Players").LocalPlayer
assert(p and p.CurrentScene == "main")
assert(not pcall(function() p:Teleport("missing") end))
assert(p:Teleport("subplace-1", { coins = 9 }))
`,
		"player teleport request",
	)
	services.Scene_Process_Pending(&game.services, game_vm.L)
	assert(
		workspace_has(&game, "LobbyMarker"),
		"Player:Teleport(scene) should load the lobby scene",
	)
	run(
		&game_vm,
		`
local p = game:GetService("Players").LocalPlayer
assert(game.CurrentScene == "subplace-1" and p.CurrentScene == "subplace-1")
assert(game:GetService("TeleportService"):GetLocalPlayerTeleportData().coins == 9)
assert(p:Teleport("main"))
`,
		"player teleport arrived",
	)
	services.Scene_Process_Pending(&game.services, game_vm.L)
	assert(
		workspace_has(&game, "MainMarker"),
		"Player:Teleport(scene) should load the main scene again",
	)

	start_vm := vm.New()
	start_game: engine_runtime.Environment
	engine_runtime.Environment_Init(&start_game, &start_vm)
	engine_runtime.Environment_Set_Mode(&start_game, target.Mode.Standalone)
	assert(engine_runtime.Load_Map_From_Data(&start_game, &start_vm, started, "started.kine"))
	assert(services.Scene_Start_Name(&start_game.services) == "subplace-1")
	assert(
		services.Scene_Start_In(
			&start_game.services,
			start_vm.L,
			services.Scene_Start_Name(&start_game.services),
		),
	)
	assert(workspace_has(&start_game, "LobbyMarker"), "the game should boot into its start scene")
	assert(!workspace_has(&start_game, "MainMarker"))
	run(
		&start_vm,
		`assert(game.PlaceId == 0 and game.CurrentScene == "subplace-1")`,
		"start scene id",
	)
	delete(started)

	name_at := -1
	for at in 0 ..< len(file_data) - len("subplace-1") {
		if string(file_data[at:at + len("subplace-1")]) == "subplace-1" {
			name_at = at
			break
		}
	}
	assert(name_at > 6, "the scene entry name should be in the scene table")
	compact := file_data[4] >= u8(serializer.KINE_COMPACT_VERSION)
	table_start := name_at - (compact ? 3 : 6)
	assert(file_data[table_start] == 0, "the current layout starts with an empty start scene")
	assert(
		file_data[table_start + 1] == 1 &&
		file_data[table_start + (compact ? 2 : 5)] == u8(len("subplace-1")),
	)
	legacy_data: [dynamic]u8
	reserve(&legacy_data, len(file_data) - 1)
	append(&legacy_data, ..file_data[:table_start])
	append(&legacy_data, ..file_data[table_start + 1:])
	defer delete(legacy_data)

	legacy_scenes: [dynamic]serializer.Kine_Scene
	legacy_start: string
	expect_ok(
		serializer.Read_Scenes(legacy_data[:], &legacy_scenes, &legacy_start),
		"read a legacy scene table without a start scene",
	)
	assert(len(legacy_scenes) == 1 && legacy_scenes[0].name == "subplace-1")
	assert(legacy_start == "")
	delete(legacy_start)
	serializer.Kine_Scenes_Destroy(&legacy_scenes)

	legacy_scene_root, legacy_scene_err := serializer.Deserialize(
		&source.classes,
		source_vm.L,
		nil,
		legacy_data[:],
	)
	expect_ok(legacy_scene_err, "load a stream with a legacy scene table")
	classes.Destroy_Hierarchy(legacy_scene_root)

	upgraded, upgraded_err := serializer.Replace_Scenes(legacy_data[:], scenes, "subplace-1")
	expect_ok(upgraded_err, "rewrite a legacy scene table")
	expect_ok(
		serializer.Read_Scenes(upgraded, &legacy_scenes, &legacy_start),
		"read the upgraded table",
	)
	assert(len(legacy_scenes) == 1 && legacy_start == "subplace-1")
	delete(legacy_start)
	serializer.Kine_Scenes_Destroy(&legacy_scenes)
	delete(upgraded)

	delete(file_data)
	delete(lobby_data)
	fmt.println("SCENE_TELEPORT_SMOKE_PASSED")
}
