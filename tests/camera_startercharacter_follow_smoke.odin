package main

import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:math"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("camera startercharacter follow smoke script failed")
	}
}

vec_close :: proc(a, b: datatypes.Vector3, tolerance: f64) -> bool {
	dx := a.x - b.x
	dy := a.y - b.y
	dz := a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz) < tolerance
}

main :: proc() {
	script_vm := vm.New()
	renderer_object: renderer.RendererObject
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm, &renderer_object)
	engine_runtime.Environment_Set_Mode(&env, .Singleplayer)
	renderer_object.HasViewportRect = true
	renderer_object.ViewportRect = {0, 0, 800, 600}

	workspace := cast(^services.Workspace)services.Ensure_Service(&env.services, "Workspace")
	assert(workspace != nil && workspace.current_camera != nil)
	camera := workspace.current_camera
	renderer_object.ActiveCamera = rawptr(camera)

	camera_step :: proc(
		script_vm: ^vm.VM,
		renderer_object: ^renderer.RendererObject,
		camera: ^classes.Camera,
	) {
		ctx := classes.Class_Step_Context {
			L          = script_vm.L,
			renderer   = renderer_object,
			delta_time = 1.0 / 60.0,
		}
		classes.Camera_Step(&camera.object, &ctx)
	}

	step_frames :: proc(
		env: ^engine_runtime.Environment,
		script_vm: ^vm.VM,
		renderer_object: ^renderer.RendererObject,
		camera: ^classes.Camera,
		frames: int,
	) {
		for i in 0 ..< frames {
			engine_runtime.Environment_Update_Step(env, script_vm, 1.0 / 60.0)
			if i % 6 == 5 {
				camera_step(script_vm, renderer_object, camera)
			}
		}
		camera_step(script_vm, renderer_object, camera)
	}

	root_position :: proc(player: ^services.Player) -> datatypes.Vector3 {
		root := classes.CharacterModel_Root(player.character)
		assert(root != nil, "local player character has no HumanoidRootPart")
		return datatypes.CFrame_Position(root.cframe)
	}

	assert_camera_follows :: proc(
		camera: ^classes.Camera,
		player: ^services.Player,
		label: string,
	) {
		assert(
			camera.CameraSubject == &player.character.object,
			fmt.tprintf("%s: CameraSubject is not the local character", label),
		)
		subject_position, has_subject := classes.Camera_Get_Subject_Position(camera)
		assert(has_subject, fmt.tprintf("%s: camera subject has no resolvable part", label))
		root := root_position(player)
		assert(
			vec_close(subject_position, root, 0.1),
			fmt.tprintf(
				"%s: subject position %v does not resolve to root %v",
				label,
				subject_position,
				root,
			),
		)
		focus := datatypes.CFrame_Position(camera.Focus)
		assert(
			vec_close(focus, root, 1.0),
			fmt.tprintf("%s: camera focus %v is not at character root %v", label, focus, root),
		)
		camera_position := datatypes.CFrame_Position(camera.CFrame)
		dx := camera_position.x - root.x
		dy := camera_position.y - root.y
		dz := camera_position.z - root.z
		distance := math.sqrt(dx * dx + dy * dy + dz * dz)
		assert(
			distance > 1 && distance < 100,
			fmt.tprintf("%s: camera distance %v from character is implausible", label, distance),
		)
	}

	run_script(
		&script_vm,
		`
local floor = Instance.new("Part", workspace)
floor.Name = "Spawn"
floor.Anchored = true
floor.Size = Vector3.new(200, 2, 200)
floor.CFrame = CFrame.new(0, -1, 0)
local template = Instance.new("Model", game:GetService("StarterPlayer"))
template.Name = "StarterCharacter"
local root = Instance.new("Part", template)
root.Name = "HumanoidRootPart"
root.Size = Vector3.new(3, 5, 3)
root.CFrame = CFrame.new(30, 10, 20)
root.Transparency = 1
local visuals = Instance.new("Model", template)
visuals.Name = "Visuals"
local body = Instance.new("Part", visuals)
body.Name = "Body"
body.CFrame = CFrame.new(32, 10, 20)
`,
		"camera_follow_setup",
	)

	players := cast(^services.Players)services.Ensure_Service(&env.services, "Players")
	players.local_player = services.Players_Add(players, script_vm.L, 1, "SinglePlayer")
	player := players.local_player
	assert(player != nil)

	services.CharacterService_Load_Local_Player(&env.services)
	assert(
		player.character != nil && !player.character.destroyed,
		"starter character did not load",
	)
	assert(
		classes.Find_First_Child(&player.character.object, "Visuals") != nil,
		"loaded character is not the custom StarterCharacter clone",
	)

	step_frames(&env, &script_vm, &renderer_object, camera, 30)
	assert_camera_follows(camera, player, "spawn")
	fmt.printf(
		"[camera_follow] spawn root=%v camera=%v focus=%v\n",
		root_position(player),
		datatypes.CFrame_Position(camera.CFrame),
		datatypes.CFrame_Position(camera.Focus),
	)

	camera_before := datatypes.CFrame_Position(camera.CFrame)
	root_before := root_position(player)
	run_script(
		&script_vm,
		`assert(game:GetService("CharacterService"):SetMoveDirection(Vector3.new(1, 0, 0)))`,
		"camera_follow_move",
	)
	step_frames(&env, &script_vm, &renderer_object, camera, 90)
	run_script(
		&script_vm,
		`assert(game:GetService("CharacterService"):SetMoveDirection(Vector3.new(0, 0, 0)))`,
		"camera_follow_stop",
	)
	step_frames(&env, &script_vm, &renderer_object, camera, 12)
	assert_camera_follows(camera, player, "walk")
	root_after := root_position(player)
	camera_after := datatypes.CFrame_Position(camera.CFrame)
	root_dx := root_after.x - root_before.x
	camera_dx := camera_after.x - camera_before.x
	assert(root_dx > 5, fmt.tprintf("walk: character barely moved dx=%v", root_dx))
	assert(
		camera_dx > 4,
		fmt.tprintf(
			"walk: camera did not follow character root_dx=%v camera_dx=%v",
			root_dx,
			camera_dx,
		),
	)
	assert(
		abs(camera_dx - root_dx) < 1.5,
		fmt.tprintf(
			"walk: camera travel %v does not match character travel %v",
			camera_dx,
			root_dx,
		),
	)
	fmt.printf("[camera_follow] walk root_dx=%v camera_dx=%v\n", root_dx, camera_dx)

	camera_before = camera_after
	run_script(
		&script_vm,
		`
local p = game:GetService("Players").LocalPlayer
assert(p:Teleport(CFrame.new(60, p.Character.RootPart.Position.Y + 2, -40)))
`,
		"camera_follow_teleport",
	)
	step_frames(&env, &script_vm, &renderer_object, camera, 60)
	assert_camera_follows(camera, player, "teleport")
	root_after = root_position(player)
	camera_after = datatypes.CFrame_Position(camera.CFrame)
	assert(
		abs(root_after.x - 60) < 2 && abs(root_after.z + 40) < 2,
		fmt.tprintf("teleport: character root %v is not at the teleport destination", root_after),
	)
	assert(
		abs(camera_after.x - camera_before.x) > 30,
		fmt.tprintf(
			"teleport: camera did not follow teleport camera_before=%v camera_after=%v",
			camera_before,
			camera_after,
		),
	)
	assert(
		abs(camera_after.z - camera_before.z) > 20,
		fmt.tprintf(
			"teleport: camera did not follow teleport z camera_before=%v camera_after=%v",
			camera_before,
			camera_after,
		),
	)
	fmt.printf("[camera_follow] teleport root=%v camera=%v\n", root_after, camera_after)

	camera.CameraSubject = nil
	services.CharacterService_Load_Local_Player(&env.services)
	assert(
		camera.CameraSubject == &player.character.object,
		"restored character: Load_Local_Player did not rebind CameraSubject",
	)
	step_frames(&env, &script_vm, &renderer_object, camera, 12)
	assert_camera_follows(camera, player, "restored")
	fmt.println("[camera_follow] restored-character rebind ok")

	original_character := player.character
	run_script(
		&script_vm,
		`
local characters = game:GetService("CharacterService")
assert(characters:UnloadCharacter(game:GetService("Players").LocalPlayer))
`,
		"camera_follow_unload",
	)
	assert(camera.CameraSubject == nil, "respawn: unload left a dangling CameraSubject")
	assert(camera.subject_pending, "respawn: camera did not enter the subject-rebind state")
	camera.velocity = datatypes.Vector3{8, 0, 0}
	camera_before = datatypes.CFrame_Position(camera.CFrame)
	camera_step(&script_vm, &renderer_object, camera)
	assert(
		datatypes.CFrame_Position(camera.CFrame) == camera_before,
		"camera drifted into freecam while waiting for the replacement character",
	)
	assert(camera.subject_pending, "camera left the pending state before a character rebound")
	services.CharacterService_Load_Local_Player(&env.services)
	assert(!camera.subject_pending, "respawn: rebinding did not release the pending camera state")
	assert(
		player.character != nil && player.character != original_character,
		"respawn: replacement starter character did not load",
	)
	assert(
		camera.CameraSubject == &player.character.object,
		"respawn: CameraSubject was not rebound to the replacement character",
	)
	camera_before = datatypes.CFrame_Position(camera.CFrame)
	root_before = root_position(player)
	run_script(
		&script_vm,
		`assert(game:GetService("CharacterService"):SetMoveDirection(Vector3.new(0, 0, 1)))`,
		"respawn_move",
	)
	step_frames(&env, &script_vm, &renderer_object, camera, 90)
	run_script(
		&script_vm,
		`assert(game:GetService("CharacterService"):SetMoveDirection(Vector3.new(0, 0, 0)))`,
		"respawn_stop",
	)
	step_frames(&env, &script_vm, &renderer_object, camera, 12)
	assert_camera_follows(camera, player, "respawn")
	root_after = root_position(player)
	camera_after = datatypes.CFrame_Position(camera.CFrame)
	root_dz := root_after.z - root_before.z
	camera_dz := camera_after.z - camera_before.z
	assert(abs(root_dz) > 3, fmt.tprintf("respawn: character barely moved dz=%v", root_dz))
	assert(
		abs(camera_dz) > 2,
		fmt.tprintf(
			"respawn: camera did not follow replacement root_dz=%v camera_dz=%v",
			root_dz,
			camera_dz,
		),
	)
	fmt.printf("[camera_follow] respawn root_dz=%v camera_dz=%v\n", root_dz, camera_dz)

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&env)
	fmt.println("CAMERA_STARTERCHARACTER_FOLLOW_SMOKE_PASSED")
}
