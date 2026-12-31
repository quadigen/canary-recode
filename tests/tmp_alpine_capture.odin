package main

import k "../src/engine/bindings"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strconv"
import sdl "vendor:sdl3"

WIDTH :: 1280
HEIGHT :: 768

run :: proc(v: ^vm.VM, source: string, name: string) {
	ok, err := vm.Run(v, source, name)
	if !ok {fmt.eprintln(err); os.exit(1)}
}

main :: proc() {
	if len(os.args) < 3 {fmt.eprintln("usage: preset.luau out.ppm [frames]"); os.exit(2)}
	frames := 90
	if len(os.args) > 3 {frames, _ = strconv.parse_int(os.args[3])}
	assert(sdl.Init({.VIDEO})); defer sdl.Quit()
	window := sdl.CreateWindow("alpine capture", WIDTH, HEIGHT, sdl.WINDOW_VULKAN | sdl.WINDOW_HIDDEN)
	assert(window != nil); defer sdl.DestroyWindow(window)
	window_id := u32(sdl.GetWindowID(window))
	assert(native_compositor.Register_Swapchain(window_id))
	ctx := k.Kine_Filament_CreateForVulkanCompositorWindow(window, WIDTH, HEIGHT)
	native_compositor.Unregister_Swapchain(window_id)
	assert(ctx != nil); defer k.Kine_Filament_Destroy(ctx)
	view := renderer.RendererObject {
		HasViewportRect = true,
		ViewportRect    = {0, 0, WIDTH, HEIGHT},
	}
	v := vm.New(); env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &v, &view)
	view.Filament = ctx
	defer {vm.Close(&v); engine_runtime.Environment_Destroy(&env)}
	preset, preset_error := os.read_entire_file(os.args[1], context.allocator)
	assert(preset_error == nil)
	run(&v, string(preset), "preset")
	k.Kine_Filament_SetViewport(ctx, 0, 0, WIDTH, HEIGHT)
	compositor := cast(^k.KineVulkanCompositor)k.Kine_Filament_GetVulkanCompositor(ctx)
	pixels := make([]u8, WIDTH * HEIGHT * 3)
	for frame in 0 ..< frames {
		services.Prepare_3D(&env.services, &view)
		base := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginFrame(compositor)
		assert(base != nil)
		k.Kine_Skia_Surface_Clear(base, 0, 0, 0, 255)
		engine_runtime.Environment_Render_2D(&env, &v, base, WIDTH, HEIGHT, 1.0 / 60.0)
		engine_runtime.Environment_Render_3D(&env, &v, 1.0 / 60.0)
		k.Kine_Filament_RenderFrame(ctx, 1.0 / 60.0)
		overlay := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginOverlay(compositor)
		assert(overlay != nil)
		engine_runtime.Environment_Render_Overlay(&env, &v, overlay, WIDTH, HEIGHT, 1.0 / 60.0)
		if frame == frames - 1 {
			rgba := make([]u8, WIDTH * HEIGHT * 4); defer delete(rgba)
			assert(k.Kine_Skia_Surface_ReadPixels(overlay, 0, 0, WIDTH, HEIGHT, raw_data(rgba), WIDTH * 4) != 0)
			for i in 0 ..< WIDTH * HEIGHT {pixels[i * 3] = rgba[i * 4]; pixels[i * 3 + 1] = rgba[i * 4 + 1]; pixels[i * 3 + 2] = rgba[i * 4 + 2]}
		}
		assert(k.Kine_VulkanCompositor_EndFrame(compositor) != 0)
	}
	file, e := os.create(os.args[2]); assert(e == nil); defer os.close(file)
	header := fmt.tprintf("P6\n%d %d\n255\n", WIDTH, HEIGHT)
	_, _ = os.write(file, transmute([]u8)header); _, _ = os.write(file, pixels)
	fmt.println("CAPTURED", os.args[2])
}
