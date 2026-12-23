package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

World :: struct {
	env:   engine_runtime.Environment,
	state: vm.VM,
}

run :: proc(w: ^World, source: string) {
	ok, err := vm.RunInternal(&w.state, source, "motor6d_smoke")
	assert(ok, err)
}

step :: proc(w: ^World, frames: int) {
	for _ in 0 ..< frames {
		engine_runtime.Environment_Update_Step(&w.env, &w.state, 1.0 / 60.0)
	}
}

open :: proc(source: string) -> ^World {
	w := new(World)
	w.state = vm.New()
	engine_runtime.Environment_Init(&w.env, &w.state, nil, .Singleplayer)
	engine_runtime.Environment_Set_Mode(&w.env, .Singleplayer)
	_ = services.Ensure_Service(&w.env.services, "Physics")
	run(
		w,
		`
workspace.FallHeightEnabled = false
function part(name, size, position, anchored, parent)
    local p = Instance.new("Part")
    p.Name = name; p.Size = size; p.CFrame = CFrame.new(position); p.Anchored = anchored
    p.Parent = parent or workspace
    return p
end
function motor(a, b, c0, c1)
    local m = Instance.new("Motor6D")
    m.Part0 = a; m.Part1 = b; m.C0 = c0 or CFrame.new(); m.C1 = c1 or CFrame.new(); m.Parent = a
    return m
end
function near(a, b, message)
    local gap = (a.Position - b.Position).Magnitude + (a.LookVector - b.LookVector).Magnitude + (a.UpVector - b.UpVector).Magnitude
    assert(gap < 0.01, message .. ": " .. tostring(a) .. " expected " .. tostring(b))
end
`,
	)
	run(w, source)
	return w
}

close :: proc(w: ^World) {
	vm.Close(&w.state)
	engine_runtime.Environment_Destroy(&w.env)
	free(w)
}

anchored_rig :: proc() {
	w := open(
		`base = part("Base", Vector3.new(2,2,2), Vector3.new(0,20,0), true)
arm = part("Arm", Vector3.new(1,4,1), Vector3.new(9,9,9), false)
hand = part("Hand", Vector3.new(1,1,1), Vector3.new(3,3,3), false)
shoulder = motor(base, arm, CFrame.new(0,1,0), CFrame.new(0,-2,0))
wrist = motor(arm, hand, CFrame.new(0,2.5,0))`,
	)
	defer close(w)
	step(w, 2)
	run(
		w,
		`near(arm.CFrame, CFrame.new(0,23,0), "C0 and C1 must place Part1")
near(hand.CFrame, CFrame.new(0,25.5,0), "a chain must follow")
assert(#arm:GetJoints() == 2 and #base:GetConnectedParts(true) == 2 and hand:IsGrounded(), "motors must count as joints")
shoulder.Transform = CFrame.Angles(0,0,math.pi/2)`,
	)
	step(w, 2)
	run(
		w,
		`local turned = base.CFrame * shoulder.C0 * CFrame.Angles(0,0,math.pi/2) * shoulder.C1:Inverse()
near(arm.CFrame, turned, "Transform must turn Part1")
near(hand.CFrame, turned * wrist.C0, "the hand must follow the arm")
shoulder.Transform = CFrame.new()
shoulder.MaxVelocity = 0.05
shoulder:SetDesiredAngle(1)`,
	)
	step(w, 10)
	run(w, `assert(math.abs(shoulder.CurrentAngle - 0.5) < 0.001, shoulder.CurrentAngle)`)
	step(w, 20)
	run(
		w,
		`assert(shoulder.CurrentAngle == 1, shoulder.CurrentAngle)
near(arm.CFrame, base.CFrame * shoulder.C0 * CFrame.Angles(0,0,1) * shoulder.C1:Inverse(), "DesiredAngle must turn Part1")
assert(not pcall(function() shoulder.MaxVelocity = -1 end) and not pcall(function() shoulder.DesiredAngle = 0/0 end))
copy = shoulder:Clone()
assert(copy.ClassName == "Motor6D" and copy:IsA("JointInstance") and copy.DesiredAngle == 1 and copy.C0 == shoulder.C0)
wrist:Destroy()`,
	)
	step(w, 60)
	run(w, `assert(hand.Position.Y < 20, "a part must fall once its motor is gone")`)
}

free_rig :: proc() {
	w := open(
		`body = part("Body", Vector3.new(4,1,4), Vector3.new(0,50,0), false)
fin = part("Fin", Vector3.new(1,2,1), Vector3.new(0,51.5,0), false)
body.Gravity = Vector3.new(0,0,0); fin.Gravity = Vector3.new(0,0,0)
joint = motor(body, fin, CFrame.new(0,0.5,0), CFrame.new(0,-1,0))`,
	)
	defer close(w)
	step(w, 2)
	run(w, `body.AssemblyLinearVelocity = Vector3.new(0,0,10)`)
	for _ in 0 ..< 60 {
		run(w, `joint.Transform *= CFrame.Angles(0,0,0.02)`)
		step(w, 1)
	}
	run(
		w,
		`near(fin.CFrame, body.CFrame * joint.C0 * joint.Transform * joint.C1:Inverse(), "a moving rig must keep its pose")
assert(body.Position.Z > 9 and body.Position.Z < 10.2 and math.abs(body.Position.Y - 50) < 0.3, "animating must not disturb the motion: " .. tostring(body.Position))`,
	)
}

character_rig :: proc() {
	w := open(
		`part("Spawn", Vector3.new(100,2,100), Vector3.new(0,-1,0), true)
local rig = Instance.new("Model"); rig.Name = "StarterCharacter"
local root = part("HumanoidRootPart", Vector3.new(2,2,1), Vector3.new(0,3,0), true, rig)
local arm = part("Arm", Vector3.new(1,2,1), Vector3.new(1.5,3,0), true, rig)
local sword = part("Sword", Vector3.new(1,1,4), Vector3.new(1.5,2,-2), true, rig)
local m = motor(root, arm, CFrame.new(1.5,0.5,0), CFrame.new(0,0.5,0)); m.Name = "Shoulder"
local w = Instance.new("WeldConstraint"); w.Name = "Grip"; w.Part0 = arm; w.Part1 = sword; w.Parent = arm
rig.Parent = game:GetService("StarterPlayer")`,
	)
	defer close(w)
	players := cast(^services.Players)services.Ensure_Service(&w.env.services, "Players")
	players.local_player = services.Players_Add(players, w.state.L, 1, "Local")
	run(
		w,
		`player = game:GetService("Players").LocalPlayer
character = player:LoadCharacter() or error("no character")`,
	)
	step(w, 5)
	run(
		w,
		`root, shoulder = character.HumanoidRootPart, character.HumanoidRootPart.Shoulder
grip = character.Arm.CFrame:ToObjectSpace(character.Sword.CFrame)
near(grip, CFrame.new(0,-1,-2), "the welded sword must keep its offset")
shoulder.Transform = CFrame.Angles(math.pi/2,0,0)
player.Character:PivotTo(CFrame.new(5,3,5) * CFrame.Angles(0,1,0))`,
	)
	step(w, 5)
	run(
		w,
		`local expected = root.CFrame * shoulder.C0 * shoulder.Transform * shoulder.C1:Inverse()
near(character.Arm.CFrame, expected, "a character limb must follow its motor")
near(character.Sword.CFrame, expected * grip, "a weld on a limb must follow it")`,
	)
}

main :: proc() {
	anchored_rig()
	free_rig()
	character_rig()
	fmt.println("MOTOR6D_SMOKE_PASSED")
}
