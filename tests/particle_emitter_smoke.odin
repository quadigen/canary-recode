package main

import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

run :: proc(script_vm: ^vm.VM, script: string) {
	ok, err := vm.RunInternal(script_vm, script, "particle_emitter_smoke")
	assert(ok, err)
}

main :: proc() {
	script_vm := vm.New()
	environment: runtime.Environment
	renderer_object: renderer.RendererObject
	runtime.Environment_Init(&environment, &script_vm, &renderer_object, .Editor)
	defer runtime.Environment_Destroy(&environment)
	defer vm.Close(&script_vm)

	run(
		&script_vm,
		`
local part = Instance.new("Part", workspace)
part.CFrame = CFrame.new(3, 4, 5)
local attachment = Instance.new("Attachment", part)
attachment.Position = Vector3.new(1, 0, 0)
emitter = Instance.new("ParticleEmitter", attachment)
assert(not emitter.Is3D)
assert(not emitter.DetailEnabled and not emitter.WarpEnabled)
assert(emitter.AlphaErosion.Keypoints[1].Value == 0)
assert(emitter.DetailContent.Uri == "builtin://particles/detail-cloud")
assert(emitter.WarpContent.Uri == "builtin://particles/warp-simplex")
emitter.Is3D = true
assert(emitter.Is3D)
emitter.Enabled = false
emitter.EmissionDirection = Enum.NormalId.Front
emitter.Speed = NumberRange.new(2)
emitter.Lifetime = NumberRange.new(0.25)
emitter.Color = ColorSequence.new(Color3.new(0, 1, 0))
emitter.Size = NumberSequence.new(2, 1)
emitter.Squash = NumberSequence.new(0.2, 0.4)
emitter.Transparency = NumberSequence.new(0, 1)
emitter.AlphaErosion = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 0),
    NumberSequenceKeypoint.new(1, 1),
})
emitter.DetailEnabled = true
emitter.DetailContent = Content.fromUri("rbxassetid://101")
emitter.DetailSize = NumberSequence.new(1.2, 0.8)
emitter.DetailSquash = NumberSequence.new(0.1)
emitter.DetailScrollSpeedX = NumberSequence.new(0.05)
emitter.DetailScrollSpeedY = NumberSequence.new(-0.1)
emitter.DetailRotation = NumberRange.new(15, 30)
emitter.DetailRotSpeed = NumberRange.new(-10, 10)
emitter.WarpEnabled = true
emitter.WarpContent = Content.fromUri("rbxassetid://202")
emitter.BaseWarpStrength = NumberSequence.new(1, 1.5)
emitter.DetailWarpStrength = NumberSequence.new(0.75)
emitter.WarpSize = NumberSequence.new(1.1)
emitter.WarpSquash = NumberSequence.new(-0.1)
emitter.WarpScrollSpeedX = NumberSequence.new(0.2)
emitter.WarpScrollSpeedY = NumberSequence.new(-0.3)
emitter.WarpRotation = NumberRange.new(5, 25)
emitter.WarpRotSpeed = NumberRange.new(-20, 20)
emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
emitter.FlipbookMode = Enum.ParticleFlipbookMode.OneShot

local clone = emitter:Clone()
assert(clone:IsA("ParticleEmitter"))
assert(clone.Is3D)
assert(clone.Speed.Min == 2 and clone.Size.Keypoints[1].Value == 2)
assert(math.abs(clone.Squash.Keypoints[2].Value - (0.4)) < 1e-6)
assert(clone.AlphaErosion.Keypoints[2].Value == 1)
assert(clone.DetailEnabled and clone.WarpEnabled)
assert(clone.DetailContent.Uri == "rbxassetid://101")
assert(clone.WarpContent.Uri == "rbxassetid://202")
assert(math.abs(clone.DetailScrollSpeedY.Keypoints[1].Value - (-0.1)) < 1e-6)
assert(math.abs(clone.BaseWarpStrength.Keypoints[2].Value - (1.5)) < 1e-6)
assert(math.abs(clone.DetailWarpStrength.Keypoints[1].Value - (0.75)) < 1e-6)
clone.Is3D = false
assert(emitter.Is3D and not clone.Is3D)
clone.Size = NumberSequence.new(9)
clone.Squash = NumberSequence.new(0)
clone.DetailSize = NumberSequence.new(9)
clone.DetailContent = Content.fromUri("rbxassetid://303")
assert(emitter.Size.Keypoints[1].Value == 2)
assert(math.abs(emitter.Squash.Keypoints[1].Value - (0.2)) < 1e-6)
assert(math.abs(emitter.DetailSize.Keypoints[1].Value - (1.2)) < 1e-6)
assert(emitter.DetailContent.Uri == "rbxassetid://101")
clone:Destroy()

emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
emitter.Shape = Enum.ParticleEmitterShape.Box
emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
assert(emitter.Orientation == Enum.ParticleOrientation.VelocityParallel)
assert(emitter.Shape == Enum.ParticleEmitterShape.Box)
local other = emitter:Clone()
assert(other.Orientation == emitter.Orientation and other.ShapeStyle == emitter.ShapeStyle)
assert(other.Is3D)
other:Destroy()
emitter:Emit(3)
`,
	)
	vm.GetGlobal(script_vm.L, "emitter")
	emitter := cast(^classes.ParticleEmitter)classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	assert(emitter != nil && len(emitter.particles) == 3)
	assert(emitter.particles[0].position == {4, 4, 5})
	assert(emitter.particles[0].velocity == {0, 0, -2})
	classes.ParticleEmitter_Step(&environment.classes, 0.1, {})
	assert(len(emitter.particles) == 3 && abs(emitter.particles[0].position.z - 4.8) < 0.001)
	for _ in 0 ..< 2 {classes.ParticleEmitter_Step(&environment.classes, 0.1, {})}
	assert(len(emitter.particles) == 0)

	run(&script_vm, `
emitter.Rate = 20
emitter.Enabled = true
`)
	classes.ParticleEmitter_Step(&environment.classes, 0.1, {})
	assert(len(emitter.particles) == 2)
	run(&script_vm, `emitter:Clear()`)
	assert(len(emitter.particles) == 0)

	run(
		&script_vm,
		`
local fluidPart = Instance.new("Part", workspace)
fluidPart.Position = Vector3.new(30, 30, 30)
fluidEmitter = Instance.new("ParticleEmitter", fluidPart)
fluidEmitter.Enabled = false
fluidEmitter.Lifetime = NumberRange.new(5)
fluidEmitter.Speed = NumberRange.new(0)
fluidEmitter:Emit(2)
fluidEmitter.GravityScale = 0
fluidEmitter.Buoyancy = 0
fluidEmitter.FlowVelocity = Vector3.new(12, 0, 0)
fluidEmitter.FlowInfluence = 0.5
fluidEmitter.Turbulence = 2
fluidEmitter.TurbulenceFrequency = 0.25
fluidEmitter.FluidEnabled = true
fluidEmitter.FluidRadius = 1
fluidEmitter.FluidPressure = 10
fluidEmitter.FluidViscosity = 2
fluidEmitter.FluidCohesion = 1
local fluidClone = fluidEmitter:Clone()
assert(fluidClone.FluidEnabled and fluidClone.FluidRadius == 1)
assert(fluidClone.FluidPressure == 10 and fluidClone.FluidViscosity == 2)
assert(fluidClone.FluidCohesion == 1 and fluidClone.Turbulence == 2)
assert(fluidClone.TurbulenceFrequency == 0.25)
assert(fluidClone.FlowVelocity.X == 12 and fluidClone.FlowInfluence == 0.5)
fluidClone:Destroy()
fluidEmitter.Turbulence = 0
fluidEmitter.FlowInfluence = 0

physicsEmitter = Instance.new("ParticleEmitter", fluidPart)
physicsEmitter.Enabled = false
physicsEmitter.Lifetime = NumberRange.new(5)
physicsEmitter.Speed = NumberRange.new(0)
physicsEmitter.GravityScale = 1
physicsEmitter.Buoyancy = 0.5
physicsEmitter:Emit(1)
local physicsClone = physicsEmitter:Clone()
assert(physicsClone.GravityScale == 1 and physicsClone.Buoyancy == 0.5)
physicsClone:Destroy()
`,
	)
	vm.GetGlobal(script_vm.L, "fluidEmitter")
	fluid_emitter := cast(^classes.ParticleEmitter)classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	assert(fluid_emitter != nil && len(fluid_emitter.particles) == 2)
	fluid_emitter.particles[0].position = {0, 0, 0}
	fluid_emitter.particles[1].position = {0.5, 0, 0}
	fluid_emitter.particles[0].velocity = {}
	fluid_emitter.particles[1].velocity = {}

	vm.GetGlobal(script_vm.L, "physicsEmitter")
	physics_emitter := cast(^classes.ParticleEmitter)classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	assert(physics_emitter != nil && len(physics_emitter.particles) == 1)
	classes.ParticleEmitter_Step(&environment.classes, 0.1, {}, gravity = 196.2)
	assert(
		abs(physics_emitter.particles[0].velocity.y + 9.81) < 0.02,
		"GravityScale and Buoyancy were not applied using world gravity",
	)
	assert(
		fluid_emitter.particles[0].velocity.x < 0 && fluid_emitter.particles[1].velocity.x > 0,
		"fluid pressure did not separate nearby particles",
	)
	run(
		&script_vm,
		`
local source = Instance.new("Part", workspace)
source.Position = Vector3.new(0, 20, 0)
source.Size = Vector3.new(2, 2, 2)
local attachment = Instance.new("Attachment", source)
colliding = Instance.new("ParticleEmitter", attachment)
assert(not colliding.CollisionEnabled)
assert(math.abs(colliding.CollisionRadius - 0.1) < 0.001)
colliding.Enabled = false
colliding.CollisionEnabled = true
colliding.CollisionRadius = 0.2
colliding.CollisionRestitution = 0.5
colliding.CollisionFriction = 0.25
colliding.Lifetime = NumberRange.new(5)
colliding.Speed = NumberRange.new(100)
colliding.EmissionDirection = Enum.NormalId.Bottom
local clone = colliding:Clone()
assert(clone.CollisionEnabled and math.abs(clone.CollisionRadius - 0.2) < 0.001)
assert(clone.CollisionRestitution == 0.5 and clone.CollisionFriction == 0.25)
clone:Destroy()
local floor = Instance.new("Part", workspace)
floor.Position = Vector3.new(0, 15, 0)
floor.Size = Vector3.new(20, 0.1, 20)
local sensor = Instance.new("Part", workspace)
sensor.Position = Vector3.new(0, 18, 0)
sensor.Size = Vector3.new(20, 0.1, 20)
sensor.CanCollide = false
colliding:Emit(1)
`,
	)
	vm.GetGlobal(script_vm.L, "colliding")
	collider := cast(^classes.ParticleEmitter)classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	assert(collider != nil && len(collider.particles) == 1)
	collider.particles[0].velocity.x = 4
	services.ParticleEmitter_Physics_Step(&environment.services, 0.1)
	p := collider.particles[0]
	assert(abs(p.velocity.y - 50) < 0.1, "high-speed bounce or sensor/source exclusion failed")
	assert(abs(p.velocity.x - 3) < 0.1, "collision friction failed")
	assert(p.position.y > 15.25 && p.position.y < 19, "sphere sweep did not hit thin floor")


	collider.particles[0].position = {0, 15.1, 0}
	collider.particles[0].velocity = {0, -0.1, 0}
	services.ParticleEmitter_Physics_Step(&environment.services, 0.1)
	assert(collider.particles[0].position.y >= 15.249, "penetration recovery failed")
	assert(abs(collider.particles[0].velocity.y) < 0.001, "resting contact bounced")
	run(&script_vm, `colliding.CollisionEnabled = false; colliding:Clear(); colliding:Emit(1)`)
	services.ParticleEmitter_Physics_Step(&environment.services, 0.1)
	assert(
		abs(collider.particles[0].position.y - 10) < 0.001,
		"disabled collisions affected motion",
	)
	run(&script_vm, `colliding.Parent.Parent:Destroy()`)

	run(
		&script_vm,
		`
local debris = game:GetService("Debris")
local attachment = emitter.Parent
expired = 0
emitter.Destroying:Connect(function() expired += 1 end)
debris:AddItem(emitter, 0.5)
debris:AddItem(emitter, 1)
local cancelled = Instance.new("ParticleEmitter", attachment)
debris:AddItem(cancelled, 0.5)
cancelled:Destroy()
assert(emitter.Parent == attachment)
`,
	)
	classes.Step(&environment.classes, script_vm.L, 0.25, phase = .Update)
	run(&script_vm, `assert(emitter.Parent and expired == 0)`)
	classes.Step(&environment.classes, script_vm.L, 0.25, phase = .Update)
	classes.Step(&environment.classes, script_vm.L, 0.5, phase = .Update)
	run(&script_vm, `assert(emitter.Parent == nil and expired == 1)`)

	if len(os.args) > 1 {
		assert(runtime.Load_Map(&environment, &script_vm, os.args[1]))
		run(
			&script_vm,
			`
local templates = game.ReplicatedStorage.Shared.Libraries.ParticleEngine.ParticleInstances
assert(require(templates.Wind.particle):IsA("ParticleEmitter"))
assert(require(templates.Force.particle):FindFirstChildOfClass("ParticleEmitter"))
assert(require(templates.Temperature.particle):IsA("ParticleEmitter"))
`,
		)
	}

	fmt.println("PARTICLE_EMITTER_SMOKE_PASSED")
}
