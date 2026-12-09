package main

import k "../src/engine/bindings"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

WIDTH :: 320
HEIGHT :: 240

capture :: proc(
	env: ^runtime.Environment,
	v: ^vm.VM,
	view: ^renderer.RendererObject,
) -> (
	center, outside, corner: [3]i32,
) {
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	defer delete(pixels)
	center_offset :: ((HEIGHT / 2) * WIDTH + WIDTH / 2) * 4
	rendered := 0
	ready := false
	for _ in 0 ..< 150 {
		services.Prepare_3D(&env.services, view)
		runtime.Environment_Render_3D(env, v, 1.0 / 60.0)
		k.Kine_Filament_RenderFrame(view.Filament, 1.0 / 60.0)
		stats: k.KineFilamentPassStats
		k.Kine_Filament_GetPassStats(view.Filament, &stats)
		if stats.world > 0 {rendered += 1}
		pixels[center_offset + 3] = 0
		_ = k.Kine_Filament_ReadPixels(view.Filament, &pixels[0])
		if rendered >= 3 && pixels[center_offset + 3] != 0 {
			ready = true
			break
		}
		time.sleep(5 * time.Millisecond)
	}
	assert(ready, "offscreen render returned no pixels")
	for x_offset in -3 ..= 3 {
		for y_offset in -3 ..= 3 {
			offset := ((HEIGHT / 2 + y_offset) * WIDTH + WIDTH / 2 + x_offset) * 4
			for channel in 0 ..< 3 {
				center[channel] += i32(pixels[offset + channel])
				outside[channel] += i32(pixels[offset + 100 * 4 + channel])
				corner[channel] += i32(pixels[offset + (WIDTH * 108 + 140) * 4 + channel])
			}
		}
	}
	return center / 49, outside / 49, corner / 49
}

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(v, source, "water_compartment_render_smoke")
	assert(ok, err)
}

main :: proc() {
	filament := k.Kine_Filament_Create(WIDTH, HEIGHT)
	assert(filament != nil)
	defer k.Kine_Filament_Destroy(filament)
	view := renderer.RendererObject {
		Filament        = filament,
		HasViewportRect = true,
		ViewportRect    = {0, 0, WIDTH, HEIGHT},
	}
	v := vm.New()
	env: runtime.Environment
	runtime.Environment_Init(&env, &v, &view)
	defer {vm.Close(&v); runtime.Environment_Destroy(&env)}
	run(
		&v,
		`
workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 14, 8), Vector3.zero)
for _, effect in game:GetService("Lighting"):GetChildren() do
    if effect:IsA("LightingEffect") then effect.Enabled = false end
end
local water = Instance.new("Water", workspace)
water.Strength = 0
water.FoamAmount = 0
local floor = Instance.new("Part", workspace)
floor.Anchored = true
floor.Color = Color3.new(0.9, 0.08, 0.02)
floor.Size = Vector3.new(70, 1, 70)
floor.CFrame = CFrame.new(0, -3, 0)
local pool = Instance.new("Part", workspace)
pool.Anchored = true
pool.Material = Enum.Material.Water
pool.Color = Color3.new(0.05, 0.25, 0.8)
pool.Size = Vector3.new(60, 4, 60)
pool.CFrame = CFrame.new(0, -2, 0)
local hull = Instance.new("Part", workspace)
hull.Anchored = true
hull.Transparency = 1
hull.CFrame = CFrame.new(0, -1, 0) * CFrame.Angles(0, math.pi / 4, 0)
cabin = Instance.new("WaterCompartment", hull)
cabin.Size = Vector3.new(6, 4, 6)
`,
	)
	sealed, sealed_outside, _ := capture(&env, &v, &view)
	run(&v, `cabin.Sealed = false`)
	flooded, flooded_outside, _ := capture(&env, &v, &view)
	fmt.println(
		"Water surface center and outside:",
		sealed,
		sealed_outside,
		flooded,
		flooded_outside,
	)
	assert(sealed[0] > flooded[0] + 25, "sealed compartment did not reveal the red floor")
	for channel in 0 ..< 3 {
		assert(
			abs(sealed_outside[channel] - flooded_outside[channel]) <= 5,
			"sealing changed water outside the cabin",
		)
	}

	run(
		&v,
		`
cabin.Parent.CFrame = CFrame.new(0, -1, 0)
cabin.MeshId = "tests/fixtures/water_compartment_l.ply"
cabin.Sealed = true
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(-1.5, 14, 9.5), Vector3.new(-1.5, 0, 1.5))
`,
	)
	mesh_interior, _, _ := capture(&env, &v, &view)
	run(
		&v,
		`
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(1.5, 14, 9.5), Vector3.new(1.5, 0, 1.5))
`,
	)
	mesh_notch, _, _ := capture(&env, &v, &view)
	fmt.println("Mesh water surface interior and notch:", mesh_interior, mesh_notch)
	assert(mesh_interior[0] > mesh_notch[0] + 25, "water did not follow the concave mesh")

	run(
		&v,
		`
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(-1.5, -0.7, 1.5), Vector3.new(-1.5, -2.6, 1.2))
`,
	)
	camera_dry, _, dry_edge := capture(&env, &v, &view)
	run(&v, `cabin.Sealed = false`)
	camera_wet, _, wet_edge := capture(&env, &v, &view)
	fmt.println(
		"Dry and underwater camera center and corner:",
		camera_dry,
		dry_edge,
		camera_wet,
		wet_edge,
	)
	assert(
		camera_dry[0] > camera_wet[0] + 25 &&
		camera_wet[2] * camera_dry[0] > camera_dry[2] * camera_wet[0] * 2,
		"camera did not tint after flooding the mesh cabin",
	)
	assert(
		dry_edge[0] - wet_edge[0] > camera_dry[0] - camera_wet[0] + 8,
		"underwater vignette did not darken the corner",
	)
	run(&v, `cabin.Sealed = true`)
	camera_resealed, _, _ := capture(&env, &v, &view)
	for channel in 0 ..< 3 {
		assert(
			abs(camera_resealed[channel] - camera_dry[channel]) <= 5,
			"camera effect persisted in the dry cabin",
		)
	}
	fmt.println("WATER_COMPARTMENT_RENDER_SMOKE_PASSED")
}
