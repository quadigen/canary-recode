#+build !js
package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

script_vm: vm.VM
environment: engine_runtime.Environment

expect :: proc(ok: bool, message: string, location := #caller_location) {
	if !ok {
		fmt.eprintln(location, message)
		os.exit(1)
	}
}

run :: proc(source: string, location := #caller_location) {
	ok, err := vm.RunWithSecurityCapabilities(&script_vm, source, vm.THREAD_SECURITY_ALL)
	if !ok {
		fmt.eprintln(location, err)
		os.exit(1)
	}
}

step :: proc(count := 1, delta: f32 = 1.0 / 60) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(&environment, &script_vm, delta)
		free_all(context.temp_allocator)
	}
}

wait_for :: proc(condition: string, seconds := 8, location := #caller_location) {
	started := time.tick_now()
	source := fmt.aprintf("assert(%s)", condition)
	defer delete(source)
	for {
		step()
		ok, err := vm.RunWithSecurityCapabilities(&script_vm, source, vm.THREAD_SECURITY_ALL)
		if ok {return}
		delete(err)
		if time.duration_seconds(time.tick_since(started)) > f64(seconds) {
			fmt.eprintln(location, "never became true:", condition)
			vm.RunWithSecurityCapabilities(
				&script_vm,
				`print("log: " .. table.concat(_G.log, " | ")) print("errors: " .. table.concat(_G.errors, " | "))`,
				vm.THREAD_SECURITY_ALL,
			)
			os.exit(1)
		}
		time.sleep(2 * time.Millisecond)
	}
}

main :: proc() {
	expect(len(os.args) > 1, "usage: csharp_native_package_smoke <extension folder or ZIP> [exported game folder] [script file]")
	script_vm = vm.New()
	engine_runtime.Environment_Init(&environment, &script_vm, nil, .Standalone)
	loader := cast(^services.NativePluginLoader)services.Ensure_Service(
		&environment.services,
		"NativePluginLoader",
	)
	began := time.tick_now()
	ok, err := services.native_plugin_loader_load(loader, os.args[1])
	expect(ok, err)
	fmt.println("extension loaded in", time.tick_since(began))

	run(`
_G.log = {}
_G.errors = {}
game:GetService("LogService").MessageOut:Connect(function(message, kind)
	if tostring(kind) == "Error" then table.insert(_G.errors, message) end
end)
function _G.note(...) 
	local parts = {}
	for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
	table.insert(_G.log, table.concat(parts, " "))
end
function _G.logged(text) return table.find(_G.log, text) ~= nil end
function _G.failed(text)
	for _, message in _G.errors do if string.find(message, text, 1, true) then return true end end
	return false
end
function _G.clean()
	assert(#_G.errors == 0, "unexpected: " .. table.concat(_G.errors, " | "))
	table.clear(_G.log)
end
function _G.make(class, name, source, parent)
	local made = Instance.new(class)
	made.Name = name
	made.Language = "C#"
	made.Source = source
	made.Parent = parent or workspace
	return made
end
note = _G.note
local bridge = Instance.new("Script")
bridge.Source = "_G.note = note"
bridge.Parent = workspace
`)
	step(2)
	source := `#:package SkiaSharp@3.119.4
#:package SkiaSharp.NativeAssets.Linux@3.119.4
using SkiaSharp;
using var bitmap = new SKBitmap(4, 4);
using (var canvas = new SKCanvas(bitmap)) canvas.Clear(new SKColor(10, 20, 30));
shared.note("drew", bitmap.GetPixel(1, 1).Blue);
`
	vm.PushString(script_vm.L, source)
	vm.SetGlobal(script_vm.L, "source")
	run(`_G.drawn = _G.make("Script", "Drawn", source)`)
	began = time.tick_now()
	wait_for(`_G.logged("drew 30") or #_G.errors > 0`, 90)
	run(`_G.clean()`)
	fmt.println("native package ran in", time.tick_since(began))
	for round in 0 ..< 10 {
		run(fmt.aprintf("_G.drawn.Source ..= 'shared.note(\"round %d\");\\n'", round))
		wait_for(fmt.aprintf(`_G.logged("round %d") or #_G.errors > 0`, round))
		run(`_G.clean()`)
	}
	fmt.println("reloads ok")

	root, root_ok := classes.Push_New(&environment.classes, &script_vm, "Folder")
	expect(root_ok, "could not create the export folder")
	vm.SetGlobal(script_vm.L, "exportRoot")
	run(`_G.drawn:Destroy() _G.make("Script", "Shipped", source, exportRoot)`)
	began = time.tick_now()
	data := save(root)
	fmt.println("exported in", time.tick_since(began), "bytes:", len(data))

	if len(os.args) > 3 {
		script, read_error := os.read_entire_file(os.args[3], context.allocator)
		expect(read_error == nil, "could not read the script")
		vm.PushString(script_vm.L, string(script))
		vm.SetGlobal(script_vm.L, "extra")
		players := cast(^services.Players)services.Ensure_Service(&environment.services, "Players")
		players.local_player = services.Players_Add(players, script_vm.L, 1, "Tester")
		run(`
local assist
for _, language in game:GetService("NativePluginLoader"):GetScriptLanguages() do
	if language.Name == "C#" then assist = language.Assist end
end
_G.extra = Instance.new("LocalScript")
_G.extra.Name = "Extra"
_G.extra.Language = "C#"
_G.extra.Enabled = false
task.spawn(function()
	local found = assist("Check", _G.extra, extra, 0)
	for _, item in found do
		print(item.Kind, item.Line, item.Message)
		if item.Kind == "Error" then table.insert(_G.errors, item.Message) end
	end
	_G.note("checked")
end)`)
		began = time.tick_now()
		wait_for(`_G.logged("checked")`, 90)
		fmt.println("editor check took", time.tick_since(began))
		run(`_G.clean()
_G.extra.Source = extra .. '\nshared.note("finished");'
_G.extra.Source = string.gsub(extra, "public sealed class", function(text) return 'shared.note("finished");\n' .. text end)
_G.extra.Enabled = true
_G.extra.Parent = game.Players.LocalPlayer.PlayerScripts`)
		began = time.tick_now()
		for round in 0 ..< 8 {
			wait_for(`_G.logged("finished") or #_G.errors > 0`, 90)
			fmt.println("extra script ran in", time.tick_since(began))
			run(`_G.clean()`)
			step(20)
			began = time.tick_now()
			run(fmt.aprintf(`_G.extra.Source ..= "\n// %d"`, round))
		}
		wait_for(`_G.logged("finished")`)
		run(`_G.clean() _G.extra:Destroy()`)
	}

	if len(os.args) > 2 && os.args[2] != "" {
		expect(services.native_plugin_loader_unload_at(loader, 0), "could not unload")
		step(3)
		manifest, _ := os.read_entire_file("extensions/csharp/extension.json", context.allocator)
		ok, err = services.native_plugin_loader_load(loader, os.args[2], string(manifest), "libkinemium_csharp.so")
		expect(ok, err)
		object, load_error := serializer.Deserialize_From_Data(&environment.classes, script_vm.L, nil, data)
		expect(serializer.Error_Is_None(load_error), "could not load the exported scripts")
		classes.Push_Object(script_vm.L, object)
		vm.SetGlobal(script_vm.L, "imported")
		run(`for _, child in imported:GetChildren() do child.Parent = workspace end`)
		wait_for(`_G.logged("drew 30") or #_G.errors > 0`)
		run(`_G.clean()`)
		fmt.println("exported script with a native package ok")
	}
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("csharp_native_package_smoke ok")
}

save :: proc(root: ^classes.Object) -> []u8 {
	data, err := serializer.Serialize(
		&environment.classes,
		script_vm.L,
		root,
		format_version = u8(serializer.KINE_EXPORT_VERSION),
	)
	expect(serializer.Error_Is_None(err), serializer.Error_String(err))
	return data
}
