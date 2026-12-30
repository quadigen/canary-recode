package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

MARKER :: "KINEMIUM_WEB_OBJ_SMOKE_OK"

QUAD :: `mtllib crate.mtl
usemtl paint
v -1 -1 0
v 1 -1 0
v 1 1 0
v -1 1 0
v -1 -1 -1
v 1 -1 -1
v 1 1 -1
v -1 1 -1
vt 0 0
vt 1 0
vt 1 1
vt 0 1
vn 0 0 1
f 1/1/1 2/2/1 3/3/1
f 1/1/1 3/3/1 4/4/1
f 5/1/1 6/2/1 7/3/1
f 5/1/1 7/3/1 8/4/1
`

write_file :: proc(root, path: string, contents: []u8) {
	assert(os.write_entire_file(fmt.tprintf("%s/%s", root, path), contents) == nil)
}

main :: proc() {
	if len(os.args) < 2 {
		fmt.eprintln("usage: web_export_obj_fixture <output folder>")
		os.exit(2)
	}
	output := os.args[1]
	root := fmt.aprintf("%s/project", output)
	assert(os.make_directory_all(fmt.tprintf("%s/assets/replicated/maps", root)) == nil)

	pixels: [18 + 8 * 8 * 3]u8
	pixels[2], pixels[12], pixels[14], pixels[16], pixels[17] = 2, 8, 8, 24, 32
	for i := 18; i < len(pixels); i += 3 {pixels[i + 2] = 255}
	quad := QUAD
	material := "newmtl paint\nKd 1 1 1\nmap_Kd maps/paint.tga\n"
	write_file(root, "assets/replicated/crate.obj", transmute([]u8)quad)
	write_file(root, "assets/replicated/crate.mtl", transmute([]u8)material)
	write_file(root, "assets/replicated/maps/paint.tga", pixels[:])

	source_vm := vm.New()
	source: engine_runtime.Environment
	engine_runtime.Environment_Init(&source, &source_vm)
	ok, err := vm.Run(
		&source_vm,
		`
local mesh = Instance.new("MeshPart", workspace)
mesh.Name = "Crate"
mesh.MeshId = "project://assets/replicated/crate.obj"
mesh.Size = Vector3.new(4, 4, 1)
mesh.Position = Vector3.new(0, 500, 0)
mesh.Anchored = true
`,
	)
	assert(ok, err)
	script_object, script_ok := classes.Push_New(&source.classes, &source_vm, "LocalScript")
	assert(script_ok && script_object != nil)
	classes.Set_Name(script_object, "View")
	classes.Script_Set_Source(
		cast(^classes.Script)script_object,
		fmt.tprintf(
			`
local camera = workspace.CurrentCamera
game:GetService("RunService").RenderStepped:Connect(function()
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.new(0, 500, 4)
end)
task.wait(3)
print("%s DONE")
`,
			MARKER,
		),
	)
	classes.Set_Parent(
		script_object,
		classes.Find_First_Child(
			services.Ensure_Service(&source.services, "StarterPlayer"),
			"StarterPlayerScripts",
		),
	)
	vm.Pop(source_vm.L)

	data, save_err := serializer.Serialize(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
		services.export_content_service_filter,
		script_asset_root = root,
		project_output_file = fmt.tprintf("%s/build/WebObjSmoke.kine", root),
		project_output_directory = fmt.tprintf("%s/build", root),
	)
	serializer.Error_Print(save_err, "could not save the game: ")
	assert(serializer.Error_Is_None(save_err))
	web, web_ok := services.Template_Platform_From("web", "wasm32")
	assert(web_ok)
	exported, message := services.Exporter_Bake(
		output,
		"",
		0,
		"Web Obj Smoke",
		data,
		.Singleplayer,
		web,
		services.Exporter_Options{output_name = "WebObjSmoke"},
	)
	if !exported {
		fmt.eprintln("web export failed:", message)
		os.exit(1)
	}
	fmt.println("WEB_OBJ_FIXTURE_DONE")
}
