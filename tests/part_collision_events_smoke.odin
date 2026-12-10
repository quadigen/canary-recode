package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

run_collision :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("part collision events smoke failed")
	}
}

step_collision :: proc(env: ^engine_runtime.Environment, script_vm: ^vm.VM, frames: int) {
	for _ in 0 ..< frames {
		engine_runtime.Environment_Render_Step(env, script_vm, 1.0 / 60.0)
	}
}

main :: proc() {
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm)
	run_collision(
		&script_vm,
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39191))
local floor = Instance.new("Part", workspace)
floor.Name = "Floor"
floor.Size = vector.create(50, 1, 50)
floor.CFrame = CFrame.new(0, 4, 0)
floor.Anchored = true
floor.CustomPhysicalProperties = PhysicalProperties.new(1, 0.5, 0, 1, 100)

local ball = Instance.new("Part", workspace)
ball.Name = "Ball"
ball.Size = vector.create(2, 2, 2)
ball.CFrame = CFrame.new(0, 6, 0)
ball.Anchored = false
ball.CustomPhysicalProperties = PhysicalProperties.new(1, 0.5, 0, 1, 100)

local state = { began = 0, floorBegan = 0, ended = 0, touchEnded = 0, floorEnded = 0 }
_G.state = state
ball.CollisionBegan:Connect(function(other, contact)
    assert(other == floor, "ball collided with floor")
    state.began += 1
    state.contact = contact
end)
floor.CollisionBegan:Connect(function(other, contact)
    assert(other == ball, "floor collided with ball")
    state.floorBegan += 1
    state.floorContact = contact
end)
ball.CollisionEnded:Connect(function(other)
    assert(other == floor, "ball separated from floor")
    state.ended += 1
end)
ball.TouchEnded:Connect(function(other)
    assert(other == floor, "ball stopped touching floor")
    state.touchEnded += 1
end)
floor.CollisionEnded:Connect(function(other)
    state.floorEnded += 1
end)
`,
		"collision_setup",
	)
	step_collision(&env, &script_vm, 180)
	run_collision(
		&script_vm,
		`
local state = _G.state
assert(state.began >= 1, "ball CollisionBegan fired")
assert(state.began == state.ended + 1, "ball is touching the floor at rest, began " .. state.began .. " ended " .. state.ended)
assert(state.floorBegan == state.began, "floor saw the same collisions")
assert(state.touchEnded == state.ended, "TouchEnded matches CollisionEnded")
local contact = state.contact
assert(typeof(contact.Position) == "Vector3", "contact has Position")
assert(math.abs(contact.Position.Y - 4.5) < 0.5, "contact near floor top, got " .. contact.Position.Y)
assert(contact.Normal.Y < -0.9, "ball normal points toward floor, got " .. tostring(contact.Normal))
assert(state.floorContact.Normal.Y > 0.9, "floor normal points toward ball")
assert(contact.ImpactSpeed > 5, "ball hit the floor with speed, got " .. contact.ImpactSpeed)
assert(math.abs(contact.ImpactSpeed - state.floorContact.ImpactSpeed) < 1e-6, "impact speed is symmetric")
assert(#contact.Points >= 1, "contact has points")
assert(not pcall(function() contact.ImpactSpeed = 0 end), "contact table is read only")
state.restingBegan = state.began
state.restingEnded = state.ended
workspace:FindFirstChild("Ball").AssemblyLinearVelocity = vector.create(4, 0, 0)
`,
		"collision_resting",
	)
	step_collision(&env, &script_vm, 30)
	run_collision(
		&script_vm,
		`
local state = _G.state
assert(state.began == state.restingBegan, "waking a resting ball does not begin again")
assert(state.ended == state.restingEnded, "waking a resting ball does not end the contact")
local ball = workspace:FindFirstChild("Ball")
ball.Anchored = true
ball.CFrame = CFrame.new(0, 60, 0)
`,
		"collision_woken",
	)
	step_collision(&env, &script_vm, 30)
	run_collision(
		&script_vm,
		`
local state = _G.state
assert(state.ended == state.began, "ball CollisionEnded paired every began, began " .. state.began .. " ended " .. state.ended)
assert(state.touchEnded == state.ended, "ball TouchEnded fired with CollisionEnded")
assert(state.floorEnded == state.ended, "floor CollisionEnded fired")
`,
		"collision_separated",
	)
	fmt.println("PART_COLLISION_EVENTS_SMOKE_PASSED")
}
