#+build !js
package main

import classes "../src/engine/classes"
import sdl3 "../src/engine/platform"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:math/rand"
import "core:os"
import "core:strings"
import "core:time"

script_vm: vm.VM
environment: engine_runtime.Environment
box: ^classes.TextBox

calls := 0
mode := 0

expect :: proc(ok: bool, message: string, location := #caller_location) {
	if !ok {
		fmt.eprintln(location, message)
		os.exit(1)
	}
}

run :: proc(source: string, location := #caller_location) {
	ok, err := vm.Run(&script_vm, source, "script_syntax")
	expect(ok, err, location)
}

kind_of :: proc(text: string, occurrence := 0) -> classes.Code_Token_Kind {
	settle()
	at := 0
	for _ in 0 ..= occurrence {
		found := strings.index(box.text[at:], text)
		if found < 0 {return .Plain}
		at += found + 1
	}
	return classes.code_token_kind_at(
		&box.code.set,
		box.line_starts[:],
		len(box.text),
		at,
	)
}

settle :: proc() {
	for _ in 0 ..< 1000 {
		classes.code_tokens_ensure(box)
		if box.code.set_ready {return}
	}
	expect(false, "highlighting never finished")
}

is_kind :: proc(
	text: string,
	kind: classes.Code_Token_Kind,
	occurrence := 0,
	location := #caller_location,
) {
	found := kind_of(text, occurrence)
	expect(found == kind, fmt.tprintf("%q is %v, not %v", text, found, kind), location)
}

fake :: proc "c" (
	user_data: rawptr,
	line: [^]u8,
	length: u32,
	state: ^u64,
	tokens: [^]classes.Code_Syntax_Token,
	capacity: u32,
	count: ^u32,
) -> bool {
	context = runtime.default_context()
	calls += 1
	text := string(line[:length])
	if mode == 1 {return false}
	if mode == 2 {time.sleep(120 * time.Millisecond)}
	if text == "<<" {state^ = 1}
	tokens[0] = {0, u32(state^ == 1 ? classes.Code_Token_Kind.Comment : classes.Code_Token_Kind.Keyword)}
	if text == ">>" {state^ = 0}
	count^ = length > 0 ? 1 : 0
	if mode == 3 {
		tokens[0].kind = 200
	}
	return true
}

type :: proc(typed: string) {
	for index in 0 ..< len(typed) {
		if typed[index] == '\n' {
			classes.text_box_handle_monaco_key(box, .RETURN, false, false, false)
		} else {
			_ = classes.code_type(box, typed[index:index + 1])
		}
	}
}

main :: proc() {
	expect(sdl3.Init(sdl3.INIT_VIDEO | sdl3.INIT_EVENTS), "SDL did not start")
	script_vm = vm.New()
	engine_runtime.Environment_Init(&environment, &script_vm)
	run(`
local box = Instance.new("TextBox")
box.CodeEditor = true
box.AutoClose = true
box.AutoCloseQuotes = true
box.Size = UDim2.fromOffset(800, 600)
_G.box = box
box:SetEditorLanguage("C#")`)
	box = cast(^classes.TextBox)classes.Find_Class(&environment.classes, "TextBox").instances[0]
	classes.Update_GUI_Layout(&environment.classes, 800, 600)
	classes.text_box_set_text(box, "int x = 1; // note")
	is_kind("int", .Plain)

	manifest, _ := os.read_entire_file("extensions/csharp/extension.json", context.allocator)
	value, parse_error := json.parse(manifest)
	expect(parse_error == nil, "the C# manifest is not JSON")
	language := value.(json.Object)["languages"].(json.Array)[0].(json.Object)
	syntax, problem := classes.code_syntax_parse("C#", language["syntax"])
	expect(problem == "", problem)
	classes.code_syntax_add(syntax)
	is_kind("int", .Type)
	is_kind("1", .Number)
	is_kind("note", .Comment)

	classes.text_box_set_text(
		box,
		"#:package A@1\nvar a = $\"hi {x}\\n\"; /* one\nreturn */ return 0xFF;\nvar s = \"\"\"\nreturn \"q\"\n\"\"\"; await Wait();\nvar bad = \"open\nvar c = 'x'; @\"a\nb\" new Part();",
	)
	is_kind("#:package", .Annotation)
	is_kind("var", .Keyword)
	is_kind("hi", .String)
	is_kind("\\n", .Escape)
	is_kind("return", .Comment)
	is_kind("return", .Keyword, 1)
	is_kind("0xFF", .Number_Hex)
	is_kind("return", .String, 2)
	is_kind("await", .Keyword)
	is_kind("Wait", .Global)
	is_kind("open", .Invalid_String)
	is_kind("var", .Keyword, 3)
	is_kind("b\" new", .String)
	is_kind("new", .Keyword)
	is_kind("Part", .Identifier)
	expect(len(box.code.set.brackets) == 4, "brackets were not matched")
	fmt.println("rules ok")

	classes.text_box_set_text(box, "")
	type("if (a)\n{\nb(\"c\");")
	expect(strings.contains(box.text, "{\n    b(\"c\");\n}"), box.text)
	classes.text_box_set_text(box, "a();")
	_ = classes.code_run_command(box, "editor.action.commentLine")
	expect(box.text == "// a();", box.text)
	fmt.println("brackets, quotes, indent and comments ok")

	builder := strings.builder_make()
	for index in 0 ..< 20000 {fmt.sbprintfln(&builder, "    var value%d = Compute(%d, \"text\"); // line", index, index)}
	classes.text_box_set_text(box, strings.to_string(builder))
	settle()
	box.cursor_byte = len(box.text) / 2
	box.selection_anchor = box.cursor_byte
	slowest: time.Duration
	for _ in 0 ..< 30 {
		_ = classes.code_type(box, "x")
		began := time.tick_now()
		classes.code_tokens_ensure(box)
		slowest = max(slowest, time.tick_since(began))
	}
	fmt.println("one key in 20,000 lines, rules:", slowest)
	rules_slowest := slowest

	classes.code_syntax_set_tokenizer("Fake", fake, nil)
	run(`_G.box:SetEditorLanguage("Fake")`)
	classes.text_box_set_text(box, "one\n<<\ntwo\n>>\nthree")
	is_kind("one", .Keyword)
	is_kind("two", .Comment)
	is_kind("three", .Keyword)
	calls = 0
	classes.text_box_set_text(box, "one\n<<\ntwo!\n>>\nthree")
	is_kind("two", .Comment)
	expect(calls == 1, fmt.tprintf("%d lines were highlighted again, not 1", calls))
	calls = 0
	classes.text_box_set_text(box, "one\n<\ntwo!\n>>\nthree")
	is_kind("two", .Keyword)
	expect(calls == 3, fmt.tprintf("%d lines were highlighted again, not 3", calls))
	calls = 0
	classes.text_box_set_text(box, "one\nnew\n<\ntwo!\n>>\nthree")
	is_kind("three", .Keyword)
	expect(calls == 1, fmt.tprintf("%d lines were highlighted again, not 1", calls))

	classes.text_box_set_text(box, strings.to_string(builder))
	settle()
	box.cursor_byte = len(box.text) / 2
	box.selection_anchor = box.cursor_byte
	slowest = 0
	calls = 0
	for _ in 0 ..< 30 {
		_ = classes.code_type(box, "x")
		began := time.tick_now()
		classes.code_tokens_ensure(box)
		slowest = max(slowest, time.tick_since(began))
	}
	fmt.println("one key in 20,000 lines, callback:", slowest, "calls:", calls)
	expect(calls == 30, "typing highlighted more than the changed line")
	when !ODIN_DEBUG {
		expect(rules_slowest < 16 * time.Millisecond, "typing is slow with rules")
		expect(slowest < 16 * time.Millisecond, "typing is slow with a callback")
	}

	classes.text_box_set_text(box, "one")
	for broken in 1 ..= 3 {
		mode = broken
		classes.code_syntax_set_tokenizer("Fake", fake, nil)
		calls = 0
		classes.text_box_set_text(box, "alpha\nbeta")
		is_kind("alpha", .Identifier)
		expect(calls == 1, "a broken highlighter was called again")
	}
	mode = 0
	classes.code_syntax_set_tokenizer("Fake", fake, nil)
	for language in ([]string{"C#", "Fake"}) {
		run(fmt.tprintf(`_G.box:SetEditorLanguage("%s")`, language))
		classes.text_box_set_text(box, "")
		settle()
		type("x")
		settle()
		classes.text_box_set_text(box, "")
		settle()
		pieces := []string{"", "\n", "a", "\"", "/*", "*/", "{", "}", "é", "\t", "'", "\\", "#", "\"\"\"\n", "<<\n", ">>\n", "// x", "0x1F "}
		for _ in 0 ..< 4000 {
			start := rand.int_max(len(box.text) + 1)
			finish := min(len(box.text), start + rand.int_max(12))
			for start > 0 && start < len(box.text) && box.text[start] & 0xC0 == 0x80 {start -= 1}
			for finish < len(box.text) && box.text[finish] & 0xC0 == 0x80 {finish += 1}
			edited := strings.concatenate({box.text[:start], rand.choice(pieces), rand.choice(pieces), box.text[finish:]})
			if rand.int_max(200) == 0 {delete(edited); edited = strings.clone("")}
			classes.text_box_set_text(box, edited)
			delete(edited)
			settle()
			reused := strings.clone(fmt.tprint(box.code.set.tokens[:]), context.temp_allocator)
			classes.code_syntax_revision += 1
			settle()
			expect(reused == fmt.tprint(box.code.set.tokens[:]), fmt.tprintf("%s: reused lines are coloured differently in %q", language, box.text))
			free_all(context.temp_allocator)
		}
		classes.text_box_set_text(box, "")
		box.cursor_byte = 0
		box.selection_anchor = 0
		for command in ([]string{"editor.action.commentLine", "editor.action.blockComment", "editor.action.formatDocument"}) {
			_ = classes.code_run_command(box, command)
			settle()
		}
	}
	fmt.println("empty text and random edits ok")
	classes.code_syntax_remove("Fake")
	classes.text_box_set_text(box, "alpha")
	is_kind("alpha", .Plain)
	fmt.println("callback, reuse and fallback ok")
	fmt.println("script_syntax_smoke ok")
}
