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
import "core:strings"

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(v, source, "editor_startup_smoke")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("editor startup smoke chunk failed")
	}
}

tick_frames :: proc(
	env: ^runtime.Environment,
	v: ^vm.VM,
	surface: ^kineffi.KineSkiaSurface,
	w: i32,
	h: i32,
	count: int,
) {
	for _ in 0 ..< count {
		runtime.Environment_Update_Step(env, v, 1.0 / 60.0)
		runtime.Environment_Render_2D(env, v, surface, w, h, 1.0 / 60.0)
		runtime.Environment_Render_Overlay(env, v, surface, w, h, 1.0 / 60.0)
		sdl.Delay(10)
	}
}

write_screenshot :: proc(surface: ^kineffi.KineSkiaSurface, path: string) {
	kineffi.Kine_Skia_Surface_Flush(surface)
	pixels := kineffi.Kine_Skia_Surface_GetPixels(surface)
	row_bytes := kineffi.Kine_Skia_Surface_GetRowBytes(surface)
	width := kineffi.Kine_Skia_Surface_GetWidth(surface)
	height := kineffi.Kine_Skia_Surface_GetHeight(surface)
	if pixels == nil || row_bytes == 0 || width <= 0 || height <= 0 {
		fmt.eprintln("screenshot failed: no pixels")
		return
	}
	data := cast([^]u8)pixels
	for y in 0 ..< int(height) {
		row := y * int(row_bytes)
		for x in 0 ..< int(width) {
			index := row + x * 4
			alpha := int(data[index + 3])
			if alpha == 0 || alpha == 255 {
				continue
			}
			data[index + 0] = u8(min(255, int(data[index + 0]) * 255 / alpha))
			data[index + 1] = u8(min(255, int(data[index + 1]) * 255 / alpha))
			data[index + 2] = u8(min(255, int(data[index + 2]) * 255 / alpha))
		}
	}
	header := fmt.tprintf("P6\n%d %d\n255\n", width, height)
	ppm: [dynamic]u8
	defer delete(ppm)
	append(&ppm, ..transmute([]u8)header)
	for y in 0 ..< int(height) {
		row := y * int(row_bytes)
		for x in 0 ..< int(width) {
			index := row + x * 4
			append(&ppm, data[index + 0], data[index + 1], data[index + 2])
		}
	}
	write_err := os.write_entire_file(path, ppm[:])
	if write_err == nil {
		fmt.eprintf("screenshot written to %s (%dx%d)\n", path, width, height)
	} else {
		fmt.eprintln("screenshot write failed:", path)
	}
}

main :: proc() {
	v := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &v, &view, .Editor)
	defer {
		vm.Close(&v)
		runtime.Environment_Destroy(&env)
	}
	surface_w := i32(1600)
	surface_h := i32(900)
	editor_dir := "../kinemium-editor/internal"
	if len(os.args) > 1 {
		editor_dir = os.args[1]
	}
	if len(os.args) > 3 && os.args[3] == "narrow" {
		surface_w = 922
		surface_h = 917
	}
	surface := kineffi.Kine_Skia_Surface_Create(surface_w, surface_h)
	assert(surface != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, editor_dir))
	run(
		&v,
		`
local Project = game:GetService("Project")
local okReg, errReg = pcall(function()
	return Project:RegisterProject("/home/devcell/Documents/construct port", "construct port")
end)
print("PROBE register", okReg, errReg)
ProjectPath = "/home/devcell/Documents/construct port"
probeWindows = function(label)
	local UI = require("@internal/editor_ui")
	local rootAlive = UI.isAlive(UI.root())
	local widgetAlive = UI.isAlive(UI.widgetOverlay())
	print("PROBE", label, "root", rootAlive, "widget", widgetAlive)
	for _, name in ipairs({ "Explorer", "Inspector", "Output", "Console", "Terrain", "Export Game", "MaterialMaker", "Animation Editor", "Viewport" }) do
		local window = UI.getWindow(name)
		local alive = window ~= nil and UI.isAlive(window)
		local visible = alive and window.Visible or false
		print("PROBE window", name, window ~= nil, alive, visible)
	end
end
probeFlyout = function(label)
	local found = nil
	local function walk(inst)
		for _, child in ipairs(inst:GetChildren()) do
			if child.Name == "FlyoutScroll" then
				found = child
				return
			end
			walk(child)
			if found then
				return
			end
		end
	end
	walk(game.CoreGui)
	print("PROBE flyout", label, found ~= nil, found and found.CanvasPosition.X, found and found.AbsoluteSize.X, found and found.CanvasSize.X.Offset)
end
`,
	)
	names: [dynamic]string
	defer delete(names)
	for module in env.packages.internal_modules {
		append(&names, module.name)
	}
	ordered: [dynamic]string
	defer delete(ordered)
	for name in names {
		if name == "editor_ui" {
			append(&ordered, name)
		}
	}
	for name in names {
		if name != "editor_ui" {
			append(&ordered, name)
		}
	}
	for name in ordered {
		source := strings.concatenate({"require(\"@internal/", name, "\")"})
		ok, err := vm.RunInternal(&v, source, name)
		delete(source)
		if !ok {
			fmt.eprintln("module failed:", name, err)
			delete(err)
		}
		tick_frames(&env, &v, surface, surface_w, surface_h, 2)
		probe_source := fmt.tprintf(
			`local UI = require("@internal/editor_ui")
local w = UI.getWindow("Explorer")
print("PROBE step %s explorer", w ~= nil, w ~= nil and UI.isAlive(w), w ~= nil and UI.isAlive(w) and w.Visible)`,
			name,
		)
		run(&v, probe_source)
	}
	tick_frames(&env, &v, surface, surface_w, surface_h, 120)
	run(&v, `probeWindows("after-load")`)
	run(
		&v,
		`
local UI = require("@internal/editor_ui")
local okToggle, errToggle = pcall(function() return UI.toggleWindow("Explorer") end)
print("PROBE toggle explorer", okToggle, errToggle)
local terrain = require("@internal/terrain_editor")
local okTerrain, errTerrain = pcall(function() return terrain.Toggle() end)
print("PROBE toggle terrain", okTerrain, errTerrain)
local material = require("@internal/material_editor")
local okMaterial, errMaterial = pcall(function() return material.Toggle() end)
print("PROBE toggle material", okMaterial, errMaterial)
probeWindows("after-toggles")
`,
	)
	tick_frames(&env, &v, surface, surface_w, surface_h, 60)
	run(&v, `probeWindows("after-toggles-ticks")`)
	run(
		&v,
		`
local UI = require("@internal/editor_ui")
local okTheme, errTheme = pcall(function() return UI.setTheme("Light", true) end)
print("PROBE theme light", okTheme, errTheme)
`,
	)
	tick_frames(&env, &v, surface, surface_w, surface_h, 30)
	run(&v, `probeWindows("after-theme")`)
	run(
		&v,
		`
local Project = game:GetService("Project")
local okOpen, errOpen = pcall(function()
	return Project:OpenProject("/home/devcell/Documents/construct port")
end)
print("PROBE openproject", okOpen, errOpen)
`,
	)
	tick_frames(&env, &v, surface, surface_w, surface_h, 120)
	run(&v, `probeWindows("after-open")`)
	run(&v, `probeFlyout("before-wheel")`)
	for _ in 0 ..< 6 {
		wheel_event: sdl.Event
		wheel_event.type = .MOUSE_WHEEL
		wheel_event.wheel.x = -1
		wheel_event.wheel.y = 0
		wheel_event.wheel.mouse_x = 700
		wheel_event.wheel.mouse_y = 72
		runtime.Environment_SetEvent(&env, &v, wheel_event)
		tick_frames(&env, &v, surface, surface_w, surface_h, 3)
	}
	tick_frames(&env, &v, surface, surface_w, surface_h, 30)
	run(&v, `probeFlyout("after-wheel")`)
	run(
		&v,
		`
local UI = require("@internal/editor_ui")
local host = UI.frame(UI.widgetOverlay(), UDim2.fromOffset(80, 160), UDim2.fromOffset(300, 220), UI.tokens.color.panel, UI.tokens.radius.md)
local dropdownButton = UI.dropdown(host, "Option A", UDim2.fromOffset(10, 10), UDim2.fromOffset(180, 24), "builtin://global-icons/chevron-down.svg", {
	items = { "Option A", "Option B", "Option C" },
	menuWidth = 180,
})
print("PROBE dropdown created", dropdownButton ~= nil)
local ctxResults = { UI.contextMenu(host, "", UDim2.fromOffset(10, 60), UDim2.fromOffset(120, 24), nil, {
	items = { { text = "First action" }, { text = "Second action" }, { text = "Third action" } },
	menuWidth = 190,
}) }
probeCtx = ctxResults[#ctxResults]
print("PROBE ctxmenu created", probeCtx ~= nil)
`,
	)
	tick_frames(&env, &v, surface, surface_w, surface_h, 30)
	motion_event: sdl.Event
	motion_event.type = .MOUSE_MOTION
	motion_event.motion.x = 180
	motion_event.motion.y = 182
	runtime.Environment_SetEvent(&env, &v, motion_event)
	tick_frames(&env, &v, surface, surface_w, surface_h, 3)
	down_event: sdl.Event
	down_event.type = .MOUSE_BUTTON_DOWN
	down_event.button.button = 1
	down_event.button.down = true
	down_event.button.x = 180
	down_event.button.y = 182
	runtime.Environment_SetEvent(&env, &v, down_event)
	tick_frames(&env, &v, surface, surface_w, surface_h, 3)
	up_event: sdl.Event
	up_event.type = .MOUSE_BUTTON_UP
	up_event.button.button = 1
	up_event.button.down = false
	up_event.button.x = 180
	up_event.button.y = 182
	runtime.Environment_SetEvent(&env, &v, up_event)
	tick_frames(&env, &v, surface, surface_w, surface_h, 60)
	run(
		&v,
		`
local found = {}
local function walkMenus(inst)
	for _, child in ipairs(inst:GetChildren()) do
		if child.Name == "DropdownMenu" or child.Name == "Panel" then
			table.insert(found, child)
		end
		walkMenus(child)
	end
end
walkMenus(game.CoreGui)
for _, m in ipairs(found) do
	print("PROBE menu found", m.Name, m.AbsolutePosition.X, m.AbsolutePosition.Y, m.AbsoluteSize.X, m.AbsoluteSize.Y, m.Visible, m.BackgroundTransparency, #m:GetChildren())
end
print("PROBE menu count", #found)
`,
	)
	write_screenshot(surface, "/tmp/opencode/dropdown_glass.ppm")
	run(
		&v,
		`
local okCtx, errCtx = pcall(function()
	if probeCtx and probeCtx.Open then
		probeCtx:Open(Vector2.new(420, 240))
	end
end)
print("PROBE ctxmenu open", okCtx, errCtx)
`,
	)
	tick_frames(&env, &v, surface, surface_w, surface_h, 60)
	run(
		&v,
		`
local UI = require("@internal/editor_ui")
local okThemeBack, errThemeBack = pcall(function() return UI.setTheme("Dark", true) end)
print("PROBE theme dark", okThemeBack, errThemeBack)
local explorer = UI.getWindow("Explorer")
if explorer and not explorer.Visible then
	UI.toggleWindow("Explorer")
end
local terrain = require("@internal/terrain_editor")
if terrain.IsVisible and terrain.IsVisible() then
	terrain.Toggle()
end
local material = require("@internal/material_editor")
if material.IsVisible and material.IsVisible() then
	material.Toggle()
end
local profiler = UI.getWindow("Profiler")
if profiler and profiler.Visible then
	UI.toggleWindow("Profiler")
end
local profilerModule = require("@internal/profiler")
if profilerModule.IsVisible and profilerModule.IsVisible() then
	profilerModule.Toggle()
end
`,
	)
	tick_frames(&env, &v, surface, surface_w, surface_h, 30)
	screenshot_path := "/tmp/opencode/editor_squircle.ppm"
	if len(os.args) > 2 {
		screenshot_path = os.args[2]
	}
	write_screenshot(surface, screenshot_path)
	fmt.println("editor_startup_smoke done")
}
