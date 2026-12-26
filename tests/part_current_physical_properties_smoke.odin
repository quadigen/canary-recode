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
	ok, err := vm.Run(
		&script_vm,
		`
local function close(a, b) return math.abs(a - b) < 0.0001 end
for _, class in ipairs({ "Part", "MeshPart" }) do
	local part = Instance.new(class)
	part.Material = Enum.Material.Wood
	local wood = part.CurrentPhysicalProperties
	assert(typeof(wood) == "PhysicalProperties")
	assert(close(wood.Density, 0.35) and close(wood.Friction, 0.48) and close(wood.Elasticity, 0.2))
	assert(part.CustomPhysicalProperties == nil)
	part.Material = Enum.Material.Brick
	assert(close(part.CurrentPhysicalProperties.Density, 1.922))
	assert(close(part.CurrentPhysicalProperties.FrictionWeight, 0.3))
	local custom = PhysicalProperties.new(2, 0.9, 0.8, 3, 4)
	part.CustomPhysicalProperties = custom
	assert(part.CurrentPhysicalProperties == custom)
	part.CustomPhysicalProperties = nil
	assert(close(part.CurrentPhysicalProperties.Density, 1.922))
	local wrote, message = pcall(function() part.CurrentPhysicalProperties = custom end)
	assert(not wrote and string.find(message, "read%-only"), tostring(message))
	assert(table.find(part:GetProperties(), "CurrentPhysicalProperties"))
	local copy = part:Clone()
	assert(close(copy.CurrentPhysicalProperties.Density, 1.922))
end
`,
		"part_current_physical_properties",
	)
	assert(ok, err)
	fmt.println("part_current_physical_properties_smoke passed")
}
