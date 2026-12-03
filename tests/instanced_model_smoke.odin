package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	source := `
local physics = game:GetService("Physics")
local group = Instance.new("InstancedModel", workspace)
assert(group:IsA("Model") and group:IsA("InstancedModel"))
assert(group.PhysicsEnabled == false, "InstancedModel should be render-only by default")

local optimizedPart = Instance.new("Part", group)
optimizedPart.Anchored = true
optimizedPart.Size = vector.create(4, 4, 4)

local ordinaryPart = Instance.new("Part", workspace)
ordinaryPart.Anchored = true
ordinaryPart.Position = vector.create(20, 0, 0)
ordinaryPart.Size = vector.create(4, 4, 4)

local function raycastAt(x)
	return workspace:Raycast(vector.create(x, 0, -10), vector.create(0, 0, 20))
end

assert(raycastAt(0) == nil, "render-only InstancedModel parts must not enter physics queries")
assert(raycastAt(20).Instance == ordinaryPart, "ordinary Workspace parts must remain queryable")
assert(physics.BodyCount == 1, "render-only children should not allocate Jolt bodies")

group.PhysicsEnabled = true
assert(group.PhysicsEnabled == true)
assert(raycastAt(0).Instance == optimizedPart, "PhysicsEnabled should restore part collision/query behavior")
assert(physics.BodyCount == 2, "enabling physics should create the missing body")

group.PhysicsEnabled = false
assert(raycastAt(0) == nil, "disabling physics should remove the child body")
assert(physics.BodyCount == 1, "disabling physics should release the Jolt body")

local clone = group:Clone()
assert(clone:IsA("InstancedModel") and clone:IsA("Model"))
assert(clone.PhysicsEnabled == false, "Clone must preserve InstancedModel settings")

group.PhysicsEnabled = true
local enabledClone = group:Clone()
assert(enabledClone.PhysicsEnabled == true, "Clone must preserve enabled physics")
`

	ok, err := vm.Run(&script_vm, source, "instanced_model_smoke")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("instanced model smoke failed")
	}
	fmt.println("INSTANCED_MODEL_SMOKE_PASSED")
}
