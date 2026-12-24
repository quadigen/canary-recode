package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

WIDTH :: 320
HEIGHT :: 200

Frame :: []u8

run :: proc(script_vm: ^vm.VM, source: string) {
	ok, err := vm.Run(script_vm, source, "visual_effects_smoke")
	assert(ok, err)
}

draw :: proc(
	env: ^engine_runtime.Environment,
	state: ^vm.VM,
	render: ^renderer.RendererObject,
	frames := 10,
) -> Frame {
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	settled := false
	for _ in 0 ..< 1500 {
		step(env, state, render)
		pending := false
		for name in ([?]string{"SurfaceAppearance", "MaterialVariant"}) {
			for object in classes.Find_Class(&env.classes, name).instances {
				if object.destroyed {continue}
				shader :=
					name == "SurfaceAppearance" ? &(cast(^classes.SurfaceAppearance)object).shader_state : &(cast(^classes.MaterialVariant)object).shader_state
				if shader.dirty || shader.compile_job != nil {pending = true}
			}
		}
		if !pending {
			settled = true
			break
		}
		time.sleep(4 * time.Millisecond)
	}
	assert(settled, "Timed out waiting for a material to compile")
	ready := 0
	for _ in 0 ..< 300 {
		step(env, state, render)
		for &value in pixels {value = 0}
		_ = k.Kine_Filament_ReadPixels(render.Filament, raw_data(pixels))
		time.sleep(4 * time.Millisecond)
		if pixels[(HEIGHT / 2 * WIDTH + WIDTH / 2) * 4 + 3] != 0 {ready += 1}
		if ready >= frames {return pixels}
	}
	panic("Timed out waiting for the frame readback")
}

step :: proc(
	env: ^engine_runtime.Environment,
	state: ^vm.VM,
	render: ^renderer.RendererObject,
) {
	services.Prepare_3D(&env.services, render)
	classes.Step(&env.classes, state.L, 1.0 / 60, phase = .Render_3D)
	services.Render_3D(&env.services, state.L, render, 1.0 / 60)
	k.Kine_Filament_RenderFrame(render.Filament, 1.0 / 60)
}

difference :: proc(a, b: Frame) -> f64 {
	sum := 0
	for i in 0 ..< WIDTH * HEIGHT {
		for c in 0 ..< 3 {sum += abs(int(a[i * 4 + c]) - int(b[i * 4 + c]))}
	}
	return f64(sum) / (WIDTH * HEIGHT * 3)
}

save :: proc(name: string, pixels: Frame) {
	directory := os.get_env("KINE_EFFECT_CAPTURE", context.temp_allocator)
	if directory == "" {return}
	out := strings.builder_make()
	defer strings.builder_destroy(&out)
	fmt.sbprintf(&out, "P6\n%d %d\n255\n", WIDTH, HEIGHT)
	for i in 0 ..< WIDTH * HEIGHT {strings.write_bytes(&out, pixels[i * 4:][:3])}
	assert(
		os.write_entire_file(fmt.tprintf("%s/engine-%s.ppm", directory, name), out.buf[:]) == nil,
	)
}

main :: proc() {
	cube := "build/ve-swap.cube"
	profile := "build/ve-lamp.ies"
	mask := "build/ve-cookie.tga"
	defer for path in ([?]string{cube, profile, mask}) {os.remove(path)}
	assert(
		os.write_entire_file(
			cube,
			transmute([]u8)string(
				"LUT_3D_SIZE 2\n0 0 0\n0 0 1\n0 1 0\n0 1 1\n1 0 0\n1 0 1\n1 1 0\n1 1 1\n",
			),
		) ==
		nil,
	)
	assert(
		os.write_entire_file(
			profile,
			transmute([]u8)string(
				"IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 5 1 1 2 0 0 0\n1 1 100\n0 10 20 30 90\n0\n0 0 1000 1000 0\n",
			),
		) ==
		nil,
	)
	tga: [18 + 8 * 8 * 3]u8
	tga[2] = 2; tga[12] = 8; tga[14] = 8; tga[16] = 24
	for i in 0 ..< 64 {
		if i % 8 < 4 {for c in 0 ..< 3 {tga[18 + i * 3 + c] = 255}}
	}
	assert(os.write_entire_file(mask, tga[:]) == nil)

	ctx := k.Kine_Filament_Create(WIDTH, HEIGHT)
	assert(ctx != nil, "Could not create an offscreen Filament renderer")
	defer k.Kine_Filament_Destroy(ctx)
	render := renderer.RendererObject {
		Filament = ctx,
	}
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm, &render)
	defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&env)}

	run(
		&script_vm,
		`
lighting = game:GetService("Lighting")
for _, effect in lighting:GetChildren() do
    if effect:IsA("LightingEffect") then effect.Enabled = false end
end
lighting.Clouds.Enabled = false
lighting.GlobalShadows = false
lighting.DynamicResolution = false
lighting.ClockTime = 12
function part(name, size, position, color)
    local p = Instance.new("Part", workspace)
    p.Name = name; p.Anchored = true; p.Size = size; p.Position = position; p.Color = color
    return p
end
floor = part("Floor", Vector3.new(200, 2, 200), Vector3.new(0, -1, 0), Color3.new(0.6, 0.6, 0.6))
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 8, 26), Vector3.new(0, 3, 0))
for index = 1, 9 do
    part("Row" .. index, Vector3.new(6, 20, 6), Vector3.new(index * 14 - 70, 10, -index * 40), Color3.new(0.7, 0.4, 0.3))
end

local night = Instance.new("NightSkyEffect")
assert(night:IsA("LightingEffect") and night.StarBrightness == 1 and math.abs(night.MoonPhase - 0.35) < 0.001)
night.MoonPhase = 7; assert(night.MoonPhase == 1)
night.Aurora = 2; assert(night:Clone().Aurora == 2)
night:Destroy()
local caustics = Instance.new("CausticsEffect")
caustics.WaterLevel = -25; assert(caustics.WaterLevel == -25)
caustics.Scale = 0; assert(caustics.Scale == 0.25)
assert(not pcall(function() caustics.Intensity = 0/0 end))
caustics:Destroy()
local scattering = Instance.new("EpipolarScatteringEffect")
assert(scattering.LineCount == 512 and scattering.SampleCount == 256 and scattering.StepCount == 64)
scattering.LineCount = 5; assert(scattering.LineCount == 32)
scattering.LineCount = 0; assert(scattering.LineCount == 0)
scattering.MaxDistance = 9000; assert(scattering.MaxDistance == 512)
scattering:Destroy()
local taa = Instance.new("TemporalAntiAliasingEffect")
assert(taa.Upscaling == 1); taa.Upscaling = 9; assert(taa.Upscaling == 3 and taa:Clone().Upscaling == 3)
taa:Destroy()
local lut = Instance.new("ColorLUTEffect")
assert(lut.LUT == "" and lut.Intensity == 1 and lut.LastError == "")
lut.LUT = "build/does-not-exist.cube"; assert(lut.LastError ~= "")
lut.LUT = "build/ve-swap.cube"; assert(lut.LastError == "", lut.LastError)
lut.LUT = "build/ve-cookie.tga"; assert(string.find(lut.LastError, "strip"))
lut:Destroy()
local settings = game:GetService("RenderSettings")
assert(settings.OcclusionCulling == "Default" and settings.AutomaticLOD == "Default")
settings.OcclusionCulling = "Off"; assert(settings.OcclusionCulling == "Off"); settings.OcclusionCulling = "Default"
settings.MobileOptimizations = "On"; assert(settings.MobileOptimizations == "On"); settings.MobileOptimizations = "Default"
assert(settings.LODPixelError == 0.75 and settings.SmallObjectPixels == 0.5)
assert(not pcall(function() settings.LODPixelError = -1 end))
local appearance = Instance.new("SurfaceAppearance")
assert(appearance.ClearCoat == 0 and appearance.Shading == Enum.MaterialShading.Standard)
appearance.Iridescence = 5; assert(appearance.Iridescence == 1)
appearance.Shading = Enum.MaterialShading.Eye
appearance.SubsurfaceColor = Color3.new(1, 0.5, 0.25)
local copy = appearance:Clone()
assert(copy.Shading == Enum.MaterialShading.Eye and copy.SubsurfaceColor == Color3.new(1, 0.5, 0.25))
copy:Destroy(); appearance:Destroy()
`,
	)

	expect_change :: proc(
		env: ^engine_runtime.Environment,
		state: ^vm.VM,
		render: ^renderer.RendererObject,
		name, on, off: string,
		minimum: f64,
	) {
		before := draw(env, state, render)
		defer delete(before)
		run(state, on)
		during := draw(env, state, render)
		defer delete(during)
		save(name, during)
		changed := difference(before, during)
		run(state, off)
		after := draw(env, state, render)
		defer delete(after)
		restored := difference(before, after)
		fmt.printfln("EFFECT %s changed=%.2f restored=%.2f", name, changed, restored)
		assert(changed > minimum, name)
		assert(restored < 0.5, name)
	}

	expect_change(&env, &script_vm, &render, "haze",
		`lighting.Atmosphere.Enabled = true; lighting.Atmosphere.Haze = 6; lighting.Atmosphere.Density = 0.6`,
		`lighting.Atmosphere.Enabled = false; lighting.Atmosphere.Haze = 0; lighting.Atmosphere.Density = 0.3`, 4)
	expect_change(&env, &script_vm, &render, "lut",
		`lut = Instance.new("ColorLUTEffect", lighting); lut.LUT = "build/ve-swap.cube"`,
		`lut:Destroy()`, 5)
	expect_change(&env, &script_vm, &render, "caustics",
		`caustics = Instance.new("CausticsEffect", lighting); caustics.WaterLevel = 10; caustics.Intensity = 1`,
		`caustics:Destroy()`, 1)

	rain: [2]f64
	for &amount, index in rain {
		if index == 1 {
			run(&script_vm, `roof = part("Roof", Vector3.new(80, 1, 60), Vector3.new(0, 40, 20), Color3.new(1, 1, 1))`)
		}
		dry := draw(&env, &script_vm, &render)
		defer delete(dry)
		run(&script_vm, `
weather = Instance.new("WeatherEffect", lighting)
weather.Wetness = 0; weather.Puddles = 0; weather.Rain = 1`)
		wet := draw(&env, &script_vm, &render)
		defer delete(wet)
		save(index == 0 ? "rain" : "rain-roof", wet)
		amount = difference(dry, wet)
		run(&script_vm, `weather:Destroy()`)
	}
	run(&script_vm, `roof:Destroy()`)
	fmt.printfln("RAIN open=%.2f roof=%.2f", rain[0], rain[1])
	assert(rain[0] > 1, "rain must be visible")
	assert(rain[1] < rain[0] * 0.6, "a roof above the view must block rain")

	run(&script_vm, `lighting.ClockTime = 7.5`)
	expect_change(&env, &script_vm, &render, "epipolar",
		`epipolar = Instance.new("EpipolarScatteringEffect", lighting); epipolar.Density = 0.02`,
		`epipolar:Destroy()`, 1)
	run(&script_vm, `lighting.ClockTime = 0; workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 8, 26), Vector3.new(0, 30, 0))`)
	expect_change(&env, &script_vm, &render, "night",
		`night = Instance.new("NightSkyEffect", lighting); night.Aurora = 1.5; night.StarDensity = 1`,
		`night:Destroy()`, 1)

	run(
		&script_vm,
		`
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 26, 12), Vector3.new(0, 0, 0))
lamp = part("Lamp", Vector3.new(0.2, 0.2, 0.2), Vector3.new(0, 14, 0), Color3.new(1, 1, 1))
light = Instance.new("SpotLight", lamp)
light.Face = Enum.NormalId.Bottom; light.Angle = 80; light.Range = 60; light.Brightness = 12
`,
	)
	expect_change(&env, &script_vm, &render, "cookie",
		`light.Cookie = "build/ve-cookie.tga"`, `light.Cookie = ""`, 1)
	expect_change(&env, &script_vm, &render, "ies",
		`light.IESProfile = "build/ve-lamp.ies"`,
		`assert(light.LastError == "", light.LastError); light.IESProfile = ""`, 1)

	run(
		&script_vm,
		`
light:Destroy(); lamp:Destroy()
lighting.ClockTime = 14
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 4, 9), Vector3.new(0, 3, 0))
ball = Instance.new("MeshPart", workspace)
ball.MeshId = "src/engine/assets/shapes/Ball.glb"
ball.Size = Vector3.new(6, 6, 6); ball.Position = Vector3.new(0, 3, 0); ball.Anchored = true
ball.Color = Color3.new(0.45, 0.2, 0.15)
look = Instance.new("SurfaceAppearance", ball)
`,
	)
	looks := [?][3]string {
		{"clearcoat", `look.ClearCoat = 1`, `look.ClearCoat = 0`},
		{"sheen", `look.SheenColor = Color3.new(1, 1, 1)`, `look.SheenColor = Color3.new(0, 0, 0)`},
		{"iridescence", `look.Iridescence = 1`, `look.Iridescence = 0`},
		{"subsurface", `look.Subsurface = 1`, `look.Subsurface = 0`},
		{"hair", `look.Shading = Enum.MaterialShading.Hair`, `look.Shading = Enum.MaterialShading.Standard`},
		{"eye", `look.Shading = Enum.MaterialShading.Eye`, `look.Shading = Enum.MaterialShading.Standard`},
	}
	for entry in looks {
		expect_change(&env, &script_vm, &render, entry[0], entry[1],
			strings.concatenate({`assert(look.LastError == "", look.LastError); `, entry[2]}, context.temp_allocator), 0.15)
	}
	run(
		&script_vm,
		`
look:Destroy(); ball:Destroy()
variant = Instance.new("MaterialVariant", workspace); variant.Name = "Look"
block = part("Block", Vector3.new(6, 6, 6), Vector3.new(0, 3, 0), Color3.new(0.6, 0.3, 0.2))
block.MaterialVariant = "Look"
`,
	)
	expect_change(&env, &script_vm, &render, "variant-iridescence",
		`variant.Iridescence = 1`, `assert(variant.LastError == "", variant.LastError); variant.Iridescence = 0`, 0.1)
	expect_change(&env, &script_vm, &render, "variant-subsurface",
		`variant.Subsurface = 1`, `assert(variant.LastError == "", variant.LastError); variant.Subsurface = 0`, 0.1)

	run(
		&script_vm,
		`
wall = part("Wall", Vector3.new(80, 60, 2), Vector3.new(0, 20, -8), Color3.new(0.5, 0.5, 0.5))
for index = 1, 200 do
    part("Hidden" .. index, Vector3.new(1, 1, 1), Vector3.new(index % 20 - 10, 1, -14 - index // 20 * 2), Color3.new(0.2, 0.8, 0.2))
end
`,
	)
	delete(draw(&env, &script_vm, &render))
	ok, err := vm.RunInternal(
		&script_vm,
		`
local culling = game:GetService("ProfilerService"):GetFrameStats(false).Culling
print("CULLING", culling.Chunks, culling.Occluded, culling.Occluders)
assert(culling.Occluded > 0, "parts behind a wall must be skipped")
`,
		"visual_effects_smoke",
	)
	assert(ok, err)
	fmt.println("VISUAL_EFFECTS_SMOKE_PASSED")
}
