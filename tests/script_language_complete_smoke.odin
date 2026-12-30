#+build !js
package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import packages "../src/engine/packages"
import sdl "../src/engine/platform"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"

WIDTH :: 1100
HEIGHT :: 700

env: runtime.Environment
v: vm.VM
surface: ^kineffi.KineSkiaSurface

run :: proc(source: string, location := #caller_location) {
	ok, err := vm.RunInternal(&v, source, "script_language_complete")
	fmt.assertf(ok, "%v: %s", location, err)
}

tick :: proc(count: int) {
	for _ in 0 ..< count {
		kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 255)
		runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		runtime.Environment_Render_2D(&env, &v, surface, WIDTH, HEIGHT, 1.0 / 60.0)
		runtime.Environment_Render_Overlay(&env, &v, surface, WIDTH, HEIGHT, 1.0 / 60.0)
		sdl.Delay(5)
	}
}

until :: proc(check: string, location := #caller_location) {
	for _ in 0 ..< 600 {
		ok, _ := vm.RunInternal(&v, check, "check")
		if ok {return}
		tick(1)
	}
	run(check, location)
}

editor_box :: proc() -> ^classes.TextBox {
	for instance in classes.Find_Class(&env.classes, "TextBox").instances {
		box := cast(^classes.TextBox)instance
		if box.name == "ProbeCode" {return box}
	}
	panic("no code editor")
}

is_kind :: proc(text: string, kind: classes.Code_Token_Kind, location := #caller_location) {
	box := editor_box()
	at := strings.index(box.text, text)
	assert(at >= 0, text, location)
	found := classes.code_token_kind_at(&box.code.set, box.line_starts[:], len(box.text), at + 1)
	fmt.assertf(found == kind, "%v: %q is %v, not %v", location, text, found, kind)
}

type_text :: proc(text: string) {
	box := editor_box()
	for index in 0 ..< len(text) {
		_ = classes.code_type(box, text[index:index + 1])
		tick(2)
	}
}

screenshot :: proc(name: string) {
	if len(os.args) < 5 {return}
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	defer delete(pixels)
	assert(kineffi.Kine_Skia_Surface_ReadPixels(surface, 0, 0, WIDTH, HEIGHT, raw_data(pixels), WIDTH * 4) != 0)
	output: [dynamic]u8
	defer delete(output)
	append(&output, fmt.tprintf("P6\n%d %d\n255\n", WIDTH, HEIGHT))
	for i := 0; i < len(pixels); i += 4 {append(&output, ..pixels[i:i + 3])}
	_ = os.write_entire_file(fmt.tprintf("%s/%s.ppm", os.args[4], name), output[:])
}

main :: proc() {
	if len(os.args) < 4 || !os.is_directory(os.args[3]) {
		fmt.println("SKIP script_language_complete_smoke: needs the C# extension, the Tiny extension and kinemium-editor/internal")
		return
	}
	data_dir, data_err := os.make_directory_temp("", "kinemium-complete-*", context.allocator)
	assert(data_err == nil)
	defer _ = os.remove_all(data_dir)
	assert(os.set_env("XDG_DATA_HOME", data_dir) == nil)
	v = vm.New()
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &v, &view, .Editor)
	surface = kineffi.Kine_Skia_Surface_Create(WIDTH, HEIGHT)
	assert(surface != nil)
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, os.args[3]))
	loader := cast(^services.NativePluginLoader)services.Ensure_Service(&env.services, "NativePluginLoader")
	for path in os.args[1:3] {
		loaded, load_error := services.native_plugin_loader_load(loader, path)
		fmt.assertf(loaded, "%s", load_error)
	}

	run(`
UI = require("@internal/editor_ui")
Host = UI.frame(UI.widgetOverlay(), UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), UI.tokens.color.canvas)
Editor = require("@internal/code_editor").new(Host)
Editor.TextBox.Name = "ProbeCode"
UI.shared().scriptDiagnostics = true
function Suggested(name)
	for _, item in ipairs(Editor.suggestions) do
		if item.name == name then return item end
	end
end
function Open(language, source)
	local script = Instance.new("Script")
	script.Name = "Typed"
	script.Enabled = false
	script.Language = language
	script.Source = source
	script.Parent = workspace
	Editor:OpenScript(script)
	return script
end
Typed = Open("C#", "// Spins a part\nvar part = new Part();\n")`)
	tick(20)
	run(`Editor.TextBox:CaptureFocus() Editor:setCaret(#Editor.TextBox.Text + 1)`)
	tick(5)
	is_kind("//", .Comment)
	is_kind("var", .Keyword)
	is_kind("new", .Keyword)
	type_text("part.Tra")
	until(`assert(Suggested("Transparency"), "no Transparency in the popup: " .. #Editor.suggestions)`)
	tick(10)
	screenshot("csharp_complete")
	run(`
assert(Editor.suggestions[1].name == "Transparency", Editor.suggestions[1].name)
Editor:acceptSuggestion(1)`)
	tick(5)
	run(`assert(string.find(Editor.TextBox.Text, "\npart.Transparency", 1, true), Editor.TextBox.Text)`)
	type_text(" = nope;")
	until(`
local found
for _, item in ipairs(Editor.diagnostics) do
	if item.Line == 3 and string.find(item.Message, "nope", 1, true) then found = true end
end
assert(found, "the mistake was not marked")`)
	tick(10)
	screenshot("csharp_error")
	fmt.println("C# popup and mistakes ok")

	for language in ([]string{"C#", "Tiny"}) {
		run(fmt.tprintf(`Typed = Open("%s", "")`, language))
		tick(20)
		run(`Editor.TextBox:CaptureFocus() Editor:setCaret(1)`)
		tick(40)
		type_text("wor")
		tick(40)
		type_text("k = \"a\";")
		box := editor_box()
		box.selection_anchor = 0
		box.cursor_byte = len(box.text)
		_ = classes.code_type(box, "x")
		tick(20)
		classes.text_box_set_text(box, "")
		tick(40)
		type_text("(")
		tick(40)
	}
	fmt.println("empty scripts ok")

	run(`Typed = Open("Tiny", "let total = 1\n")`)
	tick(20)
	run(`Editor.TextBox:CaptureFocus() Editor:setCaret(#Editor.TextBox.Text + 1)`)
	tick(5)
	is_kind("let", .Keyword)
	type_text("re")
	until(`assert(Suggested("return") and Suggested("return").kind == "Keyword", "no Tiny keyword")`)
	type_text("turn to")
	until(`assert(Suggested("total") and not Suggested("tostring"), "no word from the file")`)
	screenshot("tiny_complete")
	type_text(" # le")
	tick(10)
	run(`assert(#Editor.suggestions == 0, "suggests inside a comment")`)
	fmt.println("Tiny words ok")

	run(`Typed = Open("Luau", "")`)
	tick(20)
	run(`Editor.TextBox:CaptureFocus()`)
	type_text("local a = ")
	is_kind("local", .Keyword)
	type_text("works")
	until(`assert(Suggested("workspace"), "Luau suggestions stopped working")`)
	fmt.println("script_language_complete_smoke ok")
	os.exit(0)
}
