package main

import classes "../src/engine/classes"
import sdl3 "../src/engine/platform"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("multi-cursor smoke setup failed")
	}
}

expect_text :: proc(box: ^classes.TextBox, expected, label: string) {
	if box.text != expected {
		fmt.eprintfln("%s: expected %q, got %q", label, expected, box.text)
		panic("multi-cursor text mismatch")
	}
}

expect_cursors :: proc(box: ^classes.TextBox, expected: int, label: string) {
	if classes.text_box_cursor_count(box) != expected {
		fmt.eprintfln(
			"%s: expected %d cursors, got %d",
			label,
			expected,
			classes.text_box_cursor_count(box),
		)
		panic("multi-cursor count mismatch")
	}
}

key :: proc(
	box: ^classes.TextBox,
	scancode: sdl3.Scancode,
	shift := false,
	shortcut := false,
	alt := false,
) {
	classes.text_box_handle_monaco_key(box, scancode, shift, shortcut, alt)
}

type_text :: proc(box: ^classes.TextBox, text: string) {
	classes.code_type(box, text)
}

main :: proc() {
	ok := sdl3.Init(sdl3.INIT_VIDEO | sdl3.INIT_EVENTS)
	if !ok {
		fmt.eprintln("SDL_Init failed: ", sdl3.GetError())
		panic("SDL init failure")
	}
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	run_script(
		&script_vm,
		`
local box = Instance.new("TextBox")
box.CodeEditor = true
box.AutoClose = false
box.Size = UDim2.fromOffset(800, 600)
box.Text = "local foo = 1\nprint(foo)\nfoo = foo + 1"
_G.box = box
`,
		"multi_cursor_setup",
	)
	descriptor := classes.Find_Class(&environment.classes, "TextBox")
	assert(descriptor != nil && len(descriptor.instances) == 1)
	box := cast(^classes.TextBox)descriptor.instances[0]
	classes.Update_GUI_Layout(&environment.classes, 800, 600)

	// Ctrl+D: first selects the word, then adds whole-word occurrences.
	box.cursor_byte = 7 // inside "foo" on line 1
	box.selection_anchor = 7
	key(box, .D, shortcut = true)
	expect_cursors(box, 1, "select word")
	if box.selection_anchor != 6 || box.cursor_byte != 9 {panic("Ctrl+D did not select foo")}
	key(box, .D, shortcut = true)
	key(box, .D, shortcut = true)
	key(box, .D, shortcut = true)
	expect_cursors(box, 4, "Ctrl+D x4")

	// Typing replaces every selection, and is one undo step.
	type_text(box, "bar")
	expect_text(box, "local bar = 1\nprint(bar)\nbar = bar + 1", "type at 4 cursors")
	key(box, .BACKSPACE)
	expect_text(box, "local ba = 1\nprint(ba)\nba = ba + 1", "backspace at 4 cursors")
	key(box, .Z, shortcut = true)
	expect_text(box, "local bar = 1\nprint(bar)\nbar = bar + 1", "undo backspace")
	expect_cursors(box, 4, "undo restores cursors")
	key(box, .Z, shortcut = true)
	expect_text(box, "local foo = 1\nprint(foo)\nfoo = foo + 1", "undo typing")
	key(box, .Y, shortcut = true)
	expect_text(box, "local bar = 1\nprint(bar)\nbar = bar + 1", "redo typing")

	// Ctrl+Shift+L: every occurrence at once; Escape collapses.
	box.cursor_byte = 7
	box.selection_anchor = 7
	key(box, .L, shift = true, shortcut = true)
	expect_cursors(box, 4, "select all occurrences")
	key(box, .ESCAPE)
	expect_cursors(box, 1, "escape collapses")

	// Ctrl+U removes the last added cursor.
	box.cursor_byte = 0
	box.selection_anchor = 0
	classes.code_run_command(box, "editor.action.insertCursorBelow")
	classes.code_run_command(box, "editor.action.insertCursorBelow")
	expect_cursors(box, 3, "add cursor below x2")
	key(box, .U, shortcut = true)
	expect_cursors(box, 2, "cursor undo")

	// Home/End and typing at line starts.
	key(box, .HOME)
	type_text(box, "-- ")
	expect_text(box, "-- local bar = 1\n-- print(bar)\nbar = bar + 1", "comment two lines")
	key(box, .ESCAPE)

	// Shift+Alt+I puts a cursor at the end of every selected line.
	classes.text_box_select_all(box)
	key(box, .I, shift = true, alt = true)
	expect_cursors(box, 3, "cursors at line ends")
	type_text(box, ";")
	expect_text(box, "-- local bar = 1;\n-- print(bar);\nbar = bar + 1;", "append at line ends")

	// Copy with several cursors and paste distributes one line per cursor.
	box.cursor_byte = 0
	box.selection_anchor = 0
	classes.text_box_collapse_cursors(box)
	run_script(&script_vm, `_G.box.Text = "a\nb\nc"`, "multi_cursor_reset")
	box.cursor_byte = 0
	box.selection_anchor = 1
	key(box, .D, shortcut = true) // "a" has no other occurrence
	classes.text_box_select_all(box)
	key(box, .I, shift = true, alt = true)
	expect_cursors(box, 3, "line ends for paste")
	key(box, .HOME)
	key(box, .END, shift = true)
	key(box, .C, shortcut = true)
	key(box, .END)
	key(box, .V, shortcut = true)
	expect_text(box, "aa\nbb\ncc", "paste distributes lines")

	// Alt+Click toggles cursors.
	classes.text_box_collapse_cursors(box)
	if !classes.text_box_toggle_cursor_at(box, 4) {panic("alt click should add")}
	expect_cursors(box, 2, "alt click adds")
	if classes.text_box_toggle_cursor_at(box, 4) {panic("alt click should remove")}
	expect_cursors(box, 1, "alt click on a cursor removes it")

	// Alt+drag / Alt+double-click: a word selection next to an existing one.
	run_script(&script_vm, `_G.box.Text = "red green blue"`, "multi_cursor_alt_word")
	classes.text_box_collapse_cursors(box)
	box.selection_anchor, box.cursor_byte = 0, 3 // "red" selected
	classes.text_box_toggle_cursor_at(box, 11)
	classes.text_box_select_word_at(box, 11)
	classes.text_box_normalize_cursors(box)
	expect_cursors(box, 2, "alt double-click keeps the first selection")
	type_text(box, "x")
	expect_text(box, "x green x", "typing over two word selections")
	classes.text_box_collapse_cursors(box)

	// Double-click a word, keep the button down and drag: grows by words.
	run_script(&script_vm, `_G.box.Text = "alpha beta gamma\ndelta"`, "word_drag")
	classes.text_box_select_word_at(box, 7) // "beta"
	box.drag_unit = .Word
	box.drag_origin_start, box.drag_origin_end = 6, 10
	classes.text_box_drag_to(box, 13) // inside "gamma"
	if box.selection_anchor != 6 ||
	   box.cursor_byte != 16 {panic("word drag right should select beta gamma")}
	classes.text_box_drag_to(box, 2) // inside "alpha"
	if box.selection_anchor != 10 ||
	   box.cursor_byte != 0 {panic("word drag left should select alpha beta")}
	classes.text_box_drag_to(box, 8) // back inside "beta"
	if box.selection_anchor != 6 ||
	   box.cursor_byte != 10 {panic("word drag back keeps the clicked word")}
	box.drag_unit = .Line
	box.drag_origin_start, box.drag_origin_end = 0, 17
	classes.text_box_drag_to(box, 19)
	if box.selection_anchor != 0 ||
	   box.cursor_byte != 22 {panic("line drag should select both lines")}
	box.drag_unit = .Character

	// Column selection over three lines.
	run_script(&script_vm, `_G.box.Text = "abcd\nabcd\nabcd"`, "multi_cursor_column")
	box.cursor_byte, box.selection_anchor = 0, 0
	classes.code_run_command(box, "cursorColumnSelectDown")
	classes.code_run_command(box, "cursorColumnSelectDown")
	classes.code_run_command(box, "cursorColumnSelectRight")
	classes.code_run_command(box, "cursorColumnSelectRight")
	expect_cursors(box, 3, "column select")
	key(box, .DELETE)
	expect_text(box, "cd\ncd\ncd", "delete column selection")

	// Overlapping cursors merge instead of editing twice.
	classes.text_box_collapse_cursors(box)
	run_script(&script_vm, `_G.box.Text = "xy"`, "multi_cursor_merge")
	box.cursor_byte = 1
	box.selection_anchor = 1
	classes.text_box_push_cursor(box, classes.Text_Cursor{cursor = 2, anchor = 2})
	key(box, .BACKSPACE)
	key(box, .BACKSPACE)
	expect_text(box, "", "backspace merges cursors")
	expect_cursors(box, 1, "merged to one cursor")

	// Luau API: GetCursors/SetCursors (primary first) and the commands.
	run_script(
		&script_vm,
		`
local box = _G.box
box.Text = "one two one two one"
box:SetCursors({ { Position = 4, Anchor = 1 }, { Position = 12, Anchor = 9 } })
assert(box.CursorCount == 2, "SetCursors count " .. box.CursorCount)
local cursors = box:GetCursors()
assert(#cursors == 2 and cursors[1].Position == 4 and cursors[1].Anchor == 1, "primary first")
assert(cursors[2].Position == 12 and cursors[2].Anchor == 9, "secondary")
box:RemoveSecondaryCursors()
assert(box.CursorCount == 1)
box:SetCursors({ { Position = 1, Anchor = 4 } })
box:AddNextOccurrence()
box:AddNextOccurrence()
assert(box.CursorCount == 3, "AddNextOccurrence count " .. box.CursorCount)
assert(box:CursorUndo() == true and box.CursorCount == 2)
`,
		"multi_cursor_luau_api",
	)

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("TEXT_BOX_MULTI_CURSOR_SMOKE_PASSED")
}
