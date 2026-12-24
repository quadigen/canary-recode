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

	run(
		&v,
		`
UI = require("@internal/editor_ui")
Preferences = require("@internal/preferences")
CodeTheme = require("@internal/code_theme")
CodeTheme.resetColors()
Preferences.set("editorFont", "Theme Default")
Host = UI.frame(UI.widgetOverlay(), UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), UI.tokens.color.canvas)
Editor = require("@internal/code_editor").new(Host)
Source = Instance.new("ImageLabel")
Editor:bindWindowBackground(Host, Host, Source)
Target = Instance.new("ModuleScript")
Target.Source = "-- a comment line\nlocal count = 123456\nlocal name = 'a string value'\nreturn { count, name }\n"
Editor:OpenScript(Target)
`,
		"open",
	)
	tick(&env, &v, surface, 30)
	screenshot(surface, "code_default")
	assert(count_color(surface, 255, 0, 128) == 0)
	run(
		&v,
		`
Before = Editor.TextBox.FontFace.Family
Preferences.set("editorColor.keyword", "#FF0080")
Preferences.set("editorColor.string", "#00FF40")
Preferences.set("editorColor.background", "#102030")
Preferences.set("editorFont", "builtin://fonts/SpaceMono-Regular.ttf")
Preferences.set("editorTextSize", 24)
`,
		"customize",
	)
	tick(&env, &v, surface, 30)
	screenshot(surface, "code_custom")
	run(&v, `assert(Editor.TextBox.FontFace.Family == "builtin://fonts/SpaceMono-Regular.ttf" and Editor.TextBox.TextSize == 24)`, "font")
	fmt.println("keyword", count_color(surface, 255, 0, 128), "string", count_color(surface, 0, 255, 64), "background", count_color(surface, 16, 32, 48))
	assert(count_color(surface, 255, 0, 128) > 20)
	assert(count_color(surface, 0, 255, 64) > 20)
	assert(count_color(surface, 16, 32, 48) > WIDTH * HEIGHT / 3)
	run(
		&v,
		`
CodeTheme.resetColors()
Preferences.set("editorFont", "Theme Default")
Preferences.set("editorTextSize", 14)
`,
		"reset",
	)
	tick(&env, &v, surface, 30)
	run(&v, `assert(Editor.TextBox.FontFace.Family == Before, "font did not reset")`, "reset font")
	assert(count_color(surface, 255, 0, 128) == 0)
	assert(count_color(surface, 16, 32, 48) == 0)

	run(
		&v,
		`
Editor:Destroy()
Host:Destroy()
Page = UI.frame(UI.widgetOverlay(), UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), UI.tokens.color.panel)
require("@internal/user")(Page, false)
local function find(root, test)
	for _, item in ipairs(root:GetDescendants()) do
		if test(item) then return item end
	end
end
Find = find
local label = assert(find(Page, function(item) return item.ClassName == "TextLabel" and item.Text == "Editor" end), "no Editor category")
local button = label
while button.ClassName ~= "TextButton" do button = button.Parent end
UI.shared().probe = button
`,
		"settings",
	)
	tick(&env, &v, surface, 20)
	click(&env, &v, surface, `UI.shared().probe`)
	screenshot(surface, "settings_font")
	run(
		&v,
		`
local title = assert(Find(Page, function(item) return item.ClassName == "TextLabel" and item.Text == "Code Colors" end), "no Code Colors section")
Scroller = title
while Scroller.ClassName ~= "ScrollingFrame" do Scroller = Scroller.Parent end
Scroller.CanvasPosition = Vector2.new(0, title.AbsolutePosition.Y - Scroller.AbsolutePosition.Y)
`,
		"scroll",
	)
	tick(&env, &v, surface, 40)
	screenshot(surface, "settings_colors")
	run(
		&v,
		`
local title = assert(Find(Page, function(item) return item.ClassName == "TextLabel" and item.Text == "Keywords" end))
local row = title.Parent.Parent
Swatch = assert(Find(row, function(item) return item.ClassName == "TextButton" and item.AbsoluteSize.X == 26 end))
Row = row
`,
		"swatch",
	)
	click(&env, &v, surface, `Swatch`)
	screenshot(surface, "settings_picker")
	run(&v, `Picker = assert(Find(game:GetService("CoreGui"), function(item) return item.Name == "ColorPicker" and item.Visible end), "picker did not open")
local gap = Swatch.AbsolutePosition.X - (Picker.AbsolutePosition.X + Picker.AbsoluteSize.X)
assert(gap >= 0 and gap < 40, "picker is not beside its swatch: " .. gap)`, "picker")
	run(&v, `
local cancel = assert(Find(Picker, function(item) return item.ClassName == "TextLabel" and item.Text == "Cancel" or item.ClassName == "TextButton" and item.Text == "Cancel" end))
Cancel = cancel.ClassName == "TextButton" and cancel or cancel.Parent
`, "cancel")
	click(&env, &v, surface, `Cancel`)
	run(&v, `
assert(not UI.isAlive(Picker), "picker did not close")
assert(Preferences.get("editorColor.keyword") == "", "cancel stored a color")
`, "cancelled")
	click(&env, &v, surface, `Swatch`)
	run(&v, `Picker = assert(Find(game:GetService("CoreGui"), function(item) return item.Name == "ColorPicker" and item.Visible end))`, "reopen")
	click(&env, &v, surface, `{AbsolutePosition = Picker.AbsolutePosition + Vector2.new(100, 379), AbsoluteSize = Vector2.new(18, 18)}`)
	run(&v, `Picked = Preferences.get("editorColor.keyword"); assert(Picked ~= "", "picking did not store a color")`, "picked")
	click(&env, &v, surface, `{AbsolutePosition = Picker.AbsolutePosition + Vector2.new(130, 424), AbsoluteSize = Vector2.new(112, 26)}`)
	screenshot(surface, "settings_picked")
	run(
		&v,
		`
assert(not UI.isAlive(Picker) and Preferences.get("editorColor.keyword") == Picked)
assert(CodeTheme.toHex(Swatch.BackgroundColor3) == Picked, "swatch did not update")
`,
		"confirmed",
	)
	click(&env, &v, surface, `{AbsolutePosition = Swatch.AbsolutePosition + Vector2.new(32, 0), AbsoluteSize = Swatch.AbsoluteSize}`)
	run(&v, `assert(Preferences.get("editorColor.keyword") == "", "x did not reset the color")`, "reset color")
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
