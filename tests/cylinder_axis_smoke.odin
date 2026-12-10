package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm)
	defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&env)}
	ok, err := vm.Run(
		&script_vm,
		`
local cyl = Instance.new("Part")
cyl.Shape = Enum.PartType.Cylinder
cyl.Anchored = true
cyl.Size = Vector3.new(10, 2, 2)
cyl.Position = Vector3.new(0, 0, 0)
cyl.Parent = workspace
local function down(x, z)
	return workspace:Raycast(Vector3.new(x, 5, z), Vector3.new(0, -10, 0))
end
local hit = down(4.5, 0)
assert(hit and hit.Instance == cyl and math.abs(hit.Position.Y - 1) < 0.05, "cylinder should reach x=4.5 along its X axis")
assert(down(0, 1.5) == nil, "cylinder radius in Z should be 1")
assert(down(5.5, 0) == nil, "cylinder ends at x=5")
local side = workspace:Raycast(Vector3.new(0, 0.9, -5), Vector3.new(0, 0, 10))
assert(side and side.Instance == cyl, "circular cross-section in YZ")
local corner = workspace:Raycast(Vector3.new(0, 0.95, -5), Vector3.new(0, 0, 10))
assert(corner and math.abs(corner.Position.Z) < 0.4, "round, not square, near the top")
cyl:Destroy()

local slab = Instance.new("Part")
slab.Anchored = true
slab.Size = Vector3.new(8, 4, 8)
slab.Position = Vector3.new(30, 0, 0)
local cutter = Instance.new("Part")
cutter.Shape = Enum.PartType.Cylinder
cutter.Size = Vector3.new(10, 2, 2)
cutter.Position = slab.Position
local tunnel = slab:SubtractAsync({cutter})
assert(tunnel.Size == Vector3.new(8, 4, 8))
tunnel.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
tunnel.Parent = workspace
local through = workspace:Raycast(Vector3.new(20, 0, 0), Vector3.new(20, 0, 0))
assert(through == nil, "a ray along X should pass through the tunnel")
local blocked = workspace:Raycast(Vector3.new(30, 0, -10), Vector3.new(0, 0, 20))
assert(blocked and blocked.Instance == tunnel and math.abs(blocked.Position.Z + 4) < 0.05, "the tunnel should not cut along Z")

`,
		"cylinder_axis",
	)
	assert(ok, err)
	fmt.println("CYLINDER_AXIS_SMOKE_PASSED")
}
