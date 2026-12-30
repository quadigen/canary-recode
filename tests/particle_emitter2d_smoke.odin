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

	// Emit scatters particles inside EmissionSpread, so measure travel from the spawn point.
	spawn_y := emitter.particles[0].position.Y
	classes.Step(&environment.classes, script_vm.L, 0.25, phase = .Update)
	assert(len(emitter.particles) == 5, "particles did not survive before their lifetime")
	assert(
		abs(emitter.particles[0].position.Y - spawn_y + 2.5) < 0.01,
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
	// Emit scatters the particles, so look for each one where it is now. The frame's
	// center is at (150, 100).
	for particle, index in emitter.particles {
		center_x := 150 + int(particle.position.X)
		center_y := 100 + int(particle.position.Y)
		found_particle_pixel := false
		for y in center_y - 5 ..= center_y + 5 {
			for x in center_x - 5 ..= center_x + 5 {
				r, g, b, a: u8
				kineffi.Kine_Skia_Surface_GetPixel(surface, i32(x), i32(y), &r, &g, &b, &a)
				if a > 0 {found_particle_pixel = true}
			}
		}
		assert(
			found_particle_pixel,
			fmt.tprintf("batched ParticleEmitter2D rendering didn't draw particle %d", index),
		)
	}

	run(
		&script_vm,
		`
shaded = Instance.new("ParticleEmitter2D", frame)
shaded.Enabled = false
shaded.Speed = NumberRange.new(0)
shaded.Lifetime = NumberRange.new(100)
shaded.Size = NumberSequence.new(20)
shaded.Shader = [[
uniform vec3 tone;
vec4 particle(Particle p) {
    float ring = length(p.uv - 0.5) < 0.4 ? 1.0 : 0.0;
    return vec4(p.uv.x < 0.5 ? tone : vec3(p.age, 0.0, 1.0), ring);
}
]]
shaded:SetUniform("tone", {0, 1, 0})
shaded:Emit(1)
`,
	)
	vm.GetGlobal(script_vm.L, "shaded")
	shaded := cast(^classes.ParticleEmitter2D)classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	shaded.particles[0].age = 50
	draw_shaded :: proc(
		surface: ^kineffi.KineSkiaSurface,
		frame_object: ^classes.Object,
		ctx: ^classes.Class_Step_Context,
		x, y: f32,
	) -> [4]u8 {
		kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
		classes.ParticleEmitter2D_Render_Children(frame_object, ctx)
		kineffi.Kine_Skia_Surface_Flush(surface)
		pixel: [4]u8
		kineffi.Kine_Skia_Surface_GetPixel(
			surface,
			i32(x),
			i32(y),
			&pixel[0],
			&pixel[1],
			&pixel[2],
			&pixel[3],
		)
		return pixel
	}
	run(&script_vm, "emitter:Clear()")
	origin := shaded.particles[0].parent_center
	left := draw_shaded(surface, frame_object, &render_context, origin.X - 8, origin.Y)
	right := draw_shaded(surface, frame_object, &render_context, origin.X + 8, origin.Y)
	corner := draw_shaded(surface, frame_object, &render_context, origin.X - 18, origin.Y - 18)
	assert(left == {0, 255, 0, 255}, "2D shader uniform colour missing")
	assert(right[0] >= 126 && right[0] <= 129 && right[2] == 255, "2D shader age is wrong")
	assert(corner[3] == 0, "2D shader alpha ignored")
	run(
		&script_vm,
		`assert(shaded.ShaderCompiled and shaded.ShaderError == "", shaded.ShaderError)
shaded.Shader = "vec4 particle(Particle p) { return nonsense; }"`,
	)
	left = draw_shaded(surface, frame_object, &render_context, origin.X - 8, origin.Y)
	assert(left[1] == 255, "a failed 2D shader edit must keep the last working one")
	run(
		&script_vm,
		`assert(shaded.ShaderError ~= "")
shaded.TextureContent = emitter.TextureContent
shaded:RemoveUniform("tone")
shaded.Color = ColorSequence.new(Color3.new(1, 0, 0))
shaded.Shader = "vec4 particle(Particle p) { return particleColor(p); }"`,
	)
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	painted := 0
	for shader_on in ([?]bool{true, false}) {
		if !shader_on {run(&script_vm, `shaded.Shader = ""`)}
		_ = draw_shaded(surface, frame_object, &render_context, 0, 0)
		total := 0
		for y in 0 ..< 256 {for x in 0 ..< 256 {
				r, g, b, a: u8
				kineffi.Kine_Skia_Surface_GetPixel(surface, i32(x), i32(y), &r, &g, &b, &a)
				total += int(a)
			}}
		if shader_on {
			run(&script_vm, `assert(shaded.ShaderError == "", shaded.ShaderError)`)
			painted = total
		} else {
			fmt.println("particleColor", painted, "standard", total)
			assert(total > 0 && abs(painted - total) * 20 < total, "particleColor must match the standard look")
		}
	}
	run(&script_vm, `shaded.Shader = [[
uniform vec3 tone;

vec4 particle(Particle p) {
    float distance = length(p.uv - 0.5) * 2.0;
    float ring = smoothstep(0.7, 0.85, distance) * (1.0 - smoothstep(0.9, 1.0, distance));
    return vec4(tone, ring * (1.0 - p.age));
}
]]
shaded:SetUniform("tone", {0.3, 0.8, 1})`)
	_ = draw_shaded(surface, frame_object, &render_context, 0, 0)
	run(&script_vm, `assert(shaded.ShaderCompiled and shaded.ShaderError == "", shaded.ShaderError)`)
	run(&script_vm, "shaded:Destroy()")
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
