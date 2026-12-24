package main

import "core:fmt"
import "core:os"
import "core:strings"

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"

expect :: proc(ok: bool, message: string) {
	if !ok {panic(message)}
}

run_internal :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, message := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(message)
		panic(name)
	}
	delete(message)
}

step :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM, count := 3) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(environment, script_vm, 1.0 / 60.0)
	}
}

SETUP :: `
local storage = game:GetService("ServerScriptService")
shared.log = {}
local source = Instance.new("Script")
source.Name = "Tree Painter"
source.Source = [[
local toolbar = plugin:CreateToolbar("Tree Painter")
local button = toolbar:CreateButton("paint", "Paint", "", "Paint")
local action = plugin:CreatePluginAction("paint", "Paint", "", "", true)
action.Shortcut = "Ctrl+Shift+P"
plugin:CreatePluginMenu("menu", "Menu"):AddAction(action)
local helper = require(script.Helper)
table.insert(shared.log, "start " .. helper.version)
game:GetService("ServerScriptService").ChildAdded:Connect(function(child)
	table.insert(shared.log, helper.version .. " saw " .. child.Name)
end)
game:GetService("RunService"):BindToRenderStep("paint" .. helper.version, 1, function() end)
plugin:RegisterSetting("old", {Label = "Old", Type = "boolean", Default = true})
task.spawn(function()
	while true do
		task.wait()
		shared["ticks" .. helper.version] = (shared["ticks" .. helper.version] or 0) + 1
	end
end)
]]
local helper = Instance.new("ModuleScript")
helper.Name = "Helper"
helper.Source = "return {version = 'one'}"
helper.Parent = source
source.Enabled = false
source.Parent = storage

local packages = game:GetService("Packages")
local function rejected(instance, name)
	local ok, message = packages:CreateLocalPlugin(instance, name)
	assert(ok == false and type(message) == "string" and #message > 0, "accepted a bad conversion: " .. name)
end
local localScript = Instance.new("LocalScript")
localScript.Source = "print(1)"
rejected(localScript, "client-script")
rejected(helper, "module-script")
rejected(Instance.new("Script"), "empty-script")
rejected(Instance.new("Folder"), "folder")
local clientScript = Instance.new("Script")
clientScript.Source = "print(1)"
clientScript.RunContext = Enum.RunContext.Client
rejected(clientScript, "client-context")
rejected(source, "")
rejected(source, "..")
rejected(source, "../escape")
rejected(source, "has space")
assert(#packages:ListDownloadedPackages() == 0, "a rejected conversion left files behind")

local ok, message = packages:CreateLocalPlugin(source, "Tree-Painter")
assert(ok, message)
assert(source.Parent == storage and source.Enabled == false, "the original script was changed")
local entries = packages:ListDownloadedPackages()
assert(#entries == 1, "expected one package, got " .. #entries)
for _, field in {"isLocal", "isPlugin", "loaded", "enabled"} do
	assert(entries[1][field] == true, field .. " is " .. tostring(entries[1][field]))
end
assert(entries[1].namespace == "local" and entries[1].name == "Tree-Painter", "wrong package identity")
`

UPDATE :: `
local storage = game:GetService("ServerScriptService")
assert(#shared.log == 1 and shared.log[1] == "start one", "the plugin did not start: " .. table.concat(shared.log, ", "))
local folder = Instance.new("Folder")
folder.Name = "First"
folder.Parent = storage
assert(shared.log[2] == "one saw First", "the plugin event did not fire")
assert((shared.ticksone or 0) > 0, "the plugin loop did not run")
local source = storage["Tree Painter"]
source.Helper.Source = "return {version = 'two'}"
source.Source = string.gsub(source.Source, '"old"', '"new"')
table.clear(shared.log)
local packages = game:GetService("Packages")
local ok, message = packages:CreateLocalPlugin(source, "Tree-Painter")
assert(ok, message)
shared.ticksone = 0
assert(#packages:ListDownloadedPackages() == 1, "updating the plugin duplicated it")
`

VERIFY :: `
local storage = game:GetService("ServerScriptService")
assert(#shared.log == 1 and shared.log[1] == "start two", "the update did not restart the plugin: " .. table.concat(shared.log, ", "))
local folder = Instance.new("Folder")
folder.Name = "Second"
folder.Parent = storage
assert(#shared.log == 2 and shared.log[2] == "two saw Second", "the old plugin event is still connected: " .. table.concat(shared.log, ", "))
assert(shared.ticksone == 0, "the old plugin loop is still running")
assert((shared.tickstwo or 0) > 0, "the new plugin loop is not running")
local settings = game:GetService("Plugin"):GetRegisteredSettings()
assert(#settings == 1 and settings[1].Key == "new", "the old plugin settings are still listed")
`

DELETE :: `
local packages = game:GetService("Packages")
local function rejected(namespace, name)
	local ok, message = packages:DeletePlugin(namespace, name)
	assert(ok == false and type(message) == "string" and #message > 0, "accepted a bad delete: " .. namespace .. "/" .. name)
end
rejected("local", "missing")
rejected("local", "..")
rejected("..", "downloaded-packages")
rejected("local", "")
rejected("someone", "library")
assert(#packages:ListDownloadedPackages() == 2, "a rejected delete removed files")
local ok, message = packages:DeletePlugin("local", "Tree-Painter")
assert(ok, message)
assert(#packages:ListDownloadedPackages() == 1, "the deleted plugin is still listed")
shared.tickstwo = 0
table.clear(shared.log)
`

DELETED :: `
local folder = Instance.new("Folder")
folder.Parent = game:GetService("ServerScriptService")
assert(#shared.log == 0, "the deleted plugin still receives events")
assert(shared.tickstwo == 0, "the deleted plugin loop is still running")
assert(#game:GetService("Plugin"):GetRegisteredSettings() == 0, "the deleted plugin settings are still listed")
local ok = game:GetService("Packages"):DeletePlugin("local", "Tree-Painter")
assert(ok == false, "a plugin was deleted twice")
`

check_single_toolbar :: proc(environment: ^engine_runtime.Environment, message: string) {
	plugin := cast(^services.Plugin)services.Ensure_Service(&environment.services, "Plugin")
	expect(len(plugin.toolbars) == 1 && len(plugin.buttons) == 2 && len(plugin.menus) == 1, message)
	expect(plugin.toolbars[0].title == "Tree Painter", "the toolbar has the wrong title")
	run := cast(^services.RunService)services.Ensure_Service(&environment.services, "RunService")
	expect(len(run.callbacks) == 1, message)
}

main :: proc() {
	target.set_mode(.Editor)
	data_dir, data_error := os.make_directory_temp("", "kinemium-local-plugin-*", context.allocator)
	expect(data_error == nil, "could not create a temporary data folder")
	defer {
		_ = os.remove_all(data_dir)
		delete(data_dir)
	}
	expect(os.set_env("XDG_DATA_HOME", data_dir) == nil, "could not redirect the data folder")
	user_dir, _ := os.user_data_dir(context.temp_allocator)
	expect(user_dir == data_dir, "the data folder was not redirected")

	{
		script_vm := vm.New()
		environment: engine_runtime.Environment
		engine_runtime.Environment_Init(&environment, &script_vm, nil, .Editor)
		defer {
			vm.Close(&script_vm)
			engine_runtime.Environment_Destroy(&environment)
		}
		denied, denied_message := vm.Run(
			&script_vm,
			`game:GetService("Packages"):CreateLocalPlugin(Instance.new("Script"), "nope")`,
			"local_plugin_user_denied",
		)
		expect(!denied, "ordinary scripts can install plugins")
		delete(denied_message)
		run_internal(&script_vm, SETUP, "local_plugin_setup")
		step(&environment, &script_vm)
		check_single_toolbar(&environment, "the plugin did not create its toolbar")
		run_internal(&script_vm, UPDATE, "local_plugin_update")
		step(&environment, &script_vm)
		check_single_toolbar(&environment, "updating the plugin left old parts behind")
		run_internal(&script_vm, VERIFY, "local_plugin_verify")
	}
	{
		script_vm := vm.New()
		environment: engine_runtime.Environment
		engine_runtime.Environment_Init(&environment, &script_vm, nil, .Editor)
		defer {
			vm.Close(&script_vm)
			engine_runtime.Environment_Destroy(&environment)
		}
		run_internal(&script_vm, `shared.log = {}`, "local_plugin_restart")
		packages := cast(^services.Packages)services.Ensure_Service(&environment.services, "Packages")
		services.Packages_Run_Downloaded_Plugins(packages)
		step(&environment, &script_vm)
		check_single_toolbar(&environment, "the plugin did not come back after a restart")
		run_internal(
			&script_vm,
			`assert(shared.log[1] == "start two", "the restarted plugin is not the updated one")`,
			"local_plugin_restart_check",
		)
		denied, denied_message := vm.Run(
			&script_vm,
			`game:GetService("Packages"):DeletePlugin("local", "Tree-Painter")`,
			"local_plugin_delete_denied",
		)
		expect(!denied, "ordinary scripts can delete plugins")
		delete(denied_message)
		plugin := cast(^services.Plugin)services.Ensure_Service(&environment.services, "Plugin")
		for key in ([]string{"local/Tree-Painter::new", "local/Tree-Painter-2::new"}) {
			plugin.settings[strings.clone(key)] = {kind = .Boolean, boolean = true}
		}
		packages_root, _ := os.join_path({data_dir, "Kinemium", "downloaded-packages"}, context.temp_allocator)
		library_dir, _ := os.join_path({packages_root, "someone", "library", "1.0.0", ".kinemium-package"}, context.temp_allocator)
		expect(os.make_directory_all(library_dir) == nil, "could not create a library package")
		library_file, _ := os.join_path({library_dir, "metadata.json"}, context.temp_allocator)
		expect(
			os.write_entire_file(library_file, `{"namespace":"someone","name":"library","version":"1.0.0"}`) == nil,
			"could not write the library package",
		)
		run_internal(&script_vm, DELETE, "local_plugin_delete")
		step(&environment, &script_vm)
		expect(
			len(plugin.toolbars) == 0 && len(plugin.buttons) == 0 && len(plugin.menus) == 0,
			"deleting the plugin left its interface behind",
		)
		expect(!("local/Tree-Painter::new" in plugin.settings), "deleting the plugin kept its settings")
		expect("local/Tree-Painter-2::new" in plugin.settings, "deleting the plugin removed another plugin's settings")
		expect(os.exists(library_file), "deleting removed an ordinary package")
		run := cast(^services.RunService)services.Ensure_Service(&environment.services, "RunService")
		expect(len(run.callbacks) == 0, "deleting the plugin left a render step behind")
		run_internal(&script_vm, DELETED, "local_plugin_deleted")
	}
	{
		script_vm := vm.New()
		environment: engine_runtime.Environment
		engine_runtime.Environment_Init(&environment, &script_vm, nil, .Editor)
		defer {
			vm.Close(&script_vm)
			engine_runtime.Environment_Destroy(&environment)
		}
		run_internal(&script_vm, `shared.log = {}`, "local_plugin_deleted_restart")
		packages := cast(^services.Packages)services.Ensure_Service(&environment.services, "Packages")
		services.Packages_Run_Downloaded_Plugins(packages)
		step(&environment, &script_vm)
		run_internal(
			&script_vm,
			`assert(#shared.log == 0, "the deleted plugin came back after a restart")`,
			"local_plugin_deleted_restart_check",
		)
	}
	fmt.println("local plugin smoke passed")
}
