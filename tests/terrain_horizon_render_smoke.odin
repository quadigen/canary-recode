package main

import k "../src/engine/bindings"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"
import image "vendor:stb/image"

WIDTH :: 1280
HEIGHT :: 720

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.Run(v, source, "terrain_horizon_render_smoke")
	assert(ok, err)
}

App :: struct {
	env:        engine_runtime.Environment,
	v:          vm.VM,
	view:       renderer.RendererObject,
	compositor: ^k.KineVulkanCompositor,
	terrain:    ^services.Terrain,
	pixels:     [][4]u8,
}

frame :: proc(app: ^App, capture := false) -> f64 {
	started := time.tick_now()
	services.Prepare_3D(&app.env.services, &app.view)
	prepared := f64(time.tick_since(started)) / f64(time.Millisecond)
	base := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginFrame(app.compositor)
	assert(base != nil)
	k.Kine_Skia_Surface_Clear(base, 10, 12, 15, 255)
	engine_runtime.Environment_Render_3D(&app.env, &app.v, 1.0 / 60.0)
	k.Kine_Filament_RenderFrame(app.view.Filament, 1.0 / 60.0)
	overlay := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginOverlay(app.compositor)
	assert(overlay != nil)
	if capture {
		assert(
			k.Kine_Skia_Surface_ReadPixels(
				overlay,
				0,
				0,
				WIDTH,
				HEIGHT,
				raw_data(app.pixels),
				WIDTH * 4,
			) !=
			0,
		)
		for &pixel in app.pixels {pixel[3] = 255}
	}
	assert(k.Kine_VulkanCompositor_EndFrame(app.compositor) != 0)
	return prepared
}

busy :: proc(terrain: ^services.Terrain) -> bool {
	return(
		terrain.stream.refresh ||
		services.terrain_stream_queued(terrain) > 0 ||
		len(terrain.stream.far.requests) > 0 ||
		services.Terrain_Dirty_Queue_Depth(terrain) > 0 ||
		terrain.mesh_batch != nil \
	)
}

settle :: proc(app: ^App, label: string) {
	started := time.tick_now()
	frames, worst, total := 0, f64(0), f64(0)
	horizon := f64(-1)
	app.terrain.stream.refresh = true
	for {
		cost := frame(app)
		worst = max(worst, cost)
		total += cost
		frames += 1
		elapsed := f64(time.tick_since(started)) / f64(time.Second)
		if horizon < 0 && len(app.terrain.stream.far.selected) > 0 {horizon = elapsed}
		if frames > 4 && !busy(app.terrain) {break}
		assert(elapsed < 120, "terrain did not settle")
	}
	for _ in 0 ..< 4 {_ = frame(app)}
	voxels, tiles := 0, 0
	for key in app.terrain.stream.far.selected {
		if key.level < 0 {voxels += 1} else {tiles += 1}
	}
	fmt.printfln(
		"%s: horizon %.2fs full %.2fs frames=%d prepare avg %.2fms worst %.2fms | voxel regions=%d far tiles=%d draws=%d chunks=%d cells=%dM uploads=%dMB",
		label,
		horizon,
		f64(time.tick_since(started)) / f64(time.Second),
		frames,
		total / f64(frames),
		worst,
		voxels,
		tiles,
		services.Terrain_Draw_Item_Count(app.terrain),
		len(app.terrain.chunks),
		services.Terrain_Cell_Count(app.terrain) / 1000000,
		app.terrain.frame_work.upload_bytes / (1024 * 1024),
	)
	phase(app)
}

phase :: proc(app: ^App) {
	stats: k.KineFilamentCullingStats
	k.Kine_Filament_GetCullingStats(app.view.Filament, &stats)
	fmt.printfln("   culling: %v", stats)
}

save :: proc(app: ^App, name: cstring) {
	_ = frame(app, true)
	assert(image.write_png(name, WIDTH, HEIGHT, 4, raw_data(app.pixels), WIDTH * 4) != 0)
}

difference :: proc(a, b: [][4]u8) -> int {
	count := 0
	for pixel, index in a {
		other := b[index]
		delta := 0
		for c in 0 ..< 3 {delta += abs(int(pixel[c]) - int(other[c]))}
		if delta > 24 {count += 1}
	}
	return count
}

main :: proc() {
	assert(sdl.Init({.VIDEO}))
	defer sdl.Quit()
	window := sdl.CreateWindow("Horizon", WIDTH, HEIGHT, sdl.WINDOW_VULKAN | sdl.WINDOW_HIDDEN)
	assert(window != nil)
	defer sdl.DestroyWindow(window)
	window_id := u32(sdl.GetWindowID(window))
	assert(native_compositor.Register_Swapchain(window_id))
	defer native_compositor.Unregister_Swapchain(window_id)
	ctx := k.Kine_Filament_CreateForVulkanCompositorWindow(window, WIDTH, HEIGHT)
	assert(ctx != nil)
	defer k.Kine_Filament_Destroy(ctx)
	app := new(App)
	defer free(app)
	app.compositor = cast(^k.KineVulkanCompositor)k.Kine_Filament_GetVulkanCompositor(ctx)
	app.view = renderer.RendererObject {
		Filament        = ctx,
		HasViewportRect = true,
		ViewportRect    = {0, 0, WIDTH, HEIGHT},
	}
	app.pixels = make([][4]u8, WIDTH * HEIGHT)
	defer delete(app.pixels)
	app.v = vm.New()
	engine_runtime.Environment_Init(&app.env, &app.v, &app.view)
	defer {vm.Close(&app.v); engine_runtime.Environment_Destroy(&app.env)}
	app.terrain = cast(^services.Terrain)services.Ensure_Service(&app.env.services, "Terrain")

	run(
		&app.v,
		`
local lighting = game:GetService("Lighting")
lighting.DynamicResolution = false
local terrain = game:GetService("Terrain")
terrain:StartStreaming({seed = 12, viewDistance = 8192, mountainHeight = 620, featureScale = 0.4, maxY = 1100})
local camera = workspace.CurrentCamera
camera.CameraType = Enum.CameraType.Scriptable
camera.FieldOfView = 60
local best, bx, bz = -math.huge, 0, 0
for x = -3000, 3000, 100 do
	for z = -3000, 3000, 100 do
		local h = terrain:GetStreamHeight(x, z)
		if h > best then best, bx, bz = h, x, z end
	end
end
_G.eye = Vector3.new(bx, best + 30, bz)
camera.CFrame = CFrame.lookAt(_G.eye, _G.eye + Vector3.new(1, -0.12, 0.4))
`,
	)
	assert(os.is_directory("build"))
	settle(app, "start")
	assert(app.terrain.renderer.ActiveCamera != nil)
	save(app, "build/terrain_horizon.png")
	draws := services.Terrain_Draw_Item_Count(app.terrain)
	assert(draws > 100 && draws < 4000, fmt.tprintf("unexpected draw count %d", draws))
	with_horizon := make([][4]u8, len(app.pixels))
	defer delete(with_horizon)
	copy(with_horizon, app.pixels)

	run(
		&app.v,
		`local c = workspace.CurrentCamera
c.CFrame = CFrame.lookAt(_G.eye, _G.eye + Vector3.new(-0.3, -0.35, -1))`,
	)
	settle(app, "turn")
	save(app, "build/terrain_horizon_down.png")

	run(
		&app.v,
		`local c = workspace.CurrentCamera
c.CFrame = CFrame.lookAt(_G.eye + Vector3.new(700, 150, 280), _G.eye + Vector3.new(1700, 0, 680))`,
	)
	settle(app, "travel")

	run(
		&app.v,
		`local terrain = game:GetService("Terrain")
local score, sx, sz, sh = -math.huge, 0, 0, 0
for x = -6000, 6000, 200 do
	for z = -6000, 6000, 200 do
		local h = terrain:GetStreamHeight(x, z)
		if h > 70 and h < 150 then
			local total = -math.max(terrain:GetStreamHeight(x + 300, z), h) * 4
			for d = 900, 3300, 300 do
				for s = -600, 600, 300 do total += terrain:GetStreamHeight(x + d, z + s) / 12 end
			end
			if total > score then score, sx, sz, sh = total, x, z, h end
		end
	end
end
local eye = Vector3.new(sx, sh + 45, sz)
workspace.CurrentCamera.CFrame = CFrame.lookAt(eye, eye + Vector3.new(1, 0.03, 0))`,
	)
	settle(app, "valley")
	save(app, "build/terrain_horizon_valley.png")

	run(
		&app.v,
		`game:GetService("Terrain").ViewDistance = 0
local c = workspace.CurrentCamera
c.CFrame = CFrame.lookAt(_G.eye, _G.eye + Vector3.new(1, -0.12, 0.4))`,
	)
	settle(app, "near only")
	save(app, "build/terrain_near_only.png")
	changed := difference(with_horizon, app.pixels)
	fmt.printfln("horizon covers %d of %d pixels", changed, WIDTH * HEIGHT)
	assert(changed > WIDTH * HEIGHT / 20, "the horizon must be visible past the voxel radius")

	run(&app.v, `game:GetService("Terrain"):Clear()`)
	_ = frame(app)
	assert(services.Terrain_Draw_Item_Count(app.terrain) == 0)
	fmt.println("TERRAIN_HORIZON_RENDER_SMOKE_PASSED")
}
