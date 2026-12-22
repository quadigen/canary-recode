package main

import platform "../src/engine/platform"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import sdl "vendor:sdl3"

run_script :: proc(state: ^vm.VM, source, name: string) {
	run_ok, run_err := vm.RunInternal(state, source, name)
	if !run_ok {
		fmt.eprintln(run_err)
		delete(run_err)
		panic("WindowService smoke failed")
	}
}

main :: proc() {
	assert(platform.Init(platform.INIT_VIDEO | platform.INIT_EVENTS))
	window := sdl.CreateWindow(
		"WindowService smoke",
		320,
		240,
		sdl.WINDOW_HIDDEN | sdl.WINDOW_RESIZABLE,
	)
	assert(window != nil)
	defer {
		sdl.DestroyWindow(window)
		platform.Quit()
	}

	state := vm.New()
	view: renderer.RendererObject
	view.Window = window
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &state, &view, .Editor)
	defer {
		engine_runtime.Environment_Destroy(&env)
		vm.Close(&state)
	}

	run_script(
		&state,
		`
local windows = game:GetService("WindowService")
assert(windows.Size == Vector2.new(320, 240), tostring(windows.Size))
assert(windows:GetSize() == Vector2.new(320, 240))
assert(windows:SetTitle("Updated Kinemium title"))
assert(windows.Title == "Updated Kinemium title", windows.Title)
assert(windows:SetSize(800, 600))
assert(windows.Size == Vector2.new(800, 600))
assert(windows:GetSize() == Vector2.new(800, 600))
assert(not windows:SetSize(100, 100), "undersized window accepted")
assert(not windows:SetTitle(""), "empty title accepted")
`,
		"window_service_smoke",
	)
	fmt.println("WINDOW_SERVICE_SMOKE_PASSED")
}
