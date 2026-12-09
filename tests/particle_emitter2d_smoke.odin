package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(script_vm: ^vm.VM, script: string) {
	ok, err := vm.RunInternal(script_vm, script, "particle_emitter2d_smoke")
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
screen = Instance.new("ScreenGui")
frame = Instance.new("Frame", screen)
frame.Size = UDim2.fromOffset(240, 120)
frame.Position = UDim2.fromOffset(30, 40)

emitter = Instance.new("ParticleEmitter2D", frame)
assert(emitter:IsA("ParticleEmitter2D"))
assert(emitter.Enabled and emitter.Rate == 20)
assert(emitter.Lifetime.Min == 2 and emitter.Lifetime.Max == 2)
assert(emitter.EmissionMode == Enum.ParticleEmitter2DEmissionMode.Point)

emitter.Enabled = false
emitter.Rate = 20
emitter.Lifetime = NumberRange.new(1)
emitter.Speed = NumberRange.new(10)
emitter.Acceleration = Vector2.new(0, 0)
emitter.Rotation = NumberRange.new(0)
emitter.RotSpeed = NumberRange.new(0)
emitter.Size = NumberSequence.new(10, 20)
emitter.Squash = NumberSequence.new(0, 0.5)
emitter.Transparency = NumberSequence.new(0, 1)
emitter.Color = ColorSequence.new(Color3.new(1, 0.5, 0.25))
emitter.Blend = 1
emitter.Brightness = 1.5
emitter.Drag = 0
emitter.EmissionAngle = 0
emitter.EmissionSpread = Vector2.new(0.25, 0.5)
emitter.EmissionOffset = Vector2.new(0.1, -0.2)
emitter.LockedToParent = false
emitter.TimeScale = 1
emitter.ZIndex = 2
emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
emitter.FlipbookMode = Enum.ParticleFlipbookMode.PingPong
emitter.FlipbookFramerate = NumberRange.new(12)
emitter.FlipbookStartRandom = true
emitter.FlipbookBlendFrames = true
emitter.FlipbookSizeX = 4
emitter.FlipbookSizeY = 4
emitter.LightInfluence = 0
emitter.TextureContent = Content.fromUri("builtin://icons/ParticleEmitter2D.svg")

local clone = emitter:Clone()
assert(clone:IsA("ParticleEmitter2D"))
assert(clone.Blend == 1 and clone.Brightness == 1.5)
assert(clone.FlipbookLayout == Enum.ParticleFlipbookLayout.Grid4x4)
assert(clone.Size.Keypoints[1].Value == 10)
clone.Size = NumberSequence.new(99)
assert(emitter.Size.Keypoints[1].Value == 10)
clone:Destroy()

emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.None
emitter.FlipbookStartRandom = false
emitter:Emit(5)
`,
	)
	vm.GetGlobal(script_vm.L, "emitter")
	emitter := cast(^classes.ParticleEmitter2D)classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	assert(emitter != nil && len(emitter.particles) == 5, "Emit did not create five particles")
	assert(emitter.texture_image != nil, "TextureContent URI was not loaded")
	assert(emitter.particles[0].velocity.Y < -9.99, "default emission direction is not upward")

	classes.Step(&environment.classes, script_vm.L, 0.25, phase = .Update)
	assert(len(emitter.particles) == 5, "particles did not survive before their lifetime")
	assert(
		emitter.particles[0].position.Y < -2.4,
		"particle integration did not advance the position",
	)

	surface := kineffi.Kine_Skia_Surface_Create(256, 256)
	assert(surface != nil, "Skia test surface could not be created")
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	renderer_object.SkiaSurface = surface
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	vm.GetGlobal(script_vm.L, "frame")
	frame_object := classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	render_context := classes.Class_Step_Context {
		L               = script_vm.L,
		renderer        = &renderer_object,
		viewport_width  = 256,
		viewport_height = 256,
	}
	classes.ParticleEmitter2D_Render_Children(frame_object, &render_context)
	kineffi.Kine_Skia_Surface_Flush(surface)
	found_particle_pixel := false
	for y in 75 ..< 126 {
		for x in 125 ..< 176 {
			r, g, b, a: u8
			kineffi.Kine_Skia_Surface_GetPixel(surface, i32(x), i32(y), &r, &g, &b, &a)
			if a > 0 {
				found_particle_pixel = true
				break
			}
		}
		if found_particle_pixel {break}
	}
	assert(found_particle_pixel, "batched ParticleEmitter2D rendering produced no pixels")
	renderer_object.SkiaSurface = nil

	run(&script_vm, "emitter:Clear()")
	assert(len(emitter.particles) == 0, "Clear did not remove particles")

	run(
		&script_vm,
		`
emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.Custom
emitter.FlipbookSizeX = 3
emitter.FlipbookSizeY = 2
emitter.EmissionMode = Enum.ParticleEmitter2DEmissionMode.BoundingBox
emitter.EmissionSpread = Vector2.new(0.5, 0.25)
emitter.Rate = 20
emitter.Enabled = true
`,
	)
	classes.Step(&environment.classes, script_vm.L, 0.1, phase = .Update)
	assert(len(emitter.particles) == 2, "Rate did not emit two particles in 0.1 seconds")
	assert(
		emitter.flipbook_size_x == 3 && emitter.flipbook_size_y == 2,
		"custom flipbook dimensions were not applied",
	)
	run(
		&script_vm,
		`
emitter.Enabled = false
emitter:Clear()
emitter.LockedToParent = true
emitter.EmissionMode = Enum.ParticleEmitter2DEmissionMode.Point
emitter.EmissionSpread = Vector2.new(0, 0)
emitter.EmissionOffset = Vector2.new(0, 0)
emitter.Speed = NumberRange.new(0)
emitter.Lifetime = NumberRange.new(5)
emitter:Emit(1)
frame.Position = UDim2.fromOffset(80, 70)
`,
	)
	classes.Step(&environment.classes, script_vm.L, 0.1, phase = .Update)
	assert(len(emitter.particles) == 1, "locked-particle setup failed")
	before_world_x := emitter.particles[0].parent_center.X + emitter.particles[0].position.X
	before_world_y := emitter.particles[0].parent_center.Y + emitter.particles[0].position.Y
	run(&script_vm, `
emitter.LockedToParent = false
frame.Position = UDim2.fromOffset(120, 110)
`)
	classes.Step(&environment.classes, script_vm.L, 0.1, phase = .Update)
	after_world_x := emitter.particles[0].parent_center.X + emitter.particles[0].position.X
	after_world_y := emitter.particles[0].parent_center.Y + emitter.particles[0].position.Y
	assert(
		abs(after_world_x - before_world_x) < 0.01,
		"unlocking particles snapped their canvas X position",
	)
	assert(
		abs(after_world_y - before_world_y) < 0.01,
		"unlocking particles snapped their canvas Y position",
	)
	run(&script_vm, "emitter:Clear(); screen:Destroy()")

	fmt.println("PARTICLE_EMITTER_2D_SMOKE_PASSED")
}
