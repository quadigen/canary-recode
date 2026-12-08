


package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

MARKER :: "KINEMIUM_WEB_EXPORT_SMOKE_OK"

main :: proc() {
	if len(os.args) < 2 {
		fmt.eprintln("usage: web_export_fixture <output folder>")
		os.exit(2)
	}
	output := os.args[1]

	source_vm := vm.New()
	source: engine_runtime.Environment
	engine_runtime.Environment_Init(&source, &source_vm)
	part, part_ok := classes.Push_New(&source.classes, &source_vm, "Part")
	assert(part_ok && part != nil)
	classes.Set_Name(part, "SmokeMarker")
	(cast(^classes.Part)part).cframe.x = 17
	classes.Set_Parent(part, services.Ensure_Service(&source.services, "Workspace"))
	vm.Pop(source_vm.L)
	script_object, script_ok := classes.Push_New(&source.classes, &source_vm, "Script")
	assert(script_ok && script_object != nil)
	classes.Set_Name(script_object, "SmokeScript")
	classes.Script_Set_Source(
		cast(^classes.Script)script_object,
		fmt.tprintf(`print("%s", workspace.SmokeMarker.Position.X)`, MARKER),
	)
	classes.Set_Parent(
		script_object,
		services.Ensure_Service(&source.services, "ServerScriptService"),
	)
	vm.Pop(source_vm.L)
	data, save_err := serializer.Serialize(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
		services.export_content_service_filter,
		nil,
		"",
		"WebSmoke.kine",
		"",
	)
	serializer.Error_Print(save_err, "could not save the game: ")
	assert(serializer.Error_Is_None(save_err))

	web, web_ok := services.Template_Platform_From("web", "wasm32")
	assert(web_ok)
	exported, message := services.Exporter_Bake(
		output,
		"",
		0,
		"Web Smoke <Game>",
		data,
		.Singleplayer,
		web,
		services.Exporter_Options{output_name = "WebSmoke"},
	)
	if !exported {
		fmt.eprintln("web export failed:", message)
		os.exit(1)
	}
	server, _ := services.Exporter_Bake(output, "", 0, "x", data, .Server, web)
	assert(!server, "a web export must refuse to build a server")
	fmt.println("WEB_EXPORT_FIXTURE_DONE")
}
