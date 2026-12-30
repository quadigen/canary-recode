package main

import classes "../src/engine/classes"
import sdl3 "../src/engine/platform"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"

failures := 0

// "|" in before and after marks the caret.
check :: proc(box: ^classes.TextBox, name, before, typed, after: string) {
	at := strings.index_byte(before, '|')
	source, _ := strings.remove(before, "|", 1, context.temp_allocator)
	classes.text_box_set_text(box, source)
	box.cursor_byte = at
	box.selection_anchor = at
	for index in 0 ..< len(typed) {
		switch typed[index] {
		case '\n':
			classes.text_box_handle_monaco_key(box, .RETURN, false, false, false)
		case '\t':
			classes.text_box_handle_monaco_key(box, .TAB, false, false, false)
		case '\r':
			_ = classes.code_run_command(box, "editor.action.insertLineAfter")
		case:
			_ = classes.code_type(box, typed[index:index + 1])
		}
	}
	got := strings.concatenate(
		{box.text[:box.cursor_byte], "|", box.text[box.cursor_byte:]},
		context.temp_allocator,
	)
	if got != after {
		fmt.eprintfln("%s\n  expected %q\n  got      %q", name, after, got)
		failures += 1
	}
}

main :: proc() {
	if !sdl3.Init(sdl3.INIT_VIDEO | sdl3.INIT_EVENTS) {panic("SDL init failure")}
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	ok, err := vm.Run(
		&script_vm,
		`
local box = Instance.new("TextBox")
box.CodeEditor = true
box.AutoClose = true
box.Size = UDim2.fromOffset(800, 600)
_G.box = box
`,
		"code_editor_indent_setup",
	)
	if !ok {fmt.eprintln(err); panic("setup failed")}
	descriptor := classes.Find_Class(&environment.classes, "TextBox")
	box := cast(^classes.TextBox)descriptor.instances[0]
	classes.Update_GUI_Layout(&environment.classes, 800, 600)

	// Closing words line up with the block they belong to.
	check(box, "end", "if a then|", "\nb()\nend", "if a then\n    b()\nend|")
	check(box, "else", "if a then|", "\nb()\nelse\nc()\nend", "if a then\n    b()\nelse\n    c()\nend|")
	check(
		box,
		"elseif",
		"if a then|",
		"\nb()\nelseif c then\nd()\nend",
		"if a then\n    b()\nelseif c then\n    d()\nend|",
	)
	check(box, "until", "repeat|", "\nb()\nuntil a", "repeat\n    b()\nuntil a|")
	check(
		box,
		"nested",
		"for i = 1, 2 do\n    while a do|",
		"\nif b then return end\nc()\nend\nend",
		"for i = 1, 2 do\n    while a do\n        if b then return end\n        c()\n    end\nend|",
	)
	check(
		box,
		"callback",
		"a:Connect(function()\n    b()\n    |\n)",
		"end",
		"a:Connect(function()\n    b()\nend|\n)",
	)
	check(
		box,
		"if expression",
		"if a then\n    local x = if b then 1 else 2\n    |",
		"else",
		"if a then\n    local x = if b then 1 else 2\nelse|",
	)
	check(
		box,
		"words in strings and comments",
		"if a then\n    print('end do') -- end end\n    |",
		"end",
		"if a then\n    print('end do') -- end end\nend|",
	)

	// Names that only start like a closing word stay where they are.
	check(box, "endpoint", "if a then\n    |", "endpoint = 1", "if a then\n    endpoint = 1|")
	check(box, "nothing to close", "a()\n    |", "end", "a()\n    end|")
	check(box, "wrong block", "repeat\n    |", "end", "repeat\n    end|")

	// Undo gives the typing back as one step.
	classes.text_box_set_text(box, "if a then\n    ")
	box.cursor_byte = len(box.text)
	box.selection_anchor = box.cursor_byte
	for c in ([]string{"e", "n", "d"}) {_ = classes.code_type(box, c)}
	classes.text_box_handle_monaco_key(box, .Z, false, true, false)
	if box.text != "if a then\n    " {
		fmt.eprintfln("undo: got %q", box.text)
		failures += 1
	}

	// Function headers with types open a block.
	for header in ([]string {
			"function a()",
			"local function a(b, c)",
			"function a.b:c(d)",
			"function a(b: number): number",
			"function a(b): (number, string)",
			"function a<T>(b: T): T",
			"function a(b: () -> ())",
			"a:Connect(function(b: Player)",
			"local a = function(): boolean",
		}) {
		check(
			box,
			header,
			strings.concatenate({header, "|"}, context.temp_allocator),
			"\n",
			strings.concatenate({header, "\n    |"}, context.temp_allocator),
		)
	}
	for line in ([]string {
			"a(b)",
			"function a() end",
			"local a = function(b): number return b end",
			"-- what to do",
			"a() -- then",
			"local undo",
			"print('function a()')",
		}) {
		check(
			box,
			line,
			strings.concatenate({line, "|"}, context.temp_allocator),
			"\n",
			strings.concatenate({line, "\n|"}, context.temp_allocator),
		)
	}

	// Ctrl+Enter follows the same rule.
	check(box, "line below", "if a| then", "\r", "if a then\n    |")

	// A file indented with tabs keeps tabs.
	check(box, "tabs", "if a then\n\tb()\nend\nif c then|", "\n", "if a then\n\tb()\nend\nif c then\n\t|")
	check(box, "tab key", "if a then\n\tb()\nend\n|", "\t", "if a then\n\tb()\nend\n\t|")
	check(box, "spaces", "if a then\n    b()\nend\nif c then|", "\n", "if a then\n    b()\nend\nif c then\n    |")

	if failures > 0 {
		fmt.eprintfln("%d indentation cases failed", failures)
		os.exit(1)
	}
	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("CODE_EDITOR_INDENT_SMOKE_PASSED")
}
