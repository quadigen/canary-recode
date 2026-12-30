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
	expect(len(os.args) > 1, "usage: csharp_smoke <extension folder or ZIP> [exported game folder] [packages]")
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
	run(`
_G.first = _G.make("Script", "First", [[
shared.note("started", script.Name, script.ClassName);
await Wait(0.2);
var part = new Part(workspace) { Name = "Made", Size = new Vector3(1, 2, 3), Material = Enum.Material.Wood };
part.CFrame = new CFrame(0, 5, 0) * CFrame.Angles(0, Math.PI / 2, 0);
shared.note("waited", part.Size, part.Material, part.CFrame.LookVector.X < -0.99, workspace.FindFirstChild<Part>("Made") == part);
part.Touched.Connect((BasePart other) => shared.note("touched", other.Name));
part.Changed.Connect((string property) => { if (property == "Name") shared.note("renamed", part.Name); });
int count = 0;
Connection? beat = null;
beat = game.GetService<RunService>().Heartbeat.Connect((double delta) =>
{
    if (++count == 3) { beat!.Disconnect(); shared.note("three beats", delta > 0); }
});
await Task.Run(() => 5);
shared.note("back", part.Parent == workspace, stopping.IsCancellationRequested);
stopping.Register(() => shared.note("stopping"));
]])
`)
	began = time.tick_now()
	wait_for(`_G.logged("three beats true")`)
	fmt.println("first script compiled and ran in", time.tick_since(began))
	run(`
assert(_G.logged("started First Script"), _G.log[1])
assert(_G.logged("back true false"))
assert(_G.logged("waited 1, 2, 3 Enum.Material.Wood true true"), _G.log[2])
workspace.Made.Name = "Renamed"
`)
	wait_for(`_G.logged("renamed Renamed")`)
	run(`_G.clean() _G.first:Destroy()`)
	wait_for(`_G.logged("stopping")`)
	run(`_G.clean() workspace.Renamed.Name = "Again"`)
	step(3)
	run(`assert(#_G.log == 0, "a stopped script still got events") workspace.Again:Destroy()`)
	fmt.println("scripts, waits, events and stopping ok")

	run(`
_G.maths = _G.make("ModuleScript", "Maths", [[
shared.note("loading maths");
await Wait(0.1);
public record Pair(double Left, double Right) { public double Sum => Left + Right; }

[Export]
public static class Maths
{
    public const string Version = "one";
    public static double Add(double a, double b) => a + b;
    public static async Task<string> Slow(string text) { await Wait(0.1); return text + "!"; }
    public static (double, string) Two() => (2, "two");
    public static double Total(Dictionary<string, double> items) => items.Values.Sum();
    public static string[] Names(Instance[] things) => things.Select(thing => thing.Name).ToArray();
    public static void Bad() => throw new InvalidOperationException("no thanks");
}
]])
_G.luau = Instance.new("ModuleScript")
_G.luau.Name = "Luau"
_G.luau.Source = [[
return { greet = function(name) task.wait(0.05) return "hi " .. name end, value = 7, list = {1, 2, 3} }
]]
_G.luau.Parent = workspace
_G.user = _G.make("Script", "User", [[
#:module ./Maths

var pair = new Pair(3, 4);
shared.note("typed", pair.Sum, Maths.Add(1, 2), await Maths.Slow("slow"));
var luau = await Require(workspace["Luau"]!);
shared.note("luau", luau!.value, await ((LuaFunction)luau.greet).InvokeAsync<string>("C#"), ((LuaTable)luau.list).ToArray<int>().Sum());
var remote = new BindableFunction(script) { Name = "Ask" };
remote.OnInvoke = (string question, double number) => { return $"{question} {number}"; };
shared.note("ready");
]])
`)
	wait_for(`_G.logged("ready")`)
	run(`
assert(_G.logged("typed 7 3 slow!"), table.concat(_G.log, " | "))
assert(_G.logged("luau 7 hi C# 6"), table.concat(_G.log, " | "))
task.spawn(function()
	local maths = require(_G.maths)
	assert(maths.Version == "one" and maths.Add(2, 3) == 5)
	assert(maths.Slow("wait") == "wait!")
	local a, b = maths.Two()
	assert(a == 2 and b == "two")
	assert(maths.Total({ x = 1, y = 2.5 }) == 3.5)
	assert(maths.Names({ workspace, _G.maths })[2] == "Maths")
	local ok, err = pcall(maths.Bad)
	assert(not ok and string.find(err, "Maths:14", 1, true) and string.find(err, "no thanks", 1, true), err)
	ok, err = pcall(maths.Add, "x", 1)
	assert(not ok and string.find(err, "Expected a number, got text", 1, true), err)
	assert(_G.user:FindFirstChild("Ask"):Invoke("answer", 42) == "answer 42")
	_G.note("luau used C#")
end)
`)
	wait_for(`_G.logged("luau used C#")`)
	run(`
local loads = 0
for _, line in _G.log do if line == "loading maths" then loads += 1 end end
assert(loads == 1)
_G.clean() _G.user:Destroy()`)
	fmt.println("modules in both directions ok")

	run(`_G.bad = _G.make("Script", "Bad", 'shared.note("a");\nint x = "text";\n')`)
	wait_for(`_G.failed("Bad:2") and _G.failed("CS0029")`)
	run(`table.clear(_G.errors) _G.bad.Source = 'shared.note("fixed");\nawait Wait(0.05);\nobject? nothing = null;\nnothing!.ToString();\n'`)
	wait_for(`_G.logged("fixed") and _G.failed("Bad:4") and _G.failed("NullReferenceException")`)
	run(`table.clear(_G.errors) table.clear(_G.log)
_G.bad.Source = 'workspace["Nothing here"] = 1;\n'`)
	wait_for(`_G.failed("Bad:1")`)
	run(`table.clear(_G.errors)
_G.bad.Source = 'await Task.Run(() => { new Part(); });\n'`)
	wait_for(`_G.failed("main thread")`)
	run(`table.clear(_G.errors)
_G.bad.Source = '_ = Later();\nshared.note("on");\nasync Task Later() { await Wait(0.01); throw new Exception("lost"); }\nasync void Loose() { await Wait(0.01); throw new Exception("loose"); }\nLoose();\n'`)
	wait_for(`_G.failed("loose")`)
	run(`table.clear(_G.errors) table.clear(_G.log)
_G.bad.Source = 'new Thread(() => throw new Exception("thread")).Start();\n'`)
	wait_for(`_G.failed("thread")`)
	run(`table.clear(_G.errors) table.clear(_G.log)
_G.bad.Source = 'Console.WriteLine("console works");\nshared.note("alive");\nstopping.Register(() => shared.note("old stopped"));\n'`)
	wait_for(`_G.logged("alive")`)
	run(`_G.bad.Source = 'this is not C#'`)
	wait_for(`#_G.errors > 0`)
	run(`assert(not _G.logged("old stopped"), "a broken edit stopped the running script")
table.clear(_G.errors) table.clear(_G.log)
_G.bad.Source = 'shared.note("newer");\n'`)
	wait_for(`_G.logged("newer") and _G.logged("old stopped")`)
	run(`_G.clean() _G.bad:Destroy()`)
	fmt.println("errors and reloads ok")

	if len(os.args) > 3 {
		run(`_G.package = _G.make("Script", "Package", [[
#:package Newtonsoft.Json@13.0.3
using Newtonsoft.Json;
shared.note(JsonConvert.SerializeObject(new { a = 1, b = new[] { "x" } }));
]])`)
		wait_for(`_G.logged('{"a":1,"b":["x"]}')`)
		run(`_G.clean() _G.package:Destroy()
_G.missing = _G.make("Script", "Missing", '#:package Kinemium.Does.Not.Exist@1.0.0\n')`)
		wait_for(`_G.failed("Missing:1") and _G.failed("NuGet has no package")`)
		run(`table.clear(_G.errors) _G.missing:Destroy()`)
		fmt.println("packages ok")
	}

	run(`_G.services = _G.make("Script", "Services", [[
foreach (var property in typeof(DataModel).GetProperties())
{
    if (!property.PropertyType.IsSubclassOf(typeof(Service))) continue;
    try
    {
        if (property.GetValue(game) is not Instance found || found.ClassName != property.Name) shared.note("wrong " + property.Name);
    }
    catch (Exception error) { shared.note("wrong " + property.Name + " " + error.InnerException?.Message); }
}
shared.note("services", game.Players == game.GetService<Players>(), game.Workspace == workspace);
]])`)
	wait_for(`_G.log[1]`)
	run(`print(table.concat(_G.log, "\n")) assert(#_G.log == 1 and _G.logged("services true true"), "a service is missing") _G.clean() _G.services:Destroy()`)

	run(`
_G.calls = _G.make("Script", "Calls", [[
var part = new Part();
var watch = System.Diagnostics.Stopwatch.StartNew();
for (int i = 0; i < 100_000; i++) part.Transparency = part.Transparency;
shared.note("done");
shared.note((watch.Elapsed.TotalMicroseconds / 200_000).ToString("0.00"));
]])`)
	wait_for(`_G.log[2]`)
	run(`print("one property read or write takes " .. _G.log[2] .. " us") _G.clean() _G.calls:Destroy()`)

	run(`_G.many = _G.make("Script", "Many", 'shared.note("0");\n')`)
	wait_for(`_G.logged("0")`)
	for round in 1 ..= 40 {
		run(
			fmt.tprintf(
				`_G.many.Source = 'byte[] weight = new byte[4_000_000]; weight[1] = 1; shared.note("%d"); stopping.Register(() => weight[0] = 1); workspace.ChildAdded.Connect((Instance child) => shared.note(child.Name));\n'`,
				round,
			),
		)
		wait_for(fmt.aprintf(`_G.logged("%d")`, round))
	}
	run(`_G.clean() _G.many.Source = [[
for (int i = 0; i < 5; i++) { GC.Collect(); GC.WaitForPendingFinalizers(); await Wait(); }
int contexts = System.Runtime.Loader.AssemblyLoadContext.All.Count(context => context.IsCollectible);
shared.note("left", contexts < 6, GC.GetTotalMemory(true) < 60_000_000);
Print("code still loaded:", contexts, "memory:", GC.GetTotalMemory(true));
]]`)
	wait_for(`_G.log[1]`)
	run(`assert(_G.logged("left true true"), _G.log[1]) _G.clean()`)
	fmt.println("40 reloads don't leak")

	root, root_ok := classes.Push_New(&environment.classes, &script_vm, "Folder")
	expect(root_ok, "could not create the export folder")
	vm.SetGlobal(script_vm.L, "exportRoot")
	run(`_G.many:Destroy()
_G.make("ModuleScript", "Secret", '[Export] public static class Secret { public static double Answer() => 42; } // hidden words', exportRoot)
_G.make("Script", "Shipped", '#:module ./Secret\nshared.note("shipped", Secret.Answer());\nawait Wait(0.01);\nobject? gone = null;\ngone!.ToString();', exportRoot)`)
	began = time.tick_now()
	data := save(root)
	again := save(root)
	fmt.println("exported twice in", time.tick_since(began), "bytes:", len(data))
	expect(string(data) == string(again), "exports of the same game differ")
	expect(!strings.contains(string(data), "hidden words"), "the export contains the source")

	expect(services.native_plugin_loader_unload_at(loader, 0), "could not unload")
	step(3)
	exported_game := len(os.args) > 2 ? os.args[2] : ""
	if exported_game != "" {
		manifest, _ := os.read_entire_file("extensions/csharp/extension.json", context.allocator)
		ok, err = services.native_plugin_loader_load(
			loader,
			exported_game,
			string(manifest),
			"libkinemium_csharp.so",
		)
		expect(ok, err)
		object, load_error := serializer.Deserialize_From_Data(
			&environment.classes,
			script_vm.L,
			nil,
			data,
		)
		expect(serializer.Error_Is_None(load_error), "could not load the exported scripts")
		classes.Push_Object(script_vm.L, object)
		vm.SetGlobal(script_vm.L, "imported")
		run(`for _, child in imported:GetChildren() do child.Parent = workspace end`)
		wait_for(`_G.logged("shipped 42") and _G.failed("NullReferenceException")`)
		run(`table.clear(_G.errors) _G.uncompiled = _G.make("Script", "Uncompiled", "")
_G.uncompiled.Source = "int x = 1;"`)
		wait_for(`_G.failed("exported without the C# compiler")`)
		run(`table.clear(_G.errors) table.clear(_G.log) _G.uncompiled:Destroy()`)
		expect(services.native_plugin_loader_unload_at(loader, 0), "could not unload the game's copy")
		step(3)
		fmt.println("exported scripts run without the compiler")
	}
	ok, err = services.native_plugin_loader_load(loader, os.args[1])
	expect(ok, err)
	step(3)
	run(`table.clear(_G.errors) table.clear(_G.log)`)
	run(`_G.after = _G.make("Script", "After", 'shared.note("after reload");\n')`)
	wait_for(`_G.logged("after reload")`)
	run(`_G.clean()`)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("csharp_smoke ok")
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
