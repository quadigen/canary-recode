package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

run_pp :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("model PrimaryPart replication smoke failed")
	}
}

pp_step :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	frames: int,
) {
	for frame in 0 ..< frames {
		engine_runtime.Environment_Update_Step(server, server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Update_Step(client, client_vm, 1.0 / 60.0)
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

	run_pp(
		&server_vm,
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39417))

local floor = Instance.new("Part", workspace)
floor.Name = "Floor"
floor.Anchored = true
floor.Size = vector.create(4000, 1, 4000)
floor.CFrame = CFrame.new(0, -0.5, 0)

local model = Instance.new("Model", workspace)
model.Name = "RigModel"
local root = Instance.new("Part", model)
root.Name = "RootCollider"
root.Anchored = true
root.CFrame = CFrame.new(0, 20, 0)
local other = Instance.new("Part", model)
other.Name = "OtherPart"
other.Anchored = true
other.CFrame = CFrame.new(5, 20, 0)

pp_server_fires = 0
pp_server_changed = 0
model:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
	pp_server_fires += 1
end)
model.Changed:Connect(function(property)
	if property == "PrimaryPart" then pp_server_changed += 1 end
end)
model.PrimaryPart = root
assert(pp_server_fires == 1, "server GetPropertyChangedSignal(PrimaryPart) did not fire")
assert(pp_server_changed == 1, "server Changed(PrimaryPart) did not fire")

local physics_model = Instance.new("PhysicsModel", workspace)
physics_model.Name = "Ship"
local hull = Instance.new("Part", physics_model)
hull.Name = "Hull"
hull.Anchored = true
hull.CFrame = CFrame.new(0, 30, 0)
physics_model.PrimaryPart = hull
`,
		"pp_server_setup",
	)

	run_pp(
		&client_vm,
		`assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39417))`,
		"pp_client_connect",
	)

	pp_step(&server, &server_vm, &client, &client_vm, 120)

	run_pp(
		&client_vm,
		`
pp_model = workspace:FindFirstChild("RigModel")
assert(pp_model ~= nil, "Model should replicate to the client")
assert(pp_model:IsA("Model"))
local root = pp_model:FindFirstChild("RootCollider")
assert(root ~= nil, "RootCollider should replicate to the client")
assert(pp_model.PrimaryPart == root, "PrimaryPart should replicate to the client, got " .. tostring(pp_model.PrimaryPart))
assert(math.abs(pp_model:GetPivot().Position.Y - 20) < 0.01, "client pivot should follow the replicated PrimaryPart")

local ship = workspace:FindFirstChild("Ship")
assert(ship ~= nil, "PhysicsModel should replicate to the client")
assert(ship.PrimaryPart == ship:FindFirstChild("Hull"), "PhysicsModel PrimaryPart should replicate")

pp_client_fires = 0
pp_client_changed = 0
pp_client_last = "unset"
pp_model:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
	pp_client_fires += 1
	pp_client_last = pp_model.PrimaryPart and pp_model.PrimaryPart.Name or "nil"
end)
pp_model.Changed:Connect(function(property)
	if property == "PrimaryPart" then pp_client_changed += 1 end
end)
`,
		"pp_client_initial",
	)

	run_pp(
		&server_vm,
		`
local model = workspace:FindFirstChild("RigModel")
model.PrimaryPart = model:FindFirstChild("OtherPart")
assert(pp_server_fires == 2, "server PrimaryPart signal should fire on live reassign")
`,
		"pp_server_reassign",
	)

	pp_step(&server, &server_vm, &client, &client_vm, 30)

	run_pp(
		&client_vm,
		`
assert(pp_model.PrimaryPart == pp_model:FindFirstChild("OtherPart"), "live PrimaryPart reassign should replicate, got " .. tostring(pp_model.PrimaryPart))
assert(pp_client_fires >= 1, "client GetPropertyChangedSignal(PrimaryPart) did not fire")
assert(pp_client_changed >= 1, "client Changed(PrimaryPart) did not fire")
assert(pp_client_last == "OtherPart", "client signal callback saw " .. tostring(pp_client_last))
`,
		"pp_client_reassign",
	)

	run_pp(&server_vm, `workspace:FindFirstChild("RigModel").PrimaryPart = nil`, "pp_server_clear")

	pp_step(&server, &server_vm, &client, &client_vm, 30)

	run_pp(
		&client_vm,
		`
assert(pp_model.PrimaryPart == nil, "clearing PrimaryPart on the server should replicate nil")
assert(pp_client_last == "nil", "client signal callback saw " .. tostring(pp_client_last))
`,
		"pp_client_clear",
	)

	run_pp(&server_vm, `game:GetService("ReplicatorService"):Stop()`, "pp_server_stop")
	run_pp(&client_vm, `game:GetService("ReplicatorService"):Stop()`, "pp_client_stop")
	vm.Close(&client_vm)
	vm.Close(&server_vm)
	engine_runtime.Environment_Destroy(&client)
	engine_runtime.Environment_Destroy(&server)
	fmt.println("MODEL_PRIMARY_PART_REPLICATION_SMOKE_PASSED")
}
