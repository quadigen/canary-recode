package main

import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import tracy "../src/engine/util/odin-tracy"
import vm "../src/engine/vm"
import "core:fmt"

probe_internal_studio_capability :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.PushBoolean(
		L,
		vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		),
	)
	return 1
}

main :: proc() {
	state := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &state, nil, .Editor)
	vm.PushFunction(state.L, "hasInternalStudioCapability", probe_internal_studio_capability)
	vm.SetGlobal(state.L, "hasInternalStudioCapability")

	defer {
		engine_runtime.Environment_Destroy(&environment)
		vm.Close(&state)
	}
	ok, err := vm.Run(
		&state,
		`
local internal_services = {
	"CollaborationService", "ContentProvider", "DialogService", "ExporterService",
	"Filesystem", "Project", "TemplateService", "UpdateService", "ZipService",
	"CoreGui", "ScriptEditorService", "Studio", "StudioService",
	"StudioThemeService", "Window", "IconService", "Selection",
	"ChangeHistoryService", "ProfilerService", "ConsoleService", "ReflectionService",
	"WebviewService", "DiscordRPC", "EditorService", "ExportService", "PlaytestService", "Plugin",
	"TaskScheduler",
	"AccountService", "KinemiumService", "Packages", "PluginMarketplace",
}
for _, name in ipairs(internal_services) do
	local success = pcall(function() return game:GetService(name) end)
	assert(not success, name .. " is reachable from normal game code")
end

local instance = Instance.new("Part")
local script_instance = Instance.new("Script")
local local_script = Instance.new("LocalScript")
local module_script = Instance.new("ModuleScript")
assert(not pcall(function() return script_instance.Source end), "Script.Source leaked script source")
assert(not pcall(function() script_instance.Source = "return true" end), "Script.Source was writable from game code")
assert(not pcall(function() return local_script.Source end), "LocalScript.Source leaked script source")
assert(not pcall(function() local_script.Source = "return true" end), "LocalScript.Source was writable from game code")
assert(not pcall(function() return module_script.Source end), "ModuleScript.Source leaked script source")
assert(not pcall(function() module_script.Source = "return true" end), "ModuleScript.Source was writable from game code")
assert(not pcall(function() return instance.Capabilities end), "Instance.Capabilities leaked security metadata")
assert(not pcall(function() return instance.Sandboxed end), "Instance.Sandboxed leaked internal state")
assert(not pcall(function() return instance.IsInSandbox end), "Instance.IsInSandbox leaked internal state")

assert(not pcall(function() renderer.Pool.new("2d", function() end) end), "renderer.Pool.new is available to game code")
assert(not pcall(function() renderer.Hook.new("Afterstep", function() end) end), "renderer.Hook.new is available to game code")
assert(not pcall(function() renderer:SetViewportRect(0, 0, 320, 240) end), "renderer viewport API is available to game code")

-- A number of public services had their own GetService method, bypassing
-- DataModel:GetService's security check.
local pathtracer = game:GetService("Pathtracer")
assert(game:FindFirstChild("Project") == nil, "FindFirstChild exposed an internal service")
assert(game:FindFirstChild("TaskScheduler") == nil, "FindFirstChild exposed TaskScheduler")
for _, child in ipairs(game:GetChildren()) do
    assert(child.Name ~= "Project" and child.Name ~= "TaskScheduler", "GetChildren exposed an internal service")
end
assert(pathtracer:GetService("Project") == nil, "Pathtracer.GetService bypassed service security")
assert(pathtracer:GetService("ProfilerService") == nil, "Pathtracer.GetService bypassed service security")
local example = game:GetService("ExampleService")
assert(example:GetService("Project") == nil, "ExampleService.GetService bypassed service security")
local logs = game:GetService("LogService")
assert(not pcall(function() return logs.MessageCount end), "LogService.MessageCount leaked process-wide diagnostics")
assert(not pcall(function() return logs.MessageOut end), "LogService.MessageOut leaked other scripts' output")
assert(not pcall(function() return logs:GetLogHistory() end), "LogService:GetLogHistory leaked other scripts' output")
assert(not pcall(function() logs:Clear() end), "LogService:Clear let game code erase runtime logs")
assert(not pcall(function() logs:ClearOutput() end), "LogService:ClearOutput let game code erase runtime logs")
logs:Info("normal game logging remains available")
`,
		"security-host-api",
	)
	if !ok {
		fmt.eprintln(err)
		panic("security host API regression")
	}

	// A callback registered by normal game code must not inherit the
	// Internal Studio capability from the thread that invokes it.
	ok, err = vm.RunWithSecurityCapabilities(
		&state,
		`local callback = Instance.new("BindableFunction")
callback.OnInvoke = function()
	_G.bindable_handler_internal = hasInternalStudioCapability()
	_G.bindable_child = coroutine.create(function()
		_G.bindable_child_internal = hasInternalStudioCapability()
	end)
	return "done"
end
_G.__security_bindable = callback
game:BindToClose(function()
	_G.close_handler_internal = hasInternalStudioCapability()
	_G.close_child = coroutine.create(function()
		_G.close_child_internal = hasInternalStudioCapability()
	end)
end)`,
		vm.THREAD_SECURITY_NONE,
		"register-unprivileged-callbacks",
	)
	if !ok {
		fmt.eprintln(err)
		panic("could not register unprivileged security callbacks")
	}

	ok, err = vm.RunInternal(
		&state,
		`assert(_G.__security_bindable:Invoke() == "done")
assert(_G.bindable_handler_internal == false, "BindableFunction handler inherited caller capabilities")
assert(coroutine.resume(_G.bindable_child))
assert(_G.bindable_child_internal == false, "BindableFunction child coroutine inherited caller capabilities")`,
		"invoke-bindable-callback-unprivileged",
	)
	if !ok {
		fmt.eprintln(err)
		panic("BindableFunction callback capability regression")
	}

	previous_capabilities := vm.GetThreadSecurityCapabilities(state.L)
	vm.SetThreadSecurityCapabilities(state.L, vm.THREAD_SECURITY_ALL)
	services.DataModel_RunClose(state.L, &environment.services.data_model.object)
	vm.SetThreadSecurityCapabilities(state.L, previous_capabilities)
	ok, err = vm.RunInternal(
		&state,
		`assert(_G.close_handler_internal == false, "BindToClose callback inherited shutdown capabilities")
assert(coroutine.resume(_G.close_child))
assert(_G.close_child_internal == false, "BindToClose coroutine inherited shutdown capabilities")`,
		"invoke-bind-to-close-unprivileged",
	)
	if !ok {
		fmt.eprintln(err)
		panic("BindToClose callback capability regression")
	}

	ok, err = vm.RunWithSecurityCapabilities(
		&state,
		`local success = pcall(function() return game:GetService("Project") end)
assert(not success, "AccessOutsideWrite incorrectly grants Internal Studio access")`,
		vm.ThreadSecurityAddCapability(vm.THREAD_SECURITY_NONE, 2),
		"access-outside-write-is-not-internal",
	)
	if !ok {
		fmt.eprintln(err)
		panic("public capability reached an Internal service")
	}

	admin_capabilities := vm.ThreadSecurityAddCapability(
		vm.THREAD_SECURITY_NONE,
		datatypes.SECURITY_CAPABILITY_INTERNAL_SECURITY_ADMIN,
	)
	ok, err = vm.RunWithSecurityCapabilities(
		&state,
		`local admin_services = {"AccountService", "KinemiumService", "Packages", "PluginMarketplace"}
for _, name in ipairs(admin_services) do
	assert(game:GetService(name) ~= nil, name .. " requires Internal Security Admin")
end`,
		admin_capabilities,
		"internal-security-admin-services",
	)
	if !ok {
		fmt.eprintln(err)
		panic("Internal Security Admin service access regression")
	}

	ok, err = vm.RunWithSecurityCapabilities(
		&state,
		`
local internal_services = {
	"CollaborationService", "ContentProvider", "DialogService", "ExporterService",
	"ExportService", "Filesystem", "PlaytestService", "Project", "TemplateService",
	"UpdateService", "ZipService", "CoreGui", "ScriptEditorService", "Studio",
	"StudioService", "StudioThemeService", "Window", "IconService", "TaskScheduler",
}
_G.__security_export = game:GetService("ExportService")
_G.__security_playtest = game:GetService("PlaytestService")
for _, name in ipairs(internal_services) do
	assert(game:GetService(name) ~= nil, name .. " was hidden from Internal Studio code")
end

local script_editor = game:GetService("ScriptEditorService")
local logs = game:GetService("LogService")
assert(type(logs.MessageCount) == "number")
assert(logs.MessageOut ~= nil)
assert(type(logs:GetLogHistory()) == "table")
logs:Clear()
assert(type(logs.MessageCount) == "number")
local scheduler = game:GetService("TaskScheduler")
assert(type(scheduler.PendingTaskCount) == "number")
scheduler:CancelAll()
assert(not pcall(function() script_editor:GetEditorSource(nil) end), "source-read API ignored its dedicated capability")
assert(not pcall(function()
	script_editor:UpdateSourceAsync(nil, function(source) return source end)
end), "source-write API ignored its dedicated capability")
`,
		vm.ThreadSecurityAddCapability(
			vm.THREAD_SECURITY_NONE,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		),
		"security-studio-only",
	)
	if !ok {
		fmt.eprintln(err)
		panic("security Studio-only host API regression")
	}

	// The services are now instantiated, so verify instance traversal cannot
	// retrieve them through DataModel children instead of GetService.
	ok, err = vm.RunWithSecurityCapabilities(
		&state,
		`local internal_names = {"Project", "TaskScheduler", "PlaytestService", "ExportService", "ScriptEditorService"}
for _, name in ipairs(internal_names) do
	assert(game:FindFirstChild(name) == nil, "FindFirstChild exposed " .. name)
end
for _, child in ipairs(game:GetChildren()) do
	for _, name in ipairs(internal_names) do
		assert(child.Name ~= name, "GetChildren exposed " .. name)
	end
end`,
		vm.THREAD_SECURITY_NONE,
		"internal-service-instance-traversal",
	)
	if !ok {
		fmt.eprintln(err)
		panic("internal service instance traversal bypassed security")
	}

	// A script environment must not expose a writable parent thread globals
	// table through getfenv/getmetatable. _G remains shared and writable.
	script_object, script_ok := classes.Push_New(
		&environment.classes,
		&state,
		"Script",
		false,
	)
	if !script_ok || script_object == nil {
		panic("could not create script object for environment security test")
	}
	vm.Pop(state.L)
	script_thread := vm.NewThread(state.L)
	if script_thread == nil {
		panic("could not create script thread for environment security test")
	}
	script_thread_ref := vm.RetainValue(state.L)
	vm.Pop(state.L)
	loaded, load_error := vm.LoadSource(
		&state,
		script_thread,
		`local environment = getfenv(1)
assert(type(environment) == "table")
assert(type(environment._G) == "table", "script _G is missing")
assert(getmetatable(environment) == false, "script environment metatable is exposed")

local parent = getfenv(print)
assert(type(parent) == "table")
assert(getmetatable(parent) == false, "parent thread environment metatable is exposed")
assert(environment._G == parent._G, "script _G is not the shared user globals table")
assert(type(_G) == "table" and _G == environment._G)
assert(not pcall(function() parent.__security_global_escape = true end), "parent thread environment is writable")
assert(not pcall(function() rawset(parent, "__security_raw_escape", true) end), "rawset bypassed parent environment readonly")
assert(rawget(environment, "__security_global_escape") == nil)
assert(rawget(environment, "__security_raw_escape") == nil)

environment.private_write = true
assert(environment.private_write == true)
assert(rawget(parent, "private_write") == nil)
_G.shared_security_probe = "shared"
assert(parent._G.shared_security_probe == "shared")
assert(not pcall(function() setmetatable(environment, {}) end), "script replaced its protected environment metatable")
assert(getmetatable(environment) == false)`,
		"sandbox-environment-security",
	)
	if !loaded {
		fmt.eprintln(load_error)
		panic("could not load script environment security test")
	}
	if !classes.Script_Apply_Environment(script_thread, script_object) {
		panic("could not apply script environment security test")
	}
	_, _, environment_error := vm.ResumeThread(script_thread, state.L, 0)
	vm.ReleaseValue(state.L, script_thread_ref)
	if environment_error != "" {
		fmt.eprintln(environment_error)
		panic("script environment security regression")
	}

	ok, err = vm.RunWithSecurityCapabilities(
		&state,
		`local export_ok, export_error = pcall(function()
	__security_export:ExportToFileSync()
end)
assert(not export_ok, tostring(export_error))
local playtest_ok, playtest_error = pcall(function()
	__security_playtest:Start()
end)
assert(not playtest_ok, tostring(playtest_error))`,
		vm.THREAD_SECURITY_NONE,
		"internal-service-reference-rechecks-capabilities",
	)
	if !ok {
		fmt.eprintln(err)
		panic("retained internal service reference bypassed capability checks")
	}

	plugin_capabilities := vm.ThreadSecurityAddCapability(
		vm.THREAD_SECURITY_NONE,
		i64(23),
	)
	ok, err = vm.RunWithSecurityCapabilities(
		&state,
		`assert(game:GetService("Selection") ~= nil, "plugin Selection API is unavailable")
assert(game:GetService("ChangeHistoryService") ~= nil, "plugin ChangeHistoryService is unavailable")
local plugin = game:GetService("Plugin")
assert(plugin ~= nil, "plugin service is unavailable")
for _, name in ipairs({"Project", "TaskScheduler", "ExportService", "NativePluginLoader", "AccountService", "Packages"}) do
	assert(not pcall(function() return game:GetService(name) end), "Plugin capability reached " .. name)
	assert(plugin:GetService(name) == nil, "Plugin:GetService leaked " .. name)
end`,
		plugin_capabilities,
		"plugin-selection-access",
	)
	if !ok {
		fmt.eprintln(err)
		panic("plugin Selection service capability regression")
	}

	script_source_capabilities := vm.ThreadSecurityAddCapability(
		vm.ThreadSecurityAddCapability(
			vm.ThreadSecurityAddCapability(
				vm.THREAD_SECURITY_NONE,
				datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
			),
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_READ,
		),
		datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_WRITE,
	)
	ok, err = vm.RunWithSecurityCapabilities(
		&state,
		`local script = Instance.new("Script")
script.Source = "return 1"
local editor = game:GetService("ScriptEditorService")
assert(editor:GetEditorSource(script) == "return 1")
editor:UpdateSourceAsync(script, function(source) return source .. "\\n-- source write" end)
assert(string.find(script.Source, "-- source write", 1, true))`,
		script_source_capabilities,
		"script-editor-dedicated-capabilities",
	)
	if !ok {
		fmt.eprintln(err)
		panic("ScriptEditorService dedicated capabilities regression")
	}

	// Server-only Script source must not be sent to clients merely because
	// the Script is parented under a replicated root such as Workspace.
	source_script_object, source_script_ok := classes.Push_New(
		&environment.classes,
		&state,
		"Script",
		false,
	)
	if !source_script_ok || source_script_object == nil {
		panic("could not create Script for replication source security test")
	}
	vm.Pop(state.L)
	source_script := cast(^classes.Script)source_script_object
	assert(
		!services.Replication_Script_Source_Is_Client_Visible(source_script_object),
		"legacy Script source was marked client-visible",
	)
	source_script.run_context = .Server
	assert(
		!services.Replication_Script_Source_Is_Client_Visible(source_script_object),
		"server Script source was marked client-visible",
	)
	source_script.run_context = .Plugin
	assert(
		!services.Replication_Script_Source_Is_Client_Visible(source_script_object),
		"plugin Script source was marked client-visible",
	)
	source_script.run_context = .Client
	assert(
		services.Replication_Script_Source_Is_Client_Visible(source_script_object),
		"client Script source was hidden from its runtime",
	)

	local_script_object, local_script_ok := classes.Push_New(
		&environment.classes,
		&state,
		"LocalScript",
		false,
	)
	if !local_script_ok || local_script_object == nil {
		panic("could not create LocalScript for replication source security test")
	}
	vm.Pop(state.L)
	assert(
		services.Replication_Script_Source_Is_Client_Visible(local_script_object),
		"LocalScript source was hidden from its runtime",
	)

	module_script_object, module_script_ok := classes.Push_New(
		&environment.classes,
		&state,
		"ModuleScript",
		false,
	)
	if !module_script_ok || module_script_object == nil {
		panic("could not create ModuleScript for replication source security test")
	}
	vm.Pop(state.L)
	assert(
		services.Replication_Script_Source_Is_Client_Visible(module_script_object),
		"ModuleScript source was hidden from clients that can require it",
	)

	// BindToClose must restore the capabilities of each registering script.
	ok, err = vm.Run(
		&state,
		`game:BindToClose(function()
	local accessible = pcall(function() game:GetService("Project") end)
	_G.__bind_close_normal_before = not accessible
end)`,
		"bind-to-close-normal-before",
	)
	if !ok {
		fmt.eprintln(err)
		panic("normal BindToClose registration failed")
	}

	ok, err = vm.RunWithSecurityCapabilities(
		&state,
		`game:BindToClose(function()
	_G.__bind_close_internal = game:GetService("Project") ~= nil
end)`,
		vm.ThreadSecurityAddCapability(
			vm.THREAD_SECURITY_NONE,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		),
		"bind-to-close-internal",
	)
	if !ok {
		fmt.eprintln(err)
		panic("internal BindToClose registration failed")
	}

	ok, err = vm.Run(
		&state,
		`game:BindToClose(function()
	local accessible = pcall(function() game:GetService("Project") end)
	_G.__bind_close_normal_after = not accessible
end)`,
		"bind-to-close-normal-after",
	)
	if !ok {
		fmt.eprintln(err)
		panic("second normal BindToClose registration failed")
	}

	services.DataModel_RunClose(state.L, environment.services.data_model)
	ok, err = vm.Run(
		&state,
		`assert(_G.__bind_close_normal_before == true, "normal close callback gained Internal Studio")
assert(_G.__bind_close_internal == true, "Internal Studio close callback lost its capability")
assert(_G.__bind_close_normal_after == true, "Internal Studio capability leaked to the next close callback")`,
		"bind-to-close-capability-isolation",
	)
	if !ok {
		fmt.eprintln(err)
		panic("BindToClose capability isolation regression")
	}
	fmt.println("SECURITY_HOST_API_SMOKE_PASSED")
}
