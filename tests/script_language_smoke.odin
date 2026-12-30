#+build !js
package main

import classes "../src/engine/classes"
import native_api "../src/engine/native_api"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import luauh "../src/engine/vm/luauh"
import "core:fmt"
import "core:os"
import "core:path/filepath"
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

main :: proc() {
	expect(len(os.args) > 1, "usage: script_language_smoke <tiny-language-library>")
	manifest_bytes, read_err := os.read_entire_file(
		"templates/native-language/extension.json",
		context.allocator,
	)
	expect(read_err == nil, "could not read the Tiny manifest")
	manifest := string(manifest_bytes)
	directory, library := filepath.dir(os.args[1]), filepath.base(os.args[1])

	script_vm = vm.New()
	engine_runtime.Environment_Init(&environment, &script_vm, nil, .Standalone)
	loader := cast(^services.NativePluginLoader)services.Ensure_Service(
		&environment.services,
		"NativePluginLoader",
	)
	load :: proc(
		loader: ^services.NativePluginLoader,
		directory, manifest, library: string,
	) -> (
		bool,
		string,
	) {
		return services.native_plugin_loader_load(loader, directory, manifest, library)
	}

	undeclared, _ := strings.replace_all(manifest, `"name": "Tiny",`, `"name": "Other",`)
	ok, err := load(loader, directory, undeclared, library)
	expect(!ok, "a language that extension.json doesn't list was accepted")
	worker, _ := strings.replace_all(manifest, "trusted-in-process", "worker")
	ok, err = load(loader, directory, worker, library)
	expect(!ok && strings.contains(err, "trusted-in-process"), "a worker extension could add a language")

	run(`
_G.log = {}
_G.errors = {}
game:GetService("LogService").MessageOut:Connect(function(message)
	table.insert(_G.errors, message)
end)
function note(...) table.insert(_G.log, table.concat({...}, " ")) end
function _G.expectLog(...)
	local wanted = {...}
	assert(#_G.log == #wanted, "log: " .. table.concat(_G.log, " | "))
	for i, value in wanted do assert(_G.log[i] == value, "log: " .. table.concat(_G.log, " | ")) end
	table.clear(_G.log)
end
function _G.expectError(text)
	for _, message in _G.errors do
		if string.find(message, text, 1, true) then table.clear(_G.errors) return end
	end
	error("no error with '" .. text .. "' in: " .. table.concat(_G.errors, " | "))
end
function _G.expectNoError()
	assert(#_G.errors == 0, "unexpected: " .. table.concat(_G.errors, " | "))
end
function _G.make(class, name, language, source, parent)
	local made = Instance.new(class)
	made.Name = name
	made.Language = language
	made.Source = source
	made.Parent = parent or workspace
	return made
end
_G.first = _G.make("Script", "First", "Tiny", 'note("started", script.Name)\nwait 0.5\nnote("waited")\n')
assert(_G.first.Language == "Tiny" and Instance.new("Script").Language == "Luau")
assert(not pcall(function() _G.first.Language = "not a name!" end))
`)
	step(2)
	run(`_G.expectLog() _G.expectError("Tiny, but no loaded extension adds that language")
assert(_G.first.Source ~= "")`)

	ok, err = load(loader, directory, manifest, library)
	expect(ok, err)
	step()
	run(`_G.expectLog("started First")`)
	step(20)
	run(`_G.expectLog()`)
	step(15)
	run(`_G.expectLog("waited") _G.expectNoError()`)
	syntax := classes.code_syntax_find("Tiny")
	expect(syntax != nil && syntax.tokenizer != nil, "Tiny has no highlighter")
	run(`
local languages = game:GetService("NativePluginLoader"):GetScriptLanguages()
assert(#languages == 1 and languages[1].Name == "Tiny" and languages[1].Assist == nil)
local info = game:GetService("HttpService"):JSONDecode(languages[1].Info)
assert(info.files.Script == ".server.tiny" and string.find(info.templates.Script, "Hello", 1, true))`)
	fmt.println("start, wait and late loading ok")

	run(`
_G.part = Instance.new("Part") _G.part.Name = "Target" _G.part.Parent = workspace
local values = _G.make("ModuleScript", "Values", "Tiny", [[
func echo a b
  return a
end
func twice a
  return a * 2
end
func later a
  wait 0.2
  return a
end
func broken
  let x = workspace.Target
  let y = x:NoSuchMethod()
end
func seconds
  await got = task.wait, 0.1
  return got
end
let api = make()
set api.echo = echo
set api.twice = twice
set api.later = later
set api.broken = broken
set api.seconds = seconds
return api
]])
function make() return {} end
local api = require(values)
assert(require(values) == api)
for _, value in {1.5, "a\0b", true, Vector3.new(1,2,3), Vector2.new(4,5), Color3.new(0.5,0.25,1),
	UDim.new(0.5,3), UDim2.new(0.5,1,0.25,2), NumberRange.new(1,2), Rect.new(1,2,3,4),
	CFrame.new(1,2,3) * CFrame.Angles(0.3,0.2,0.1), Enum.Material.Wood, workspace, _G, print,
	workspace.ChildAdded, NumberSequence.new(0,1), TweenInfo.new(2), BrickColor.new("Bright red"),
	Ray.new(Vector3.zero, Vector3.one)} do
	assert(api.echo(value) == value, typeof(value) .. " changed on the way")
end
assert(api.echo(nil) == nil and api.echo() == nil)
local data = buffer.create(3) buffer.writeu8(data, 1, 200)
assert(buffer.readu8(api.echo(data), 1) == 200 and buffer.len(api.echo(data)) == 3)
local proxy = {} assert(api.echo(proxy) == proxy)
assert(api.twice(21) == 42)
local ok, message = pcall(api.broken)
assert(not ok and string.find(message, "Values:13") and string.find(message, "NoSuchMethod"), message)
assert(not pcall(api.twice, "text"))
_G.api = api
task.spawn(function()
	note(api.later("late"), tostring(api.seconds() >= 0.1))
end)
`)
	step(1)
	run(`_G.expectLog()`)
	step(40)
	run(`_G.expectLog("late true") _G.expectNoError()`)
	fmt.println("values, functions, waits and errors ok")

	run(`
_G.make("ModuleScript", "LuauModule", "Luau", 'return {name = "luau", add = function(a, b) return a + b end}')
_G.make("Script", "Mixed", "Tiny", [[
let m = require("./LuauModule")
note(m.name, m.add(2, 3) + 1)
let v = require("./Values")
note(v.twice(4))
func added child
  note("added", child.Name)
end
workspace.ChildAdded:Connect(added)
set script.Parent.Target.Transparency = 0.5
await found = workspace.WaitForChild, workspace, "Later"
note("found", found.Name)
]])`)
	step(2)
	run(`_G.expectLog("luau 6", "8") assert(workspace.Target.Transparency == 0.5)
local later = Instance.new("Folder") later.Name = "Later" later.Parent = workspace`)
	step(3)
	run(`_G.expectLog("added Later", "found Later") _G.expectNoError()
workspace.Mixed.Enabled = false`)
	step(2)
	run(`Instance.new("Folder").Parent = workspace`)
	step(2)
	run(`_G.expectLog() _G.expectNoError()`)
	fmt.println("require both ways, signals and stopping ok")

	run(`
_G.make("Script", "Waiting", "Tiny", 'note("one")\nwait 0.1\nnote("never")')`)
	step()
	run(`workspace.Waiting:Destroy()`)
	step(20)
	run(`_G.expectLog("one") _G.expectNoError()
_G.make("Script", "Bad", "Tiny", 'note("no")\nlet = 5')`)
	step(2)
	run(`_G.expectLog() _G.expectError("Bad:2:")
workspace.Bad.Source = 'note("fixed")'`)
	step(2)
	run(`_G.expectLog("fixed")
_G.make("Script", "Fails", "Tiny", 'note("a")\nlet x = nothing.here')`)
	step(2)
	run(`_G.expectLog("a") _G.expectError("Fails:2:")
_G.make("Script", "Endless", "Tiny", 'func loop\nreturn loop()\nend\nloop()')`)
	step(2)
	run(`_G.expectError("Endless")
_G.make("Script", "Suicide", "Tiny", 'note("bye")\nscript:Destroy()\nnote("after")')`)
	step(3)
	run(`table.clear(_G.log) _G.expectNoError()
local actor = Instance.new("Actor") actor.Parent = workspace
_G.make("Script", "InActor", "Tiny", 'note("no")', actor)`)
	step(2)
	run(`_G.expectLog() _G.expectError("can't run inside an Actor") workspace.Actor:Destroy()
local module = workspace.Values:Clone() module.Name = "Remade" module.Parent = workspace
module.Source = 'return 1' assert(require(module) == 1)
module.Source = 'return 2' assert(require(module) == 2)
module.Source = 'return missing.thing' assert(not pcall(require, module))
module.Source = 'return 3' assert(require(module) == 3)
module.Language = "Luau" assert(require(module) == 3)
`)
	fmt.println("errors, reload and destroy ok")

	scripts := &environment.classes
	for descriptor in scripts.classes {
		for object in descriptor.instances {
			if object.name != "First" || object.destroyed {continue}
			common := classes.Script_Common_Of(object)
			common.remote_source = true
			common.restart_requested = true
		}
	}
	step(2)
	run(`_G.expectLog() _G.expectError("only Luau scripts can come from a server")`)

	root, root_ok := classes.Push_New(&environment.classes, &script_vm, "Folder")
	expect(root_ok, "could not create the export folder")
	vm.SetGlobal(script_vm.L, "exportRoot")
	run(`_G.make("Script", "Shipped", "Tiny", 'note("shipped")', exportRoot)
_G.make("ModuleScript", "Plain", "Luau", "return 1", exportRoot)`)
	for exported in ([2]bool{false, true}) {
		data, save_error := save(root, exported)
		expect(save_error == "", save_error)
		users, users_error := serializer.Script_Language_Users(
			&environment.classes,
			script_vm.L,
			data,
		)
		expect(serializer.Error_Is_None(users_error), "could not list the scripts")
		expect(
			len(users) == 1 &&
			strings.contains(users[0], "Shipped") &&
			strings.contains(users[0], "(Tiny)"),
			"web and Android exports would not name the Tiny script",
		)
		loaded := restore(data)
		classes.Push_Object(script_vm.L, loaded)
		vm.SetGlobal(script_vm.L, "loadedRoot")
		run(`assert(loadedRoot.Shipped.Language == "Tiny" and loadedRoot.Shipped.Source == 'note("shipped")')
assert(loadedRoot.Plain.Language == "Luau" and require(loadedRoot.Plain) == 1)
loadedRoot.Shipped.Parent = workspace`)
		step(2)
		run(`_G.expectLog("shipped") workspace.Shipped:Destroy()`)
	}
	run(`exportRoot.Shipped.Language = "Missing"`)
	_, save_error := save(root, true)
	expect(strings.contains(save_error, "no loaded extension"), "exported a script that can't run")
	fmt.println("save and export ok")

	ctx := &environment.native_context
	size := native_api.Kinemium_CopyAPIJSON(ctx, nil, 0)
	json := make([]u8, size + 1)
	native_api.Kinemium_CopyAPIJSON(ctx, raw_data(json), size + 1)
	expect(strings.contains(string(json), `"name":"Part","base":`), "the API list has no Part")
	expect(strings.contains(string(json), `"name":"Material","items":[`), "the API list has no enums")
	expect(os.write_entire_file(fmt.tprintf("%s/api.json", directory), json[:size]) == nil, "api.json")

	run(`_G.make("Script", "Forever", "Tiny", 'note("up")\nfunc f\nnote("f")\nend\nworkspace.ChildAdded:Connect(f)\nwait 100')
task.spawn(function() _G.lateResult = {pcall(_G.api.later, 1)} end)`)
	step()
	for round in 0 ..< 5 {
		run(`_G.expectLog("up")`)
		expect(services.native_plugin_loader_unload_at(loader, 0), "could not unload")
		step(2)
		run(`_G.expectError("no loaded extension adds that language")
Instance.new("Folder").Parent = workspace
local ok, message = pcall(_G.api.echo, 1)
assert(not ok and string.find(message, "unloaded"), message)
assert(not _G.lateResult[1] and string.find(_G.lateResult[2], "unloaded"))`)
		step()
		run(`_G.expectLog()`)
		state := &ctx.languages
		expect(
			len(state.scripts) +
				len(state.references) +
				len(state.functions) +
				len(state.calls) +
				len(state.asyncs) +
				len(state.releases) ==
			0,
			fmt.tprint("leaked", len(state.scripts), len(state.references), len(state.functions)),
		)
		ok, err = load(loader, directory, manifest, library)
		expect(ok, err)
		run(`for _, child in workspace:GetChildren() do
	if child:IsA("BaseScript") and child.Name ~= "Forever" then child:Destroy() end
end`)
		step()
	}
	fmt.println("unload and reload ok")

	when #config(KINEMIUM_LANGUAGE_WATCH_SECONDS, 10) < 3 {
		run(`function busy() local start = os.clock() while os.clock() - start < 3 do end end
_G.make("Script", "Stuck", "Tiny", 'busy()')`)
		step()
		run(`workspace.Stuck:Destroy()`)
	}
	run(`table.clear(_G.log)
_G.bench = _G.make("ModuleScript", "Bench", "Tiny", 'func f a\nreturn a\nend\nreturn f')
_G.benched = require(_G.bench)
for i = 1, 5000 do Instance.new("Part").Parent = workspace end`)
	started := time.tick_now()
	run(`local f = _G.benched for i = 1, 20000 do f(_G.part) end`)
	elapsed := time.duration_microseconds(time.tick_since(started)) / 20000
	fmt.printfln("a Luau call into Tiny with an Instance takes %.2f microseconds", elapsed)
	expect(elapsed < 50, "calls between languages are too slow")
	before := len(ctx.languages.functions)
	run(`for i = 1, 2000 do _G.bench.Source = 'func f a\nreturn a\nend\nreturn f --' .. i end`)
	run(`for i = 1, 300 do
	_G.bench.Source = '# ' .. i .. '\nfunc f a\nreturn a\nend\nreturn f'
	assert(require(_G.bench)(i) == i)
end
_G.benched = nil`)
	step(2)
	for _ in 0 ..< 2 {luauh.lua_gc(script_vm.L, i32(luauh.lua_GCOp.COLLECT), 0)}
	step(2)
	fmt.println("alive after reloads:", len(ctx.languages.functions) - before, "functions,", len(ctx.languages.scripts), "scripts")
	expect(len(ctx.languages.functions) <= before + 4, "reloading keeps old functions alive")
	expect(len(ctx.languages.scripts) <= 4, "reloading keeps old scripts alive")

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("Script language smoke passed")
}

save :: proc(root: ^classes.Object, exported: bool) -> ([]u8, string) {
	version := exported ? serializer.KINE_EXPORT_VERSION : serializer.KINE_VERSION
	data, err := serializer.Serialize(
		&environment.classes,
		script_vm.L,
		root,
		format_version = u8(version),
	)
	if serializer.Error_Is_None(err) {return data, ""}
	return nil, serializer.Error_String(err)
}

restore :: proc(data: []u8) -> ^classes.Object {
	object, err := serializer.Deserialize_From_Data(
		&environment.classes,
		script_vm.L,
		nil,
		data,
	)
	expect(serializer.Error_Is_None(err), "could not load the saved scripts")
	return object
}
