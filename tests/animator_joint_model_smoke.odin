package main

import classes "../src/engine/classes"
import platform "../src/engine/platform"
import packages "../src/engine/packages"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:strconv"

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
		classes.Update_GUI_Layout(&env.classes, 1400, 900)
	}
}

point :: proc(source: string) -> (x, y: f32) {
	run("point", strings.concatenate({"local p = ", source, " _G.point = p.X .. ' ' .. p.Y"}))
	vm.GetGlobal(v.L, "_G")
	_ = vm.GetField(v.L, -1, "point")
	text, _ := vm.ToString(v.L, -1)
	parts := strings.split(text, " ")
	x, _ = strconv.parse_f32(parts[0])
	y, _ = strconv.parse_f32(parts[1])
	vm.Pop(v.L, 2)
	return
}

move :: proc(source: string) {
	x, y := point(source)
	e: platform.Event
	e.type = .MOUSE_MOTION
	e.motion.x, e.motion.y = x, y
	engine_runtime.Environment_SetEvent(&env, &v, e)
	frame(1)
}

press :: proc(source: string, down: bool) {
	move(source)
	x, y := point(source)
	e: platform.Event
	e.type = down ? .MOUSE_BUTTON_DOWN : .MOUSE_BUTTON_UP
	e.button.button = platform.BUTTON_LEFT
	e.button.clicks = 1
	e.button.x, e.button.y = x, y
	engine_runtime.Environment_SetEvent(&env, &v, e)
	frame(2)
}

click :: proc(source: string) {
	press(source, true)
	press(source, false)
}

main :: proc() {
	platform.UI_Safe_Right, platform.UI_Safe_Bottom = -1400, -900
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
		"easing",
		`
assert(Animator.SetPose("LeftUpperArm", 0, CFrame.new()))
assert(Animator.SetEasing("Cubic", "In"))
Animator.SetFrame(15)
near(upper.CFrame.RightVector, CFrame.Angles(0, 0, math.rad(-90 / 8)).RightVector, "eased preview")
assert(Animator.SetEasing("Constant"))
Animator.SetFrame(29)
near(upper.Position, Vector3.new(-2.5, 10.5, 0), "held preview")
assert(Animator.SetEasing("Linear"))
step = Animator.AddMarker(12, "Step", "left")
assert(step and math.abs(step.Parent.Time - 12 / 30) < 0.0001 and step.Name == "Step" and step.Value == "left")
Animator.SetFrame(0)
panel = nil
for _, gui in UI.widgetOverlay():GetChildren() do
	if gui:FindFirstChild("JointBar", true) then panel = gui end
end
assert(panel, "no animator window")
function middle(gui) return gui.AbsolutePosition + gui.AbsoluteSize / 2 end
function find(root, text)
	for _, gui in root:GetDescendants() do
		if (gui:IsA("TextButton") or gui:IsA("TextLabel")) and gui.Text == text and gui.AbsoluteSize.X > 0 then
			return gui
		end
	end
	error("no " .. text)
end
function flag() return panel:FindFirstChild("Markers", true):FindFirstChild("Marker") end
assert(Animator.SelectBone("LeftLowerArm"))
`,
	)
	frame()
	click(`middle(find(panel:FindFirstChild("JointBar", true), "LeftUpperArm"))`)
	frame(40)
	run("menu", `
assert(UI.shared().activeDropdown, "the Attached to menu didn't open")`)
	click(`middle(find(UI.shared().activeDropdown.menu, "Torso"))`)
	frame(40)
	run(
		"attach",
		`
assert(motor(lower).Part0 == body, "the forearm hangs from " .. tostring(motor(lower).Part0))
assert(Animator.GetSelectedBone() == "LeftLowerArm", "the menu click went through to " .. tostring(Animator.GetSelectedBone()))
near(upper.Position, Vector3.new(-2.5, 10.5, 0), "the menu click moved the playhead")
UI.history.undo()
assert(motor(lower).Part0 == upper, "undo kept the forearm on the torso")
`,
	)
	frame()
	press(`flag().AbsolutePosition + Vector2.new(4, 8)`, true)
	run("marker selected", `assert(panel:FindFirstChild("MarkerBar", true).Visible, "the marker has no fields")`)
	move(`flag().AbsolutePosition + Vector2.new(60, 8)`)
	run("drop", `dropped = UserInputService or game:GetService("UserInputService"):GetMouseLocation()`)
	press(`dropped`, false)
	run(
		"marker moved",
		`
assert(step.Parent.Time > 13 / 30, "dragging the marker didn't move it: " .. step.Parent.Time)
UI.history.undo()
assert(Animator.SelectBone("LeftUpperArm"))
assert(not panel:FindFirstChild("MarkerBar", true).Visible)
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
	frame(40)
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
