package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("replication load control smoke failed")
	}
}

step_network :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM) {
	descriptor := services.Find_Service(&environment.services, "ReplicatorService")
	services.Replication_Step(
		cast(^services.ReplicatorService)descriptor.object,
		script_vm.L,
		1.0 / 60.0,
	)
	// Packets cross a real socket, so give them real time to arrive.
	time.sleep(2 * time.Millisecond)
}

settle :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	count: int,
) {
	for _ in 0 ..< count {
		step_network(server, server_vm)
		step_network(client, client_vm)
	}
}

main :: proc() {
	server_vm := vm.New()
	client_vm := vm.New()
	server: engine_runtime.Environment
	client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)


	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
assert(r:RegisterSchema("Part", { "CanQuery" }))
r.BandwidthBudget = 256 * 1024
r.RelevancyDistance = 100000
assert(r.BandwidthBudget == 256 * 1024, "join budget setter should apply, got " .. tostring(r.BandwidthBudget))
assert(r:StartServer("127.0.0.1", 39217))
for index = 1, 40 do
    local part = Instance.new("Part")
    part.Name = "LoadPart" .. tostring(index)
    part.CFrame = CFrame.new(index * 3, 0, 0)
    part.Anchored = true
    part.Parent = game:GetService("Workspace")
end
`,
		"load_control_server_setup",
	)

	run_script(
		&client_vm,
		`
local r = game:GetService("ReplicatorService")
assert(r:RegisterSchema("Part", { "CanQuery" }))
assert(r:ConnectClient("127.0.0.1", 39217))
`,
		"load_control_client_setup",
	)

	settle(&server, &server_vm, &client, &client_vm, 90)
	server_replication := cast(^services.ReplicatorService)services.Ensure_Service(
		&server.services,
		"ReplicatorService",
	)
	assert(len(server_replication.peers) == 1)
	peer := &server_replication.peers[0]
	join_pending :=
		(peer.client_capabilities & services.Replication_Capability_Finished_Replicating) != 0 &&
		!peer.finished_replicating_sent
	assert(!join_pending, "initial snapshot must finish before measuring sustained overload")
	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
r.BandwidthBudget = 1024
assert(r.BandwidthBudget == 1024, "steady-state budget setter should apply")
`,
		"load_control_enter_steady_state",
	)
	for _ in 0 ..< 30 {
		run_script(
			&server_vm,
			`
local workspace = game:GetService("Workspace")
for index = 1, 40 do
    local part = workspace:FindFirstChild("LoadPart" .. tostring(index))
    part.CFrame = part.CFrame + Vector3.new(0, 0.05, 0)
end
`,
			"load_control_pressure",
		)
		step_network(&server, &server_vm)
		step_network(&client, &client_vm)
	}

	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
local stats = r:GetStats()
assert(stats.bandwidthDrops > 0, "the tiny budget should have refused packets")
assert(
    stats.adaptiveScale < 1,
    "load controller did not back off under sustained overload, scale=" .. tostring(stats.adaptiveScale)
)
assert(
    stats.effectiveBandwidthBudget <= 1024,
    "effective budget grew above the configured value: " .. tostring(stats.effectiveBandwidthBudget)
)
-- The load controller sheds load with the budget only. The rate must stay at
-- the configured cadence: it was advertised to the client at handshake and its
-- interpolation timebase is derived from it, so any silent change (in either
-- direction) desynchronises remote Part rendering.
assert(
    stats.effectiveSnapshotRate <= r.SnapshotRate,
    "snapshot rate left the configured value under overload: " .. tostring(stats.effectiveSnapshotRate)
)
`,
		"load_control_backoff",
	)

	run_script(
		&server_vm,
		`
scale_after_backoff = game:GetService("ReplicatorService"):GetStats().adaptiveScale
`,
		"load_control_scale_snapshot",
	)


	for _ in 0 ..< 240 {
		run_script(
			&server_vm,
			`
local workspace = game:GetService("Workspace")
for index = 1, 40 do
    local part = workspace:FindFirstChild("LoadPart" .. tostring(index))
    part.CFrame = part.CFrame + Vector3.new(0, 0.05, 0)
end
`,
			"load_control_sustained_pressure",
		)
		step_network(&server, &server_vm)
		step_network(&client, &client_vm)
	}
	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
local stats = r:GetStats()
assert(
    stats.adaptiveScale <= scale_after_backoff + 1e-6,
    "scale climbed back up while still overloaded: " .. tostring(scale_after_backoff) .. " -> " .. tostring(stats.adaptiveScale)
)
assert(stats.adaptiveScale >= 0.05, "scale fell below the configured floor: " .. tostring(stats.adaptiveScale))
-- Still replicating, just more slowly. A controller that starves the link
-- outright would be no better than the runaway it replaced.
assert(stats.effectiveSnapshotRate == r.SnapshotRate, "the snapshot rate must stay at the configured cadence under overload")
`,
		"load_control_sustained",
	)


	run_script(
		&server_vm,
		`
local workspace = game:GetService("Workspace")
for _, child in workspace:GetChildren() do
    if child:IsA("Part") then child:Destroy() end
end
`,
		"load_control_release",
	)
	settle(&server, &server_vm, &client, &client_vm, 400)
	run_script(
		&server_vm,
		`
local stats = game:GetService("ReplicatorService"):GetStats()
assert(
    stats.adaptiveScale > 0.9,
    "load controller did not recover once the link was free: " .. tostring(stats.adaptiveScale)
)
assert(stats.effectiveBandwidthBudget == 1024, "budget should be back at the configured value")
`,
		"load_control_recovery",
	)

	run_script(
		&client_vm,
		`game:GetService("ReplicatorService"):Stop()`,
		"load_control_client_stop",
	)
	run_script(
		&server_vm,
		`game:GetService("ReplicatorService"):Stop()`,
		"load_control_server_stop",
	)

	vm.Close(&server_vm)
	vm.Close(&client_vm)
	engine_runtime.Environment_Destroy(&server)
	engine_runtime.Environment_Destroy(&client)
	fmt.println("REPLICATION_LOAD_CONTROL_SMOKE_PASSED")
}
