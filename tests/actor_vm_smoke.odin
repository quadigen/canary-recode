package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

// Every Actor has a Luau VM of its own. A script must still see the same game from in there:
// instances, values, events, yields, modules and errors behave as they do outside an Actor.

env: engine_runtime.Environment
v: vm.VM

run :: proc(code: string) {
	ok, err := vm.RunInternal(&v, code, "actor_vm_smoke")
	if !ok {fmt.eprintln(err); delete(err); panic("Actor VM smoke failed")}
}

frame :: proc(count := 1) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&env, &v, 1.0 / 60.0)
	}
}

HELPERS :: `
function actor(name, source, modules)
	local new = Instance.new("Actor")
	new.Name = name
	local code = Instance.new("Script", new)
	code.Name = "Main"
	for module, text in modules or {} do
		local child = Instance.new("ModuleScript", code)
		child.Name = module
		child.Source = text
	end
	code.Source = "local actor = script.Parent\nlocal function done(name) actor:SetAttribute(name, true) end\n" .. source
	new.Parent = workspace
	return new
end
function passed(name, ...)
	local found = workspace:FindFirstChild(name)
	assert(found, name .. " is gone")
	for _, step in { ... } do
		assert(found:GetAttribute(step), name .. " did not reach " .. step)
	end
end
`

main :: proc() {
	v = vm.New()
	engine_runtime.Environment_Init(&env, &v, nil, .Server)
	defer {
		vm.Close(&v)
		engine_runtime.Environment_Destroy(&env)
	}
	run(HELPERS)
	scheduler := cast(^services.TaskScheduler)services.Find_Service(&env.services, "TaskScheduler").object
	runtime := &scheduler.actors

	run(
		`
Shared = { count = 0 }
actor("Values", [==[
local part = Instance.new("Part")
part.Anchored = true
part.Name = "Probe"
part.Position = Vector3.new(1, 2, 3)
part.Parent = workspace
assert(workspace.Probe == part and part.Parent == workspace, "an instance has one handle")
assert(typeof(part) == "Instance" and part:IsA("BasePart"))
assert(typeof(part.CFrame) == "CFrame" and (part.CFrame * CFrame.new(1, 0, 0)).Position == Vector3.new(2, 2, 3))
assert(part.Material == Enum.Material.SmoothPlastic and Enum.Material == part.Material.EnumType)
part.Color = Color3.new(1, 0, 0)
assert(part.Color == Color3.new(1, 0, 0))
part:SetAttribute("Colors", ColorSequence.new(Color3.new(1, 1, 1)))
assert(typeof(part:GetAttribute("Colors")) == "ColorSequence")
local count = 0
for name, enum in Enum do
	if name ~= "GetEnums" then
		count += 1
		assert(Enum[name] == enum)
	end
end
assert(count == #Enum:GetEnums() and not pcall(function() return Enum.NotAnEnum end))
local params = RaycastParams.new()
params.FilterDescendantsInstances = { part }
params.FilterType = Enum.RaycastFilterType.Include
local hit = workspace:Raycast(Vector3.new(1, 20, 3), Vector3.new(0, -40, 0), params)
assert(hit and hit.Instance == part and hit.Material == part.Material)
assert(params.FilterDescendantsInstances[1] == part)
done("Values")

local ok, err = pcall(function() part.NotAProperty = 1 end)
assert(not ok and string.find(err, "Main\"]:%d+: "), err)
ok, err = pcall(function() part:NotAMethod() end)
assert(not ok and string.find(err, "unknown method"), err)
part:Destroy()
ok, err = pcall(function() return part.Name end)
assert(not ok and string.find(err, "destroyed"), err)
assert(part.Parent == nil)
done("Errors")
]==])

actor("Calls", [==[
local event = Instance.new("BindableEvent", actor)
local got
event.Event:Connect(function(...) got = { ... } end)
local nested = { list = { 1, 2 } }
nested.again = nested.list
event:Fire(nested, actor, Vector3.one, nil, "text")
assert(got[1].list[2] == 2 and got[1].again == got[1].list and got[2] == actor)
assert(got[3] == Vector3.one and got[4] == nil and got[5] == "text")
local connection = event.Event:Connect(function() end)
assert(connection.Connected)
connection:Disconnect()
assert(not connection.Connected)
local once = 0
event.Event:Once(function() once += 1 end)
event:Fire() event:Fire()
assert(once == 1)
done("Events")

local callback = Instance.new("BindableFunction", actor)
callback.OnInvoke = function(value) return value * 2, actor end
local double, who = callback:Invoke(21)
assert(double == 42 and who == actor)
callback.OnInvoke = function() error("on purpose") end
local ok, err = pcall(function() callback:Invoke() end)
assert(not ok and string.find(err, "on purpose"), err)
ok, err = pcall(function() event:Fire(coroutine.create(print)) end)
assert(not ok and string.find(err, "thread"), err)
done("Functions")

task.delay(0.05, function()
	Instance.new("Folder", actor).Name = "Late"
	event:Fire("woken")
end)
assert(event.Event:Wait() == "woken")
assert(actor:WaitForChild("Late", 2) == actor.Late)
assert(actor:WaitForChild("Never", 0.02) == nil)
assert(coroutine.wrap(function() return actor:WaitForChild("Late").Name end)() == "Late")
assert(task.wait(0.02) >= 0.02)
game:GetService("RunService").Heartbeat:Wait()
done("Yields")

local cancelled = task.spawn(function() actor:WaitForChild("Later") actor:SetAttribute("Cancelled", false) end)
task.cancel(cancelled)
Instance.new("Folder", actor).Name = "Later"
task.wait(0.05)
assert(actor:GetAttribute("Cancelled") == nil, "a cancelled thread went on")
done("Cancel")
]==])

actor("Modules", [==[
local results = {}
for i = 1, 2 do task.spawn(function() results[i] = require(script.Slow) end) end
task.wait(0.1)
assert(results[1] and results[1] == results[2] and results[1].name == "Slow", "a module loads once")
assert(require("./Main/Slow") == results[1] and require("@self/Slow") == results[1])
local ok, err = pcall(require, script.Two)
assert(not ok and string.find(err, "exactly one value"), err)
ok, err = pcall(require, script.Broken)
assert(not ok and string.find(err, "on purpose"), err)
ok, err = pcall(require, script.CycleA)
assert(not ok and string.find(err, "cyclic"), err)
assert(not pcall(require, workspace))
done("Modules")
_G.mine, shared.mine = 1, 1
]==], {
	Slow = "task.wait(0.03) return { name = script.Name }",
	Two = "return 1, 2",
	Broken = "error('on purpose')",
	CycleA = "return require(script.Parent.CycleB)",
	CycleB = "return require(script.Parent.CycleA)",
})
actor("Apart", [==[
task.wait(0.1)
assert(_G.mine == nil and shared.mine == nil, "Actors share no tables")
done("Apart")
]==])

actor("Parallel", [==[
local event = Instance.new("BindableEvent", actor)
local signal = event.Event
actor:BindToMessage("back", function(value, who)
	assert(value.n == 5 and who == actor)
	done("SendMessage")
end)
task.spawn(function()
	task.desynchronize()
	local value = signal:Wait()
	assert(value == "go" and not pcall(function() actor.Name = "Illegal" end), "Wait keeps the phase")
	task.synchronize()
	done("Wait")
end)
event.Event:ConnectParallel(function(value) if value == "fail" then error("raised in parallel") end end)
task.wait(0.05)
event:Fire("go")
event:Fire("fail")
local temporary = Instance.new("Folder", actor)
temporary.Name = "Temporary"
task.desynchronize()
local held = actor.Temporary
assert(held == temporary and held.Parent == actor)
assert(not pcall(require, script))
assert(not pcall(function() Instance.new("Part") end))
assert(not pcall(function() event:Fire() end))
actor:SendMessage("back", { n = 5 }, actor)
assert(not pcall(function() actor:SendMessage() end))
local ran = false
task.cancel(task.delay(0.01, function() ran = true end))
task.wait(0.05)
assert(not ran)
task.synchronize()
temporary:Destroy()
assert(not pcall(function() return held.Name end))
done("Phase")
]==])

actor("Handles", [==[
local later = Instance.new("Folder")
later.Name = "HandleTarget"
local handle = InstanceHandle.new(later)
later.Parent = workspace
local found = 0
for _ = 1, 3 do
	task.spawn(function() if handle:Wait(1) == later then found += 1 end end)
end
local missing = InstanceHandle.new(script.Gone)
script.Gone:Destroy()
for _ = 1, 3 do task.spawn(function() missing:Wait(0.02) found += 1 end) end
task.wait(0.1)
assert(found == 6, "every wait on a handle must end")
done("Handles")
]==], { Gone = "return 1" })
`,
	)
	frame(40)
	run(
		`
passed("Values", "Values", "Errors")
passed("Calls", "Events", "Functions", "Yields", "Cancel")
passed("Modules", "Modules")
passed("Apart", "Apart")
passed("Handles", "Handles")
passed("Parallel", "SendMessage", "Wait", "Phase")
local failures = 0
for _, entry in game:GetService("LogService"):GetLogHistory() do
	if string.find(entry.message, "raised in parallel", 1, true) then
		failures += 1
	elseif entry.messageType == Enum.MessageType.MessageError then
		error(entry.message)
	end
end
assert(failures == 1, "an error in the parallel phase must be reported once")
`,
	)

	// Stopping, restarting and moving scripts.
	run(
		`
actor("Restart", [==[
actor:SetAttribute("Runs", (actor:GetAttribute("Runs") or 0) + 1)
while true do
	actor:SetAttribute("Beats", (actor:GetAttribute("Beats") or 0) + 1)
	task.wait()
end
]==])
actor("Waits", [==[
script.ChildAdded:Wait()
done("Woken")
]==])
`,
	)
	frame(5)
	run(`Restart = workspace.Restart Restart.Main.Enabled = false workspace.Waits.Main.Enabled = false`)
	frame(3)
	run(
		`
Beats = Restart:GetAttribute("Beats")
assert(Beats > 1 and Restart:GetAttribute("Runs") == 1)
Instance.new("Folder", workspace.Waits.Main)
`,
	)
	run(
		`
local loading = actor("Loading", [==[
task.defer(function() script.Enabled = false end)
require(actor.Shared)
]==])
local module = Instance.new("ModuleScript")
module.Name = "Shared"
module.Source = "task.wait(0.2) return { ready = true }"
module.Parent = loading
local second = Instance.new("Script")
second.Name = "Second"
second.Source = [==[
local actor = script.Parent
task.defer(function()
	local waiter = task.spawn(function() require(actor.Shared) actor:SetAttribute("Cancelled", true) end)
	task.cancel(waiter)
	local ok, err = pcall(require, actor.Shared)
	actor:SetAttribute("Failed", not ok and string.find(err, "removed while loading") ~= nil)
	actor:SetAttribute("Again", require(actor.Shared).ready)
end)
]==]
second.Parent = loading
`,
	)
	frame(24)
	run(
		`
local loading = workspace.Loading
assert(loading:GetAttribute("Again"), "a module whose loader stopped must load again")
assert(loading:GetAttribute("Failed") and loading:GetAttribute("Cancelled") == nil)
`,
	)
	frame(5)
	run(
		`
assert(Restart:GetAttribute("Beats") == Beats, "a disabled script went on")
assert(workspace.Waits:GetAttribute("Woken") == nil, "a disabled script was woken")
Restart.Main.Enabled = true
`,
	)
	frame(5)
	run(
		`
assert(Restart:GetAttribute("Runs") == 2 and Restart:GetAttribute("Beats") > Beats)
actor("OwnActor", [==[
script.Parent:SetAttribute("Started", true)
workspace:SetAttribute("OwnActor", 1)
actor:Destroy()
workspace:SetAttribute("OwnActor", 2)
task.wait()
workspace:SetAttribute("OwnActor", 3)
]==])
`,
	)
	frame(5)
	run(`assert(workspace:GetAttribute("OwnActor") == 2, "a script went on after its Actor was destroyed")`)

	// Breakpoints reach the scripts of an Actor.
	assert(vm.Debugger_Enable(v.L, true))
	assert(vm.Debugger_SetBreakpoint(v.L, "game.Workspace.Debugged.Main", 4, true))
	run(`actor("Debugged", "local answer = 42\nactor:SetAttribute('Before', answer)\nactor:SetAttribute('After', answer)")`)
	frame(2)
	paused := vm.Debugger_PausedThreads(v.L)
	assert(len(paused) == 1, "the breakpoint in the Actor was not hit")
	info, known := vm.Debugger_ThreadInfo(paused[0])
	assert(known && info.line == 4 && vm.Debugger_ThreadByID(v.L, info.id) == paused[0])
	run(`passed("Debugged") assert(workspace.Debugged:GetAttribute("Before") == nil)`)
	scripts := cast(^services.ScriptContext)services.Find_Service(&env.services, "ScriptContext").object
	assert(services.script_debugger_resume_native(scripts, u32(info.id), "continue"))
	delete(paused)
	frame(3)
	run(`assert(workspace.Debugged:GetAttribute("After") == 42)`)
	assert(vm.Debugger_Enable(v.L, false))

	// A destroyed Actor gives its VM back.
	open := len(runtime.actors)
	assert(open >= 6)
	run(
		`
for _, child in workspace:GetChildren() do
	if child:IsA("Actor") then child:Destroy() end
end
`,
	)
	frame(2)
	assert(len(runtime.actors) == 0, "the VMs of destroyed Actors stayed open")
	assert(!classes.Actor_Is_Alive(1))
	run(
		`
for i = 1, 50 do
	actor("Many", "local e = Instance.new('BindableEvent', actor) e.Event:Connect(function() end) task.wait(1)")
end
`,
	)
	frame(2)
	assert(len(runtime.actors) == 50)
	run(`for _, child in workspace:GetChildren() do if child:IsA("Actor") then child:Destroy() end end`)
	frame(2)
	assert(len(runtime.actors) == 0)
	fmt.println("PASSED: Actors run in VMs of their own")
}
