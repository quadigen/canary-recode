package main

// Exercises every 2D class through real simulation and rendering:
// World2D, Part2D, CharacterController2D, Trigger2D, Model2D, RigidBody2D,
// the 2D constraints, Attachment2D, Camera2D, Sprite2D, Shape2D,
// ParticleEmitter2D and Workspace2D's queries, plus save/load and Clone.

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import vm "../src/engine/vm"
import "core:fmt"

W :: 320
H :: 240

run :: proc(v: ^vm.VM, name, script: string) {
	ok, err := vm.Run(v, script, name)
	if !ok {fmt.eprintln(err); panic("physics2d suite failed")}
}

pixel :: proc(s: ^renderer.Skia_Surface, x, y: i32) -> [4]u8 {
	p: [4]u8
	kineffi.Kine_Skia_Surface_GetPixel(s, x, y, &p[0], &p[1], &p[2], &p[3])
	return p
}

steps :: proc(e: ^runtime.Environment, v: ^vm.VM, count: int) {
	for _ in 0 ..< count {runtime.Environment_Update_Step(e, v, 1.0 / 60)}
}

render :: proc(e: ^runtime.Environment, v: ^vm.VM, s: ^renderer.Skia_Surface) {
	kineffi.Kine_Skia_Surface_Clear(s, 0, 0, 0, 0)
	runtime.Environment_Render_2D(e, v, s, W, H, 0)
	kineffi.Kine_Skia_Surface_Flush(s)
}

main :: proc() {
	v := vm.New()
	r: renderer.RendererObject
	e: runtime.Environment
	runtime.Environment_Init(&e, &v, &r)
	s := kineffi.Kine_Skia_Surface_Create(W, H)
	assert(s != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(s)

	// ---- class tree and shared helpers
	run(&v, "setup", `
workspace.Dimension = Enum.Dimension.D2
physics = game:GetService("Workspace2D")
function scene(gravity)
	if world then world:Destroy() end
	physics.Gravity = gravity or Vector2.new(0, 130)
	world = Instance.new("World2D", workspace)
	return world
end
function box(name, x, y, w, h, anchored, parent)
	local p = Instance.new("Part2D")
	p.Name = name
	p.Position = UDim2.fromOffset(x - w / 2, y - h / 2)
	p.Size = UDim2.fromOffset(w, h)
	p.Anchored = anchored
	p.Parent = parent or world
	return p
end
function attach(part, x, y)
	local a = Instance.new("Attachment2D", part)
	a.Position = UDim2.fromOffset(x, y)
	return a
end
-- Position is current immediately; AbsolutePosition waits for the next layout.
function center(p)
	return Vector2.new(p.Position.X.Offset + p.Size.X.Offset / 2, p.Position.Y.Offset + p.Size.Y.Offset / 2)
end
for _, name in {"World2D", "Part2D", "Attachment2D", "Camera2D", "Shape2D", "Sprite2D", "Trigger2D",
	"CharacterController2D", "Model2D", "RigidBody2D", "ParticleEmitter2D", "WeldConstraint2D",
	"HingeConstraint2D", "RopeConstraint2D", "SpringConstraint2D", "PrismaticConstraint2D"} do
	local ok, obj = pcall(Instance.new, name)
	assert(ok, name .. " must be creatable: " .. tostring(obj))
	obj:Destroy()
end
assert(not pcall(Instance.new, "WorldObject2D"), "WorldObject2D is abstract")
assert(not pcall(Instance.new, "Constraint2D"), "Constraint2D is abstract")
assert(Instance.new("RigidBody2D"):IsA("Model2D"))
assert(Instance.new("HingeConstraint2D"):IsA("Constraint2D"))
assert(Instance.new("CharacterController2D"):IsA("Part2D"))
assert(Instance.new("Part2D"):IsA("WorldObject2D"))
`)

	// ---- Part2D: falling, shape, mass, materials, velocity aliases
	run(&v, "part", `
scene()
floor = box("Floor", 160, 200, 320, 20, true)
ball = box("Ball", 60, 40, 32, 32, false)
ball.Shape = Enum.PartType.Ball
assert(ball.IsBall and ball.Shape == Enum.PartType.Ball)
assert(not pcall(function() ball.Shape = Enum.PartType.Wedge end))
assert(ball.CustomPhysicalProperties == nil)
ball.CustomPhysicalProperties = PhysicalProperties.new(2, 0.5, 0)
assert(ball.Density == 2 and ball.Friction == 0.5 and ball.CustomPhysicalProperties.Density == 2)
crate = box("Crate", 200, 40, 32, 32, false)
assert(not pcall(function() crate.Mass = 5 end), "Mass is read-only")
`)
	steps(&e, &v, 120)
	run(&v, "part check", `
-- 32 px = 1 m: a 1x1 m crate at density 1 has mass 1, the ball pi*0.25*2.
assert(math.abs(crate.Mass - 1) < 1e-3, "crate mass " .. crate.Mass)
assert(math.abs(crate:GetMass() - 1) < 1e-3)
assert(math.abs(ball.Mass - math.pi * 0.25 * 2) < 1e-3, "ball mass " .. ball.Mass)
assert(crate.AssemblyMass == crate.Mass)
assert(math.abs(center(crate).Y - 174) < 2, "crate rests on floor: " .. center(crate).Y)
assert(math.abs(center(ball).Y - 174) < 2, "ball rests on floor: " .. center(ball).Y)
assert(crate.AssemblyLinearVelocity == crate.Velocity)
crate.AssemblyLinearVelocity = Vector2.new(0, -200)
assert(crate.Velocity.Y == -200)
spinner = box("Spinner", 250, 100, 40, 10, false)
spinner.CanCollide = false
spinner:ApplyImpulseAtPosition(Vector2.new(0, -5), center(spinner) + Vector2.new(20, 0))
`)
	steps(&e, &v, 10)
	run(&v, "impulse check", `
assert(crate.Velocity.Y < 0, "velocity alias must reach the body")
assert(spinner.AssemblyAngularVelocity ~= 0, "an off-center impulse must spin the part")
`)

	// ---- Touched / TouchEnded / GetTouchingParts / CanTouch
	run(&v, "touch", `
scene()
floor = box("Floor", 160, 200, 320, 20, true)
pad = box("Pad", 60, 180, 60, 20, true)
touches, ended = {}, {}
floor.Touched:Connect(function(other) table.insert(touches, other) end)
floor.TouchEnded:Connect(function(other) table.insert(ended, other) end)
faller = box("Faller", 160, 100, 20, 20, false)
mute = box("Mute", 260, 100, 20, 20, false)
mute.CanTouch = false
`)
	steps(&e, &v, 90)
	run(&v, "touch check", `
local names = {}
for _, p in touches do names[p.Name] = (names[p.Name] or 0) + 1 end
assert(names.Faller == 1, "Faller must touch the floor once, got " .. tostring(names.Faller))
assert(names.Mute == nil, "CanTouch=false must not fire Touched")
assert(names.Pad == nil, "two anchored parts never touch")
local touching = floor:GetTouchingParts()
local found = false
for _, p in touching do if p == faller then found = true end end
assert(found, "GetTouchingParts must include the resting part")
faller.Parent = nil
`)
	steps(&e, &v, 3)
	run(&v, "touch ended", `
assert(#ended == 1 and ended[1] == faller, "removing the part must fire TouchEnded")
`)

	// ---- CanCollide / CanQuery / collision groups / raycasts / overlaps
	run(&v, "queries", `
scene()
local PhysicsService = game:GetService("PhysicsService")
PhysicsService:RegisterCollisionGroup("Ghosts")
PhysicsService:CollisionGroupSetCollidable("Ghosts", "Default", false)
floor = box("Floor", 160, 200, 320, 20, true)
ghost = box("Ghost", 40, 100, 20, 20, false)
ghost.CollisionGroup = "Ghosts"
assert(ghost.CollisionGroup == "Ghosts")
sensor = box("Sensor", 160, 150, 40, 40, true)
sensor.CanCollide = false
hidden = box("Hidden", 260, 150, 40, 40, true)
hidden.CanQuery = false
`)
	steps(&e, &v, 120)
	run(&v, "query check", `
assert(center(ghost).Y > 230, "a non-colliding group must fall through the floor: " .. center(ghost).Y)
-- CanCollide=false parts are still hit by raycasts; CanQuery=false are not.
local hit = physics:Raycast(Vector2.new(160, 0), Vector2.new(0, 300))
assert(hit and hit.Instance == sensor, "raycast must hit the non-colliding sensor first")
assert(math.abs(hit.Position.Y - 130) < 0.5 and hit.Normal.Y < -0.99)
assert(math.abs(hit.Distance - 130) < 0.5)
local hidden_hit = physics:Raycast(Vector2.new(260, 0), Vector2.new(0, 300))
assert(hidden_hit and hidden_hit.Instance == floor, "CanQuery=false must be skipped")
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = {sensor}
assert(physics:Raycast(Vector2.new(160, 0), Vector2.new(0, 300), params).Instance == floor)
params.RespectCanCollide = true
params.FilterDescendantsInstances = {}
assert(physics:Raycast(Vector2.new(160, 0), Vector2.new(0, 300), params).Instance == floor,
	"RespectCanCollide must skip non-colliding parts")
local include = RaycastParams.new()
include.FilterType = Enum.RaycastFilterType.Include
include.FilterDescendantsInstances = {floor}
assert(physics:Raycast(Vector2.new(160, 0), Vector2.new(0, 300), include).Instance == floor)
local grouped = RaycastParams.new()
grouped.CollisionGroup = "Ghosts"
assert(physics:Raycast(Vector2.new(160, 0), Vector2.new(0, 300), grouped) == nil,
	"a Ghosts query must not see Default parts")
assert(physics:Raycast(Vector2.new(160, 0), Vector2.new(0, 50)) == nil)

local sphere = physics:Spherecast(Vector2.new(10, 0), 15, Vector2.new(0, 300))
assert(sphere and sphere.Instance == floor and math.abs(sphere.Distance - 175) < 1, "spherecast " .. tostring(sphere and sphere.Distance))

local function names(list)
	local out = {}
	for _, p in list do out[p.Name] = true end
	return out
end
local inBox = names(physics:GetPartBoundsInBox(CFrame.new(160, 150, 0), Vector2.new(20, 20)))
assert(inBox.Sensor and not inBox.Floor)
local inRadius = names(physics:GetPartBoundsInRadius(Vector2.new(160, 185), 30))
assert(inRadius.Sensor and inRadius.Floor and not inRadius.Hidden)
local inPart = names(physics:GetPartsInPart(sensor))
assert(not inPart.Sensor, "GetPartsInPart excludes the part itself")
local limited = OverlapParams.new()
limited.MaxParts = 1
assert(#physics:GetPartBoundsInRadius(Vector2.new(160, 185), 30, limited) == 1)
`)

	// ---- constraints
	run(&v, "constraints", `
scene(Vector2.new(0, 130))
-- Weld: an unanchored part welded to an anchored one stays put.
weldBase = box("WeldBase", 40, 40, 20, 20, true)
welded = box("Welded", 60, 40, 20, 20, false)
weld = Instance.new("WeldConstraint2D", world)
weld.Part0, weld.Part1 = weldBase, welded

-- Hinge motor and servo around anchored pivots.
pivot = box("Pivot", 120, 60, 10, 10, true)
arm = box("Arm", 150, 60, 60, 10, false)
arm.CanCollide = false
hinge = Instance.new("HingeConstraint2D", world)
hinge.Attachment0, hinge.Attachment1 = attach(pivot, 5, 5), attach(arm, 0, 5)
hinge.ActuatorType = Enum.ActuatorType.Servo
hinge.ServoMaxTorque = 1e9
hinge.AngularSpeed = 20
hinge.TargetAngle = 60

-- Rope: a dropped ball hangs at the rope's length.
ropeTop = box("RopeTop", 220, 30, 10, 10, true)
ropeBall = box("RopeBall", 220, 60, 16, 16, false)
ropeBall.CanCollide = false
rope = Instance.new("RopeConstraint2D", world)
rope.Attachment0, rope.Attachment1 = attach(ropeTop, 5, 5), attach(ropeBall, 8, 8)
rope.Length = 60

-- Spring: a hanging weight settles below the free length.
springTop = box("SpringTop", 290, 30, 10, 10, true)
weight = box("Weight", 290, 80, 20, 20, false)
weight.CanCollide = false
spring = Instance.new("SpringConstraint2D", world)
spring.Attachment0, spring.Attachment1 = attach(springTop, 5, 5), attach(weight, 10, 10)
spring.FreeLength = 50
spring.Stiffness = 2
spring.Damping = 1

-- Prismatic motor with a limit; zero gravity is not needed: the axis is X.
rail = box("Rail", 60, 150, 10, 10, true)
slider = box("Slider", 60, 150, 20, 20, false)
slider.CanCollide = false
prism = Instance.new("PrismaticConstraint2D", world)
prism.Attachment0, prism.Attachment1 = attach(rail, 5, 5), attach(slider, 10, 10)
prism.ActuatorType = Enum.ActuatorType.Motor
prism.Velocity = 100
prism.MotorMaxForce = 1e9
prism.LimitsEnabled = true
prism.LowerLimit, prism.UpperLimit = -100, 50
`)
	steps(&e, &v, 300)
	run(&v, "constraint check", `
for _, c in {weld, hinge, rope, spring, prism} do assert(c.Active, c.Name .. " must be active") end
assert(math.abs(center(welded).Y - 40) < 1, "welded part must not fall: " .. center(welded).Y)
assert(math.abs(welded.AssemblyMass - (welded.Mass + weldBase.Mass)) < 1e-4, "weld joins the assembly")
assert(math.abs(hinge.CurrentAngle - 60) < 3, "servo reaches its target: " .. hinge.CurrentAngle)
assert(math.abs(arm.Rotation - 60) < 3, "the arm turns with the hinge: " .. arm.Rotation)
assert(rope.CurrentDistance <= 61 and rope.CurrentDistance > 55, "rope " .. rope.CurrentDistance)
-- extension = m*g/k = (0.39 kg * 4.06 m/s^2) / 2 = 0.79 m = 25 px
assert(spring.CurrentLength > 65 and spring.CurrentLength < 85, "spring " .. spring.CurrentLength)
assert(math.abs(prism.CurrentPosition - 50) < 2, "prismatic stops at its limit: " .. prism.CurrentPosition)
assert(math.abs(center(slider).X - 110) < 2 and math.abs(center(slider).Y - 150) < 2, "slider moves along X only")
assert(not pcall(function() hinge.CurrentAngle = 1 end), "Current* values are read-only")

-- Switching the hinge to a motor spins it continuously.
hinge.ActuatorType = Enum.ActuatorType.Motor
hinge.MotorMaxTorque = 1e9
hinge.AngularVelocity = 4
startAngle = hinge.CurrentAngle
`)
	steps(&e, &v, 30)
	run(&v, "motor check", `
local moved = hinge.CurrentAngle - startAngle
assert(math.abs(math.abs(moved) - 114.6) < 15, "4 rad/s for 0.5 s is ~115 degrees, got " .. moved)
-- Destroying an endpoint deactivates the constraint and clears the reference.
rope.Attachment1:Destroy()
`)
	steps(&e, &v, 2)
	run(&v, "endpoint destroy", `
assert(rope.Attachment1 == nil and not rope.Active)
weld.Enabled = false
`)
	steps(&e, &v, 60)
	run(&v, "weld disabled", `
assert(center(welded).Y > 50, "a disabled weld releases the part")
`)

	// ---- Model2D, RigidBody2D, CharacterController2D, Trigger2D
	run(&v, "models", `
scene()
floor = box("Floor", 160, 200, 320, 20, true)
model = Instance.new("Model2D", world)
a = box("A", 40, 40, 20, 20, true, model)
b = box("B", 80, 40, 20, 20, true, model)
local cf, size = model:GetBoundingBox()
assert(cf.Position == Vector3.new(60, 40, 0) and size == Vector2.new(60, 20))
assert(model:GetExtentsSize() == Vector2.new(60, 20))
model.PrimaryPart = b
assert(model:GetPivot().Position == Vector3.new(80, 40, 0), "pivot follows PrimaryPart")
model:PivotTo(CFrame.new(100, 60, 0))
assert(center(b) == Vector2.new(100, 60) and center(a) == Vector2.new(60, 60), "pivot moved parts to " .. tostring(center(a)) .. " " .. tostring(center(b)) .. " pos " .. tostring(a.Position))
assert(not pcall(function() model.PrimaryPart = Instance.new("Folder") end))

rigid = Instance.new("RigidBody2D", world)
r1 = box("R1", 200, 40, 20, 20, false, rigid)
r2 = box("R2", 220, 40, 20, 20, false, rigid)

trigger = Instance.new("Trigger2D", world)
trigger.Position = UDim2.fromOffset(250, 120)
trigger.Size = UDim2.fromOffset(60, 40)
triggerHits = {}
trigger.Touched:Connect(function(p) triggerHits[p.Name] = true end)
dropper = box("Dropper", 280, 60, 10, 10, false)

hero = Instance.new("CharacterController2D", world)
hero.Position = UDim2.fromOffset(20, 120)
hero.Size = UDim2.fromOffset(20, 30)
`)
	steps(&e, &v, 2)
	run(&v, "hero", `
for _ = 1, 60 do
	hero.Velocity = Vector2.new(0, 300)
	hero:Move(1 / 60)
end
assert(hero.Grounded, "the controller lands on the floor")
assert(math.abs(center(hero).Y - 175) < 2, "hero stands on the floor: " .. center(hero).Y)
`)
	steps(&e, &v, 120)
	run(&v, "model check", `
local offset = center(r2) - center(r1)
assert(math.abs(offset.Magnitude - 20) < 0.5, "a RigidBody2D keeps its parts together")
assert(center(r1).Y > 150, "the rigid body falls as one")
assert(math.abs(r1.AssemblyMass - (r1.Mass + r2.Mass)) < 1e-4)
assert(triggerHits.Dropper, "Trigger2D sees the falling part")
`)

	// ---- Camera2D, Sprite2D, Shape2D, ParticleEmitter2D rendering
	run(&v, "camera", `
scene(Vector2.new(0, 0))
target = box("Target", 500, 500, 20, 20, true)
target.BackgroundColor3 = Color3.new(1, 0, 0)
local decoy = Instance.new("Camera2D", world)
cam = Instance.new("Camera2D", world)
cam.CameraSubject = target
physics.CurrentCamera = cam
assert(physics.CurrentCamera == cam)
shape = Instance.new("Shape2D", world)
shape.Position = UDim2.fromOffset(480, 400)
shape.Points = {Vector2.new(0, 0), Vector2.new(40, 0), Vector2.new(40, 30), Vector2.new(0, 30)}
shape.Closed = true
shape.Color = Color3.new(0, 0, 1)
sprite = Instance.new("Sprite2D", world)
sprite.FrameGrid = Vector2.new(4, 1)
sprite.FrameRate = 10
sprite.Looped = false
sprite:Play()
emitter = Instance.new("ParticleEmitter2D", target)
emitter.Enabled = false
emitter:Emit(5)
`)
	steps(&e, &v, 1)
	render(&e, &v, s)
	assert(pixel(s, W / 2, H / 2) == [4]u8{255, 0, 0, 255}, "camera centers its subject")
	// Shape2D occupies world (480..520, 400..430): 100 px above the target's center.
	assert(pixel(s, W / 2, H / 2 - 85) == [4]u8{0, 0, 255, 255}, "Shape2D draws its polygon")
	steps(&e, &v, 15)
	run(&v, "camera check", `
local screen = cam:WorldToScreenPoint(Vector2.new(500, 500))
assert(screen == Vector2.new(160, 120), "WorldToScreenPoint " .. tostring(screen))
assert(cam:ScreenToWorldPoint(Vector2.new(170, 130)) == Vector2.new(510, 510))
cam.Zoom = 2
assert(cam:WorldToScreenPoint(Vector2.new(510, 500)) == Vector2.new(180, 120))
assert(sprite.Frame == 2, "10 fps for 0.25 s advances two frames, got " .. sprite.Frame)
target:Destroy()
`)
	steps(&e, &v, 30)
	run(&v, "sprite end", `
assert(cam.CameraSubject == nil, "destroying the subject clears CameraSubject")
assert(sprite.Frame == 3 and not sprite.Playing, "a non-looped sprite stops on its last frame")
sprite:Stop()
assert(sprite.Frame == 0)
`)

	// ---- save/load and Clone keep references and settings
	run(&v, "persist", `
scene()
local m = Instance.new("Model2D", world)
m.Name = "Saved"
local base = box("Base", 50, 50, 20, 20, true, m)
local wheel = box("Wheel", 80, 50, 20, 20, false, m)
wheel.Shape = Enum.PartType.Ball
wheel.CanTouch = false
wheel.CollisionGroup = "Ghosts"
wheel.CustomPhysicalProperties = PhysicalProperties.new(3, 0.2, 0.4)
m.PrimaryPart = base
local h = Instance.new("HingeConstraint2D", m)
h.Name = "Axle"
h.Attachment0, h.Attachment1 = attach(base, 10, 10), attach(wheel, 10, 10)
h.ActuatorType = Enum.ActuatorType.Motor
h.AngularVelocity = 3
local w = Instance.new("WeldConstraint2D", m)
w.Part0, w.Part1 = base, wheel
local c = Instance.new("Camera2D", m)
c.CameraSubject = wheel
local align = Instance.new("AlignPosition2D", m)
align.Attachment0, align.Attachment1 = h.Attachment1, h.Attachment0
align.Mode = Enum.PositionAlignmentMode.TwoAttachment
align.Position = Vector2.new(12, 34)
align.RigidityEnabled = true
align.MaxVelocity = 250
local vf = Instance.new("VectorForce2D", m)
vf.Attachment0 = h.Attachment1
vf.Force = Vector2.new(-5, 7)
vf.RelativeTo = Enum.ActuatorRelativeTo.World
saved = m
function verify(copy, label)
	local b, wh = copy:FindFirstChild("Base"), copy:FindFirstChild("Wheel")
	assert(copy.PrimaryPart == b, label .. ": PrimaryPart")
	local axle = copy:FindFirstChild("Axle")
	assert(axle.Attachment0.Parent == b and axle.Attachment1.Parent == wh, label .. ": hinge attachments")
	assert(axle.ActuatorType == Enum.ActuatorType.Motor and axle.AngularVelocity == 3, label .. ": hinge settings")
	local align = copy:FindFirstChildOfClass("AlignPosition2D")
	assert(align.Attachment0.Parent == wh and align.Attachment1.Parent == b, label .. ": mover attachments")
	assert(align.Mode == Enum.PositionAlignmentMode.TwoAttachment and align.Position == Vector2.new(12, 34)
		and align.RigidityEnabled and align.MaxVelocity == 250, label .. ": AlignPosition2D settings")
	local vf = copy:FindFirstChildOfClass("VectorForce2D")
	assert(vf.Force == Vector2.new(-5, 7) and vf.RelativeTo == Enum.ActuatorRelativeTo.World, label .. ": VectorForce2D settings")
	local weld = copy:FindFirstChildOfClass("WeldConstraint2D")
	assert(weld.Part0 == b and weld.Part1 == wh, label .. ": weld parts")
	assert(copy:FindFirstChildOfClass("Camera2D").CameraSubject == wh, label .. ": camera subject")
	assert(wh.Shape == Enum.PartType.Ball and not wh.CanTouch and wh.CollisionGroup == "Ghosts", label .. ": part flags")
	local props = wh.CustomPhysicalProperties
	assert(props and props.Density == 3 and math.abs(props.Elasticity - 0.4) < 1e-6, label .. ": materials")
	assert(b.CustomPhysicalProperties == nil, label .. ": default materials stay default")
end
verify(m:Clone(), "Clone")
`)
	vm.GetGlobal(v.L, "saved")
	saved := classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	data, save_err := serializer.Serialize(&e.classes, v.L, saved)
	assert(serializer.Error_Is_None(save_err), serializer.Error_String(save_err))
	defer delete(data)
	loaded, load_err := serializer.Deserialize(&e.classes, v.L, nil, data)
	assert(serializer.Error_Is_None(load_err), serializer.Error_String(load_err))
	classes.Push_Object(v.L, loaded)
	vm.SetGlobal(v.L, "loaded")
	run(&v, "load", `verify(loaded, "Load")`)

	// ---- Movers: forces and velocity actuators on Attachment0's part
	run(&v, "movers", `
scene(Vector2.new(0, 0))
-- The test viewport is 320x240; these parts sit outside it.
physics.ViewportBounds = false
for _, name in {"VectorForce2D", "LineForce2D", "Torque2D", "LinearVelocity2D",
	"AngularVelocity2D", "AlignPosition2D", "AlignOrientation2D"} do
	local m = Instance.new(name)
	assert(m:IsA("Constraint2D"), name .. " is a Constraint2D")
	m:Destroy()
end
function mover(class, part, props)
	local m = Instance.new(class)
	m.Attachment0 = attach(part, 16, 16)
	for k, val in props or {} do m[k] = val end
	m.Parent = part
	return m
end
-- 32x32 px at density 1 is 1 mass unit, so Force 100 gives 100 px/s^2.
pushed = box("Pushed", 100, 100, 32, 32, false)
push = mover("VectorForce2D", pushed, {Force = Vector2.new(100, 0), ApplyAtCenterOfMass = true})
assert(push.RelativeTo == Enum.ActuatorRelativeTo.Attachment0)
turned = box("Turned", 100, 200, 32, 32, false)
turned.Rotation = 90
mover("VectorForce2D", turned, {Force = Vector2.new(100, 0), ApplyAtCenterOfMass = true})
spun = box("Spun", 100, 500, 32, 32, false)
mover("Torque2D", spun, {Torque = 2000})
cruise = box("Cruise", 300, 100, 32, 32, false)
mover("LinearVelocity2D", cruise, {VectorVelocity = Vector2.new(0, 50), MaxForce = 1e6})
wheel = box("Wheel", 300, 400, 32, 32, false)
mover("AngularVelocity2D", wheel, {AngularVelocity = 2, MaxTorque = 1e6})
seeker = box("Seeker", 500, 100, 32, 32, false)
seek = mover("AlignPosition2D", seeker, {Position = Vector2.new(560, 140)})
compass = box("Compass", 500, 300, 32, 32, false)
mover("AlignOrientation2D", compass, {Rotation = 45, MaxTorque = 1e6})
magnet = box("Magnet", 900, 100, 32, 32, true)
iron = box("Iron", 700, 100, 32, 32, false)
pull = mover("LineForce2D", iron, {Magnitude = 200, ApplyAtCenterOfMass = true})
pull.Attachment1 = attach(magnet, 16, 16)
stuck = box("Stuck", 900, 300, 32, 32, true)
stuckForce = mover("VectorForce2D", stuck)
off = box("Off", 700, 300, 32, 32, false)
mover("VectorForce2D", off, {Enabled = false})
`)
	steps(&e, &v, 60)
	run(&v, "movers check", `
local function near(a, b, tol, what) assert(math.abs(a - b) <= tol, what .. ": " .. a .. " vs " .. b) end
-- One second of 100 px/s^2: 100 px/s and about 50 px.
near(pushed.Velocity.X, 100, 3, "VectorForce velocity")
near(center(pushed).X - 100, 50, 3, "VectorForce distance")
assert(push.Active, "a mover on a free part is active")
near(turned.Velocity.Y, 100, 3, "RelativeTo Attachment0 follows the part's rotation")
near(turned.Velocity.X, 0, 1, "no sideways push on the turned part")
assert(spun.AssemblyAngularVelocity > 0, "Torque2D spins the part")
near(cruise.Velocity.Y, 50, 1, "LinearVelocity2D")
near(wheel.AssemblyAngularVelocity, math.deg(2), 2, "AngularVelocity2D (deg/s)")
local s = center(seeker)
near(s.X, 560, 2, "AlignPosition2D X")
near(s.Y, 140, 2, "AlignPosition2D Y")
near(compass.Rotation % 360, 45, 2, "AlignOrientation2D")
assert(center(iron).X > 700 + 5, "LineForce2D pulls toward Attachment1: " .. center(iron).X)
assert(not stuckForce.Active, "movers on anchored parts are inactive")
assert(center(stuck).X == 900)
assert(center(off).X == 700, "a disabled mover does nothing")
-- AlignPosition2D follows Attachment1 in TwoAttachment mode, and holds against gravity.
physics.Gravity = Vector2.new(0, 300)
local anchor = box("Anchor", 640, 400, 10, 10, true)
anchor.CanCollide = false
seek.Attachment1 = attach(anchor, 5, 5)
seek.Mode = Enum.PositionAlignmentMode.TwoAttachment
copy = seek:Clone()
assert(copy.Mode == Enum.PositionAlignmentMode.TwoAttachment and copy.Position == Vector2.new(560, 140), "Clone copies mover settings")
copy:Destroy()
`)
	steps(&e, &v, 120)
	run(&v, "movers follow", `
local s = center(seeker)
assert(math.abs(s.X - 640) < 3 and math.abs(s.Y - 400) < 3, "TwoAttachment target reached: " .. tostring(s))
physics.ViewportBounds = true
`)

	// ---- Viewport border: walls around (0, 0)..ViewportSize
	run(&v, "bounds", `
scene(Vector2.new(0, 0))
assert(physics.ViewportBounds == true, "border is on by default")
local size = physics.ViewportSize
leftward = box("Leftward", 40, size.Y / 2, 20, 20, false)
leftward.AssemblyLinearVelocity = Vector2.new(-2000, 0)
downward = box("Downward", size.X / 2, size.Y - 40, 20, 20, false)
downward.AssemblyLinearVelocity = Vector2.new(0, 3000)
ghost = box("Ghost", size.X - 40, 60, 20, 20, false)
ghost.CanCollide = false
ghost.AssemblyLinearVelocity = Vector2.new(2000, 0)
-- The border is not a part: queries never return it.
assert(physics:Raycast(Vector2.new(20, 20), Vector2.new(-200, 0)) == nil, "raycast ignores the border")
`)
	steps(&e, &v, 60)
	run(&v, "bounds check", `
local size = physics.ViewportSize
local l, d = center(leftward), center(downward)
assert(l.X >= 9 and l.X <= size.X, "left wall holds: " .. l.X)
assert(d.Y <= size.Y - 9 and d.Y >= 0, "bottom wall holds: " .. d.Y)
assert(center(ghost).X > size.X, "non-colliding parts pass through")
physics.ViewportBounds = false
leftward.AssemblyLinearVelocity = Vector2.new(-2000, 0)
`)
	steps(&e, &v, 30)
	run(&v, "bounds off", `
assert(center(leftward).X < 0, "disabled border lets parts leave: " .. center(leftward).X)
physics.ViewportBounds = true
`)

	runtime.Environment_Destroy(&e)
	fmt.println("PHYSICS2D_SUITE_SMOKE_PASSED")
}
