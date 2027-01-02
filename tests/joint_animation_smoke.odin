package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

// A KeyframeSequence plays on a model of separate parts by moving its Motor6Ds, also on a server.

env: engine_runtime.Environment
v: vm.VM

steps: int

run :: proc(code: string) {
	steps += 1
	ok, err := vm.RunInternal(&v, code, "joint_animation_smoke")
	if !ok {fmt.eprintln("step", steps, err); delete(err); panic("joint animation smoke failed")}
}

frame :: proc(count := 1) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&env, &v, 1.0 / 60.0)
	}
}

main :: proc() {
	v = vm.New()
	engine_runtime.Environment_Init(&env, &v, nil, .Server)
	defer {
		vm.Close(&v)
		engine_runtime.Environment_Destroy(&env)
	}
	run(
		`
model = Instance.new("Model")
model.Name = "Robot"
function part(name, position, anchored)
	local p = Instance.new("MeshPart")
	p.Name, p.Size, p.Position, p.Anchored = name, Vector3.new(1, 2, 1), position, anchored
	p.CanCollide = false
	p.Parent = model
	return p
end
body = part("Body", Vector3.new(0, 10, 0), true)
arm = part("Arm", Vector3.new(2, 10, 0), false)
hand = part("Hand", Vector3.new(2, 8, 0), false)
function joint(a, b, at)
	local m = Instance.new("Motor6D")
	m.Name = b.Name
	m.Part0, m.Part1 = a, b
	m.C0, m.C1 = a.CFrame:ToObjectSpace(CFrame.new(at)), b.CFrame:ToObjectSpace(CFrame.new(at))
	m.Parent = a
	return m
end
shoulder = joint(body, arm, Vector3.new(2, 11, 0))
wrist = joint(arm, hand, Vector3.new(2, 9, 0))
model.Parent = workspace

function sequence(name, keys, loop, priority)
	local s = Instance.new("KeyframeSequence")
	s.Name, s.Loop, s.Priority = name, loop == true, priority or Enum.AnimationPriority.Action
	for _, key in keys do
		local k = Instance.new("Keyframe")
		k.Time, k.Name = key[1], "At" .. key[1]
		for joint, frame in key[2] do
			local pose = Instance.new("Pose")
			pose.Name, pose.CFrame, pose.Weight = joint, frame, key[3] or 1
			k:AddPose(pose)
		end
		s:AddKeyframe(k)
	end
	local a = Instance.new("Animation")
	a.Name = name
	s.Parent = a
	a.Source = s
	return a, s
end
function near(a, b, what)
	if typeof(a) == "number" then
		assert(math.abs(a - b) < 0.02, what .. ": got " .. a .. ", expected " .. b)
	else
		assert((a.Position - b.Position).Magnitude < 0.02
			and a.LookVector:Dot(b.LookVector) > 0.9999 and a.UpVector:Dot(b.UpVector) > 0.9999,
			what .. ": got " .. tostring(a) .. ", expected " .. tostring(b))
	end
end
controller = Instance.new("AnimationController")
controller.Parent = model
swing, swingSequence = sequence("Swing", {
	{ 0, { Arm = CFrame.new(), Hand = CFrame.new() } },
	{ 1, { Arm = CFrame.Angles(math.rad(90), 0, 0), Hand = CFrame.new(0, 0, 1) } },
})
local marker = Instance.new("KeyframeMarker")
marker.Name, marker.Value = "Hit", "hard"
swingSequence:GetKeyframes()[2]:AddMarker(marker)
swing.Parent = model
track = controller:LoadAnimation(swing)
events = {}
track.Stopped:Connect(function() table.insert(events, "stopped") end)
track.Ended:Connect(function() table.insert(events, "ended") end)
track.KeyframeReached:Connect(function(name) table.insert(events, name) end)
track:GetMarkerReachedSignal("Hit"):Connect(function(value) table.insert(events, "Hit " .. value) end)
assert(track.Length == 1 and track.IsPlaying == false and track.Priority == Enum.AnimationPriority.Action)
assert(track:GetTimeOfKeyframe("At1") == 1)
track:Play(0)
`,
	)
	frame(30)
	run(
		`
near(track.TimePosition, 0.5, "half way")
near(shoulder.Transform, CFrame.Angles(math.rad(45), 0, 0), "arm half way")
near(wrist.Transform, CFrame.new(0, 0, 0.5), "hand half way")
near(arm.CFrame, body.CFrame * shoulder.C0 * shoulder.Transform * shoulder.C1:Inverse(), "arm part follows")
near(hand.CFrame, arm.CFrame * wrist.C0 * wrist.Transform * wrist.C1:Inverse(), "hand part follows")
assert(#controller:GetPlayingAnimationTracks() == 1 and #events == 0)
track:AdjustSpeed(0)
track.TimePosition = 0.25
`,
	)
	frame(3)
	run(`near(shoulder.Transform, CFrame.Angles(math.rad(22.5), 0, 0), "scrubbed") track:AdjustSpeed(1)`)
	frame(60)
	run(
		`
assert(table.concat(events, ",") == "At1,Hit hard,stopped,ended", table.concat(events, ","))
near(shoulder.Transform, CFrame.new(), "back to rest after the end")
near(arm.CFrame, CFrame.new(2, 10, 0), "arm part back at rest")

-- A motor that no animation moves stays with the game's scripts.
wrist.Transform = CFrame.new(0, 3, 0)
local wave = sequence("Wave", { { 0, { Arm = CFrame.new() } }, { 0.5, { Arm = CFrame.new(0, 1, 0) } } }, true)
wave.Parent = model
loop = controller:LoadAnimation(wave)
loops = 0
loop.DidLoop:Connect(function() loops += 1 end)
loop:Play(0)
`,
	)
	frame(75)
	run(
		`
assert(loops == 2, loops)
near(loop.TimePosition, 0.25, "loop position")
near(shoulder.Transform, CFrame.new(0, 0.5, 0), "looping arm")
near(wrist.Transform, CFrame.new(0, 3, 0), "script motor untouched")
loop:Stop(0)

-- Higher priorities win by weight, equal ones mix.
local a = sequence("A", { { 0, { Arm = CFrame.new(0, 1, 0) } }, { 9, { Arm = CFrame.new(0, 1, 0) } } }, true, Enum.AnimationPriority.Idle)
local b = sequence("B", { { 0, { Arm = CFrame.new(0, 3, 0) } }, { 9, { Arm = CFrame.new(0, 3, 0) } } }, true, Enum.AnimationPriority.Action)
A, B = controller:LoadAnimation(a), controller:LoadAnimation(b)
A:Play(0)
B:Play(0, 0.5)
`,
	)
	frame(2)
	run(
		`
near(shoulder.Transform, CFrame.new(0, 2, 0), "half weight over idle")
B.Priority = Enum.AnimationPriority.Idle
B:AdjustWeight(3, 0)
`,
	)
	frame(2)
	run(
		`
near(shoulder.Transform, CFrame.new(0, 2.5, 0), "same priority mixes")
A:Stop(0)
B:Stop(0)
-- Fading in goes from rest to the pose.
F = controller:LoadAnimation((sequence("F", { { 0, { Arm = CFrame.new(0, 4, 0) } }, { 9, { Arm = CFrame.new(0, 4, 0) } } })))
F:Play(1)
`,
	)
	frame(30)
	run(
		`
near(shoulder.Transform, CFrame.new(0, 2, 0), "half faded in")
-- A joint can change or go while its animation plays.
wrist:Destroy()
arm.Name = "Arm"
shoulder.Enabled = false
`,
	)
	frame(3)
	run(
		`
shoulder.Enabled = true
local wrong = sequence("Wrong", { { 0, { Tail = CFrame.new() } } })
local ok, err = pcall(function() controller:LoadAnimation(wrong) end)
assert(not ok and string.find(tostring(err), "no pose named after a part", 1, true), tostring(err))
controller:Destroy()
`,
	)
	frame(3)
	run(
		`
near(shoulder.Transform, CFrame.new(), "rest after the controller is destroyed")
easedController = Instance.new("AnimationController")
easedController.Parent = model
function eased(style, direction)
	local a, s = sequence(style, { { 0, { Arm = CFrame.new() } }, { 1, { Arm = CFrame.new(0, 4, 0) } } })
	local pose = s:GetKeyframes()[1]:GetPoses()[1]
	assert(pose.EasingStyle == Enum.PoseEasingStyle.Linear and pose.EasingDirection == Enum.PoseEasingDirection.Out)
	pose.EasingStyle, pose.EasingDirection = Enum.PoseEasingStyle[style], Enum.PoseEasingDirection[direction]
	local start = Instance.new("KeyframeMarker")
	start.Name, start.Value = "Start", style
	s:GetKeyframes()[1]:AddMarker(start)
	a.Parent = model
	local t = easedController:LoadAnimation(a)
	t:GetMarkerReachedSignal("Start"):Connect(function(value) started = value end)
	t:Play(0)
	return t
end
E = eased("Cubic", "In")
`,
	)
	frame(3)
	run(
		`
assert(started == "Cubic", "a marker on the first frame is silent")
E:AdjustSpeed(0)
E.TimePosition = 0.5
`,
	)
	frame(3)
	run(
		`
near(shoulder.Transform, CFrame.new(0, 0.5, 0), "cubic in, half way")
E:Stop(0)
E = eased("Constant", "Out")
E:AdjustSpeed(0)
E.TimePosition = 0.9
`,
	)
	frame(3)
	run(
		`
near(shoulder.Transform, CFrame.new(), "constant holds its pose")
E.TimePosition = 1
`,
	)
	frame(3)
	run(
		`
near(shoulder.Transform, CFrame.new(0, 4, 0), "constant jumps to the next pose")
easedController:Destroy()
`,
	)
	frame(3)
	run(
		`
-- StepAnimations takes over the clock.
animator = Instance.new("Animator")
animator.Parent = model
S = animator:LoadAnimation(swing)
S:Play(0)
animator:StepAnimations(0.5)
near(shoulder.Transform, CFrame.Angles(math.rad(45), 0, 0), "stepped by hand")
`,
	)
	frame(10)
	run(`near(S.TimePosition, 0.5, "no automatic steps") model:Destroy()`)
	frame(5)
	// Projects made in the editor start with physics off. Joints still move then.
	run(
		`
workspace.SimulatePhysics = false
model = Instance.new("Model")
body = part("Body", Vector3.new(0, 10, 0), true)
arm = part("Arm", Vector3.new(2, 10, 0), false)
hand = part("Hand", Vector3.new(2, 8, 0), false)
glove = part("Glove", Vector3.new(2, 7, 0), false)
shoulder, wrist = joint(body, arm, Vector3.new(2, 11, 0)), joint(arm, hand, Vector3.new(2, 9, 0))
local weld = Instance.new("WeldConstraint")
weld.Part0, weld.Part1, weld.Parent = hand, glove, hand
model.Parent = workspace
controller = Instance.new("AnimationController")
controller.Parent = model
held = controller:LoadAnimation((sequence("Held", {
	{ 0, { Arm = CFrame.Angles(0, 0, math.rad(90)) } }, { 60, { Arm = CFrame.Angles(0, 0, math.rad(90)) } },
})))
held:Play(0)
`,
	)
	frame(10)
	run(
		`
-- The shoulder is at (2, 11, 0) and the arm hangs below it, so a quarter turn puts it to the right.
near(arm.CFrame, CFrame.new(3, 11, 0) * CFrame.Angles(0, 0, math.rad(90)), "arm without physics")
near(hand.CFrame, CFrame.new(5, 11, 0) * CFrame.Angles(0, 0, math.rad(90)), "hand without physics")
near(glove.CFrame, CFrame.new(6, 11, 0) * CFrame.Angles(0, 0, math.rad(90)), "welded glove without physics")
near(body.CFrame, CFrame.new(0, 10, 0), "anchored body")
workspace.SimulatePhysics = true
`,
	)
	frame(10)
	run(
		`
near(hand.CFrame, CFrame.new(5, 11, 0) * CFrame.Angles(0, 0, math.rad(90)), "hand with physics again")
held:Stop(0)
`,
	)
	frame(10)
	run(`near(hand.CFrame, CFrame.new(2, 8, 0), "hand back at rest") model:Destroy()`)
	frame(3)
	fmt.println("PASS joint_animation_smoke")
}
