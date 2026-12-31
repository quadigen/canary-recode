package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

run :: proc(v: ^vm.VM, source: string) {
	previous := vm.GetThreadSecurityCapabilities(v.L)
	vm.SetThreadSecurityCapabilities(v.L, vm.THREAD_SECURITY_ALL)
	defer vm.SetThreadSecurityCapabilities(v.L, previous)
	ok, err := vm.Run(v, source, "scatter_model_smoke")
	assert(ok, err)
}

find :: proc(env: ^engine_runtime.Environment, name: string) -> ^classes.ScatterModel {
	for object in classes.Find_Class(&env.classes, "ScatterModel").instances {
		if object.name == name && !object.destroyed {return cast(^classes.ScatterModel)object}
	}
	return nil
}

main :: proc() {
	v := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &v)
	defer {vm.Close(&v); engine_runtime.Environment_Destroy(&env)}
	workspace := cast(^services.Workspace)services.Ensure_Service(&env.services, "Workspace")
	physics := cast(^services.Physics)services.Ensure_Service(&env.services, "Physics")
	terrain := cast(^services.Terrain)services.Ensure_Service(&env.services, "Terrain")

	run(
		&v,
		`
workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
workspace.CurrentCamera.CFrame = CFrame.new(0, 5, 0)
local forest = Instance.new("ScatterModel")
forest.Name = "Forest"
assert(forest:IsA("Model") and forest.InstanceCount == 0 and forest.PlacementData == "")
local tree = Instance.new("Model")
tree.Name = "Tree"
local trunk = Instance.new("Part")
trunk.Name = "Trunk"
trunk.Anchored = true
trunk.Size = Vector3.new(2, 10, 2)
trunk.CFrame = CFrame.new(500, 105, 500)
trunk.Material = Enum.Material.Wood
trunk.Parent = tree
tree.Parent = forest
forest.Parent = workspace

local a = forest:AddInstance(CFrame.new(20, 0, 0))
local b = forest:AddInstance(Vector3.new(40, 0, 0), 2)
assert(a ~= b and forest.InstanceCount == 2)
local many = {}
for i = 1, 200 do many[i] = CFrame.new(1000 + i * 10, 0, 300) end
local ids = forest:AddInstances(many)
assert(#ids == 200 and forest.InstanceCount == 202)

local function cast(x, y, z)
	return workspace:Raycast(Vector3.new(x, y, z or -20), Vector3.new(0, 0, 40))
end
local hit = cast(20, 9)
assert(hit and hit.Instance == trunk, "a copy must be solid and report its template part")
assert(math.abs(hit.Position.Z + 1) < 0.01, "the copy must stand on its placement")
assert(cast(20, 11) == nil, "the copy must keep its height")
assert(cast(40, 19) and math.abs(cast(40, 19).Position.Z + 2) < 0.01, "scale must apply to collision")
assert(cast(500, 105, 480) == nil, "the template itself must not collide")
assert(cast(1010, 5, 280) == nil, "distant copies must not have collision")

local near = forest:FindInstances(Vector3.new(21, 0, 0), 5)
assert(#near == 1 and near[1] == a)
assert(#forest:FindInstances(Vector3.new(20, 9, 1.5), 2) == 1, "a hit on the trunk must find its copy")
local frame, scale, variant = forest:GetInstance(b)
assert(frame.X == 40 and scale == 2 and variant == 1)
assert(forest:SetInstance(b, CFrame.new(30, 0, 0)))
assert(cast(40, 5) == nil and cast(30, 19), "a moved copy must move its collision")
assert(select(2, forest:GetInstance(b)) == 2, "moving must keep scale")
assert(forest:RemoveInstance(a) and not forest:RemoveInstance(a) and cast(20, 5) == nil)

forest.CollisionDistance = 0
assert(cast(30, 5) == nil)
forest.CollisionDistance = 96
trunk.CanCollide = false
assert(cast(30, 5) == nil, "template collision settings must apply")
trunk.CanCollide = true
assert(cast(30, 5))
trunk.Size = Vector3.new(4, 10, 4)
assert(math.abs(cast(30, 5).Position.Z + 4) < 0.01, "a template edit must update every copy")
trunk.Size = Vector3.new(2, 10, 2)

for _, bad in {
	function() forest:AddInstance(CFrame.new(0/0, 0, 0)) end,
	function() forest:AddInstance(CFrame.new(), 0) end,
	function() forest:AddInstance(CFrame.new(), 1, 300) end,
	function() forest:FindInstances(Vector3.zero, -1) end,
	function() forest:AddInstances(5) end,
	function() forest.Density = 0/0 end,
	function() forest.PlacementData = "AAAA" end,
	function() forest.PlacementData = "not base64!" end,
} do assert(not pcall(bad)) end
assert(forest.InstanceCount == 201, "a rejected call must not change placements")
assert(not forest:RemoveInstance(-5) and not forest:RemoveInstance(1e300))

local copy = forest:Clone()
assert(copy.InstanceCount == 201 and copy.PlacementData == forest.PlacementData)
copy:ClearInstances()
assert(copy.InstanceCount == 0 and forest.InstanceCount == 201)
copy.PlacementData = forest.PlacementData
assert(copy:GetInstance(b).X == 30 and copy:AddInstance(CFrame.new()) > ids[200])
copy:Destroy()

assert(forest:RemoveInstances(Vector3.new(1050, 0, 300), 21) == 5)
_G.data = forest.PlacementData
`,
	)
	assert(len(physics.scatter.parts) == 1, "only the nearby copy may own a body")
	fmt.println("PASS placements and collision")

	saved := find(&env, "Forest")
	data, err := serializer.Serialize(&env.classes, v.L, &saved.object)
	assert(serializer.Error_Is_None(err))
	loaded, load_err := serializer.Deserialize_From_Data(&env.classes, v.L, nil, data)
	assert(serializer.Error_Is_None(load_err))
	restored := cast(^classes.ScatterModel)loaded
	assert(restored.class == &classes.ScatterModel_Class && len(restored.children) == 1)
	assert(classes.ScatterModel_Encode(restored) == classes.ScatterModel_Encode(saved))
	assert(len(restored.manual_cells) == 196)
	delete(data)
	fmt.println("PASS save and load")

	camera := cast(^classes.Camera)workspace.current_camera
	assert(camera != nil)
	view := classes.Renderer_Object {
		ActiveCamera = camera,
	}
	env.classes.renderer = &view

	run(
		&v,
		`
local terrain = game:GetService("Terrain")
terrain:StartStreaming({seed = 77, radius = 128, viewDistance = 3000, caves = false, overhangs = false})
workspace.Forest.Name = "Old"
workspace.Old:ClearInstances()
local wild = workspace.Old:Clone()
wild.Name = "Wild"
wild.OnTerrain = true
wild.Density = 30
wild.Clumping = 0
wild.Surfaces = ""
wild.MaxSlope = 60
wild.CollisionDistance = 64
wild.Parent = workspace
local best, bx, by, bz = math.huge, 0, 0, 0
for x = -4000, 4000, 250 do for z = -4000, 4000, 250 do
	local h = terrain:GetStreamHeight(x, z)
	local rough, low = 0, h
	for _, d in {{120, 0}, {-120, 0}, {0, 120}, {0, -120}, {60, 60}, {-60, -60}} do
		local other = terrain:GetStreamHeight(x + d[1], z + d[2])
		rough += math.abs(other - h)
		low = math.min(low, other)
	end
	if low > 55 and rough < best then best, bx, by, bz = rough, x, h, z end
end end
_G.center = Vector3.new(bx, by, bz)
workspace.CurrentCamera.CFrame = CFrame.new(_G.center)
local found = wild:FindInstances(_G.center, 120)
assert(#found > 90 and #found < 180, "expected about 135 copies, found " .. #found .. " roughness " .. best)
for _, id in found do
	local frame, scale = wild:GetInstance(id)
	local ground = terrain:GetStreamHeight(frame.X, frame.Z)
	assert(math.abs(ground - wild.Sink * scale - frame.Y) < 0.01, "copies must stand on the ground")
	assert(scale >= 0.79 and scale <= 1.3125)
end
assert(wild.InstanceCount == 0 and wild.PlacementData == "", "terrain copies must not be saved")
_G.chopped = found[1]
local frame = wild:GetInstance(found[1])
local y = frame.Y + 5
local function solid()
	return workspace:Raycast(Vector3.new(frame.X, y, frame.Z) - Vector3.new(0, 0, 3), Vector3.new(0, 0, 4))
end
local hit = solid()
assert(hit and hit.Instance == wild.Tree.Trunk, "terrain copies near the camera must be solid")
assert(wild:RemoveInstance(found[1]) and wild:GetInstance(found[1]) == nil)
assert(not solid(), "a removed terrain copy must lose its collision")
assert(#wild.PlacementData > 0)
assert(not table.find(wild:FindInstances(_G.center, 120), found[1]))

local twin = wild:Clone()
twin.Name = "Twin"
twin.Parent = workspace
local same = twin:FindInstances(_G.center, 120)
assert(#same == #found - 1 and same[1] == found[2], "the same settings must give the same copies")
twin.Seed = 9
assert(twin:FindInstances(_G.center, 120)[1] ~= nil)
twin:Destroy()

local dug = wild:GetInstance(found[2])
terrain:FillBall(dug.Position, 12, Enum.Material.Air)
assert(wild:GetInstance(found[2]) and not table.find(wild:FindInstances(_G.center, 120), found[2]) , "digging out the ground must remove the copy")
`,
	)
	fmt.println("PASS terrain filling")

	assert(terrain.stream != nil)
	wild := find(&env, "Wild")
	settle :: proc(workspace: ^services.Workspace, view: ^classes.Renderer_Object, wild: ^classes.ScatterModel) -> f64 {
		started := time.tick_now()
		worst := f64(0)
		quiet := 0
		for quiet < 25 {
			step := time.tick_now()
			services.Scatter_Step(workspace, view)
			worst = max(worst, f64(time.tick_since(step)) / f64(time.Millisecond))
			quiet = len(services.scatter_runtime(wild).jobs) == 0 ? quiet + 1 : 0
			assert(time.tick_since(started) < 30 * time.Second, "filling did not settle")
			time.sleep(time.Millisecond)
		}
		return worst
	}
	first := settle(workspace, &view, wild)
	cells := len(wild.cells)
	assert(cells > 150, fmt.tprintf("only %d cells", cells))
	total := 0
	for _, cell in wild.cells {
		assert(cell.terrain_ready && !cell.queued)
		total += len(cell.terrain)
	}
	worst := first
	for trip in 1 ..= 3 {
		camera.CFrame.x += 3000
		worst = max(worst, settle(workspace, &view, wild))
		assert(len(wild.cells) < cells * 3 / 2, "cells must be released behind the camera")
	}
	fmt.printfln("PASS streaming cells=%d copies=%d worst step=%.2fms", cells, total, worst)

	run(
		&v,
		`
workspace.Wild:Destroy()
workspace.Old:Destroy()
workspace:Raycast(Vector3.zero, Vector3.new(0, 1, 0))
`,
	)
	assert(len(physics.scatter.parts) == 0 && len(physics.scatter.entries) == 0)
	env.classes.renderer = nil
	fmt.println("SCATTER_MODEL_SMOKE_PASSED")
}
