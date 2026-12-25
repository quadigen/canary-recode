package main

import kineffi "../src/engine/bindings"
import native_compositor "../src/engine/renderer/compositor"
import "core:fmt"
import sdl3 "vendor:sdl3"

main :: proc() {
	if !sdl3.Init({.VIDEO}) {
		fmt.println("VULKAN_COMPOSITOR_FAILURE_SMOKE_SKIPPED (SDL video unavailable)")
		return
	}
	defer sdl3.Quit()
	window := sdl3.CreateWindow(
		"Vulkan compositor failure",
		320,
		240,
		sdl3.WINDOW_VULKAN | sdl3.WINDOW_HIDDEN,
	)
	if window == nil {
		fmt.println("VULKAN_COMPOSITOR_FAILURE_SMOKE_SKIPPED (Vulkan window unavailable)")
		return
	}
	defer sdl3.DestroyWindow(window)
	native_compositor.unregister_swapchain(u32(sdl3.GetWindowID(window)))

	for _ in 0 ..< 2 {
		filament := kineffi.Kine_Filament_CreateForVulkanCompositorWindow(window, 320, 240)
		assert(filament == nil, "a failed compositor must not return a render context")
	}
	fmt.println("VULKAN_COMPOSITOR_FAILURE_SMOKE_PASSED")
}
