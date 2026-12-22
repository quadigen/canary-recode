package main

import kineffi "../src/engine/bindings"
import native "../src/engine/renderer/compositor"
import "core:fmt"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

HTML :: `<!doctype html><html><head><style>
html,body{margin:0;padding:0;background:transparent;overflow:hidden}
div{position:absolute}
</style></head><body>
<div style="left:0;top:0;width:256px;height:32px;background:rgb(0,255,0)"></div>
<div style="left:0;top:32px;width:128px;height:96px;background:rgb(255,0,0)"></div>
<div style="left:128px;top:32px;width:128px;height:96px;background:rgb(0,0,255)"></div>
<div id="tick" style="left:244px;top:116px;width:12px;height:12px;background:rgb(255,255,0)"></div>
</body></html>`

fail :: proc(message: string, args: ..any) -> ! {
	fmt.eprintfln(message, ..args)
	os.exit(1)
}

pixel_at :: proc(surface: ^kineffi.KineSkiaSurface, x, y: i32) -> [4]u8 {
	value: [4]u8
	if kineffi.Kine_Skia_Surface_ReadPixels(surface, x, y, 1, 1, &value, 4) == 0 {
		fail("ReadPixels failed at %d,%d", x, y)
	}
	return value
}

near :: proc(value: [4]u8, expected: [3]u8) -> bool {
	for i in 0 ..< 3 {
		if abs(i32(value[i]) - i32(expected[i])) > 8 {return false}
	}
	return true
}

main :: proc() {
	if !sdl.Init({.VIDEO}) {fail("SDL init failed")}
	defer sdl.Quit()
	window := sdl.CreateWindow("Servo shared image smoke", 512, 256, sdl.WINDOW_VULKAN | sdl.WINDOW_HIDDEN)
	if window == nil {fail("window failed")}
	defer sdl.DestroyWindow(window)
	id := u32(sdl.GetWindowID(window))
	if !native.register_swapchain(id, true) {fail("register_swapchain failed")}
	compositor := kineffi.Kine_VulkanCompositor_CreateForSDLWindow(window, 512, 256)
	native.unregister_swapchain(id)
	if compositor == nil || kineffi.Kine_VulkanCompositor_IsReady(compositor) == 0 {
		fail("compositor failed")
	}
	defer kineffi.Kine_VulkanCompositor_Destroy(compositor)
	state: native.Backend
	if !native.attach(&state, compositor) {fail("attach backend failed")}
	defer native.detach(&state)

	if !kineffi.Kine_Html_Initialize(cstring("")) {fail("html initialize failed")}
	defer kineffi.Kine_Html_Shutdown()
	handle := kineffi.Kine_Html_Create_View(256, 128)
	if handle == 0 {fail("create view failed")}
	if !kineffi.Kine_Html_Is_GPU(handle) {fail("view is not GPU backed")}
	if !kineffi.Kine_Html_Load_HTML(handle, cstring(HTML), cstring("file:///__shared_smoke.html")) {
		fail("load html failed")
	}
	raster_w, raster_h: u32
	if !kineffi.Kine_Html_Get_Raster_Size(handle, &raster_w, &raster_h) {fail("raster size failed")}
	fmt.println("raster", raster_w, raster_h)

	images: [3]kineffi.KineVulkanSharedImage
	for i in 0 ..< len(images) {
		image := &images[i]
		if kineffi.Kine_VulkanCompositor_CreateSharedImage(compositor, raster_w, raster_h, image) == 0 {
			fail("CreateSharedImage %d failed", i)
		}
		ok := kineffi.Kine_Html_Attach_Shared_Image(
			handle,
			raster_w,
			raster_h,
			image.memoryFd,
			image.allocationSize,
			image.semaphoreFd,
			raw_data(image.deviceUUID[:]),
			raw_data(image.driverUUID[:]),
		)
		image.memoryFd = -1
		image.semaphoreFd = -1
		if !ok {fail("Attach_Shared_Image %d failed", i)}
	}

	slots_seen: [3]bool
	frames := 0
	waits := 0
	draw_times: [dynamic]time.Duration
	defer delete(draw_times)
	deadline := time.tick_now()
	for waits < 9 {
		if time.tick_since(deadline) > 20 * time.Second {fail("timed out after %d frames", frames)}
		if frames > 0 {
			kineffi.Kine_Html_Evaluate(
				handle,
				cstring("var t = document.getElementById('tick'); t.style.background = t.style.background === 'rgb(255, 255, 0)' ? 'rgb(0, 255, 255)' : 'rgb(255, 255, 0)'; '1'"),
				nil,
				0,
			)
		}
		start := time.tick_now()
		if !kineffi.Kine_Html_Render_View(handle) {
			time.sleep(time.Millisecond)
			continue
		}
		slot: i32
		needs_wait: bool
		if !kineffi.Kine_Html_Get_Shared_Frame(handle, &slot, &needs_wait) {
			time.sleep(time.Millisecond)
			continue
		}
		if slot < 0 || slot >= 3 {fail("bad slot %d", slot)}
		slots_seen[slot] = true
		if needs_wait {waits += 1}
		base := cast(^kineffi.KineSkiaSurface)kineffi.Kine_VulkanCompositor_BeginFrame(compositor)
		if base == nil {fail("BeginFrame failed")}
		kineffi.Kine_Skia_Surface_Clear(base, 0, 0, 0, 255)
		image := &images[slot]
		info := kineffi.KineSkiaVulkanImageInfo {
			image              = image.image,
			format             = image.format,
			imageLayout        = image.layout,
			imageUsageFlags    = image.usage,
			sampleCount        = 1,
			levelCount         = 1,
			currentQueueFamily = max(u32),
		}
		if kineffi.Kine_Skia_Surface_DrawVulkanImage(
			   base,
			   &info,
			   i32(image.width),
			   i32(image.height),
			   0,
			   0,
			   256,
			   128,
			   1,
			   255,
			   needs_wait ? image.semaphore : nil,
		   ) ==
		   0 {
			fail("DrawVulkanImage failed")
		}
		if waits == 9 && needs_wait {
			top := pixel_at(base, 200, 10)
			left := pixel_at(base, 40, 100)
			right := pixel_at(base, 220, 100)
			outside := pixel_at(base, 400, 100)
			fmt.println("top", top, "left", left, "right", right, "outside", outside)
			if !near(top, {0, 255, 0}) {fail("top band should be green (orientation)")}
			if !near(left, {255, 0, 0}) {fail("left should be red")}
			if !near(right, {0, 0, 255}) {fail("right should be blue")}
			if !near(outside, {0, 0, 0}) {fail("outside should be clear colour")}
		}
		if kineffi.Kine_VulkanCompositor_EndFrame(compositor) == 0 {fail("EndFrame failed")}
		append(&draw_times, time.tick_since(start))
		frames += 1
	}
	total: time.Duration
	for d in draw_times {total += d}
	fmt.println("frames", frames, "waits", waits, "slots", slots_seen, "avg render+composite", total / time.Duration(len(draw_times)))
	if !(slots_seen[0] && slots_seen[1] && slots_seen[2]) {fail("ring did not rotate through all slots")}

	if kineffi.Kine_VulkanCompositor_WaitForQueueIdle(compositor) == 0 {fail("queue idle failed")}
	kineffi.Kine_Html_Detach_Shared_Images(handle)
	for i in 0 ..< len(images) {
		kineffi.Kine_VulkanCompositor_DestroySharedImage(compositor, &images[i])
	}
	kineffi.Kine_Html_Destroy_View(handle)
	fmt.println("SERVO_SHARED_IMAGE_SMOKE_PASSED")
}
