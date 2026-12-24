package main

import k "../src/engine/bindings"
import platform "../src/engine/platform"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import sdl "vendor:sdl3"

main :: proc() {
	assert(sdl.Init({.VIDEO}))
	defer sdl.Quit()
	window := sdl.CreateWindow("Handles hit test", 960, 720, sdl.WINDOW_VULKAN | sdl.WINDOW_HIDDEN)
	assert(window != nil)
	defer sdl.DestroyWindow(window)
	window_id := u32(sdl.GetWindowID(window))
	assert(native_compositor.Register_Swapchain(window_id))
	defer native_compositor.Unregister_Swapchain(window_id)
	ctx := k.Kine_Filament_CreateForVulkanCompositorWindow(window, 960, 720)
	assert(ctx != nil)
	defer k.Kine_Filament_Destroy(ctx)
	k.Kine_Filament_SetCameraPerspective(ctx, 60, 640.0 / 480.0, 0.1, 1000)
	k.Kine_Filament_SetCameraPose(ctx, 0, 0, 10, 0, 0, -1, 0, 1, 0)
	k.Kine_Filament_SetViewport(ctx, 200, 100, 640, 480)

	view := renderer.RendererObject {
		Filament        = ctx,
		HasViewportRect = true,
		ViewportRect    = {200, 100, 640, 480},
	}
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm, &view)
	defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&env)}

	for scale in ([3]f32{1, 1.5, 2}) {
		platform.Set_UI_Scale(scale)
		script := fmt.tprintf(
			`
local scale = %f
local part = Instance.new("Part")
part.CFrame = CFrame.new(0, 0, 0)
for _, class in {{ "Handles", "ArcHandles" }} do
	local handles = Instance.new(class)
	handles.Adornee = part
	local hits = 0
	for x = 520, 640, 2 do
		if handles:HitTest(x / scale, 340 / scale) then hits += 1 end
	end
	assert(hits > 0, class .. " must be hit in UI units at scale " .. scale)
	assert(not handles:HitTest(830 / scale, 570 / scale), "empty space must miss")
	handles:Destroy()
end
part:Destroy()
`,
			scale,
		)
		ok, err := vm.Run(&script_vm, script, "handles_hit_test")
		assert(ok, err)
	}
	platform.Set_UI_Scale(1)
	fmt.println("HANDLES_HIT_TEST_SCALE_SMOKE_PASSED")
}
