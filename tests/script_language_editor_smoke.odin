#+build !js
package main

import packages "../src/engine/packages"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

ROOT :: "/tmp/kine-script-language-editor"

main :: proc() {
	extension := len(os.args) > 1 ? os.args[1] : ""
	directory := len(os.args) > 2 ? os.args[2] : "../kinemium-editor/internal"
	if absolute, abs_err := os.get_absolute_path(directory, context.allocator); abs_err == nil {
		directory = absolute
	}
	if extension == "" || !os.is_directory(directory) {
		fmt.println("SKIP script_language_editor_smoke: needs the C# extension and a kinemium-editor checkout")
		return
	}
	_ = os.remove_all(ROOT)
	assert(os.make_directory_all(ROOT) == nil)
	defer os.remove_all(ROOT)

	v := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &v, &view, .Editor)
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, directory))
	loader := cast(^services.NativePluginLoader)services.Ensure_Service(
		&env.services,
		"NativePluginLoader",
	)
	loaded, load_error := services.native_plugin_loader_load(loader, extension)
	fmt.assertf(loaded, "%s", load_error)

	vm.PushString(v.L, extension)
	vm.SetGlobal(v.L, "extension")
	ok, err := vm.RunInternal(
		&v,
		`
local Sync = require("@internal/project_sync")
local Languages = require("@internal/code_languages")
local FS = require("@internal/filesystem_async")
local root = "/tmp/kine-script-language-editor"
local server = game:GetService("ServerScriptService")
local shared = game:GetService("ReplicatedStorage")
local folder = root .. "/scenes/main/server"
local problems = {}
local function note(text) table.insert(problems, text) end
local function expect(ok, text) if not ok then note(text) end end
local function untilTrue(label, check, limit)
	local finish = os.clock() + (limit or 9)
	while os.clock() < finish do
		if check() then return true end
		task.wait()
	end
	note("timed out: " .. label .. " " .. tostring(Sync.status().error))
	return false
end
local function stage(name) shared:SetAttribute("Stage", name) end

task.spawn(function()
	local ok, err = pcall(function()
		local csharp = Languages.named("C#")
		expect(csharp.registered and csharp.assist ~= nil, "C# has no assistant")
		expect(Languages.forFile("/a/Door.server.cs") == csharp, "a .server.cs file is not C#")
		expect(Languages.forFile("/a/Door.luau").luau, "a .luau file is not Luau")

		local script = Instance.new("Script")
		script.Name = "Assisted"
		script.Language = "C#"
		script.Enabled = false
		script.Parent = workspace
		expect(Languages.forInstance(script) == csharp, "a C# script is not shown as C#")
		local function names(source)
			local position = string.find(source, "|", 1, true) - 1
			local list = csharp.assist("Complete", script, (string.gsub(source, "|", "", 1)), position)
			local found = {}
			for _, item in list do found[item.Name] = item end
			return found
		end
		stage("completion")
		local part = names("var part = new Part();\npart.|")
		expect(part.Transparency and part.Transparency.Kind == "Property", "no Transparency")
		expect(part.Touched and part.Touched.Kind == "Event", "no Touched")
		expect(part.WaitForChildAsync and part.GetChildren and not part.TryGetMember, "wrong members")
		expect(string.find(part.Transparency.Detail, "double", 1, true), "no type shown")
		expect(names("workspace.CurrentCamera?.|").CFrame, "no members after ?.")
		expect(names("var a = Enum.Material.|").Wood, "no enum items")
		expect(names("var a = Vec|").Vector3, "no types")
		expect(names("Wa|").Wait and names("wor|").workspace, "no globals")
		expect(names("wor|").KinemiumScript == nil, "internals are shown")
		expect(names("new Part { |").Anchored, "no properties to set")
		expect(next(names('var a = "wor|"')) == nil, "completes inside text")
		expect(next(names("// wor|")) == nil, "completes inside a comment")
		expect(names("var é = 1; workspace.|").Gravity, "wide characters move the position")
		stage("checks")
		local results = csharp.assist("Check", script, "int a = 1;\nstring b = a;\nPrint(b)\n", 0)
		expect(results[1] and results[1].Kind == "Error" or results[2], "no problems found")
		local lines = {}
		for _, item in results do if item.Kind == "Error" then lines[item.Line] = item end end
		expect(lines[2] and lines[2].Column == 12 and lines[2].EndColumn == 13, "wrong place for a problem")
		expect(lines[3], "missing ; was not found")
		expect(#csharp.assist("Check", script, "Print(1);", 0) == 0, "problems in correct code")
		expect(#csharp.assist("Check", script, "#:module ./Nope\nPrint(1);", 0) == 1, "missing module not reported")
		local kept = 0
		for index = 1, 10 do
			local started = os.clock()
			names("var part" .. index .. " = new Part();\npart" .. index .. ".|")
			kept = math.max(kept, os.clock() - started)
		end
		print(string.format("slowest completion %.0f ms", kept * 1000))
		script:Destroy()

		stage("sync")
		assert(FS:WriteFileAtomic(root .. "/autosave.kine", ""))
		Sync.start({ Name = "Languages", Path = root })
		untilTrue("source folder", function() return FS:IsDirectory(folder) end)
		local made = Instance.new("Script")
		made.Name = "Made"
		made.Language = "C#"
		made.Source = "// made here"
		made.Parent = server
		untilTrue("save", function() return FS:PathExists(folder .. "/Made.server.cs") end)
		expect(FS:ReadFile(folder .. "/Made.server.cs") == "// made here", "C# script not saved")
		assert(FS:WriteFileAtomic(folder .. "/Made.server.cs", "// changed on disk"))
		untilTrue("import", function() return made.Source == "// changed on disk" end)
		expect(made.Parent == server and made.Language == "C#", "the script was replaced")
		assert(FS:WriteFileAtomic(root .. "/scenes/main/replicated/Tools.cs", "// module"))
		untilTrue("module", function()
			local tools = shared:FindFirstChild("Tools")
			return tools and tools.ClassName == "ModuleScript" and tools.Language == "C#"
		end)

		stage("switch")
		made.Language = "Luau"
		untilTrue("to Luau", function()
			return FS:PathExists(folder .. "/Made.server.luau") and not FS:PathExists(folder .. "/Made.server.cs")
		end)
		made.Language = "C#"
		untilTrue("to C#", function()
			return FS:PathExists(folder .. "/Made.server.cs") and not FS:PathExists(folder .. "/Made.server.luau")
		end)
		expect(made.Parent == server, "switching language replaced the script")

		stage("unload")
		assert(game:GetService("NativePluginLoader"):Unload("org.kinemium.csharp"))
		task.wait(3)
		expect(#Languages.list() == 0, "C# is still listed")
		expect(FS:PathExists(folder .. "/Made.server.cs"), "unloading deleted a C# file")
		expect(made.Parent == server and shared:FindFirstChild("Tools"), "unloading deleted a C# script")
		expect(Languages.forInstance(made).missing, "the script is not marked as missing its language")
		assert(FS:WriteFileAtomic(folder .. "/Made.server.cs", "// changed while unloaded"))
		task.wait(1.5)
		assert(game:GetService("NativePluginLoader"):Load(extension))
		untilTrue("reload", function() return made.Source == "// changed while unloaded" end)
		expect(#Sync.getConflicts() == 0, "reloading made a conflict")
		Sync.stop()
	end)
	if not ok then note(tostring(err)) end
	shared:SetAttribute("Result", #problems == 0 and "ok" or table.concat(problems, "\n"))
end)
`,
		"script_language_editor_smoke",
	)
	fmt.assertf(ok, "%s", err)

	started := time.tick_now()
	for time.tick_since(started) < 75 * time.Second {
		runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		time.sleep(8 * time.Millisecond)
		done, _ := vm.RunInternal(
			&v,
			`assert(game:GetService("ReplicatedStorage"):GetAttribute("Result") ~= nil)`,
			"done",
		)
		if done {break}
		free_all(context.temp_allocator)
	}
	ok, err = vm.RunInternal(
		&v,
		`
local shared = game:GetService("ReplicatedStorage")
local result = shared:GetAttribute("Result")
assert(result == "ok", result or "timed out at " .. tostring(shared:GetAttribute("Stage")))
`,
		"result",
	)
	fmt.assertf(ok, "%s", err)
	fmt.println("script_language_editor_smoke ok")
}
