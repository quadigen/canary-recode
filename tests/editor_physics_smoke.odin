package main

import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

// Parts stay put while a project is edited, and fall when the same project is played.

World :: struct {
	env: engine_runtime.Environment,
	vm:  vm.VM,
}

run :: proc(world: ^World, label, source: string) {
	ok, err := vm.RunInternal(&world.vm, source, label)
	if !ok {fmt.eprintln(label, err); panic("editor physics smoke failed")}
}

frames :: proc(world: ^World, count: int) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(&world.env, &world.vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&world.env, &world.vm, 1.0 / 60.0)
	}
}

save :: proc(world: ^World) -> []u8 {
	exporter := cast(^services.ExportService)services.Ensure_Service(
		&world.env.services,
		"ExportService",
	)
	data, err := services.export_datamodel_snapshot(exporter, world.vm.L)
	assert(serializer.Error_Is_None(err))
	return data
}

load :: proc(world: ^World, data: []u8) {
	assert(services.Restore_Map(&world.env.services, world.vm.L, data, "editor_physics.kine"))
}

main :: proc() {
	editor, game, paused := new(World), new(World), new(World)
	for world in ([?]^World{editor, game, paused}) {world.vm = vm.New()}
	engine_runtime.Environment_Init(&editor.env, &editor.vm, nil, .Editor)
	editor.env.services.editing = true
	engine_runtime.Environment_Init(&game.env, &game.vm, nil, .Singleplayer)
	engine_runtime.Environment_Init(&paused.env, &paused.vm, nil, .Singleplayer)

	run(
		editor,
		"edit",
		`
crate = Instance.new("Part")
crate.Name, crate.Position, crate.Anchored, crate.Parent = "Crate", Vector3.new(0, 50, 0), false, workspace
assert(workspace.SimulatePhysics == true, "a new project starts with physics off")
assert(workspace.IsSimulating == false, "the editor simulates")
`,
	)
	frames(editor, 60)
	run(editor, "still", `assert(crate.Position.Y == 50, "the part fell in the editor")`)
	load(game, save(editor))
	frames(game, 60)
	run(
		game,
		"play",
		`
assert(workspace.SimulatePhysics and workspace.IsSimulating, "the game starts with physics off")
assert(workspace.Crate.Position.Y < 45, "the part didn't fall in the game")
`,
	)

	// Turning it off is a choice about the game, and is saved.
	run(editor, "choose", `workspace.SimulatePhysics = false`)
	load(paused, save(editor))
	frames(paused, 60)
	run(
		paused,
		"paused",
		`
assert(not workspace.SimulatePhysics and not workspace.IsSimulating, "the choice was not saved")
assert(workspace.Crate.Position.Y == 50, "the part fell with physics off")
workspace.SimulatePhysics = true
`,
	)
	frames(paused, 60)
	run(paused, "resumed", `assert(workspace.Crate.Position.Y < 45, "physics did not start")`)
	fmt.println("PASS editor_physics_smoke")
	os.exit(0)
}
