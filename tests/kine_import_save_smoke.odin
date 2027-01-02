package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"

IMPORT_PATH :: "build/kine-import-save-smoke.kine"

clear_archivable :: proc(data: []u8, name: string) {
	index := strings.index(string(data), name)
	assert(index >= 0, name)
	flag := index + len(name)
	assert(data[flag] == 1, name)
	data[flag] = 0
	property := strings.index(string(data[flag:]), "Archivable")
	assert(property >= 0, name)
	value := flag + property + len("Archivable")
	assert(data[value] == u8(serializer.Value_Tag.Boolean) && data[value + 1] == 1, name)
	data[value + 1] = 0
}

main :: proc() {
	source_vm := vm.New()
	source: engine_runtime.Environment
	engine_runtime.Environment_Init(&source, &source_vm)
	ok, err := vm.Run(
		&source_vm,
		`
local model = Instance.new("Model")
model.Name = "ConvertedModel"
local part = Instance.new("Part")
part.Name = "ConvertedPart"
part.Parent = model
model.Parent = workspace
`,
		"converted map setup",
	)
	assert(ok, err)
	data, data_err := serializer.Serialize_Legacy(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
	)
	assert(serializer.Error_Is_None(data_err))
	clear_archivable(data, "ConvertedModel")
	clear_archivable(data, "ConvertedPart")
	assert(os.write_entire_file(IMPORT_PATH, data) == nil)
	defer os.remove(IMPORT_PATH)

	editor_vm := vm.New()
	editor: engine_runtime.Environment
	engine_runtime.Environment_Init(&editor, &editor_vm)
	vm.SetThreadSecurityCapabilities(editor_vm.L, vm.THREAD_SECURITY_ALL)
	ok, err = vm.Run(
		&editor_vm,
		`
local imported = game:GetService("ExportService"):ImportFile("build/kine-import-save-smoke.kine")
local model = imported:FindFirstChild("ConvertedModel", true)
model.Parent = workspace
workspace.Name = "Renamed"
`,
		"import converted map",
	)
	assert(ok, err)

	exporter := cast(^services.ExportService)services.Ensure_Service(
		&editor.services,
		"ExportService",
	)
	saved, save_err := services.export_datamodel_snapshot(exporter, editor_vm.L)
	assert(serializer.Error_Is_None(save_err))

	client_vm := vm.New()
	client: engine_runtime.Environment
	engine_runtime.Environment_Init(&client, &client_vm)
	assert(engine_runtime.Load_Map_From_Data(&client, &client_vm, saved, "saved.kine"))
	workspace := services.Ensure_Service(&client.services, "Workspace")
	model := classes.Find_First_Child(workspace, "ConvertedModel")
	assert(model != nil, "an imported model was left out of the save")
	assert(classes.Find_First_Child(model, "ConvertedPart") != nil)
	fmt.println("kine import save smoke passed")
}
