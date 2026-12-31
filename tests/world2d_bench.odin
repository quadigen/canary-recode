package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import native_compositor "../src/engine/renderer/compositor"
import "core:encoding/base64"
import "core:fmt"
import "core:hash"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:time"
import sdl3 "vendor:sdl3"

WIDTH :: 1280
HEIGHT :: 720
GRAY :: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAE0lEQVR42mM4ceLEf3yYYWQoAAAp2tXBIzzdcAAAAABJRU5ErkJggg=="

SETUP :: `
local kind, count, image = %q, %d, %q
workspace.Dimension = Enum.Dimension.D2
local world = Instance.new("World2D", workspace)
_G.items = {{}}
local columns = 160
for i = 0, count - 1 do
	local x, y = (i %% columns) * 8, (i // columns) %% 90 * 8
	local item
	if kind == "parts" then
		item = Instance.new("Part2D")
		item.Anchored = false
		item.Size = UDim2.fromOffset(6, 6)
	elseif kind == "anchored" then
		item = Instance.new("Part2D")
		item.Anchored = true
		item.Size = UDim2.fromOffset(6, 6)
	else
		item = Instance.new("Sprite2D")
		item.Image = image
		item.Size = UDim2.fromOffset(8, 8)
		if kind == "offscreen" then x += 100000 end
		if kind == "overlap" then item.Image = _G.images[i %% #_G.images + 1] item.Size = UDim2.fromOffset(24, 24) end
		if kind == "mixed" then item.Image = _G.images[i %% #_G.images + 1] end
		if kind == "tinted" then item.ImageColor3 = Color3.new((i * 7 %% 256) / 255, (i * 13 %% 256) / 255, (i * 29 %% 256) / 255) end
		if kind == "faded" then item.ImageTransparency = (i %% 90) / 100 end
		if kind == "rotated" then item.Rotation = i %% 360 end
		if kind == "shrunk" then item.Size = UDim2.fromOffset(3, 3) end
		if kind == "animated" then item.FrameGrid = Vector2.new(4, 2) item.FrameRate = 60 item.Playing = true end
	end
	item.Position = UDim2.fromOffset(x, y)
	item.Parent = world
	_G.items[i + 1] = item
end
if kind == "moving" then
	local t = 0
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		t += 1
		for i, item in _G.items do item.Position = UDim2.fromOffset((i * 8 + t) %% 1280, (i // columns) %% 90 * 8) end
	end)
end
`

median :: proc(values: []f64) -> f64 {
	slice.sort(values)
	return values[len(values) / 2]
}

main :: proc() {
	kind := os.args[1] if len(os.args) > 1 else "static"
	count := 5000
	if len(os.args) > 2 {if value, ok := strconv.parse_int(os.args[2]); ok {count = value}}
	frames := 60
	if len(os.args) > 3 {if value, ok := strconv.parse_int(os.args[3]); ok {frames = value}}
	v := vm.New()
	e: runtime.Environment
	r: renderer.RendererObject
	runtime.Environment_Init(&e, &v, &r)
	vulkan := len(os.args) > 4 && os.args[4] == "vulkan"
	gpu := len(os.args) > 4 && os.args[4] == "gpu"
	vulkan_compositor: ^kineffi.KineVulkanCompositor
	compositor: ^kineffi.KineGLCompositor
	s: ^renderer.Skia_Surface
	if vulkan {
		assert(sdl3.Init({.VIDEO, .EVENTS}))
		window := sdl3.CreateWindow("world2d bench", WIDTH, HEIGHT, sdl3.WINDOW_VULKAN | sdl3.WINDOW_HIDDEN)
		assert(window != nil)
		id := u32(sdl3.GetWindowID(window))
		assert(native_compositor.register_swapchain(id, true))
		filament := kineffi.Kine_Filament_CreateForVulkanCompositorWindow(window, WIDTH, HEIGHT)
		native_compositor.unregister_swapchain(id)
		assert(filament != nil)
		vulkan_compositor = cast(^kineffi.KineVulkanCompositor)kineffi.Kine_Filament_GetVulkanCompositor(filament)
		assert(vulkan_compositor != nil && kineffi.Kine_VulkanCompositor_IsReady(vulkan_compositor) != 0)
	} else if gpu {
		assert(sdl3.Init({.VIDEO, .EVENTS}))
		kineffi.Kine_GL_Compositor_SetDefaultAttributes()
		window := sdl3.CreateWindow("world2d bench", WIDTH, HEIGHT, sdl3.WINDOW_OPENGL | sdl3.WINDOW_HIDDEN)
		assert(window != nil)
		assert(native_compositor.Register_Swapchain(u32(sdl3.GetWindowID(window))))
		compositor = kineffi.Kine_GL_Compositor_CreateForSDLWindow(window, WIDTH, HEIGHT)
		assert(compositor != nil && kineffi.Kine_GL_Compositor_IsReady(compositor) != 0)
		_ = sdl3.GL_SetSwapInterval(0)
	} else {
		s = kineffi.Kine_Skia_Surface_Create(WIDTH, HEIGHT)
		assert(s != nil)
	}
	r.SkiaSurface = s
	data, _ := base64.decode(GRAY)
	for i in 0 ..< 8 {
		pixels: [54 + 8 * 8 * 4]u8
		pixels[0], pixels[1] = 'B', 'M'
		put :: proc(b: []u8, at: int, value: u32) {for k in 0 ..< 4 {b[at + k] = u8(value >> uint(k * 8))}}
		put(pixels[:], 2, len(pixels))
		put(pixels[:], 10, 54)
		put(pixels[:], 14, 40)
		put(pixels[:], 18, 8)
		put(pixels[:], 22, 8)
		pixels[26], pixels[28] = 1, 32
		for k in 0 ..< 64 {
			at := 54 + k * 4
			pixels[at], pixels[at + 1], pixels[at + 2], pixels[at + 3] = u8(i * 30), u8(k * 4), u8(255 - i * 30), 255
		}
		name := classes.ImageLabel_Register_Runtime_Image(
			fmt.tprintf("%smixed%d", classes.RUNTIME_IMAGE_PREFIX, i),
			string(pixels[:]),
		)
		_, _ = vm.Run(&v, fmt.tprintf("_G.images = _G.images or {{}} table.insert(_G.images, %q)", name), "images")
	}
	uri := classes.ImageLabel_Register_Runtime_Image(
		fmt.tprintf("%s%s", classes.RUNTIME_IMAGE_PREFIX, "gray"),
		string(data),
	)
	ok, err := vm.Run(&v, fmt.tprintf(SETUP, kind, count, uri), "bench")
	if !ok {fmt.eprintln(err); os.exit(1)}
	step, draw := make([]f64, frames), make([]f64, frames)
	for i in -5 ..< frames {
		a := time.tick_now()
		runtime.Environment_Update_Step(&e, &v, 1.0 / 60.0)
		b := time.tick_now()
		if vulkan {
			s = cast(^renderer.Skia_Surface)kineffi.Kine_VulkanCompositor_BeginFrame(vulkan_compositor)
			assert(s != nil)
			r.SkiaSurface = s
		}
		if gpu {
			s = cast(^renderer.Skia_Surface)kineffi.Kine_GL_Compositor_BeginFrame(compositor)
			assert(s != nil)
			r.SkiaSurface = s
		}
		kineffi.Kine_Skia_Surface_Clear(s, 0, 0, 0, 0)
		runtime.Environment_Render_2D(&e, &v, s, WIDTH, HEIGHT, 1.0 / 60.0)
		kineffi.Kine_Skia_Surface_Flush(s)
		c := time.tick_now()
		if vulkan {
			assert(kineffi.Kine_VulkanCompositor_BeginOverlay(vulkan_compositor) != nil)
			_ = kineffi.Kine_VulkanCompositor_EndFrame(vulkan_compositor)
			c = time.tick_now()
		}
		if gpu {
			_ = kineffi.Kine_GL_Compositor_EndFrame(compositor)
			c = time.tick_now()
		}
		if i < 0 {continue}
		step[i] = time.duration_milliseconds(time.tick_diff(a, b))
		draw[i] = time.duration_milliseconds(time.tick_diff(b, c))
	}
	if vulkan || gpu {
		fmt.printfln("%-10s n=%d gpu step %.3f ms draw %.3f ms", kind, count, median(step), median(draw))
		return
	}
	pixels := ([^]u8)(kineffi.Kine_Skia_Surface_GetPixels(s))[:int(kineffi.Kine_Skia_Surface_GetRowBytes(s)) * HEIGHT]
	fmt.printfln(
		"%-10s n=%d step %.3f ms draw %.3f ms image %08x",
		kind,
		count,
		median(step),
		median(draw),
		hash.crc32(pixels),
	)
}
