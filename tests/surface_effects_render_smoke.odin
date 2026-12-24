package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

W :: 320
H :: 240
Frame :: [W * H][3]u8

run :: proc(script_vm: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(script_vm, source, "surface_effects_render_smoke")
	assert(ok, err)
}

shaders_pending :: proc(env: ^engine_runtime.Environment) -> bool {
	for object in classes.Find_Class(&env.classes, "ParticleEmitter").instances {
		if object.destroyed {continue}
		shader := &(cast(^classes.ParticleEmitter)object).shader
		if shader.compile_job != nil || (shader.dirty && shader.source != "") {return true}
	}
	return false
}

capture :: proc(env: ^engine_runtime.Environment, script_vm: ^vm.VM, name: string) -> ^Frame {
	filament := env.renderer.Filament
	compositor := cast(^k.KineVulkanCompositor)k.Kine_Filament_GetVulkanCompositor(filament)
	for frame in 0 ..< 8000 {
		ready := frame >= 6 && !shaders_pending(env)
		services.Prepare_3D(&env.services, env.renderer)
		base := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginFrame(compositor)
		assert(base != nil)
		k.Kine_Skia_Surface_Clear(base, 0, 0, 0, 255)
		engine_runtime.Environment_Render_2D(env, script_vm, base, W, H, 1.0 / 60.0)
		engine_runtime.Environment_Render_3D(env, script_vm, 0)
		k.Kine_Filament_RenderFrame(filament, 1.0 / 60.0)
		overlay := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginOverlay(compositor)
		assert(overlay != nil)
		engine_runtime.Environment_Render_Overlay(env, script_vm, overlay, W, H, 1.0 / 60.0)
		result: ^Frame
		if ready {
			result = new(Frame)
			pixels := make([][4]u8, W * H)
			defer delete(pixels)
			assert(k.Kine_Skia_Surface_ReadPixels(overlay, 0, 0, W, H, raw_data(pixels), W * 4) != 0)
			for pixel, i in pixels {result[i] = pixel.rgb}
		}
		assert(k.Kine_VulkanCompositor_EndFrame(compositor) != 0)
		if ready {
			if directory := os.get_env("KINE_SURFACE_CAPTURE", context.temp_allocator); directory != "" {
				file, err := os.create(fmt.tprintf("%s/%s.ppm", directory, name))
				assert(err == nil)
				_, _ = os.write(file, transmute([]u8)fmt.tprintf("P6\n%d %d\n255\n", W, H))
				_, _ = os.write(file, (cast([^]u8)result)[:size_of(Frame)])
				os.close(file)
			}
			fmt.println(name, "center", result[H / 2 * W + W / 2])
			return result
		}
		time.sleep(time.Millisecond)
	}
	panic("Timed out waiting for particle shaders")
}

at :: proc(frame: ^Frame, x, y: int) -> [3]int {
	p := frame[y * W + x]
	return {int(p[0]), int(p[1]), int(p[2])}
}

changed :: proc(a, b: ^Frame, threshold := 24) -> int {
	count := 0
	for i in 0 ..< W * H {
		difference := 0
		for c in 0 ..< 3 {difference += abs(int(a[i][c]) - int(b[i][c]))}
		if difference > threshold {count += 1}
	}
	return count
}

failures := 0

check :: proc(ok: bool, message := "check failed", loc := #caller_location) {
	if ok {return}
	failures += 1
	fmt.println("FAILED", loc.line, message)
}

main :: proc() {
	assert(sdl.Init({.VIDEO})); defer sdl.Quit()
	window := sdl.CreateWindow("Surface effects", W, H, sdl.WINDOW_VULKAN | sdl.WINDOW_HIDDEN)
	assert(window != nil); defer sdl.DestroyWindow(window)
	window_id := u32(sdl.GetWindowID(window))
	assert(native_compositor.Register_Swapchain(window_id))
	filament := k.Kine_Filament_CreateForVulkanCompositorWindow(window, W, H)
	native_compositor.Unregister_Swapchain(window_id)
	assert(filament != nil); defer k.Kine_Filament_Destroy(filament)
	renderer_object := renderer.RendererObject {
		Filament = filament,
	}
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm, &renderer_object)
	defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&env)}
	run(
		&script_vm,
		`
for _, effect in game:GetService("Lighting"):GetChildren() do
    if effect:IsA("LightingEffect") then effect.Enabled = false end
end
function block(size, position, color)
    local part = Instance.new("Part", workspace)
    part.Anchored = true
    part.Size = size
    part.Position = position
    part.Color = color
    part.Material = Enum.Material.SmoothPlastic
    return part
end
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 10)
workspace.CurrentCamera.FieldOfView = 60
stripes = {}
for i = -8, 8 do
    table.insert(stripes, block(Vector3.new(0.5, 12, 0.2), Vector3.new(i, 0, -4), Color3.new(0.6, 0.6, 0.6)))
end
holder = block(Vector3.new(0.1, 0.1, 0.1), Vector3.new(0, 0, 0), Color3.new(1, 1, 1))
holder.Transparency = 1
emitter = Instance.new("ParticleEmitter", holder)
emitter.Enabled = false
emitter.Lifetime = NumberRange.new(1000)
emitter.Speed = NumberRange.new(0)
emitter.Size = NumberSequence.new(6)
`,
	)
	empty := capture(&env, &script_vm, "empty")
	run(&script_vm, `
emitter.Color = ColorSequence.new(Color3.new(1, 0, 0))
emitter.Shader = "uniform vec3 tone; vec4 particle(Particle p) { return vec4(tone, p.uv.x < 0.5 ? 1.0 : 0.0); }"
emitter:SetUniform("tone", {0, 1, 0})
emitter:Emit(1)
`)
	shaded := capture(&env, &script_vm, "shader")
	left, right := at(shaded, 120, 120), at(shaded, 190, 120)
	check(left[1] > left[0] + 30 && left[1] > left[2] + 30, "custom shader colour missing")
	check(abs(right[1] - right[0]) < 40, "custom shader alpha ignored")
	run(&script_vm, `assert(emitter.ShaderCompiled, emitter.ShaderError); emitter:SetUniform("tone", {0, 0, 1})
twin = emitter:Clone(); twin.Parent = holder; twin:SetUniform("tone", {1, 0, 0}); twin:Emit(1); emitter:Destroy()`)
	shared := capture(&env, &script_vm, "shared")
	left = at(shared, 120, 120)
	check(left[0] > left[1] + 60 && left[0] > left[2] + 60, "cloned emitter needs its own uniforms")
	run(&script_vm, `twin.Shader = "vec4 particle(Particle p) { return nonsense; }"`)
	broken := capture(&env, &script_vm, "broken")
	run(&script_vm, `assert(#twin.ShaderError > 0, "compile error must be reported"); print(twin.ShaderError)`)
	run(&script_vm, `twin:RemoveUniform("tone"); twin.Shader = "vec4 particle(Particle p) { return vec4(sceneColor(vec2(0.5, 0.0)) * vec3(1.0, 0.2, 0.2), 1.0); }"`)
	scene := capture(&env, &script_vm, "scene_shader")
	run(&script_vm, `assert(twin.ShaderCompiled and twin.ShaderError == "", twin.ShaderError)`)
	check(changed(scene, empty) > 3000, "sceneColor shader did not draw")
	run(&script_vm, `twin.LightInfluence = 0.5; twin.Shader = [[
uniform vec3 edgeColor;
uniform float edgeWidth;

vec4 particle(Particle p) {
    vec4 look = particleColor(p);
    float rim = smoothstep(0.5 - edgeWidth, 0.5, length(p.uv - 0.5));
    look.rgb = mix(look.rgb, edgeColor, rim);
    look.a *= 1.0 - p.age;
    return look;
}
]]
twin:SetUniform("edgeColor", {1, 0.4, 0.1}); twin:SetUniform("edgeWidth", 0.15)`)
	documented := capture(&env, &script_vm, "documented")
	defer free(documented)
	run(&script_vm, `assert(twin.ShaderCompiled and twin.ShaderError == "", twin.ShaderError)
twin:RemoveUniform("edgeColor"); twin:RemoveUniform("edgeWidth"); twin.LightInfluence = 0`)
	check(changed(documented, scene) > 3000, "documented lit shader did not draw")
	run(&script_vm, `twin.Shader = ""; twin.Color = ColorSequence.new(Color3.new(1, 1, 1)); twin.Distortion = 1`)
	bent := capture(&env, &script_vm, "distort_particle")
	check(changed(bent, empty) > 500, "particle distortion did not bend the background")
	run(&script_vm, `twin.Distortion = 0; twin.Color = ColorSequence.new(Color3.new(0, 1, 0))
wall = block(Vector3.new(20, 20, 0.2), Vector3.new(0, 0, -0.6), Color3.new(0.3, 0, 0))`)
	hard := capture(&env, &script_vm, "hard")
	run(&script_vm, `twin.Softness = 2`)
	soft := capture(&env, &script_vm, "soft")
	a, b := at(hard, 160, 120), at(soft, 160, 120)
	check(b[1] < a[1] - 30 && b[1] > 10, "soft particle did not fade against the wall")
	run(&script_vm, `wall:Destroy()`)
	free_soft := capture(&env, &script_vm, "soft_far")
	c := at(free_soft, 160, 120)
	check(c[1] > b[1] + 20, "soft particle faded with nothing behind it")
	run(&script_vm, `twin.Softness = 0; twin.Color = ColorSequence.new(Color3.new(1,1,1)); twin.LightInfluence = 1
game:GetService("Lighting").ClockTime = 14`)
	day := capture(&env, &script_vm, "lit_day")
	run(&script_vm, `game:GetService("Lighting").ClockTime = 0`)
	night := capture(&env, &script_vm, "lit_night")
	d, n := at(day, 160, 60), at(night, 160, 60)
	check(d[0] + d[1] + d[2] > n[0] + n[1] + n[2] + 60, "lit particle ignores the time of day")
	run(&script_vm, `twin.LightInfluence = 0`)
	unlit_night := capture(&env, &script_vm, "unlit_night")
	u := at(unlit_night, 160, 60)
	check(u[0] > n[0] + 40, "unlit particle must ignore lighting")
	run(&script_vm, `twin.LightInfluence = 1; twin.Is3D = true; game:GetService("Lighting").ClockTime = 14`)
	sphere := capture(&env, &script_vm, "lit_sphere")
	check(changed(sphere, night) > 3000)

	run(&script_vm, `twin.Is3D = false; twin.Color = ColorSequence.new(Color3.new(0.2, 0.2, 0.2))`)
	sunny := capture(&env, &script_vm, "lit_sun")
	run(&script_vm, `roof = block(Vector3.new(60, 1, 60), Vector3.new(0, 12, 0), Color3.new(1, 1, 1))`)
	shade := capture(&env, &script_vm, "lit_shade")
	e, f := at(sunny, 160, 120), at(shade, 160, 120)
	check(f[0] + f[1] + f[2] < e[0] + e[1] + e[2] - 60, "lit particle ignores shadows")
	run(&script_vm, `roof:Destroy(); lamp = Instance.new("PointLight", holder); lamp.Color = Color3.new(1, 0, 0); lamp.Brightness = 8; lamp.Range = 20
game:GetService("Lighting").ClockTime = 0`)
	lamp := capture(&env, &script_vm, "lit_lamp")
	g := at(lamp, 125, 120)
	check(g[0] > g[1] + 30, "lit particle ignores point lights")
	run(&script_vm, `game:GetService("Lighting").ClockTime = 14; lamp:Destroy()`)
	run(&script_vm, `twin:Destroy()
haze = block(Vector3.new(6, 6, 2), Vector3.new(0, 0, 0), Color3.new(1, 1, 1)); haze.Transparency = 1
effect = Instance.new("Distortion", haze); effect.Strength = 1`)
	clear_day := capture(&env, &script_vm, "haze")
	run(&script_vm, `effect.Enabled = false`)
	no_haze := capture(&env, &script_vm, "no_haze")
	check(changed(clear_day, no_haze) > 300, "part distortion did not bend the background")
	run(&script_vm, `haze:Destroy()
for _, stripe in stripes do stripe:Destroy() end
glass = block(Vector3.new(8, 8, 0.2), Vector3.new(0, 0, 0), Color3.new(0.05, 0.05, 0.05))
mirror = Instance.new("Mirror", glass); mirror.Face = Enum.NormalId.Back; mirror.Reflectivity = 1
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 10)
red = block(Vector3.new(2, 2, 2), Vector3.new(-4, 0, 8), Color3.new(1, 0, 0))
green = block(Vector3.new(2, 2, 2), Vector3.new(4, 0, 8), Color3.new(0, 1, 0))`)
	reflected := capture(&env, &script_vm, "mirror")
	check(k.Kine_Filament_GetActiveMirrorCount(filament) == 1)
	left, right = at(reflected, 114, 120), at(reflected, 212, 120)
	check(left[0] > left[1] + 60, "the mirror must show the red box on its own side")
	check(right[1] > right[0] + 60, "the mirror must show the green box on its own side")
	run(&script_vm, `workspace.CurrentCamera.CFrame = CFrame.new(0, 0, -10) * CFrame.Angles(0, math.pi, 0)`)
	behind := capture(&env, &script_vm, "behind")
	check(k.Kine_Filament_GetActiveMirrorCount(filament) == 0, "a mirror seen from behind must cost nothing")
	run(&script_vm, `workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 10); mirror:Destroy()`)
	gone := capture(&env, &script_vm, "mirror_gone")
	check(k.Kine_Filament_GetActiveMirrorCount(filament) == 0)
	left = at(gone, 114, 120)
	check(left[0] < 100)
	for frame in ([?]^Frame{empty, shaded, shared, broken, scene, bent, hard, soft, free_soft, day, night, unlit_night, sphere, sunny, shade, lamp, clear_day, no_haze, reflected, behind, gone}) {free(frame)}
	assert(failures == 0, "surface effect checks failed")
	fmt.println("SURFACE_EFFECTS_RENDER_SMOKE_PASSED")
}
