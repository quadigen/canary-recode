package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import sdl3 "vendor:sdl3"

W :: 480
H :: 320

SCENE :: `
workspace.Dimension = Enum.Dimension.D2
local reference, view = ...
local world = Instance.new("World2D", workspace)
local camera = Instance.new("Camera2D", world)
camera.Position = UDim2.fromOffset(240, 160)
local random = Random.new(7)
_G.sprites = {}
local function sprite(parent, x, y, w, h, image)
	local s = Instance.new("Sprite2D")
	s.Position = UDim2.fromOffset(x, y)
	s.Size = UDim2.fromOffset(w, h)
	s.Image = image
	s.Parent = parent
	table.insert(_G.sprites, s)
	return s
end
for i = 1, 260 do
	local s = sprite(world, random:NextNumber(-60, 520), random:NextNumber(-60, 360),
		random:NextNumber(4, 60), random:NextNumber(4, 60), _G.images[i % 3 + 1])
	if i % 2 == 0 then s.Rotation = random:NextNumber(0, 360) end
	if i % 3 == 0 then s.ImageColor3 = Color3.new(random:NextNumber(), random:NextNumber(), random:NextNumber()) end
	if i % 5 == 0 then s.ImageTransparency = random:NextNumber(0, 0.9) end
	if i % 7 == 0 then s.ResampleMode = Enum.ResampleMode.Nearest end
	if i % 11 == 0 then s.FrameGrid = Vector2.new(2, 2) s.Frame = i % 4 end
	if i % 13 == 0 then s.BackgroundTransparency = 0.5 end
	if i % 17 == 0 then s.ZIndex = 3 end
end
for i = 1, 12 do
	local part = Instance.new("Part2D")
	part.Anchored = true
	part.Position = UDim2.fromOffset(i * 36, 150)
	part.Size = UDim2.fromOffset(30, 30)
	part.Rotation = i * 15
	part.BackgroundTransparency = i % 2
	part.ClipsDescendants = i % 3 == 0
	part.Parent = world
	sprite(part, 10, -8, 30, 24, _G.images[i % 3 + 1])
end
_G.show = function(reference, view)
	for _, s in _G.sprites do
		local marker = s:FindFirstChild("Marker")
		if reference and not marker then
			local folder = Instance.new("Folder")
			folder.Name = "Marker"
			folder.Parent = s
		elseif marker and not reference then
			marker:Destroy()
		end
	end
	camera.Zoom = if view == 0 then 1 elseif view == 1 then 1.7 else 0.45
	camera.Rotation = if view == 0 then 0 else 33 * view
end
`

v: vm.VM
e: runtime.Environment
r: renderer.RendererObject

run :: proc(source: string) {
	ok, err := vm.Run(&v, source, "world2d_batch_smoke")
	if !ok {fmt.eprintln(err); panic("2D batch smoke failed")}
}

capture :: proc(s: ^renderer.Skia_Surface, reference: bool, view: int) -> []u8 {
	run(fmt.tprintf("_G.show(%v, %d)", reference, view))
	r.SkiaSurface = s
	kineffi.Kine_Skia_Surface_Clear(s, 20, 30, 40, 255)
	runtime.Environment_Render_2D(&e, &v, s, W, H, 0)
	kineffi.Kine_Skia_Surface_Flush(s)
	pixels := make([]u8, W * H * 4)
	assert(kineffi.Kine_Skia_Surface_ReadPixels(s, 0, 0, W, H, raw_data(pixels), W * 4) != 0)
	return pixels
}

save :: proc(name: string, pixels: []u8) {
	folder := os.get_env("KINE_2D_SHOTS", context.temp_allocator)
	if folder == "" {return}
	header := fmt.tprintf("P6\n%d %d\n255\n", W, H)
	data := make([dynamic]u8, context.temp_allocator)
	append(&data, header)
	for i in 0 ..< W * H {append(&data, pixels[i * 4], pixels[i * 4 + 1], pixels[i * 4 + 2])}
	_ = os.write_entire_file(fmt.tprintf("%s/%s.ppm", folder, name), data[:])
}

compare :: proc(name: string, fast, reference: []u8) {
	total, worst, off := 0, 0, 0
	for i in 0 ..< W * H {
		difference := 0
		for c in 0 ..< 3 {difference = max(difference, abs(int(fast[i * 4 + c]) - int(reference[i * 4 + c])))}
		total += difference
		worst = max(worst, difference)
		if difference > 24 {off += 1}
	}
	fmt.printfln("%s: mean %.4f worst %d pixels over 24: %d", name, f64(total) / (W * H), worst, off)
	save(fmt.tprintf("%s-fast", name), fast)
	save(fmt.tprintf("%s-reference", name), reference)
	assert(f64(total) / (W * H) < 0.35 && off < W * H / 500, "fast sprites do not match the reference")
}

main :: proc() {
	v = vm.New()
	runtime.Environment_Init(&e, &v, &r)
	for i in 0 ..< 3 {
		SIZE :: 32
		pixels: [54 + SIZE * SIZE * 4]u8
		put :: proc(b: []u8, at: int, value: u32) {for k in 0 ..< 4 {b[at + k] = u8(value >> uint(k * 8))}}
		pixels[0], pixels[1] = 'B', 'M'
		put(pixels[:], 2, len(pixels))
		put(pixels[:], 10, 54)
		put(pixels[:], 14, 40)
		put(pixels[:], 18, SIZE)
		put(pixels[:], 22, SIZE)
		pixels[26], pixels[28] = 1, 32
		for y in 0 ..< SIZE {for x in 0 ..< SIZE {
				at := 54 + (y * SIZE + x) * 4
				pixels[at], pixels[at + 1], pixels[at + 2] = u8(80 + i * 80), u8(60 + x * 5), u8(60 + y * 5)
				pixels[at + 3] = 255
			}}
		uri := classes.ImageLabel_Register_Runtime_Image(
			fmt.tprintf("%sbatch%d", classes.RUNTIME_IMAGE_PREFIX, i),
			string(pixels[:]),
		)
		run(fmt.tprintf("_G.images = _G.images or {{}} table.insert(_G.images, %q)", uri))
	}
	run(SCENE)

	s := kineffi.Kine_Skia_Surface_Create(W, H)
	for view in 0 ..< 3 {
		compare(fmt.tprintf("cpu-%d", view), capture(s, false, view), capture(s, true, view))
	}

	before := capture(s, false, 0)
	run(`
local copies = {}
for i, image in _G.images do
	copies[i] = Instance.new("Sprite2D")
	copies[i].Image = image
end
for _, copy in copies do copy:Destroy() end
`)
	after := capture(s, false, 0)
	assert(string(before) == string(after), "destroying a sprite changed others that share its image")

	if len(os.args) > 1 && os.args[1] == "vulkan" {
		assert(sdl3.Init({.VIDEO, .EVENTS}))
		window := sdl3.CreateWindow("world2d batch smoke", W, H, sdl3.WINDOW_VULKAN | sdl3.WINDOW_HIDDEN)
		assert(window != nil)
		id := u32(sdl3.GetWindowID(window))
		assert(native_compositor.register_swapchain(id, true))
		filament := kineffi.Kine_Filament_CreateForVulkanCompositorWindow(window, W, H)
		native_compositor.unregister_swapchain(id)
		assert(filament != nil)
		compositor := cast(^kineffi.KineVulkanCompositor)kineffi.Kine_Filament_GetVulkanCompositor(filament)
		assert(compositor != nil && kineffi.Kine_VulkanCompositor_IsReady(compositor) != 0)
		for view in 0 ..< 3 {
			images: [2][]u8
			for reference in 0 ..< 2 {
				base := cast(^renderer.Skia_Surface)kineffi.Kine_VulkanCompositor_BeginFrame(compositor)
				assert(base != nil)
				images[reference] = capture(base, reference == 1, view)
				assert(kineffi.Kine_VulkanCompositor_BeginOverlay(compositor) != nil)
				assert(kineffi.Kine_VulkanCompositor_EndFrame(compositor) != 0)
			}
			compare(fmt.tprintf("vulkan-%d", view), images[0], images[1])
		}
		fmt.println("WORLD2D_BATCH_SMOKE_PASSED")
		return
	}

	if !sdl3.Init({.VIDEO, .EVENTS}) {fmt.println("WORLD2D_BATCH_SMOKE_PASSED (no video, CPU only)"); return}
	kineffi.Kine_GL_Compositor_SetDefaultAttributes()
	window := sdl3.CreateWindow("world2d batch smoke", W, H, sdl3.WINDOW_OPENGL | sdl3.WINDOW_HIDDEN)
	if window == nil {fmt.println("WORLD2D_BATCH_SMOKE_PASSED (no OpenGL window, CPU only)"); return}
	assert(native_compositor.Register_Swapchain(u32(sdl3.GetWindowID(window))))
	compositor := kineffi.Kine_GL_Compositor_CreateForSDLWindow(window, W, H)
	if compositor == nil || kineffi.Kine_GL_Compositor_IsReady(compositor) == 0 {
		fmt.println("WORLD2D_BATCH_SMOKE_PASSED (no OpenGL compositor, CPU only)")
		return
	}
	for view in 0 ..< 3 {
		images: [2][]u8
		for reference in 0 ..< 2 {
			base := cast(^renderer.Skia_Surface)kineffi.Kine_GL_Compositor_BeginFrame(compositor)
			assert(base != nil)
			images[reference] = capture(base, reference == 1, view)
			_ = kineffi.Kine_GL_Compositor_EndFrame(compositor)
		}
		compare(fmt.tprintf("gpu-%d", view), images[0], images[1])
	}
	fmt.println("WORLD2D_BATCH_SMOKE_PASSED")
}
