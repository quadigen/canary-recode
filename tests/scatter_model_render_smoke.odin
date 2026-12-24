package main

import k "../src/engine/bindings"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import classes "../src/engine/classes"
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
	ok, err := vm.Run(v, source, "scatter_model_render_smoke")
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

split: [2]f64

frame :: proc(app: ^App, capture := false) -> f64 {
	started := time.tick_now()
	services.Prepare_3D(&app.env.services, &app.view)
	prepared := f64(time.tick_since(started)) / f64(time.Millisecond)
	base := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginFrame(app.compositor)
	assert(base != nil)
	k.Kine_Skia_Surface_Clear(base, 10, 12, 15, 255)
	mark := time.tick_now()
	engine_runtime.Environment_Render_3D(&app.env, &app.v, 1.0 / 60.0)
	split[0] += f64(time.tick_since(mark)) / f64(time.Millisecond)
	mark = time.tick_now()
	k.Kine_Filament_RenderFrame(app.view.Filament, 1.0 / 60.0)
	split[1] += f64(time.tick_since(mark)) / f64(time.Millisecond)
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

forest :: proc(app: ^App) -> ^classes.ScatterModel {
	return cast(^classes.ScatterModel)classes.Find_Class(&app.env.classes, "ScatterModel").instances[0]
}

forest_busy :: proc(app: ^App) -> bool {
	model := forest(app)
	runtime := services.scatter_runtime(model)
	if len(model.cells) == 0 {return model.on_terrain}
	for _, cell in model.cells {if cell.queued {return true}}
	return len(runtime.jobs) > 0 || runtime.pending || runtime.seen != model.content_version
}

settle :: proc(app: ^App, label: string) {
	started := time.tick_now()
	frames, worst, total := 0, f64(0), f64(0)
	app.terrain.stream.refresh = true
	quiet := 0
	for quiet < 15 {
		tick := time.tick_now()
		_ = frame(app)
		cost := f64(time.tick_since(tick)) / f64(time.Millisecond)
		if frames > 3 {worst = max(worst, cost)}
		total += cost
		frames += 1
		quiet = 0 if busy(app.terrain) || forest_busy(app) else quiet + 1
		if time.tick_since(started) > 40 * time.Second {
			model := forest(app)
			runtime := services.scatter_runtime(model)
			queued := 0
			for _, cell in model.cells {if cell.queued {queued += 1}}
			fmt.println(
				"frames", frames, "average", total / f64(frames), "terrain refresh",
				app.terrain.stream.refresh, "queued", services.terrain_stream_queued(app.terrain),
				"far", len(app.terrain.stream.far.requests), "dirty",
				services.Terrain_Dirty_Queue_Depth(app.terrain), "batch", app.terrain.mesh_batch != nil,
				"cells", len(model.cells), queued, "jobs", len(runtime.jobs), "pending",
				runtime.pending, "seen", runtime.seen, model.content_version,
			)
			panic("scene did not settle")
		}
	}
	fmt.printfln(
		"%s: %.2fs frames=%d avg %.2fms worst %.2fms copies=%d items=%d",
		label,
		f64(time.tick_since(started)) / f64(time.Second),
		frames,
		total / f64(frames),
		worst,
		copies(app),
		services.Scatter_Draw_Item_Count(forest(app)),
	)
}

copies :: proc(app: ^App) -> int {
	total := 0
	for _, cell in forest(app).cells {total += len(cell.terrain) + len(cell.manual)}
	return total
}

steady :: proc(app: ^App, label: string) -> f64 {
	split = {}
	started := time.tick_now()
	for _ in 0 ..< 90 {_ = frame(app)}
	cost := f64(time.tick_since(started)) / f64(time.Millisecond) / 90
	stats: k.KineFilamentCullingStats
	k.Kine_Filament_GetCullingStats(app.view.Filament, &stats)
	fmt.printfln("%s: steady %.2fms per frame (submit %.2f render %.2f), %v", label, cost, split[0] / 90, split[1] / 90, stats)
	return cost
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
local forest = Instance.new("ScatterModel")
forest.Name = "Forest"
local function part(parent, shape, size, y, color, material, tilt)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Shape = shape
	p.Size = size
	p.CFrame = CFrame.new(0, y, 0) * (tilt or CFrame.new())
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end
local green, dark = Color3.fromRGB(48, 84, 42), Color3.fromRGB(36, 68, 38)
local bark = Color3.fromRGB(84, 62, 44)
local upright = CFrame.Angles(0, 0, math.rad(90))
local function conifer(name, height, color)
	local tree = Instance.new("Model")
	tree.Name = name
	part(tree, Enum.PartType.Cylinder, Vector3.new(height * 0.3, 1.8, 1.8), height * 0.15, bark, Enum.Material.Wood, upright)
	for i = 0, 2 do
		local width = height * (0.42 - i * 0.1)
		part(tree, Enum.PartType.Cone, Vector3.new(width, height * 0.42, width), height * (0.38 + i * 0.21), color, Enum.Material.Grass)
	end
	local far = Instance.new("Model")
	far.Name = "Far"
	part(far, Enum.PartType.Cone, Vector3.new(height * 0.38, height * 0.9, height * 0.38), height * 0.55, color, Enum.Material.Grass)
	far.Parent = tree
	tree.Parent = forest
end
conifer("Pine", 34, green)
conifer("Spruce", 46, dark)
conifer("Young", 22, green)
forest.OnTerrain = true
forest.Density = 14
forest.Clumping = 0.85
forest.MaxSlope = 42
forest.MinScale = 0.7
forest.MaxScale = 1.35
forest.RenderDistance = 0
forest.FarDistance = 350
forest.Parent = workspace
local score, sx, sz, sh = -math.huge, 0, 0, 0
for x = -6000, 6000, 200 do
	for z = -6000, 6000, 200 do
		local h = terrain:GetStreamHeight(x, z)
		if h > 70 and h < 170 then
			local total = -math.max(terrain:GetStreamHeight(x + 300, z), h) * 4
			for d = 900, 3300, 300 do
				for s = -600, 600, 300 do total += terrain:GetStreamHeight(x + d, z + s) / 12 end
			end
			if total > score then score, sx, sz, sh = total, x, z, h end
		end
	end
end
_G.eye = Vector3.new(sx, sh + 70, sz)
camera.CFrame = CFrame.lookAt(_G.eye, _G.eye + Vector3.new(1, -0.02, 0))
`,
	)
	assert(os.is_directory("build"))
	settle(app, "bare terrain")
	bare := steady(app, "bare terrain")
	save(app, "build/scatter_bare.png")
	plain := make([][4]u8, len(app.pixels))
	defer delete(plain)
	copy(plain, app.pixels)

	run(&app.v, `workspace.Forest.RenderDistance = 6000`)
	settle(app, "forest")
	save(app, "build/scatter_forest.png")
	with_trees := steady(app, "forest")
	fmt.printfln("forest adds %.2fms per frame", with_trees - bare)
	changed := difference(plain, app.pixels)
	fmt.printfln("trees cover %d of %d pixels", changed, WIDTH * HEIGHT)
	assert(changed > WIDTH * HEIGHT / 50, "the forest must be visible")
	assert(copies(app) > 10000)

	run(
		&app.v,
		`local terrain = game:GetService("Terrain")
local forest = workspace.Forest
local most, at = -1, nil
for x = -3000, 3000, 300 do
	for z = -3000, 3000, 300 do
		local h = terrain:GetStreamHeight(x, z)
		if h > 55 and h < 220 then
			local spot = Vector3.new(x, h, z)
			local count = #forest:FindInstances(spot, 180) + #forest:FindInstances(spot + Vector3.new(300, 0, 0), 180)
			if count > most then most, at = count, spot end
		end
	end
end
_G.grove = at
workspace.CurrentCamera.CFrame = CFrame.lookAt(at + Vector3.new(-120, 90, 0), at + Vector3.new(400, 0, 0))`,
	)
	settle(app, "grove")
	save(app, "build/scatter_grove.png")
	run(
		&app.v,
		`local forest = workspace.Forest
forest.Density = 80
forest.Clumping = 0.6
forest.ShadowDistance = 400`,
	)
	settle(app, "dense")
	save(app, "build/scatter_dense.png")
	_ = steady(app, "dense")
	worst, total := f64(0), f64(0)
	for step in 0 ..< 240 {
		camera := services.terrain_camera(&app.view)
		camera.CFrame.x += 12
		tick := time.tick_now()
		_ = frame(app)
		cost := f64(time.tick_since(tick)) / f64(time.Millisecond)
		worst = max(worst, cost)
		total += cost
	}
	fmt.printfln("moving 720 studs/s: avg %.2fms worst %.2fms copies=%d", total / 240, worst, copies(app))
	run(&app.v, `workspace.Forest.RenderDistance = 0`)
	worst, total = 0, 0
	for step in 0 ..< 240 {
		camera := services.terrain_camera(&app.view)
		camera.CFrame.x -= 12
		tick := time.tick_now()
		_ = frame(app)
		cost := f64(time.tick_since(tick)) / f64(time.Millisecond)
		worst = max(worst, cost)
		total += cost
	}
	fmt.printfln("same trip without trees: avg %.2fms worst %.2fms", total / 240, worst)

	run(&app.v, `workspace.Forest:Destroy()`)
	_ = frame(app)
	_ = frame(app)
	save(app, "build/scatter_removed.png")
	fmt.println("SCATTER_MODEL_RENDER_SMOKE_PASSED")
}
