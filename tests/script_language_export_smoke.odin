#+build !js
package main

import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

main :: proc() {
	if len(os.args) < 3 {
		fmt.println("SKIP script_language_export_smoke: needs the C# extension ZIP and an output folder")
		return
	}
	extension, output := os.args[1], os.args[2]
	v := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &v, &view, .Editor)
	loader := cast(^services.NativePluginLoader)services.Ensure_Service(&env.services, "NativePluginLoader")
	loaded, load_error := services.native_plugin_loader_load(loader, extension)
	fmt.assertf(loaded, "%s", load_error)

	run :: proc(v: ^vm.VM, source: string, location := #caller_location) {
		ok, err := vm.RunInternal(v, source, "script_language_export")
		fmt.assertf(ok, "%v: %s", location, err)
	}
	run(&v, `
local function add(class, name, parent, language, source)
	local script = Instance.new(class)
	script.Name = name
	script.Language = language
	script.Source = source
	script.Parent = parent
end
local server = game:GetService("ServerScriptService")
add("ModuleScript", "Numbers", server, "C#", "[Export] public static class Numbers { public static double Twice(double value) => value * 2; }")
add("ModuleScript", "Words", server, "Luau", "return { Hello = function(name) return 'hello ' .. name end }")
add("Script", "Main", server, "C#", [[
#:module ./Numbers
var words = await Require(script.Parent.FindFirstChild("Words"));
Print("EXPORTED", Numbers.Twice(21), words.Hello("C#"));
var part = new Part { Name = "Made", Anchored = true, Parent = workspace };
await Task.Delay(50);
await Wait(0.1);
Print("EXPORTED later", workspace.FindFirstChild("Made").Name, MainThread);
throw new Exception("EXPORTED error");
]])
add("Script", "Caller", server, "Luau", "print('EXPORTED luau', require(script.Parent.Numbers).Twice(4))")
`)
	path := fmt.tprintf("%s/game.kine", output)
	data, serialize_error := serializer.Serialize(&env.classes, v.L, &env.services.data_model.object)
	assert(serializer.Error_Is_None(serialize_error))
	written := serializer.Write_File_Data(path, data)
	assert(serializer.Error_Is_None(written))

	vm.PushString(v.L, extension)
	vm.SetGlobal(v.L, "extension")
	vm.PushString(v.L, output)
	vm.SetGlobal(v.L, "output")
	run(&v, `
Exporter = game:GetService("ExporterService")
function Export(system, arch)
	Exporter:ExportExecutable("Singleplayer", output .. "/" .. system, "", 0, output .. "/game.kine", system, arch,
		{ outputName = "Game", nativeExtensions = { extension }, console = true })
end
Export("linux", "x86_64")`)
	wait(&v)
	run(&v, `assert(Exporter:GetExportError() == "", Exporter:GetExportError())`)
	for system in ([]string{"web", "android"}) {
		started, message := vm.RunInternal(&v, fmt.tprintf(`Export("%s", "%s")`, system, system == "web" ? "wasm32" : "arm64"), "export")
		if started {
			wait(&v)
			_, message = vm.RunInternal(&v, `error(Exporter:GetExportError())`, "message")
		}
		fmt.println(system, "export:", message)
	}
	fmt.println("script_language_export_smoke exported")
}

wait :: proc(v: ^vm.VM) {
	for _ in 0 ..< 1200 {
		busy, _ := vm.RunInternal(v, `assert(Exporter:IsExporting())`, "busy")
		if !busy {return}
		time.sleep(25 * time.Millisecond)
	}
	panic("the export never finished")
}
