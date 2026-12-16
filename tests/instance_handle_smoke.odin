package main

import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("InstanceHandle smoke test failed")
	}
}

main :: proc() {
	script_vm := vm.New()
	renderer_object: renderer.RendererObject
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, &renderer_object)
	defer engine_runtime.Environment_Destroy(&environment)

	run_script(
		&script_vm,
		`
-- Constructors, typeof, Get(), Equality
local p1 = Instance.new("Part")
p1.Name = "Target1"
local p2 = Instance.new("Part")
p2.Name = "Target2"

local h1a = InstanceHandle.new(p1)
local h1b = InstanceHandle.new(p1)
local h2 = InstanceHandle.new(p2)
local empty1 = InstanceHandle.new(nil)
local empty2 = InstanceHandle.new()

assert(typeof(h1a) == "InstanceHandle")
assert(type(h1a) == "userdata")
assert(h1a:Get() == p1)
assert(h1a.Get(h1a) == p1)
assert(empty1:Get() == nil)
assert(empty2:Get() == nil)
assert(h1a == h1b)
assert(h1a ~= h2)
assert(empty1 == empty2)
assert(empty1 ~= h1a)

assert(not pcall(function() return InstanceHandle.new("not_an_instance") end))
assert(not pcall(function() return InstanceHandle.new(123) end))

-- Wait() validation and immediate return
assert(empty1:Wait() == nil)
assert(empty1:Wait(1) == nil)
assert(h1a:Wait(1) == p1)
assert(h1a:Wait() == p1)
assert(not pcall(function() h1a:Wait(0) end))
assert(not pcall(function() h1a:Wait(-0.5) end))
assert(not pcall(function() h1a:Wait("1") end))

-- Attributes integration
local host = Instance.new("Part")
host.Parent = workspace
p1.Parent = workspace

assert(host:GetAttribute("Target") == nil)
local changedCount = 0
host:GetAttributeChangedSignal("Target"):Connect(function()
	changedCount += 1
end)

host:SetAttribute("Target", p1)
assert(changedCount == 1)
local attrHandle = host:GetAttribute("Target")
assert(typeof(attrHandle) == "InstanceHandle")
assert(attrHandle == h1a)
assert(attrHandle:Get() == p1)
assert(attrHandle:Wait(1) == p1)

host:SetAttribute("EmptyTarget", InstanceHandle.new(nil))
local emptyAttr = host:GetAttribute("EmptyTarget")
assert(emptyAttr ~= nil)
assert(typeof(emptyAttr) == "InstanceHandle")
assert(emptyAttr:Get() == nil)

local allAttrs = host:GetAttributes()
assert(typeof(allAttrs.Target) == "InstanceHandle")
assert(typeof(allAttrs.EmptyTarget) == "InstanceHandle")

-- Destroy target: Get() returns nil, equality still holds, AttributeChanged does NOT fire
p1:Destroy()
assert(changedCount == 1)
assert(h1a:Get() == nil)
assert(h1a == h1b)

-- Yielding Wait(timeout) expires and returns nil
timedOutResult = "unset"
task.spawn(function()
	timedOutResult = h1a:Wait(0.05)
end)

-- Weak reference check (Destroy releases target even while handle is held)
local weakHandle
do
	local temp = Instance.new("Part")
	weakHandle = InstanceHandle.new(temp)
	assert(weakHandle:Get() == temp)
	temp:Destroy()
end
assert(weakHandle:Get() == nil)
`,
		"instance_handle_core",
	)

	// Step scheduler past 0.05s to test Wait(timeout) expiry
	for _ in 0 ..< 10 {
		engine_runtime.Environment_Update_Step(&environment, &script_vm, 0.016)
	}
	run_script(&script_vm, `assert(timedOutResult == nil)`, "instance_handle_timeout_check")

	// Test replicated InstanceHandle with network_id arriving later
	pending_net_id := u32(99001)
	pending_handle := datatypes.InstanceHandle{network_id = pending_net_id}
	datatypes.Push_InstanceHandle(script_vm.L, &environment.datatypes, pending_handle)
	vm.SetGlobalFromStack(&script_vm, "pendingRemoteHandle")

	run_script(
		&script_vm,
		`
assert(pendingRemoteHandle:Get() == nil)
arrivedResult = nil
task.spawn(function()
	arrivedResult = pendingRemoteHandle:Wait(2)
end)
`,
		"instance_handle_wait_start",
	)

	// Step 2 frames while target has not arrived yet
	engine_runtime.Environment_Update_Step(&environment, &script_vm, 0.016)
	engine_runtime.Environment_Update_Step(&environment, &script_vm, 0.016)
	run_script(&script_vm, `assert(arrivedResult == nil)`, "instance_handle_still_waiting")

	// Now create the target Instance and assign its network_id (simulating replication arrival)
	run_script(&script_vm, `arrivedPart = Instance.new("Part"); arrivedPart.Name = "ReplicatedPart"`, "instance_handle_spawn_arrived")
	_ = vm.GetGlobal(script_vm.L, "arrivedPart")
	arrived_obj := cast(^classes.Object)vm.UserdataValue(script_vm.L, -1)
	vm.Pop(script_vm.L, 1)
	assert(arrived_obj != nil)
	arrived_obj.network_id = pending_net_id

	// Step once more: Wait(2) should wake up and return ReplicatedPart!
	engine_runtime.Environment_Update_Step(&environment, &script_vm, 0.016)
	run_script(
		&script_vm,
		`
assert(arrivedResult ~= nil)
assert(arrivedResult.Name == "ReplicatedPart")
assert(pendingRemoteHandle:Get() == arrivedResult)
`,
		"instance_handle_arrived_check",
	)

	fmt.println("InstanceHandle smoke test passed!")
}
