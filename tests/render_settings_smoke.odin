package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run_render_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("render settings smoke test failed")
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	run_render_script(
		&script_vm,
		`
local RenderSettings = game:GetService("RenderSettings")
assert(RenderSettings:IsA("Service"))
assert(RenderSettings.Name == "RenderSettings")
assert(RenderSettings.VSync == false)
assert(RenderSettings.MaxFPS == 0)
assert(RenderSettings.Backend == "Vulkan")
assert(RenderSettings.Potato == false)

RenderSettings.VSync = true
RenderSettings.MaxFPS = 60
assert(RenderSettings.VSync == true)
assert(RenderSettings.MaxFPS == 60)

-- Out-of-range caps clamp instead of erroring, and 0 means unlimited.
RenderSettings.MaxFPS = -30
assert(RenderSettings.MaxFPS == 0)
RenderSettings.MaxFPS = 5000
assert(RenderSettings.MaxFPS == 1000)
RenderSettings.MaxFPS = 0
assert(RenderSettings.MaxFPS == 0)

-- Backend names are case-insensitive and stored canonically; the value
-- applies at the next renderer start.
RenderSettings.Backend = "opengl"
assert(RenderSettings.Backend == "OpenGL")
RenderSettings.Backend = "Vulkan"
assert(RenderSettings.Backend == "Vulkan")

RenderSettings.Potato = true
assert(RenderSettings.Potato == true)
RenderSettings.Potato = false
assert(RenderSettings.Potato == false)
`,
		"render_settings_service",
	)

	// Seeded defaults (CLI / payload) are visible to scripts and can be
	// overridden by them.
	service := services.Render_Settings_Service(&environment.services)
	assert(service != nil)
	service.vsync = true
	service.vsync_set = true
	service.max_fps = 144
	service.max_fps_set = true
	service.backend = "OpenGL"
	service.backend_set = true
	service.potato = true
	service.potato_set = true

	run_render_script(
		&script_vm,
		`
local RenderSettings = game:GetService("RenderSettings")
assert(RenderSettings.VSync == true)
assert(RenderSettings.MaxFPS == 144)
assert(RenderSettings.Backend == "OpenGL")
assert(RenderSettings.Potato == true)
RenderSettings.VSync = false
RenderSettings.MaxFPS = 30
assert(RenderSettings.VSync == false)
assert(RenderSettings.MaxFPS == 30)
`,
		"render_settings_seeded",
	)
	assert(!service.vsync && service.max_fps == 30 && service.backend == "OpenGL" && service.potato)

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("RENDER_SETTINGS_SMOKE_PASSED")
}
