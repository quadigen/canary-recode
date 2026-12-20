package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

WIDTH :: 320
HEIGHT :: 240

run :: proc(script_vm: ^vm.VM, source: string) {
	ok, err := vm.Run(script_vm, source, "surface_appearance_render_smoke")
	assert(ok, err)
}

write_rgb :: proc(path: string, color: [3]u8) {
	pixels: [18 + 4 * 4 * 3]u8
	pixels[2] = 2; pixels[12] = 4; pixels[14] = 4; pixels[16] = 24; pixels[17] = 32
	for y in 0 ..< 4 {
		for x in 0 ..< 4 {
			i := 18 + (y * 4 + x) * 3
			pixels[i] = color[2]; pixels[i + 1] = color[1]; pixels[i + 2] = color[0]
		}
	}
	assert(os.write_entire_file(path, pixels[:]) == nil)
}

write_alpha_split :: proc(path: string) {
	pixels: [18 + 64 * 64 * 4]u8
	pixels[2] = 2; pixels[12] = 64; pixels[14] = 64; pixels[16] = 32; pixels[17] = 8
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			i := 18 + (y * 64 + x) * 4
			pixels[i] = 0; pixels[i + 1] = 0; pixels[i + 2] = 255
			pixels[i + 3] = 255 if y >= 56 else 0
		}
	}
	assert(os.write_entire_file(path, pixels[:]) == nil)
}

draw :: proc(env: ^engine_runtime.Environment, state: ^vm.VM, render: ^renderer.RendererObject) {
	classes.Step(&env.classes, state.L, 1.0 / 60, phase = .Render_3D)
	services.Render_3D(&env.services, state.L, render, 1.0 / 60)
	k.Kine_Filament_SetSun(render.Filament, 0.4, 0.6, 1, 100000)
	k.Kine_Filament_RenderFrame(render.Filament, 1.0 / 60)
	time.sleep(16 * time.Millisecond)
}

Capture :: struct {
	center, left, right: [4]u8,
	samples:             [144][3]u8,
}

changed_pixels :: proc(a, b: Capture) -> int {
	count := 0
	for p, i in a.samples {
		difference := 0
		for value, channel in p {difference += abs(int(value) - int(b.samples[i][channel]))}
		if difference > 12 {count += 1}
	}
	fmt.println("Surface pixels changed beyond dithering:", count)
	return count
}

capture :: proc(
	env: ^engine_runtime.Environment,
	state: ^vm.VM,
	render: ^renderer.RendererObject,
) -> Capture {
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	at :: proc(pixels: []u8, x, y: int) -> [4]u8 {
		i := (y * WIDTH + x) * 4
		return {pixels[i], pixels[i + 1], pixels[i + 2], pixels[i + 3]}
	}
	for iteration in 0 ..< 600 {
		draw(env, state, render)
		for &p in pixels {p = 0}
		_ = k.Kine_Filament_ReadPixels(render.Filament, raw_data(pixels))
		pending := false
		for object in classes.Find_Class(&env.classes, "SurfaceAppearance").instances {
			if !object.destroyed && (cast(^classes.SurfaceAppearance)object).compile_job != nil {
				pending = true
				break
			}
		}
		mesh_ready := false
		for object in classes.Find_Class(&env.classes, "MeshPart").instances {
			if object.destroyed || object.name != "Subject" {continue}
			mesh_ready = (cast(^classes.MeshPart)object).native_mesh != nil
			break
		}
		center := at(pixels, WIDTH / 2, HEIGHT / 2)
		if iteration >= 2 && !pending && mesh_ready && center[3] != 0 {
			result := Capture {
				center = center,
				left   = at(pixels, 125, HEIGHT / 2),
				right  = at(pixels, 195, HEIGHT / 2),
			}
			for y in 0 ..< 12 {
				for x in 0 ..< 12 {
					p := at(pixels, 112 + x * 8, 72 + y * 8)
					result.samples[y * 12 + x] = {p[0], p[1], p[2]}
				}
			}
			fmt.println("Surface capture:", result.left, result.center, result.right)
			delete(pixels)
			return result
		}
	}
	panic("Timed out waiting for surface appearance preparation")
}

dominant :: proc(p: [4]u8, channel: int) -> bool {
	others := 0
	for i in 0 ..< 3 {
		if i != channel {others = max(others, int(p[i]))}
	}
	return int(p[channel]) > others + 30
}

main :: proc() {
	paths := [?]string {
		"build/sa-red.tga",
		"build/sa-green.tga",
		"build/sa-alpha.tga",
		"build/sa-black.tga",
		"build/sa-white.tga",
		"build/sa-normal.tga",
	}
	defer {
		for path in paths {os.remove(path)}
	}
	write_rgb(paths[0], {255, 0, 0})
	write_rgb(paths[1], {0, 255, 0})
	write_alpha_split(paths[2])
	write_rgb(paths[3], {0, 0, 0})
	write_rgb(paths[4], {255, 255, 255})
	write_rgb(paths[5], {220, 128, 220})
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
mesh = Instance.new("MeshPart", workspace)
mesh.Name = "Subject"
mesh.MeshId = "src/engine/assets/shapes/Block.glb"
mesh.Size = Vector3.new(4, 4, 4)
mesh.Anchored = true
appearance = Instance.new("SurfaceAppearance", mesh)
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 9)
for _, effect in game:GetService("Lighting"):GetChildren() do
    if effect:IsA("LightingEffect") then effect.Enabled = false end
end
appearance.AlphaMode = Enum.AlphaMode.Opaque
appearance.ColorMap = "build/sa-red.tga"
`,
	)
	red := capture(&env, &script_vm, &render)
	assert(dominant(red.center, 0), "color map did not render red")
	run(&script_vm, `appearance.ColorMap = "build/sa-green.tga"`)
	green := capture(&env, &script_vm, &render)
	assert(dominant(green.center, 1), "live color map replacement did not render green")
	run(
		&script_vm,
		`appearance.ColorMap = "build/sa-white.tga"; appearance.Color = Color3.new(0, 0, 1)`,
	)
	tinted := capture(&env, &script_vm, &render)
	assert(dominant(tinted.center, 2), "color tint did not multiply the color map")
	run(
		&script_vm,
		`
appearance.Color = Color3.new(1, 1, 1)
appearance.AlphaMode = Enum.AlphaMode.Overlay
appearance.ColorMap = "build/sa-alpha.tga"
mesh.Color = Color3.new(0, 0, 1)
`,
	)
	overlay := capture(&env, &script_vm, &render)
	assert(
		(dominant(overlay.left, 0) && dominant(overlay.right, 2)) ||
		(dominant(overlay.right, 0) && dominant(overlay.left, 2)),
		"overlay mode did not reveal the mesh color through transparent texels",
	)
	run(&script_vm, `
appearance.AlphaMode = Enum.AlphaMode.Transparency
mesh.Transparency = 0
`)
	masked := capture(&env, &script_vm, &render)
	run(
		&script_vm,
		`assert(appearance.Compiled, "masked shader not compiled: " .. appearance.LastError)`,
	)
	assert(
		(dominant(masked.left, 0) && !dominant(masked.right, 0)) ||
		(dominant(masked.right, 0) && !dominant(masked.left, 0)),
		"transparency mode cutout did not remove transparent texels",
	)
	run(&script_vm, `
mesh.Transparency = 0.5
appearance.AlphaMode = Enum.AlphaMode.Opaque
`)
	faded := capture(&env, &script_vm, &render)
	assert(
		int(faded.center[0]) < int(red.center[0]) - 20,
		"part transparency did not fade the opaque surface",
	)
	run(
		&script_vm,
		`
mesh.Transparency = 0
mesh.Color = Color3.new(1, 1, 1)
mesh.MeshId = "src/engine/assets/shapes/Ball.glb"
appearance.ColorMap = ""
appearance.RoughnessMap = "build/sa-black.tga"
`,
	)
	smooth := capture(&env, &script_vm, &render)
	assert(smooth.center[3] != 0)
	{
		vm.GetGlobal(script_vm.L, "appearance")
		app := cast(^classes.SurfaceAppearance)classes.Object_From_Argument(script_vm.L, -1)
		vm.Pop(script_vm.L)
		assert(app.maps_loaded[2], "roughness map did not load")
	}
	run(&script_vm, `appearance.MetalnessMap = "build/sa-white.tga"`)
	metal := capture(&env, &script_vm, &render)
	run(&script_vm, `appearance.MetalnessMap = "build/sa-black.tga"`)
	rough := capture(&env, &script_vm, &render)
	assert(
		int(rough.center[0]) > int(metal.center[0]) + 40,
		"metalness map did not affect shading",
	)
	run(&script_vm, `appearance.NormalMap = "build/sa-normal.tga"`)
	bumped := capture(&env, &script_vm, &render)
	assert(changed_pixels(bumped, rough) > 8, "normal map did not affect shading")
	run(
		&script_vm,
		`assert(appearance.Compiled and appearance.LastError == "", appearance.LastError)`,
	)
	run(
		&script_vm,
		`
appearance.NormalMap = ""
appearance.EmissiveMask = "build/sa-white.tga"
appearance.EmissiveTint = Color3.new(1, 0, 0)
appearance.EmissiveStrength = 0
`,
	)
	dark := capture(&env, &script_vm, &render)
	run(&script_vm, `appearance.EmissiveStrength = 4`)
	lit := capture(&env, &script_vm, &render)
	assert(int(lit.center[0]) > int(dark.center[0]) + 30, "emissive mask did not emit light")
	run(
		&script_vm,
		`assert(appearance.Compiled and appearance.LastError == "", appearance.LastError)`,
	)
	fmt.println("SURFACE_APPEARANCE_RENDER_SMOKE_PASSED")
}
