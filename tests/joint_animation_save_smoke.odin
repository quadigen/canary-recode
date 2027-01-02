package main

import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

// A model of parts keeps its joints, its animation and its resting place when it is
// saved, also while the animation editor shows it in a pose.

run :: proc(state: ^vm.VM, source, label: string) {
	ok, err := vm.RunInternal(state, source, label)
	if !ok {
		fmt.eprintln(label, err)
		panic("script failed")
	}
}

main :: proc() {
	first_vm, second_vm := vm.New(), vm.New()
	first, second: engine_runtime.Environment
	engine_runtime.Environment_Init(&first, &first_vm, nil, .Editor)
	engine_runtime.Environment_Init(&second, &second_vm, nil, .Editor)

	run(
		&first_vm,
		`
model = Instance.new("Model")
model.Name = "Robot"
body, arm = Instance.new("Part"), Instance.new("MeshPart")
body.Name, body.Position, body.Parent = "Body", Vector3.new(0, 10, 0), model
arm.Name, arm.Position, arm.Anchored, arm.Parent = "Arm", Vector3.new(2, 10, 0), false, model
motor = Instance.new("Motor6D")
motor.Part0, motor.Part1, motor.Name = body, arm, "Arm"
motor.C0, motor.C1 = CFrame.new(1, 1, 0), CFrame.new(-1, 1, 0)
motor.Parent = arm
animation, sequence = Instance.new("Animation"), Instance.new("KeyframeSequence")
animation.Name, sequence.Name = "Wave", "Wave"
for time, frame in { [0] = CFrame.new(), [1] = CFrame.Angles(0, 0, 1) } do
	local key, pose = Instance.new("Keyframe"), Instance.new("Pose")
	key.Time, pose.Name, pose.CFrame = time, "Arm", frame
	pose.EasingStyle, pose.EasingDirection = Enum.PoseEasingStyle.Bounce, Enum.PoseEasingDirection.InOut
	local marker = Instance.new("KeyframeMarker")
	marker.Name, marker.Value = "Step", "left"
	key:AddMarker(marker)
	key:AddPose(pose)
	sequence:AddKeyframe(key)
end
sequence.Parent = animation
animation.Source = sequence
animation.Parent = model
model.Parent = workspace

local shown = CFrame.new(5, 5, 5) * CFrame.Angles(0, 1, 0)
model:PreviewPose(body, { arm }, { shown })
assert((arm.Position - shown.Position).Magnitude < 0.001, "the pose is not shown")
model:PreviewPose(body, { arm }, { shown * CFrame.new(1, 0, 0) })
-- A copy stands at rest too.
local copy = model:Clone()
assert((copy.Arm.Position - Vector3.new(2, 10, 0)).Magnitude < 0.001, "the copy was posed")
-- and has its own keyframes and controller.
assert(copy.Wave.Source == copy.Wave.Wave, "the copied animation plays the original's keyframes")
copy:Destroy()
local rig = Instance.new("Folder")
local mesh, host = Instance.new("MeshPart"), Instance.new("AnimationController")
mesh.Parent, host.Parent, host.MeshPart = rig, rig, mesh
local rigCopy = rig:Clone()
assert(rigCopy.AnimationController.MeshPart == rigCopy.MeshPart, "the copied controller lost its mesh")
`,
		"make",
	)

	exporter := cast(^services.ExportService)services.Ensure_Service(
		&first.services,
		"ExportService",
	)
	data, err := services.export_datamodel_snapshot(exporter, first_vm.L)
	assert(serializer.Error_Is_None(err))
	assert(services.Restore_Map(&second.services, second_vm.L, data, "joint_animation.kine"))

	run(
		&first_vm,
		`
assert((arm.Position - Vector3.new(2, 10, 0)).Magnitude > 1, "saving ended the pose")
body.Position += Vector3.new(0, 5, 0)
model:PreviewPose()
assert((arm.Position - Vector3.new(2, 15, 0)).Magnitude < 0.001, "the arm did not return to its body")
-- Deleting the part a pose hangs from puts the others back.
model:PreviewPose(body, { arm }, { CFrame.new(9, 9, 9) })
body:Destroy()
model:PreviewPose()
assert((arm.Position - Vector3.new(2, 15, 0)).Magnitude < 0.001, "the arm kept a pose without a body")
`,
		"after",
	)
	run(
		&second_vm,
		`
local model = workspace:FindFirstChild("Robot")
assert(model, "no model")
local motor = model.Arm:FindFirstChild("Arm")
assert((model.Arm.Position - Vector3.new(2, 10, 0)).Magnitude < 0.001, "the pose was saved: " .. tostring(model.Arm.Position))
assert(motor and motor.Part0 == model.Body and motor.Part1 == model.Arm, "the joint lost its parts")
assert((motor.C1.Position - Vector3.new(-1, 1, 0)).Magnitude < 0.001, "C1 was lost")
assert(model.Wave.Source == model.Wave.Wave, "the animation lost its keyframes: " .. tostring(model.Wave.Source))
assert(#model.Wave.Source:GetKeyframes() == 2)
for _, key in model.Wave.Source:GetKeyframes() do
	local pose, marker = key:GetPoses()[1], key:GetMarkers()[1]
	assert(pose.EasingStyle == Enum.PoseEasingStyle.Bounce, "the easing was lost")
	assert(pose.EasingDirection == Enum.PoseEasingDirection.InOut, "the easing direction was lost")
	assert(marker.Name == "Step" and marker.Value == "left", "the marker was lost")
end
-- Projects saved before Source was kept still have the keyframes inside the animation.
model.Wave.Source = nil
assert(model.Wave.Source == model.Wave.Wave, "an old project's animation is empty")
local controller = Instance.new("AnimationController")
controller.Parent = model
local track = controller:LoadAnimation(model.Wave)
assert(math.abs(track.Length - 1) < 0.001)
`,
		"restored",
	)
	fmt.println("PASS joint_animation_save_smoke")
	os.exit(0)
}
