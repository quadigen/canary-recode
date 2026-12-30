package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("instance handle replication failed")
	}
}

step_both :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	count: int,
) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Render_Step(server, server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(client, client_vm, 1.0 / 60.0)
		// Packets cross a real socket, so give them real time to arrive.
		time.sleep(4 * time.Millisecond)
	}
}

main :: proc() {
	server_vm := vm.New()
	client_vm := vm.New()
	server: engine_runtime.Environment
	client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)
	defer {
		vm.Close(&server_vm)
		vm.Close(&client_vm)
		engine_runtime.Environment_Destroy(&server)
		engine_runtime.Environment_Destroy(&client)
	}

	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
assert(r:StartServer("127.0.0.1", 39271))
local floor = Instance.new("Part")
floor.Name = "Floor"
floor.Anchored = true
floor.Size = Vector3.new(4000, 1, 4000)
floor.CFrame = CFrame.new(0, -0.5, 0)
floor.Parent = workspace
local host = Instance.new("Part")
host.Name = "Host"
host.Anchored = true
host.CFrame = CFrame.new(0, 5, 0)
host.Parent = workspace
`,
		"instance_handle_replication_server_setup",
	)
	run_script(
		&client_vm,
		`
assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39271))
`,
		"instance_handle_replication_client_setup",
	)
	step_both(&server, &server_vm, &client, &client_vm, 180)

	run_script(
		&server_vm,
		`
local workspace = game:GetService("Workspace")
local host = workspace:FindFirstChild("Host")
assert(host)
local target = Instance.new("Part")
target.Name = "AttrTarget"
target.Anchored = true
target.CFrame = CFrame.new(2, 5, 0)
target.Parent = workspace
host:SetAttribute("Target", target)
local delayed = Instance.new("Part")
delayed.Name = "AttrTarget2"
delayed.Anchored = true
delayed.CFrame = CFrame.new(4, 5, 0)
host:SetAttribute("DelayedTarget", InstanceHandle.new(delayed))
delayedTarget = delayed
`,
		"instance_handle_replication_server_attributes",
	)
	step_both(&server, &server_vm, &client, &client_vm, 30)

	run_script(
		&server_vm,
		`delayedTarget.Parent = game:GetService("Workspace")`,
		"instance_handle_replication_server_delayed_parent",
	)
	step_both(&server, &server_vm, &client, &client_vm, 90)

	run_script(
		&client_vm,
		`
local workspace = game:GetService("Workspace")
local host = workspace:FindFirstChild("Host")
assert(host, "host did not replicate")
local target = workspace:FindFirstChild("AttrTarget")
assert(target, "target did not replicate")
local handle = host:GetAttribute("Target")
assert(typeof(handle) == "InstanceHandle", "Target attribute is not an InstanceHandle")
assert(handle:Get() == target, "Target attribute handle did not resolve on the client")
local delayed = workspace:FindFirstChild("AttrTarget2")
assert(delayed, "delayed target did not replicate")
local delayed_handle = host:GetAttribute("DelayedTarget")
assert(typeof(delayed_handle) == "InstanceHandle", "DelayedTarget attribute is not an InstanceHandle")
assert(delayed_handle:Get() == delayed, "DelayedTarget attribute handle did not resolve on the client")
waitedTarget = nil
task.spawn(function()
	waitedTarget = delayed_handle:Wait(5)
end)
`,
		"instance_handle_replication_client_verify",
	)
	step_both(&server, &server_vm, &client, &client_vm, 120)
	run_script(
		&client_vm,
		`
assert(waitedTarget ~= nil and waitedTarget.Name == "AttrTarget2", "InstanceHandle:Wait did not resolve on the client")
game:GetService("ReplicatorService"):Stop()
`,
		"instance_handle_replication_client_wait",
	)
	run_script(
		&server_vm,
		`game:GetService("ReplicatorService"):Stop()`,
		"instance_handle_replication_server_stop",
	)
	fmt.println("INSTANCE_HANDLE_REPLICATION_SMOKE_PASSED")
}
