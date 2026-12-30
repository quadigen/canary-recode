package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import platform "../src/engine/platform"
import "core:fmt"

// Everything that a script starts stops when the script is destroyed or disabled: its event
// handlers, tasks, coroutines and bindings. What belongs to somebody else has to go on.

env: engine_runtime.Environment
v: vm.VM

run :: proc(code: string) {
	ok, err := vm.RunInternal(&v, code, "script_stop_smoke")
	if !ok {fmt.eprintln(err); delete(err); panic("script stop smoke failed")}
}

frame :: proc(count := 1) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&env, &v, 1.0 / 60.0)
	}
}

main :: proc() {
	v = vm.New()
	engine_runtime.Environment_Init(&env, &v, nil, .Server)
	defer {
		vm.Close(&v)
		engine_runtime.Environment_Destroy(&env)
	}
	run(
		`
local pulse = Instance.new("BindableEvent")
pulse.Name = "Pulse"
pulse.Parent = workspace
local module = Instance.new("ModuleScript")
module.Name = "Library"
module.Source = [[
	local library = {}
	workspace.Pulse.Event:Connect(function() workspace:SetAttribute("Library_loading", (workspace:GetAttribute("Library_loading") or 0) + 1) end)
	function library.listen(hit) workspace.Pulse.Event:Connect(function() hit("module") end) end
	return library
]]
module.Parent = workspace

SOURCE = [[
	local home = script.Parent.Name
	local pulse = workspace.Pulse.Event
	local function hit(kind)
		local name = home .. "_" .. kind
		workspace:SetAttribute(name, (workspace:GetAttribute(name) or 0) + 1)
	end
	local library = require(workspace.Library)
	library.listen(hit)
	pulse:Connect(function() hit("connect") end)
	game:GetService("RunService").Heartbeat:Connect(function() hit("heartbeat") end)
	task.spawn(function() while true do task.wait() hit("spawn") end end)
	task.spawn(function() while true do pulse:Wait() hit("signalwait") end end)
	coroutine.wrap(function() while true do task.wait() hit("coroutine") end end)()
	task.delay(0.25, function() hit("delay") end)
	task.spawn(function() workspace:WaitForChild("Later") hit("child") end)
	pulse:Connect(function() task.delay(0.05, function() hit("nested") end) end)
	if script:GetActor() == nil then
		game:GetService("RunService"):BindToRenderStep(home, 1, function() hit("render") end)
		game:GetService("ContextActionService"):BindAction(home, function()
			hit("action")
			return Enum.ContextActionResult.Pass
		end, false, Enum.KeyCode.A)
	end
	script.Destroying:Connect(function() workspace:SetAttribute(home .. "_goodbye", true) end)
	if script:GetAttribute("Finish") then return end
	while true do pulse:Wait() hit("main") end
]]
function make(class, name, finish)
	local home = Instance.new(class)
	home.Name = name
	local code = Instance.new("Script", home)
	code.Name = "Code"
	code.Source = SOURCE
	code:SetAttribute("Finish", finish)
	home.Parent = workspace
	return home
end
function forget() for name in workspace:GetAttributes() do workspace:SetAttribute(name, nil) end end
function hits(name)
	local count = 0
	for key in workspace:GetAttributes() do
		if string.find(key, "^" .. name .. "_") then count += 1 end
	end
	return count
end
for _, class in { "Folder", "Actor" } do
	make(class, class .. "Destroyed")
	make(class, class .. "Disabled")
	make(class, class .. "FinishedDestroyed", true)
	make(class, class .. "FinishedDisabled", true)
	make(class, class .. "HomeDestroyed", true)
	make(class, class .. "Alive")
	make(class, class .. "FinishedAlive", true)
end
`,
	)
	frame(4)
	run(
		`
workspace.Pulse:Fire()
for _, class in { "Folder", "Actor" } do
	assert(hits(class .. "Alive") >= 7, "the handlers must run while the script lives")
	workspace[class .. "Destroyed"].Code:Destroy()
	workspace[class .. "FinishedDestroyed"].Code:Destroy()
	workspace[class .. "HomeDestroyed"]:Destroy()
	workspace[class .. "Disabled"].Code.Enabled = false
	workspace[class .. "FinishedDisabled"].Code.Enabled = false
	for _, name in { "Destroyed", "FinishedDestroyed", "HomeDestroyed" } do
		assert(workspace:GetAttribute(class .. name .. "_goodbye"), "Destroying still reaches the script")
	end
end
`,
	)
	frame(2)
	run(`forget() workspace.Pulse:Fire() Instance.new("Folder", workspace).Name = "Later"`)
	frame(20)
	key: platform.Event
	key.type = .KEY_DOWN
	key.key.scancode = .A
	engine_runtime.Environment_SetEvent(&env, &v, key)
	run(`workspace.Pulse:Fire()`)
	frame(5)
	run(
		`
for _, class in { "Folder", "Actor" } do
	for _, name in { "Destroyed", "Disabled", "FinishedDestroyed", "FinishedDisabled", "HomeDestroyed" } do
		for key in workspace:GetAttributes() do
			assert(not string.find(key, "^" .. class .. name .. "_"), key .. " went on after its script stopped")
		end
	end
	for _, kind in { "module", "connect", "heartbeat", "spawn", "signalwait", "coroutine", "delay", "child", "nested", "main" } do
		assert(workspace:GetAttribute(class .. "Alive_" .. kind), class .. " lost " .. kind)
		assert(kind == "main" or workspace:GetAttribute(class .. "FinishedAlive_" .. kind), class .. " finished and lost " .. kind)
	end
end
assert(workspace:GetAttribute("FolderAlive_action") == 1 and workspace:GetAttribute("FolderFinishedAlive_action") == 1)
assert(game:GetService("ContextActionService"):GetBoundActionInfo("FolderDestroyed").inputTypes == nil)
assert(workspace:GetAttribute("FolderAlive_render") and workspace:GetAttribute("FolderFinishedAlive_render"))
assert(workspace:GetAttribute("Library_loading") >= 2, "a module's own handlers outlive the script that loaded it")

forget()
workspace.FolderDisabled.Code.Enabled = true
workspace.ActorDisabled.Code.Enabled = true
`,
	)
	frame(4)
	run(`workspace.Pulse:Fire()`)
	frame(2)
	run(
		`
for _, name in { "FolderDisabled", "ActorDisabled" } do
	assert(workspace:GetAttribute(name .. "_connect") == 1, "a script that starts again has one set of handlers")
	assert(workspace:GetAttribute(name .. "_main") == 1)
end

-- A handler can destroy the script of another handler, or its own.
local home = Instance.new("Folder", workspace)
home.Name = "Pair"
for index = 1, 2 do
	local code = Instance.new("Script")
	code.Name = "Code" .. index
	code.Source = [[
		workspace.Pulse.Event:Connect(function()
			workspace:SetAttribute("Pair", (workspace:GetAttribute("Pair") or 0) + 1)
			local connection
			script.Parent:Destroy()
			connection = workspace.Pulse.Event:Connect(function() workspace:SetAttribute("PairLate", true) end)
			workspace:SetAttribute("PairConnected", connection.Connected)
			task.wait()
			workspace:SetAttribute("PairLate", true)
		end)
	]]
	code.Parent = home
end
`,
	)
	frame(3)
	run(`workspace.Pulse:Fire()`)
	frame(3)
	run(`workspace.Pulse:Fire()`)
	frame(3)
	run(
		`
assert(workspace:GetAttribute("Pair") == 1, "the second handler ran after its script was destroyed")
assert(workspace:GetAttribute("PairConnected") == false and workspace:GetAttribute("PairLate") == nil)
`,
	)

	// A script that stops while a module loads for it: the module finishes, the script doesn't.
	run(
		`
Instance.new("BindableEvent", workspace).Name = "Go"
for _, class in { "Folder", "Actor" } do
	local slow = Instance.new("ModuleScript")
	slow.Name = "Slow" .. class
	slow.Source = [[
		workspace.Go.Event:Wait()
		workspace.Pulse.Event:Connect(function() workspace:SetAttribute(script.Name .. "Pulse", true) end)
		return {}
	]]
	slow.Parent = workspace
	local home = Instance.new(class, workspace)
	home.Name = "Loader" .. class
	local code = Instance.new("Script")
	code.Name = "Code"
	code:SetAttribute("Module", slow.Name)
	code.Source = [[
		local name = script:GetAttribute("Module")
		task.spawn(function() require(workspace[name]) workspace:SetAttribute(name .. "After", true) end)
	]]
	code.Parent = home
end
`,
	)
	frame(2)
	run(`for _, class in { "Folder", "Actor" } do workspace["Loader" .. class].Code:Destroy() end workspace.Go:Fire()`)
	frame(4)
	run(`workspace.Pulse:Fire()`)
	frame(2)
	run(
		`
for _, class in { "Folder", "Actor" } do
	assert(workspace:GetAttribute("Slow" .. class .. "Pulse"), "the module must finish loading")
	assert(workspace:GetAttribute("Slow" .. class .. "After") == nil, class .. ": the stopped script ran on after require")
	workspace["Loader" .. class]:Destroy()
end
`,
	)

	// Nothing of the stopped scripts may stay behind.
	run(
		`
for _, child in workspace:GetChildren() do
	if child:IsA("Actor") or child:IsA("Folder") then child:Destroy() end
end
for index = 1, 200 do make("Folder", "Leak", index % 2 == 0) end
`,
	)
	frame(4)
	run(
		`
for _, child in workspace:GetChildren() do if child.Name == "Leak" then child:Destroy() end end
Held = workspace.Pulse.Event
`,
	)
	frame(2)
	scheduler := cast(^services.TaskScheduler)services.Find_Service(&env.services, "TaskScheduler").object
	assert(len(scheduler.tasks) == 0, "tasks of destroyed scripts stayed scheduled")
	assert(len(scheduler.child_waiters) == 0)
	pulse := cast(^classes.BindableEvent)classes.Find_First_Child(
		cast(^classes.Object)services.Find_Service(&env.services, "Workspace").object,
		"Pulse",
	)
	// The two modules that were loaded outside of Actors keep theirs.
	assert(len(pulse.event.listeners) == 2 && len(pulse.event.waiters) == 0, "handlers stayed connected")
	fmt.println("PASSED: stopped scripts leave nothing running")
}
