package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("joints and body movers smoke failed")
	}
}

step :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM, frames: int) {
	for _ in 0 ..< frames {
		engine_runtime.Environment_Update_Step(environment, script_vm, 1.0 / 60.0)
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	defer engine_runtime.Environment_Destroy(&environment)
	defer vm.Close(&script_vm)

	run(
		&script_vm,
		`
workspace.FallHeightEnabled = false
function part(x, y, z, anchored)
	local result = Instance.new("Part", workspace)
	result.Size = Vector3.new(2, 2, 2)
	result.CFrame = CFrame.new(x, y, z)
	result.Anchored = anchored
	result.CanCollide = false
	return result
end
function near(a, b, tolerance, message)
	assert((a - b).Magnitude < tolerance, message .. ": " .. tostring(a) .. ", expected " .. tostring(b))
end

-- Weld: Part1 sits at Part0 * C0 * C1:Inverse().
weldBase = part(0, 50, 0, true)
welded = part(9, 9, 9, false)
weld = Instance.new("Weld", weldBase)
assert(weld:IsA("JointInstance") and weld.Enabled and not weld.Active)
weld.C0, weld.C1 = CFrame.new(3, 0, 0), CFrame.new(0, 1, 0)
weld.Part0, weld.Part1 = weldBase, welded
assert(not pcall(function() weld.Part1 = workspace end), "Part1 only takes parts")
assert(not pcall(function() weld.Active = true end), "Active is read-only")
local copy = weld:Clone()
assert(copy.Part0 == weldBase and copy.Part1 == welded and copy.C0 == weld.C0 and not copy.Active)
copy:Destroy()

-- RigidConstraint: the two attachments stay together.
rigidBase = part(20, 50, 0, true)
rigidPart = part(23, 50, 0, false)
local a, b = Instance.new("Attachment", rigidBase), Instance.new("Attachment", rigidPart)
a.Position, b.Position = Vector3.new(1.5, 0, 0), Vector3.new(-1.5, 0, 0)
rigid = Instance.new("RigidConstraint", rigidBase)
rigid.Attachment0, rigid.Attachment1 = a, b
assert(not pcall(function() rigid.Attachment1 = rigidPart end), "Attachment1 only takes attachments")

-- BodyPosition: one strong enough to lift its part, one that is not.
-- Its spring sags under gravity, so the target check runs without it.
lifted = part(40, 50, 0, false)
lifted.Gravity = Vector3.zero
mover = Instance.new("BodyPosition", lifted)
assert(mover:IsA("BodyMover") and mover.MaxForce == Vector3.new(4000, 4000, 4000))
mover.MaxForce = Vector3.new(1e6, 1e6, 1e6)
mover.Position = Vector3.new(44, 56, -3)
reached = 0
mover.ReachedTarget:Connect(function() reached += 1 end)
heavy = part(60, 50, 0, false)
weakMover = Instance.new("BodyPosition", heavy)
weakMover.Position = Vector3.new(60, 60, 0)
weakMover.MaxForce = Vector3.new(0, 0.01, 0)

-- BodyGyro: turns to its CFrame, but only around axes that MaxTorque allows.
turned = part(80, 50, 0, false)
turned.Gravity = Vector3.zero
gyro = Instance.new("BodyGyro", turned)
assert(gyro.MaxTorque.Y == 0, "BodyGyro leaves yaw alone by default")
gyro.CFrame = CFrame.Angles(math.rad(40), 0, 0)
yawOnly = part(100, 50, 0, false)
yawOnly.Gravity = Vector3.zero
local yawGyro = gyro:Clone()
assert(yawGyro.CFrame == gyro.CFrame and yawGyro.P == gyro.P and yawGyro.D == gyro.D)
yawGyro.CFrame = CFrame.Angles(0, math.rad(60), 0)
yawGyro.Parent = yawOnly
`,
		"setup",
	)

	step(&environment, &script_vm, 180)
	run(
		&script_vm,
		`
assert(weld.Active)
near(welded.Position, Vector3.new(3, 49, 0), 0.05, "the weld must place and hold Part1")
assert(rigid.Active)
near(rigidPart.Position, Vector3.new(23, 50, 0), 0.05, "the rigid constraint must hold its part")
near(lifted.Position, Vector3.new(44, 56, -3), 0.2, "BodyPosition must reach its target")
assert(reached == 1, "ReachedTarget must fire once, fired " .. reached)
assert(heavy.Position.Y < 40, "MaxForce must limit BodyPosition")
near(turned.CFrame.LookVector, gyro.CFrame.LookVector, 0.05, "BodyGyro must turn its part")
near(yawOnly.CFrame.LookVector, Vector3.new(0, 0, -1), 0.01, "BodyGyro must not turn without torque")
weld.Enabled = false
rigid.Enabled = false
mover:Destroy()
lifted.Gravity = Vector3.new(0, -50, 0)
`,
		"joints hold and movers reach their targets",
	)

	step(&environment, &script_vm, 60)
	run(
		&script_vm,
		`
assert(not weld.Active and not rigid.Active)
assert(welded.Position.Y < 45, "a disabled weld must let go")
assert(rigidPart.Position.Y < 45, "a disabled rigid constraint must let go")
assert(lifted.Position.Y < 52, "a destroyed BodyPosition must stop pushing")
weld.Enabled = true
`,
		"disabled joints let go",
	)

	step(&environment, &script_vm, 30)
	run(
		&script_vm,
		`
assert(weld.Active)
near(welded.Position, Vector3.new(3, 49, 0), 0.05, "an enabled weld must take its part back")
welded:Destroy()
`,
		"enable the weld again",
	)

	step(&environment, &script_vm, 2)
	run(
		&script_vm,
		`assert(weld.Part1 == nil and not weld.Active, "a weld must drop a destroyed part")`,
		"destroy a welded part",
	)
	fmt.println("JOINTS_AND_BODY_MOVERS_SMOKE_PASSED")
}
