package main

import assetstore "../src/engine/assetstore"
import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"

// A finished game must carry the project files that only scripts name, and it
// must load a model together with the files next to it.

ROOT :: "build/export-assets-smoke"
GLTF :: `{"asset":{"version":"2.0"},"buffers":[{"uri":"cube.bin","byteLength":4}]}`

failures := 0

expect :: proc(condition: bool, message: string) {
	if condition {return}
	failures += 1
	fmt.eprintln("FAILED:", message)
}

expect_none :: proc(err: ^serializer.Error, what: string) {
	if serializer.Error_Is_None(err^) {return}
	failures += 1
	serializer.Error_Print(err^, what)
	serializer.Error_Delete(err)
}

write_project_file :: proc(path, contents: string) {
	full := fmt.tprintf("%s/%s", ROOT, path)
	_ = os.make_directory_all(full[:strings.last_index_byte(full, '/')])
	expect(os.write_entire_file(full, transmute([]u8)contents) == nil, "could not write the project")
}

carries :: proc(path: string) -> bool {
	_, found := assetstore.Find_Path_File(path)
	return found
}

main :: proc() {
	_ = os.remove_all(ROOT)
	defer os.remove_all(ROOT)
	write_project_file("assets/replicated/only-a-script.png", "image")
	write_project_file("assets/replicated/cube.gltf", GLTF)
	write_project_file("assets/replicated/cube.bin", "data")
	write_project_file("assets/replicated/crate.obj", "mtllib crate.mtl\nusemtl wood\nv 0 0 0\n")
	write_project_file("assets/replicated/crate.mtl", "newmtl wood\nmap_Kd maps/wood.png\n")
	write_project_file("assets/replicated/maps/wood.png", "wood")
	write_project_file("assets/replicated/plain.obj", "v 0 0 0\n")
	write_project_file("assets/server/map.json", "server")
	write_project_file("scripts/server/main.server.luau", "return 1")

	v := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &v, nil, .Server)
	defer {
		vm.Close(&v)
		engine_runtime.Environment_Destroy(&environment)
	}
	game := &environment.services.data_model.object
	saved, saved_err := serializer.Serialize(
		&environment.classes,
		v.L,
		game,
		script_asset_root = ROOT,
		project_output_file = ROOT + "/build/game.kine",
		project_output_directory = ROOT + "/build",
	)
	defer delete(saved)
	expect_none(&saved_err, "save: ")

	exported, exported_err := serializer.Convert_To_Exported(&environment.classes, v.L, saved)
	defer delete(exported)
	expect_none(&exported_err, "export: ")
	keep_all :: proc(parent, object: ^classes.Object) -> bool {return false}
	client, client_err := serializer.Filter_Data(&environment.classes, v.L, saved, keep_all)
	defer delete(client)
	expect_none(&client_err, "client export: ")

	assetstore.Clear()
	load_err := serializer.Load_Embedded_Assets(exported)
	expect_none(&load_err, "load the export: ")
	expect(
		carries("project://assets/replicated/only-a-script.png"),
		"a file that only a script names is in the exported game",
	)
	expect(carries("project://assets/server/map.json"), "the server keeps its own files")
	expect(
		!carries("project://scripts/server/main.server.luau"),
		"the exported game carries no script source",
	)
	model := assetstore.Resolve_Path("project://assets/replicated/cube.gltf")
	defer delete(model)
	expect(model != "", "an exported .gltf model has a path to load")
	if model != "" {
		buffer := fmt.tprintf("%s/cube.bin", model[:strings.last_index_byte(model, '/')])
		expect(os.exists(buffer), "the .bin file is next to the exported .gltf model")
	}

	expect(
		assetstore.Loads_From_Folder("project://assets/replicated/crate.obj") &&
		!assetstore.Loads_From_Folder("project://assets/replicated/plain.obj"),
		"only a model that refers to other files needs its folder",
	)
	crate := assetstore.Resolve_Path("project://assets/replicated/crate.obj")
	defer delete(crate)
	folder := crate[:strings.last_index_byte(crate, '/') + 1]
	expect(
		os.exists(fmt.tprintf("%scrate.mtl", folder)) &&
		os.exists(fmt.tprintf("%smaps/wood.png", folder)),
		"the material and texture files are next to the exported .obj model",
	)

	assetstore.Clear()
	client_load_err := serializer.Load_Embedded_Assets(client)
	expect_none(&client_load_err, "load the client export: ")
	expect(
		carries("project://assets/replicated/only-a-script.png"),
		"a client gets the replicated files",
	)
	expect(!carries("project://assets/server/map.json"), "a client gets no server files")

	if failures != 0 {
		fmt.eprintln("EXPORT_ASSETS_SMOKE_FAILED", failures)
		os.exit(1)
	}
	fmt.println("EXPORT_ASSETS_SMOKE_PASSED")
}
