#+build !js
package main

import kineffi "../src/engine/bindings"
import packages "../src/engine/packages"
import sdl "../src/engine/platform"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

WIDTH :: 1100
HEIGHT :: 1000

run :: proc(v: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(v, source, name)
	if !ok {
		fmt.eprintln(err)
		panic(name)
	}
	delete(err)
}

tick :: proc(env: ^runtime.Environment, v: ^vm.VM, surface: ^kineffi.KineSkiaSurface, count: int) {
	for _ in 0 ..< count {
		kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 255)
		runtime.Environment_Update_Step(env, v, 1.0 / 60.0)
		runtime.Environment_Render_2D(env, v, surface, WIDTH, HEIGHT, 1.0 / 60.0)
		runtime.Environment_Render_Overlay(env, v, surface, WIDTH, HEIGHT, 1.0 / 60.0)
		sdl.Delay(5)
	}
}

count_color :: proc(surface: ^kineffi.KineSkiaSurface, r, g, b: u8) -> (count: int) {
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	defer delete(pixels)
	assert(kineffi.Kine_Skia_Surface_ReadPixels(surface, 0, 0, WIDTH, HEIGHT, raw_data(pixels), WIDTH * 4) != 0)
	for i := 0; i < len(pixels); i += 4 {
		if pixels[i] == r && pixels[i + 1] == g && pixels[i + 2] == b {count += 1}
	}
	return
}

screenshot :: proc(surface: ^kineffi.KineSkiaSurface, name: string) {
	if len(os.args) < 3 {return}
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	defer delete(pixels)
	assert(kineffi.Kine_Skia_Surface_ReadPixels(surface, 0, 0, WIDTH, HEIGHT, raw_data(pixels), WIDTH * 4) != 0)
	output: [dynamic]u8
	defer delete(output)
	append(&output, fmt.tprintf("P6\n%d %d\n255\n", WIDTH, HEIGHT))
	for i := 0; i < len(pixels); i += 4 {append(&output, ..pixels[i:i + 3])}
	_ = os.write_entire_file(fmt.tprintf("%s/%s.ppm", os.args[2], name), output[:])
}

main :: proc() {
	data_dir, data_err := os.make_directory_temp("", "kinemium-code-theme-*", context.allocator)
	assert(data_err == nil)
	defer _ = os.remove_all(data_dir)
	assert(os.set_env("XDG_DATA_HOME", data_dir) == nil)
	directory := "../kinemium-editor/internal"
	if len(os.args) > 1 {directory = os.args[1]}
	v := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &v, &view, .Editor)
	defer {
		vm.Close(&v)
		runtime.Environment_Destroy(&env)
	}
	surface := kineffi.Kine_Skia_Surface_Create(WIDTH, HEIGHT)
	assert(surface != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, directory))

	run(&v, `
UI = require("@internal/editor_ui")
local source = Instance.new("Script")
source.Source = "plugin:CreateToolbar('Tree Painter'):CreateButton('paint', 'Paint', '', 'Paint')"
local ok, message = game:GetService("Packages"):CreateLocalPlugin(source, "Tree-Painter")
assert(ok, message)
Plugins = require("@internal/plugins")
Plugins.openWindow()
function Button(text)
	local found
	for _, item in ipairs(game:GetService("CoreGui"):GetDescendants()) do
		if (item.ClassName == "TextLabel" or item.ClassName == "TextButton") and item.Text == text then
			found = item.ClassName == "TextButton" and item or item.Parent
		end
	end
	return assert(found, "no button " .. text)
end
`, "open")
	tick(&env, &v, surface, 40)
	screenshot(surface, "plugins")
	click(&env, &v, surface, `Button("Delete")`)
	screenshot(surface, "plugins_confirm")
	run(&v, `assert(#game:GetService("Packages"):ListDownloadedPackages() == 1, "deleted without confirming")`, "unconfirmed")
	click(&env, &v, surface, `Button("Cancel")`)
	run(&v, `assert(#game:GetService("Packages"):ListDownloadedPackages() == 1, "cancel deleted the plugin")`, "cancelled")
	click(&env, &v, surface, `Button("Delete")`)
	click(&env, &v, surface, `Button("Delete")`)
	screenshot(surface, "plugins_deleted")
	run(&v, `assert(#game:GetService("Packages"):ListDownloadedPackages() == 0, "confirm did not delete the plugin")`, "deleted")
	fmt.println("PASS")
}

click :: proc(env: ^runtime.Environment, v: ^vm.VM, surface: ^kineffi.KineSkiaSurface, target: string) {
	run(v, fmt.tprintf("local item = %s; local p = item.AbsolutePosition + item.AbsoluteSize / 2; ClickX, ClickY = p.X, p.Y", target), "click target")
	x := number(v, "ClickX")
	y := number(v, "ClickY")
	motion: sdl.Event
	motion.type = .MOUSE_MOTION
	motion.motion.x, motion.motion.y = x, y
	runtime.Environment_SetEvent(env, v, motion)
	tick(env, v, surface, 3)
	for down in ([]bool{true, false}) {
		event: sdl.Event
		event.type = .MOUSE_BUTTON_DOWN if down else .MOUSE_BUTTON_UP
		event.button.button = 1
		event.button.down = down
		event.button.clicks = 1
		event.button.x, event.button.y = x, y
		runtime.Environment_SetEvent(env, v, event)
		tick(env, v, surface, 3)
	}
	tick(env, v, surface, 20)
}

number :: proc(v: ^vm.VM, name: string) -> f32 {
	value, ok := vm.GetGlobalNumber(v, name)
	assert(ok)
	return f32(value)
}
