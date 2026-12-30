package main

import assetstore "../src/engine/assetstore"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"
import "core:os"

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.Run(v, source, "water_character_network_smoke")
	assert(ok, err)
}

main :: proc() {
	sv, cv := vm.New(), vm.New()
	server, client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &sv, nil, .Server)
	engine_runtime.Environment_Init(&client, &cv, nil, .Client)
	defer {
		vm.Close(&cv); vm.Close(&sv)
		engine_runtime.Environment_Destroy(&client); engine_runtime.Environment_Destroy(&server)
	}
	run(
		&sv,
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1",39494))
local pool = Instance.new("Part",workspace)
pool.Name = "Pool"; pool.Anchored = true
pool.Material = Enum.Material.Water
pool.Size = Vector3.new(80,20,80); pool.CFrame = CFrame.new(0,-6,0)
local hull = Instance.new("Part", workspace)
hull.Name = "CabinHull"; hull.Anchored = true
hull.CFrame = CFrame.new(20, -8, 0)
local cabin = Instance.new("WaterCompartment", hull)
cabin.Name = "Cabin"
cabin.Size = Vector3.new(4, 5, 6)
cabin.CFrame = CFrame.new(0, 2, 0)
`,
	)
	run(&cv, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1",39494))`)
	for _ in 0 ..< 360 {
		engine_runtime.Environment_Render_Step(&server, &sv, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &cv, 1.0 / 60.0)
		// Real time matters here: packets cross a real socket, and the server drops a
		// client that sends more than 480 packets per second.
		time.sleep(4 * time.Millisecond)
	}
	run(
		&cv,
		`
local char = game:GetService("Players").LocalPlayer.Character
assert(char and char.RootPart)
local y = char.RootPart.CFrame.Position.Y
assert(y > 1 and y < 6,"networked player did not float: "..tostring(y))
local cabin = workspace.CabinHull.Cabin
assert(cabin.Sealed and cabin.Size == Vector3.new(4, 5, 6))
assert(cabin.CFrame == CFrame.new(0, 2, 0))
char:PivotTo(CFrame.new(0,-5,0))
`,
	)
	mesh_path :: "tests/fixtures/water_compartment_l.ply"
	mesh_bytes, read_error := os.read_entire_file(mesh_path, context.allocator)
	assert(read_error == nil)
	mesh_id := assetstore.Register(mesh_bytes, mesh_path, .Mesh)
	defer delete(mesh_id)
	assert(mesh_id != "")
	mesh_uri := assetstore.Make_Uri(mesh_id)
	defer delete(mesh_uri)
	vm.PushString(sv.L, mesh_uri)
	vm.SetGlobalFromStack(&sv, "cabinMesh")
	vm.PushString(cv.L, mesh_uri)
	vm.SetGlobalFromStack(&cv, "cabinMesh")
	run(
		&sv,
		`
workspace.CabinHull.Cabin.MeshId = cabinMesh
workspace.CabinHull.Cabin.Sealed = false
`,
	)
	for _ in 0 ..< 240 {
		engine_runtime.Environment_Render_Step(&server, &sv, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &cv, 1.0 / 60.0)
		// Real time matters here: packets cross a real socket, and the server drops a
		// client that sends more than 480 packets per second.
		time.sleep(4 * time.Millisecond)
	}
	run(
		&cv,
		`
local y = game:GetService("Players").LocalPlayer.Character.RootPart.CFrame.Position.Y
assert(y > 1 and y < 6,"submerged player did not rise: "..tostring(y))
assert(workspace.CabinHull.Cabin.Sealed == false, "opening the cabin did not replicate")
assert(workspace.CabinHull.Cabin.MeshId == cabinMesh, "mesh assignment did not replicate")
`,
	)
	run(
		&sv,
		`
local y = game:GetService("Players"):GetPlayers()[1].Character.RootPart.CFrame.Position.Y
assert(y > 1 and y < 6,"server did not receive floating character: "..tostring(y))
game:GetService("Players"):GetPlayers()[1].Character.Humanoid:TakeDamage(100)
`,
	)
	for _ in 0 ..< 120 {
		engine_runtime.Environment_Render_Step(&server, &sv, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &cv, 1.0 / 60.0)
		// Real time matters here: packets cross a real socket, and the server drops a
		// client that sends more than 480 packets per second.
		time.sleep(4 * time.Millisecond)
	}
	run(
		&sv,
		`
local y = game:GetService("Players"):GetPlayers()[1].Character.RootPart.CFrame.Position.Y
assert(y > -1 and y < 7,"ragdoll did not float: "..tostring(y))
`,
	)
	run(&cv, `game:GetService("ReplicatorService"):Stop()`)
	run(&sv, `game:GetService("ReplicatorService"):Stop()`)
	fmt.println("WATER_CHARACTER_NETWORK_SMOKE_PASSED")
}
