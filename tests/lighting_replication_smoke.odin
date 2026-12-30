package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

run_lighting_replication :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("lighting replication smoke failed")
	}
}

lighting_step :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	frames: int,
) {
	for _ in 0 ..< frames {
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
	defer {
		vm.Close(&client_vm)
		vm.Close(&server_vm)
		engine_runtime.Environment_Destroy(&client)
		engine_runtime.Environment_Destroy(&server)
	}

	run_lighting_replication(
		&server_vm,
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39235))
local lighting = game:GetService("Lighting")
lighting.Brightness = 2
local fog = Instance.new("VolumetricFogEffect", lighting)
fog.Name = "VolFog"
fog.Enabled = false
fog.Density = 0.7
local floor = Instance.new("Part", workspace)
floor.Name = "Floor"
floor.Anchored = true
floor.Size = vector.create(4000, 1, 4000)
floor.CFrame = CFrame.new(0, -0.5, 0)
`,
		"lighting_repl_server_setup",
	)

	run_lighting_replication(
		&client_vm,
		`assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39235))`,
		"lighting_repl_client_connect",
	)

	lighting_step(&server, &server_vm, &client, &client_vm, 120)

	run_lighting_replication(
		&client_vm,
		`
local function close(a, b) return math.abs(a - b) <= 0.01 end
local lighting = game:GetService("Lighting")
print("[check] client Brightness=", lighting.Brightness)
local fog = lighting:FindFirstChild("VolFog")
print("[check] client VolFog=", fog, fog and fog.Enabled, fog and fog.Density)
assert(fog ~= nil, "VolumetricFogEffect should replicate (initial)")
assert(fog.Enabled == false, "initial Enabled=false should replicate")
assert(close(fog.Density, 0.7), "initial Density should replicate")
assert(close(lighting.Brightness, 2), "initial Lighting.Brightness should replicate")
`,
		"lighting_repl_client_initial",
	)

	run_lighting_replication(
		&server_vm,
		`
local lighting = game:GetService("Lighting")
lighting.Brightness = 3
lighting.FogColor = Color3.new(0.1, 0.2, 0.3)
local fog = lighting:FindFirstChild("VolFog")
fog.Enabled = true
fog.Density = 0.2
`,
		"lighting_repl_server_mutate",
	)

	lighting_step(&server, &server_vm, &client, &client_vm, 30)

	run_lighting_replication(
		&client_vm,
		`
local function close(a, b) return math.abs(a - b) <= 0.01 end
local lighting = game:GetService("Lighting")
local fog = lighting:FindFirstChild("VolFog")
print("[check] after mutate Brightness=", lighting.Brightness, "FogColor=", lighting.FogColor)
print("[check] after mutate fog Enabled=", fog and fog.Enabled, "Density=", fog and fog.Density)
assert(fog ~= nil and fog.Enabled == true, "live Enabled toggle should replicate")
assert(close(fog.Density, 0.2), "live Density change should replicate")
assert(close(lighting.Brightness, 3), "live Lighting.Brightness should replicate")
local fc = lighting.FogColor
assert(close(fc.R, 0.1) and close(fc.G, 0.2) and close(fc.B, 0.3), "live Lighting.FogColor should replicate")
`,
		"lighting_repl_client_live",
	)

	run_lighting_replication(&server_vm, `game:GetService("ReplicatorService"):Stop()`, "stop_server")
	run_lighting_replication(&client_vm, `game:GetService("ReplicatorService"):Stop()`, "stop_client")
	fmt.println("LIGHTING_REPLICATION_SMOKE_PASSED")
}
