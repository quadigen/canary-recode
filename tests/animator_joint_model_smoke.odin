package main

import packages "../src/engine/packages"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

// The Animation Editor on a model made of separate parts, driven through its module.

env: engine_runtime.Environment
v: vm.VM

run :: proc(label, source: string) {
	ok, err := vm.RunInternal(&v, source, label)
	if !ok {fmt.eprintln(label, err); panic("animator joint model smoke failed")}
}

frame :: proc(count := 3) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&env, &v, 1.0 / 60.0)
	}
}

main :: proc() {
	v = vm.New()
	engine_runtime.Environment_Init(&env, &v, nil, .Editor)
	directory, directory_err := os.get_absolute_path(os.args[1], context.allocator)
	assert(directory_err == nil)
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, directory))

	run(
		"make",
		`
UI = require("@internal/editor_ui")
Rig = require("@internal/animator_rig")
Animator = require("@internal/animator")
Owner = require("@internal/keyboard_owner")
function near(a, b, what)
	assert((a - b).Magnitude < 0.02, what .. ": got " .. tostring(a) .. ", expected " .. tostring(b))
end
model = Instance.new("Model")
model.Name = "Robot"
local function part(name, position, size)
	local p = Instance.new("Part")
	p.Name, p.Size, p.Position, p.Anchored, p.Parent = name, size, position, true, model
	return p
end
body = part("Torso", Vector3.new(0, 10, 0), Vector3.new(4, 4, 2))
upper = part("LeftUpperArm", Vector3.new(-2.5, 10.5, 0), Vector3.new(1, 3, 1))
lower = part("LeftLowerArm", Vector3.new(-2.5, 7.5, 0), Vector3.new(1, 3, 1))
other = part("RightUpperArm", Vector3.new(2.5, 10.5, 0), Vector3.new(1, 3, 1))
head = part("Head", Vector3.new(0, 13, 0), Vector3.new(2, 2, 2))
extra = part("Head", Vector3.new(0, 14.5, 0), Vector3.new(1, 1, 1))
model.Parent = workspace

-- Joints: closest part first, pivots where the parts meet, limbs free to move.
count, undoJoints, redoJoints = Rig.addJoints(model)
assert(count == 5, "expected 5 joints, got " .. tostring(count))
function motor(p) return p:FindFirstChildOfClass("Motor6D") end
assert(motor(lower).Part0 == upper, "the forearm hangs from " .. tostring(motor(lower).Part0))
assert(motor(upper).Part0 == body and motor(other).Part0 == body and motor(head).Part0 == body)
assert(extra.Name == "Head2" and motor(extra).Part0 == head, "parts with one name got no names of their own")
assert(body.Anchored and not upper.Anchored and not head.Anchored)
near((body.CFrame * motor(upper).C0).Position, Vector3.new(-2.5, 11.5, 0), "shoulder")
near((upper.CFrame * motor(lower).C0).Position, Vector3.new(-2.5, 9, 0), "elbow")
near((body.CFrame * motor(head).C0).Position, Vector3.new(0, 12, 0), "neck")
undoJoints()
assert(motor(upper) == nil and upper.Anchored and extra.Name == "Head", "undo left joints behind")
redoJoints()
assert(motor(upper) and not upper.Anchored and extra.Name == "Head2")
`,
	)
	frame()
	run(
		"pose",
		`
assert(Animator.Open(model), "the animator refused a model of parts")
assert(Owner.holds("Animator"), "the open animator doesn't hold the keyboard, so the Explorer acts on its keys")
assert(Animator.SetPose("LeftUpperArm", 30, CFrame.Angles(0, 0, math.rad(-90))))
Animator.SetFrame(30)
-- The arm hung from its shoulder; now it points to the left, and the forearm came along.
near(upper.Position, Vector3.new(-3.5, 11.5, 0), "upper arm")
near(lower.Position, Vector3.new(-6.5, 11.5, 0), "forearm")
near(body.Position, Vector3.new(0, 10, 0), "body")
Animator.SetFrame(0)
`,
	)
	run(
		"save",
		`
assert(model:FindFirstChildOfClass("Animation") == nil)
assert(Animator.KeepDraft(), "the draft was not kept")
animation = model:FindFirstChildOfClass("Animation")
assert(animation and animation.Source and #animation.Source:GetKeyframes() > 0, "the draft was lost")
assert(not Animator.KeepDraft(), "a saved animation was saved twice")
Animator.SetFrame(30)
Animator.Disable()
`,
	)
	frame()
	run(
		"rest",
		`
near(upper.Position, Vector3.new(-2.5, 10.5, 0), "closing the animator left the arm posed")
near(lower.Position, Vector3.new(-2.5, 7.5, 0), "closing the animator left the forearm posed")
assert(not Owner.isHeld(), "the closed animator still holds the keyboard")
assert(Animator.Open(model, animation), "the saved animation doesn't open")
Animator.SetFrame(30)
near(upper.Position, Vector3.new(-3.5, 11.5, 0), "reopened pose")
upper:Destroy()
`,
	)
	frame()
	run(
		"limb",
		`
-- A limb was deleted while its model was open: the rest can still be animated.
assert(not Animator.SelectBone("LeftUpperArm"), "the deleted arm still has a joint")
assert(Animator.SelectBone("RightUpperArm"), "the other arm lost its joint")
assert(Animator.SetPose("RightUpperArm", 10, CFrame.Angles(0, 0, 1)))
model:Destroy()
`,
	)
	frame()
	run("gone", `assert(not Animator.SelectBone("RightUpperArm"), "the deleted model is still open")`)
	fmt.println("PASS animator_joint_model_smoke")
	os.exit(0)
}
