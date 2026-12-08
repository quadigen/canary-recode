package main


import k "../src/engine/bindings"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(v, source, "workspace_static_cache_smoke")
	assert(ok, err)
}

render :: proc(env: ^runtime.Environment, v: ^vm.VM) {
	ctx := env.renderer.Filament
	comp := cast(^k.KineVulkanCompositor)k.Kine_Filament_GetVulkanCompositor(ctx)
	services.Prepare_3D(&env.services, env.renderer)
	base := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginFrame(comp)
	assert(base != nil)
	k.Kine_Skia_Surface_Clear(base, 0, 0, 0, 255)
	runtime.Environment_Render_2D(env, v, base, 320, 240, 1.0 / 60)
	runtime.Environment_Render_3D(env, v, 1.0 / 60)
	k.Kine_Filament_RenderFrame(ctx, 1.0 / 60)
	overlay := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginOverlay(comp)
	assert(overlay != nil)
	runtime.Environment_Render_Overlay(env, v, overlay, 320, 240, 1.0 / 60)
	assert(k.Kine_VulkanCompositor_EndFrame(comp) != 0)
}

has_item_with_color :: proc(ws: ^services.Workspace, r, g, b: f32) -> bool {
	for item in services.Workspace_Draw_Items(ws) {
		if math.abs(item.r - r) < 1e-4 &&
		   math.abs(item.g - g) < 1e-4 &&
		   math.abs(item.b - b) < 1e-4 {
			return true
		}
	}
	return false
}

has_item_at :: proc(ws: ^services.Workspace, x, y, z: f64) -> bool {
	for item in services.Workspace_Draw_Items(ws) {
		p := item.worldPosition
		if math.abs(p[0] - x) < 1e-3 && math.abs(p[1] - y) < 1e-3 && math.abs(p[2] - z) < 1e-3 {
			return true
		}
	}
	return false
}

main :: proc() {
	assert(sdl.Init({.VIDEO}))
	defer sdl.Quit()
	window := sdl.CreateWindow(
		"Workspace static cache",
		320,
		240,
		sdl.WINDOW_VULKAN | sdl.WINDOW_HIDDEN,
	)
	assert(window != nil)
	defer sdl.DestroyWindow(window)
	window_id := u32(sdl.GetWindowID(window))
	assert(native_compositor.Register_Swapchain(window_id))
	ctx := k.Kine_Filament_CreateForVulkanCompositorWindow(window, 320, 240)
	native_compositor.Unregister_Swapchain(window_id)
	assert(ctx != nil)
	defer k.Kine_Filament_Destroy(ctx)
	view := renderer.RendererObject {
		Filament        = ctx,
		HasViewportRect = true,
		ViewportRect    = {0, 0, 320, 240},
	}
	v := vm.New()
	env: runtime.Environment
	runtime.Environment_Init(&env, &v, &view)
	defer {vm.Close(&v); runtime.Environment_Destroy(&env)}

	run(
		&v,
		`
workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 30, 60), Vector3.zero)
model = Instance.new("Model", workspace)
other = Instance.new("Model", workspace)
parts = {}
for i = 1, 40 do
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = Vector3.new(2, 2, 2)
	p.Color = Color3.new(0.1, 0.2, 0.3)
	p.CFrame = CFrame.new((i % 8) * 3 - 12, 1, math.floor(i / 8) * 3 - 6)
	p.Parent = model
	parts[i] = p
end
loose = Instance.new("Part", workspace)
loose.Anchored = false
loose.Position = Vector3.new(0, 10, 0)
loose.Color = Color3.new(0.9, 0.1, 0.1)
`,
	)
	ws := cast(^services.Workspace)services.Ensure_Service(&env.services, "Workspace")


	render(&env, &v)
	render(&env, &v)
	rebuilds := ws.cache_rebuilds
	refreshes := ws.cache_refreshes
	count := services.Workspace_Draw_Item_Count(ws)
	assert(count > 0)
	for _ in 0 ..< 3 {render(&env, &v)}
	assert(ws.cache_rebuilds == rebuilds, "unchanged frames rebuilt the static cache")
	assert(services.Workspace_Draw_Item_Count(ws) == count)


	run(&v, `parts[1].Color = Color3.new(0.25, 0.5, 0.75)`)
	render(&env, &v)
	assert(ws.cache_rebuilds == rebuilds, "a Color edit rebuilt the whole cache")
	assert(ws.cache_refreshes > refreshes, "a Color edit did not refresh the part")
	assert(has_item_with_color(ws, 0.25, 0.5, 0.75), "cached part kept its old color")

	run(&v, `parts[2].CFrame = CFrame.new(5, 7, 1)`)
	render(&env, &v)
	assert(ws.cache_rebuilds == rebuilds)
	assert(has_item_at(ws, 5, 7, 1), "cached part kept its old CFrame")

	run(&v, `model:PivotTo(model:GetPivot() * CFrame.new(0, 3, 0))`)
	render(&env, &v)
	assert(ws.cache_rebuilds == rebuilds, "PivotTo rebuilt the whole cache")
	assert(has_item_at(ws, 5, 10, 1), "PivotTo did not move cached parts")


	run(&v, `parts[3].Anchored = false`)
	render(&env, &v)
	assert(ws.cache_rebuilds > rebuilds, "un-anchoring a cached part did not rebuild")
	rebuilds = ws.cache_rebuilds
	run(&v, `parts[4]:Destroy()`)
	render(&env, &v)
	assert(ws.cache_rebuilds > rebuilds, "destroying a cached part did not rebuild")


	services.Workspace_Verify_Static_Cache = true
	edits := []string {
		`parts[5].Size = Vector3.new(4, 1, 4)`,
		`parts[6].Transparency = 1`,
		`parts[6].Transparency = 0`,
		`parts[7].Material = Enum.Material.Neon`,
		`parts[8].TopSurface = Enum.SurfaceType.Studs`,
		`parts[9].Shape = Enum.PartType.Ball`,
		`parts[10].CastShadow = false`,
		`parts[11].Position = Vector3.new(2000, 0, 0)`,
		`parts[12].Parent = other`,
		`other:PivotTo(CFrame.new(0, 0, 5))`,
		`parts[3].Anchored = true`,
		`Instance.new("SpecialMesh", parts[13]).MeshType = Enum.MeshType.Sphere`,
		`parts[14].MaterialVariant = "Missing"`,
		`loose.Color = Color3.new(0, 1, 0)`,
		`model:ScaleTo(1.5)`,
		`parts[15]:Destroy()`,
		`model.Parent = nil`,
		`model.Parent = workspace`,
	}
	for edit in edits {
		run(&v, edit)
		render(&env, &v)
		render(&env, &v)
	}
	services.Workspace_Verify_Static_Cache = false
	fmt.println("WORKSPACE_STATIC_CACHE_SMOKE_PASSED")
}
