package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(name)
		fmt.eprintln(err)
		delete(err)
		panic("linear velocity warp smoke test failed")
	}
}

step :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM, count := 1) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(environment, script_vm, 1.0 / 60.0)
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	run_script(
		&script_vm,
		`
finite = function(v)
	return v == v and math.abs(v) < 100000000
end

wall = Instance.new("Part", workspace)
wall.Name = "Wall"
wall.Anchored = true
wall.Size = Vector3.new(2, 40, 40)
wall.Position = Vector3.new(200, 100, -100)

fast = Instance.new("Part", workspace)
fast.Name = "Fast"
fast.Anchored = false
fast.Gravity = Vector3.zero
fast.Size = Vector3.new(4, 4, 4)
fast.Position = Vector3.new(0, 100, -100)
fastAtt = Instance.new("Attachment", fast)
fastLv = Instance.new("LinearVelocity", fast)
fastLv.Attachment0 = fastAtt
fastLv.RelativeTo = Enum.ActuatorRelativeTo.World
fastLv.VectorVelocity = Vector3.new(7200, 0, 0)
fastLv.MaxForce = 1000000000

local function makeShip(name, pos)
	local root = Instance.new("Part")
	root.Name = name .. "Root"
	root.Anchored = false
	root.Gravity = Vector3.zero
	root.Size = Vector3.new(3, 2, 8)
	root.CFrame = CFrame.new(pos)
	root.Parent = workspace
	local child = Instance.new("Part")
	child.Name = name .. "Child"
	child.Anchored = false
	child.Gravity = Vector3.zero
	child.Size = Vector3.new(2, 2, 2)
	child.CFrame = CFrame.new(pos + Vector3.new(0, 3, 6))
	child.Parent = root
	local weld = Instance.new("WeldConstraint", root)
	weld.Part0 = root
	weld.Part1 = child
	local att = Instance.new("Attachment", root)
	return root, child, att
end

shipRoot, shipChild, shipAtt = makeShip("Ship", Vector3.new(0, 100, -300))
shipLv = Instance.new("LinearVelocity", shipRoot)
shipLv.Attachment0 = shipAtt
shipLv.RelativeTo = Enum.ActuatorRelativeTo.World
shipLv.VectorVelocity = Vector3.new(7200, 0, 0)
shipLv.MaxForce = 25000

directRoot, directChild, directAtt = makeShip("Direct", Vector3.new(0, 100, -500))
`,
		"lv_warp_setup",
	)
	step(&environment, &script_vm)

	run_script(
		&script_vm,
		`
local speed = fast.AssemblyLinearVelocity.Magnitude
assert(speed > 1000, "linear velocity target 7200 must not be capped at 500, speed=" .. speed)
`,
		"lv_fast_above_cap",
	)

	step(&environment, &script_vm, 60)
	run_script(
		&script_vm,
		`
assert(finite(fast.Position.X), "fast part x not finite: " .. tostring(fast.Position.X))
assert(fast.Position.X < 210, "fast part tunneled through the wall, x=" .. fast.Position.X)
`,
		"lv_fast_no_tunnel",
	)

	step(&environment, &script_vm, 60)
	run_script(
		&script_vm,
		`
local shipSpeed = shipRoot.AssemblyLinearVelocity.Magnitude
assert(shipSpeed > 800, "ship linear velocity must exceed the old 500 cap, speed=" .. shipSpeed)
assert(finite(shipRoot.Position.X) and finite(shipChild.Position.X), "ship positions must stay finite")
local offset = (shipChild.Position - shipRoot.Position).Magnitude
assert(offset > 5 and offset < 8.5, "welded child must stay attached, offset=" .. offset)
assert(finite(offset), "weld offset must stay finite")
`,
		"lv_ship_above_cap",
	)

	for _ in 1 ..= 3 {
		run_script(
			&script_vm,
			`directRoot.AssemblyLinearVelocity = Vector3.new(7200, 0, 0)`,
			"lv_direct_set",
		)
		step(&environment, &script_vm, 20)
	}
	run_script(
		&script_vm,
		`
local directSpeed = directRoot.AssemblyLinearVelocity.Magnitude
assert(directSpeed > 500, "direct velocity set must exceed the old 500 cap, speed=" .. directSpeed)
assert(finite(directRoot.Position.X) and finite(directChild.Position.X), "direct positions must stay finite")
local directOffset = (directChild.Position - directRoot.Position).Magnitude
assert(directOffset > 5 and directOffset < 8.5, "direct welded child must stay attached, offset=" .. directOffset)
`,
		"lv_direct_above_cap",
	)

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("LINEAR_VELOCITY_WARP_SMOKE_PASSED")
}
