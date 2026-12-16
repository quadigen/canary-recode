#+build !js
package main

import kineffi "../src/engine/bindings"
import packages "../src/engine/packages"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

run :: proc(v: ^vm.VM, source: string, name: string) {
	ok, err := vm.RunInternal(v, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("playtest tree editor smoke chunk failed")
	}
}

try_run :: proc(v: ^vm.VM, source: string) -> bool {
	ok, err := vm.RunInternal(v, source, "wait_for")
	if !ok {
		delete(err)
		return false
	}
	return true
}

tick :: proc(env: ^runtime.Environment, v: ^vm.VM, surface: ^kineffi.KineSkiaSurface, count: int) {
	for _ in 0 ..< count {
		runtime.Environment_Update_Step(env, v, 1.0 / 60.0)
		runtime.Environment_Render_2D(env, v, surface, 1600, 900, 1.0 / 60.0)
		runtime.Environment_Render_Overlay(env, v, surface, 1600, 900, 1.0 / 60.0)
		time.sleep(5 * time.Millisecond)
	}
}

wait_for :: proc(
	env: ^runtime.Environment,
	v: ^vm.VM,
	surface: ^kineffi.KineSkiaSurface,
	source: string,
) -> bool {
	for _ in 0 ..< 400 {
		tick(env, v, surface, 2)
		if try_run(v, source) {return true}
	}
	return false
}

main :: proc() {
	directory := ""
	for arg, i in os.args {
		if arg == "--playtest-tree-dir" && i + 1 < len(os.args) {directory = os.args[i + 1]}
	}
	v := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &v, &view, .Editor)
	defer {
		vm.Close(&v)
		runtime.Environment_Destroy(&env)
	}
	if directory != "" {
		ok, err := vm.RunInternal(
			&v,
			`
local folder = Instance.new("Folder", workspace)
folder.Name = "WorkerOnly"
local part = Instance.new("Part", folder)
part.Name = "Original"
part.Anchored = true
`,
			"worker",
		)
		if !ok {fmt.eprintln(err); os.exit(1)}
		for {
			services.Playtest_Tree_Pump(directory, &env.services, v.L)
			time.sleep(100 * time.Millisecond)
		}
	}
	assert(len(os.args) > 1)
	surface := kineffi.Kine_Skia_Surface_Create(1600, 900)
	assert(surface != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, os.args[1]))
	dir, dir_err := os.make_directory_temp("", "kinemium-tree-editor-test-*", context.allocator)
	assert(dir_err == nil)
	defer delete(dir)
	defer _ = os.remove_all(dir)
	path, path_err := os.join_path({dir, "test.kine"}, context.allocator)
	assert(path_err == nil)
	defer delete(path)
	assert(os.write_entire_file(path, []u8{0}) == nil)
	vm.AddGlobal_String(&v, "TestMapPath", path)
	run(
		&v,
		`
PT = require("@internal/playtest_tree")
assert(PT, "playtest_tree module missing")
local p = game:GetService("PlaytestService")
assert(p:StartSinglePlayer(TestMapPath, true, false, {}), p.LastError)
assert(PT.setRole("Client"))
FindByName = function(name)
    for _, node in pairs(PT.nodes) do
        if node.Name == name then return node end
    end
end
LocalFolderInstance = Instance.new("Folder")
LocalFolderInstance.Name = "LocalFolder"
`,
		"start",
	)
	assert(
		wait_for(&env, &v, surface, `assert(PT.root and FindByName("Original"))`),
		"live tree never loaded",
	)
	run(
		&v,
		`
local ws = assert(FindByName("Workspace"))
assert(PT.create(ws, "Folder", "LiveFolder"))
`,
		"create_folder",
	)
	assert(
		wait_for(&env, &v, surface, `assert(FindByName("LiveFolder"))`),
		"created folder never appeared",
	)
	run(
		&v,
		`
local folder = assert(FindByName("LiveFolder"))
assert(PT.create(folder, "Part"))
`,
		"create_part",
	)
	assert(
		wait_for(&env, &v, surface, `assert(PT.selected and PT.selected.ClassName == "Part")`),
		"created part was never found or selected",
	)
	run(
		&v,
		`
local part = assert(FindByName("Part"))
assert(PT.duplicate(part))
`,
		"duplicate_part",
	)
	assert(
		wait_for(
			&env,
			&v,
			surface,
			`
local n = 0
for _, node in pairs(PT.nodes) do
    if node.ClassName == "Part" then n += 1 end
end
assert(n == 2, "expected 2 parts, got " .. n)
`,
		),
		"duplicate never appeared",
	)
	run(
		&v,
		`
local buffer = game:GetService("SerializationService"):SerializeInstancesAsync({LocalFolderInstance})
local ws = assert(FindByName("Workspace"))
assert(PT.insert(ws, buffer))
`,
		"insert_folder",
	)
	assert(
		wait_for(&env, &v, surface, `assert(FindByName("LocalFolder"))`),
		"inserted folder never appeared",
	)
	run(
		&v,
		`
local folder = assert(FindByName("LiveFolder"))
assert(PT.create(folder, "Folder", "ChildFolder"))
`,
		"create_child",
	)
	assert(
		wait_for(&env, &v, surface, `assert(FindByName("ChildFolder"))`),
		"child folder never appeared",
	)
	run(
		&v,
		`
local folder = assert(FindByName("LiveFolder"))
assert(PT.destroyChildren(folder) == 3)
`,
		"destroy_children",
	)
	assert(
		wait_for(
			&env,
			&v,
			surface,
			`assert(FindByName("LiveFolder") and not FindByName("ChildFolder"))`,
		),
		"child folder was not destroyed",
	)
	run(
		&v,
		`
local folder = assert(FindByName("LiveFolder"))
assert(PT.destroy(folder))
`,
		"destroy_tree",
	)
	assert(
		wait_for(
			&env,
			&v,
			surface,
			`assert(not FindByName("LiveFolder") and not FindByName("Part"))`,
		),
		"tree was not destroyed",
	)
	run(
		&v,
		`
local ws = assert(FindByName("Workspace"))
assert(not PT.destroy(ws))
assert(not PT.destroy(PT.root))
assert(not PT.create(PT.root, "Folder"))
assert(not PT.insert(PT.root, buffer.create(1)))
`,
		"guards",
	)
	run(&v, `assert(game:GetService("PlaytestService"):Stop())`, "stop")
	tick(&env, &v, surface, 5)
	fmt.println(
		"PLAYTEST_TREE_EDITOR_SMOKE PASSED (live create, duplicate, insert, destroy children and tree via editor module)",
	)
}
