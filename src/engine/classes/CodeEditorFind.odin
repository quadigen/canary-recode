package classes

import "base:runtime"
import kineffi "../bindings"
import sdl3 "../platform"
import "core:fmt"
import "core:math"
import "core:strings"
import "core:text/regex"

CODE_ICON_FONT :: #load("../assets/codicon.ttf")
CODE_FIND_LIMIT :: 19999

Code_Find_Focus :: enum u8 {
	None,
	Find,
	Replace,
}

Code_Field :: struct {
	text:           string,
	cursor, anchor: int,
	scroll:         f32,
}

Code_Find :: struct {
	visible:        bool,
	replacing:      bool,
	focus:          Code_Find_Focus,
	find, replace:  Code_Field,
	match_case:     bool,
	whole_word:     bool,
	regex:          bool,
	preserve_case:  bool,
	scopes:         [dynamic]Code_Range,
	shown:          f32,
	animation:      f32,
	start_position: int,
	landed:         Code_Range,
	revision:       u64,
	dirty:          bool,
	highlight:      int,
}

Code_Find_Part :: enum u8 {
	None,
	Expand,
	Find_Input,
	Case,
	Word,
	Regex,
	Previous,
	Next,
	Selection,
	Close,
	Replace_Input,
	Preserve_Case,
	Replace_One,
	Replace_All,
}

Code_Find_Layout :: struct {
	x, y, width, height: f32,
	parts:               [Code_Find_Part][4]f32,
	count:               [4]f32,
}

@(private = "file")
icon_typeface: ^kineffi.KineSkiaTypeface

code_find_destroy :: proc(find: ^Code_Find) {
	delete(find.find.text)
	delete(find.replace.text)
	delete(find.scopes)
	find^ = {}
}

@(private = "file")
field_set :: proc(field: ^Code_Field, value: string) {
	next := strings.clone(value)
	delete(field.text)
	field.text = next
	field.cursor = clamp(field.cursor, 0, len(next))
	field.anchor = clamp(field.anchor, 0, len(next))
}

@(private = "file")
field_insert :: proc(field: ^Code_Field, value: string) {
	start, finish := min(field.cursor, field.anchor), max(field.cursor, field.anchor)
	next := strings.concatenate({field.text[:start], value, field.text[finish:]})
	delete(field.text)
	field.text = next
	field.cursor = start + len(value)
	field.anchor = field.cursor
}

@(private = "file")
field_word :: proc(field: ^Code_Field, forward: bool) -> int {
	i := field.cursor
	if forward {
		for i < len(field.text) && code_word_class(field.text[i]) != 0 {i += 1}
		for i < len(field.text) && code_word_class(field.text[i]) == 0 {i += 1}
	} else {
		for i > 0 && code_word_class(field.text[i - 1]) != 0 {i -= 1}
		for i > 0 && code_word_class(field.text[i - 1]) == 0 {i -= 1}
	}
	return i
}

@(private = "file")
field_key :: proc(field: ^Code_Field, scancode: sdl3.Scancode, ctrl, shift: bool) -> bool {
	start, finish := min(field.cursor, field.anchor), max(field.cursor, field.anchor)
	#partial switch scancode {
	case .LEFT:
		target := field_word(field, false) if ctrl else text_box_utf8_prev_boundary(field.text, field.cursor)
		if !shift && !ctrl && start != finish {target = start}
		field.cursor = target
		if !shift {field.anchor = target}
	case .RIGHT:
		target := field_word(field, true) if ctrl else text_box_utf8_next_boundary(field.text, field.cursor)
		if !shift && !ctrl && start != finish {target = finish}
		field.cursor = target
		if !shift {field.anchor = target}
	case .HOME:
		field.cursor = 0
		if !shift {field.anchor = 0}
	case .END:
		field.cursor = len(field.text)
		if !shift {field.anchor = field.cursor}
	case .BACKSPACE:
		if start == finish {
			field.anchor = field_word(field, false) if ctrl else text_box_utf8_prev_boundary(field.text, field.cursor)
		}
		if field.anchor != field.cursor {field_insert(field, "")}
	case .DELETE:
		if start == finish {
			field.anchor = field_word(field, true) if ctrl else text_box_utf8_next_boundary(field.text, field.cursor)
		}
		if field.anchor != field.cursor {field_insert(field, "")}
	case .A:
		if !ctrl {return false}
		field.anchor, field.cursor = 0, len(field.text)
	case .C, .X:
		if !ctrl {return false}
		if start == finish {return true}
		value := strings.clone_to_cstring(field.text[start:finish], context.temp_allocator)
		_ = sdl3.SetClipboardText(value)
		if scancode == .X {field_insert(field, "")}
	case .V:
		if !ctrl {return false}
		clipboard := sdl3.GetClipboardText()
		if clipboard == nil {return true}
		defer sdl3.free(rawptr(clipboard))
		value, _ := strings.replace_all(string(cstring(clipboard)), "\r", "", context.temp_allocator)
		if line := strings.index_byte(value, '\n'); line >= 0 {value = value[:line]}
		field_insert(field, value)
	case:
		return false
	}
	return true
}

@(private = "file")
active_field :: proc(box: ^TextBox) -> ^Code_Field {
	find := &box.code.find
	return &find.replace if find.focus == .Replace else &find.find
}

code_find_height :: proc(box: ^TextBox) -> f32 {
	return 62 if box.code.find.replacing else 33
}

@(private = "file")
update_space :: proc(box: ^TextBox, adjust: bool) {
	wanted: f32 = 0
	if box.code.find.visible {wanted = code_find_height(box)}
	delta := wanted - box.code.suggest_space_top
	if delta == 0 {return}
	box.code.suggest_space_top = wanted
	if adjust {code_scroll_to(box, box.scroll_target_x, box.scroll_target_y + delta, true)}
}

@(private = "file")
set_focus :: proc(box: ^TextBox, focus: Code_Find_Focus, select_all: bool) {
	find := &box.code.find
	find.focus = focus
	box.code.highlight_ready = false
	if focus == .None {
		if !box.text_editable && box.focused && TEXTBOX_IS_USED {
			window := sdl3.GetKeyboardFocus()
			if window != nil {_ = sdl3.StopTextInput(window)}
			TEXTBOX_IS_USED = false
		}
	} else {
		if !box.focused {TextBox_focus(box)}
		window := sdl3.GetKeyboardFocus()
		if window != nil {
			_ = sdl3.StartTextInput(window)
			TEXTBOX_IS_USED = true
		}
		if select_all {
			field := active_field(box)
			field.anchor, field.cursor = 0, len(field.text)
		}
	}
	box.caret_timer = 0
	gui_invalidate_draw(&box.object)
}

code_find_blur :: proc(box: ^TextBox) {
	if box.code.find.focus != .None {set_focus(box, .None, false)}
}

@(private = "file")
escape_pattern :: proc(value: string) -> string {
	builder := strings.builder_make(context.temp_allocator)
	for i in 0 ..< len(value) {
		if strings.index_byte("\\{}*+?|^$.[]()", value[i]) >= 0 {strings.write_byte(&builder, '\\')}
		strings.write_byte(&builder, value[i])
	}
	return strings.to_string(builder)
}

@(private = "file")
seed :: proc(box: ^TextBox, allow_word: bool) -> bool {
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	if start == finish {
		if !allow_word {return false}
		ok: bool
		start, finish, ok = code_word_at(box, start)
		if !ok {return false}
	}
	value := box.text[start:finish]
	if len(value) == 0 || strings.index_byte(value, '\n') >= 0 {return false}
	if box.code.find.regex {value = escape_pattern(value)}
	field_set(&box.code.find.find, value)
	return true
}

code_find_open :: proc(box: ^TextBox, replacing: bool, focus := true) {
	if box == nil || !box.code_editor {return}
	find := &box.code.find
	was_visible := find.visible
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	target := Code_Find_Focus.Find
	if replacing {
		seeded := false
		if start != finish && find.focus != .Find {seeded = seed(box, false)}
		if find.focus == .Find || seeded {target = .Replace}
		if box.text_editable {find.replacing = true} else {target = .Find}
	} else if find.focus == .None {
		_ = seed(box, true)
	}
	if !was_visible {
		clear(&find.scopes)
		find.start_position = box.cursor_byte
		find.landed = {start, finish}
	}
	find.visible = true
	find.dirty = true
	layout := code_layout(box)
	adjust := true
	if start != finish || replacing {
		lines := code_visual_lines(box)
		row := code_row_of(box, lines, start)
		top := f32(row) * layout.line_height - box.scroll_y
		if top < code_find_height(box) {
			widget := code_find_layout(box, layout)
			left := layout.content_left + code_visual_x(box, lines[row], start) - box.scroll_x
			right := layout.content_left + code_visual_x(box, lines[row], min(finish, lines[row].finish)) - box.scroll_x
			if finish > lines[row].finish || left > widget.x || right > widget.x {adjust = false}
		}
	}
	update_space(box, adjust)
	if focus {set_focus(box, target, true)}
	code_find_update(box)
	gui_invalidate_draw(&box.object)
}

code_find_close :: proc(box: ^TextBox) {
	if box == nil {return}
	find := &box.code.find
	if !find.visible {return}
	find.visible = false
	clear(&find.scopes)
	clear(&box.code.find_matches)
	box.code.find_current = -1
	box.code.visual_revision += 1
	update_space(box, true)
	set_focus(box, .None, false)
}

@(private = "file")
is_word_edge :: proc(text: string, start, finish: int) -> bool {
	before := start == 0 || code_word_class(text[start - 1]) != 0 || code_word_class(text[start]) != 0
	after :=
		finish >= len(text) ||
		code_word_class(text[finish]) != 0 ||
		code_word_class(text[finish - 1]) != 0
	return before && after
}

@(private = "file")
compile_pattern :: proc(find: ^Code_Find) -> (pattern: regex.Regular_Expression, ok: bool) {
	flags := regex.Flags{.Unicode}
	if !find.match_case {flags += {.Case_Insensitive}}
	error: regex.Error
	pattern, error = regex.create(find.find.text, flags)
	return pattern, error == nil
}

@(private = "file")
search_pattern :: proc(box: ^TextBox, pattern: regex.Regular_Expression, from, to: int) {
	find := &box.code.find
	matches := &box.code.find_matches
	capture := regex.preallocate_capture(context.temp_allocator)
	anchored := strings.has_prefix(find.find.text, "^")
	across := strings.contains(find.find.text, "\\n")
	start := from
	for start <= to && len(matches) < CODE_FIND_LIMIT {
		finish := to
		if !across {
			if line := strings.index_byte(box.text[start:to], '\n'); line >= 0 {finish = start + line}
		}
		at := start
		for at <= finish && len(matches) < CODE_FIND_LIMIT {
			runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD()
			_, found := regex.match(pattern, box.text[at:finish], &capture)
			if !found {break}
			first, last := at + capture.pos[0][0], at + capture.pos[0][1]
			if last > first {
				if !find.whole_word || is_word_edge(box.text, first, last) {
					append(matches, Code_Range{first, last})
				}
				at = last
			} else {
				append(matches, Code_Range{first, last})
				if last >= finish {break}
				at = text_box_utf8_next_boundary(box.text, last)
			}
			if anchored {break}
		}
		start = finish + 1
	}
}

@(private = "file")
search_plain :: proc(box: ^TextBox, from, to: int) {
	find := &box.code.find
	needle := find.find.text
	at := from
	for at + len(needle) <= to && len(box.code.find_matches) < CODE_FIND_LIMIT {
		next := -1
		if find.match_case {
			if offset := strings.index(box.text[at:to], needle); offset >= 0 {next = at + offset}
		} else {
			next = code_find_fold(box.text[:to], needle, at)
		}
		if next < 0 {return}
		finish := next + len(needle)
		if !find.whole_word || is_word_edge(box.text, next, finish) {
			append(&box.code.find_matches, Code_Range{next, finish})
			at = finish
		} else {
			at = next + 1
		}
	}
}

@(private = "file")
update_current :: proc(box: ^TextBox) {
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	box.code.find_current = -1
	matches := box.code.find_matches[:]
	low, high := 0, len(matches)
	for low < high {
		middle := (low + high) / 2
		if matches[middle].start < start {low = middle + 1} else {high = middle}
	}
	if low < len(matches) && matches[low] == {start, finish} {box.code.find_current = low}
}

code_find_update :: proc(box: ^TextBox) {
	find := &box.code.find
	if !find.visible {return}
	if find.dirty || find.revision != box.text_revision {
		find.dirty = false
		find.revision = box.text_revision
		clear(&box.code.find_matches)
		find.highlight = -1
		box.code.visual_revision += 1
		if len(find.find.text) > 0 {
			ranges := find.scopes[:]
			whole := [1]Code_Range{{0, len(box.text)}}
			if len(ranges) == 0 {ranges = whole[:]}
			if find.regex {
				if pattern, ok := compile_pattern(find); ok {
					for range in ranges {
						search_pattern(box, pattern, min(range.start, len(box.text)), min(range.finish, len(box.text)))
					}
					regex.destroy(pattern)
				}
			} else {
				for range in ranges {
					search_plain(box, min(range.start, len(box.text)), min(range.finish, len(box.text)))
				}
			}
		}
	}
	update_current(box)
}

@(private = "file")
land_on :: proc(box: ^TextBox, index: int) {
	scope := code_scope_begin(box)
	defer code_scope_end(box, scope)
	range := box.code.find_matches[index]
	code_set_cursors(box, {{anchor = range.start, cursor = range.finish}})
	code_break_undo(box)
	box.code.find.landed = range
	box.code.find.highlight = index
	code_reveal_hidden(box)
	limit := box.scroll_target_y
	text_box_restart_caret(box)
	box.caret_needs_scroll = false
	code_reveal_center(box, range.start, true)
	if box.scroll_target_y == limit || !box.wrap {
		layout := code_layout(box)
		lines := code_visual_lines(box)
		row := code_row_of(box, lines, range.finish)
		x := code_visual_x(box, lines[row], range.finish)
		left := code_visual_x(box, lines[row], max(range.start, lines[row].start))
		target := box.scroll_target_x
		if x + 15 > target + layout.text_width {target = x + 15 - layout.text_width}
		if left - 30 < target {target = max(left - 30, 0)}
		box.code.max_width = max(box.code.max_width, x)
		code_scroll_to(box, target, box.scroll_target_y)
	}
	update_current(box)
}

@(private = "file")
index_after :: proc(box: ^TextBox, position: int) -> int {
	for range, i in box.code.find_matches {if range.start >= position {return i}}
	return 0
}

code_find_move :: proc(box: ^TextBox, backward: bool) -> bool {
	find := &box.code.find
	if !find.visible {
		if len(find.find.text) == 0 {_ = seed(box, true)}
		code_find_open_quiet(box)
	}
	code_find_update(box)
	matches := box.code.find_matches[:]
	if len(matches) == 0 {return false}
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	index := 0
	if backward {
		index = len(matches) - 1
		#reverse for range, i in matches {
			if range.finish <= start && !(range.start == start && range.finish == finish) {index = i; break}
		}
	} else {
		index = index_after(box, finish)
		if matches[index] == {start, finish} {index = (index + 1) % len(matches)}
	}
	land_on(box, index)
	return true
}

@(private = "file")
code_find_open_quiet :: proc(box: ^TextBox) {
	find := &box.code.find
	find.visible = true
	find.dirty = true
	clear(&find.scopes)
	update_space(box, true)
}

@(private = "file")
query_changed :: proc(box: ^TextBox, move: bool) {
	find := &box.code.find
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	if find.landed != {start, finish} {find.start_position = box.cursor_byte}
	find.dirty = true
	code_find_update(box)
	if move && len(box.code.find_matches) > 0 {land_on(box, index_after(box, find.start_position))}
	gui_invalidate_draw(&box.object)
}

code_find_set_query :: proc(box: ^TextBox, value: string) {
	if box.code.find.find.text == value {return}
	field_set(&box.code.find.find, value)
	if box.code.find.visible {query_changed(box, false)}
}

code_find_set_case :: proc(box: ^TextBox, value: bool) {
	if box.code.find.match_case == value {return}
	box.code.find.match_case = value
	if box.code.find.visible {query_changed(box, false)}
}

@(private = "file")
keep_case :: proc(source, value: string) -> string {
	if len(source) == 0 || len(value) == 0 {return value}
	if strings.to_upper(source, context.temp_allocator) == source &&
	   strings.to_lower(source, context.temp_allocator) != source {
		return strings.to_upper(value, context.temp_allocator)
	}
	if strings.to_lower(source, context.temp_allocator) == source &&
	   strings.to_upper(source, context.temp_allocator) != source {
		return strings.to_lower(value, context.temp_allocator)
	}
	split := text_box_utf8_next_boundary(value, 0)
	first := source[:text_box_utf8_next_boundary(source, 0)]
	head := value[:split]
	if strings.to_upper(first, context.temp_allocator) != strings.to_lower(first, context.temp_allocator) {
		if strings.to_upper(first, context.temp_allocator) == first {
			head = strings.to_upper(head, context.temp_allocator)
		} else {
			head = strings.to_lower(head, context.temp_allocator)
		}
	}
	return strings.concatenate({head, value[split:]}, context.temp_allocator)
}

@(private = "file")
replacement :: proc(box: ^TextBox, pattern: ^regex.Regular_Expression, range: Code_Range) -> string {
	find := &box.code.find
	source := box.text[range.start:range.finish]
	value := find.replace.text
	if pattern != nil {
		capture, found := regex.match(pattern^, source, context.temp_allocator, context.temp_allocator)
		builder := strings.builder_make(context.temp_allocator)
		for i := 0; i < len(value); i += 1 {
			c := value[i]
			if i + 1 < len(value) {
				next := value[i + 1]
				if c == '\\' && (next == 'n' || next == 't' || next == '\\') {
					strings.write_byte(&builder, '\n' if next == 'n' else '\t' if next == 't' else '\\')
					i += 1
					continue
				}
				if c == '$' {
					if next == '$' {strings.write_byte(&builder, '$'); i += 1; continue}
					if next == '&' || next == '0' {strings.write_string(&builder, source); i += 1; continue}
					if next >= '1' && next <= '9' {
						group := int(next - '0')
						if found && group < len(capture.groups) {
							strings.write_string(&builder, capture.groups[group])
							i += 1
							continue
						}
					}
				}
			}
			strings.write_byte(&builder, c)
		}
		value = strings.to_string(builder)
	}
	if find.preserve_case {value = keep_case(source, value)}
	return value
}

code_find_replace :: proc(box: ^TextBox, all: bool) -> bool {
	find := &box.code.find
	if !find.visible || !box.text_editable || len(find.find.text) == 0 {return false}
	code_find_update(box)
	matches := box.code.find_matches[:]
	if len(matches) == 0 {return false}
	if !all && box.code.find_current < 0 {return code_find_move(box, false)}
	pattern: regex.Regular_Expression
	compiled: ^regex.Regular_Expression
	if find.regex {
		ok: bool
		pattern, ok = compile_pattern(find)
		if !ok {return false}
		compiled = &pattern
	}
	defer if compiled != nil {regex.destroy(pattern)}
	scope := code_scope_begin(box)
	defer code_scope_end(box, scope)
	if !all {
		range := matches[box.code.find_current]
		value := replacement(box, compiled, range)
		at := range.start + len(value)
		if !code_commit(box, {{range.start, range.finish, value}}, {{anchor = at, cursor = at}}) {return false}
		find.start_position = at
		find.dirty = true
		code_find_update(box)
		if len(box.code.find_matches) > 0 {land_on(box, index_after(box, at))}
		return true
	}
	edits := make([]Code_Edit, len(matches), context.temp_allocator)
	for range, i in matches {
		edits[i] = {range.start, range.finish, strings.clone(replacement(box, compiled, range), context.temp_allocator)}
	}
	cursors := code_cursors(box)
	for &cursor in cursors {cursor = code_shift_cursor(edits, cursor)}
	if !code_commit(box, edits, cursors) {return false}
	find.dirty = true
	code_find_update(box)
	return true
}

@(private = "file")
select_matches :: proc(box: ^TextBox) {
	code_find_update(box)
	matches := box.code.find_matches[:]
	if len(matches) == 0 {return}
	scope := code_scope_begin(box)
	defer code_scope_end(box, scope)
	cursors := make([dynamic]Text_Cursor, 0, len(matches), context.temp_allocator)
	first := max(box.code.find_current, 0)
	append(&cursors, Text_Cursor{anchor = matches[first].start, cursor = matches[first].finish})
	for range, i in matches {
		if i != first {append(&cursors, Text_Cursor{anchor = range.start, cursor = range.finish})}
	}
	code_set_cursors(box, cursors[:])
	set_focus(box, .None, false)
	text_box_restart_caret(box)
	box.caret_needs_scroll = false
}

@(private = "file")
toggle_scope :: proc(box: ^TextBox) {
	find := &box.code.find
	if len(find.scopes) > 0 {
		clear(&find.scopes)
	} else {
		for cursor in text_box_sorted_cursors(box) {
			start, finish := text_box_cursor_bounds(cursor)
			if start == finish {continue}
			if box.text[finish - 1] == '\n' {finish -= 1}
			append(&find.scopes, Code_Range{start, finish})
		}
		if len(find.scopes) == 0 {return}
	}
	query_changed(box, true)
}

@(private = "file")
part_enabled :: proc(box: ^TextBox, part: Code_Find_Part) -> bool {
	find := &box.code.find
	#partial switch part {
	case .Previous, .Next:
		return len(box.code.find_matches) > 0
	case .Replace_One, .Replace_All:
		return len(find.find.text) > 0
	case .Selection:
		if len(find.scopes) > 0 {return true}
		for cursor in code_cursors(box) {if cursor.cursor != cursor.anchor {return true}}
		return false
	case .Expand:
		return box.text_editable
	}
	return true
}

@(private = "file")
press :: proc(box: ^TextBox, part: Code_Find_Part) {
	if !part_enabled(box, part) {return}
	find := &box.code.find
	switch part {
	case .None, .Find_Input, .Replace_Input:
	case .Expand:
		find.replacing = !find.replacing
		update_space(box, true)
		set_focus(box, .Replace if find.replacing else .Find, false)
	case .Case:
		find.match_case = !find.match_case
		query_changed(box, true)
	case .Word:
		find.whole_word = !find.whole_word
		query_changed(box, true)
	case .Regex:
		find.regex = !find.regex
		query_changed(box, true)
	case .Preserve_Case:
		find.preserve_case = !find.preserve_case
	case .Previous:
		_ = code_find_move(box, true)
	case .Next:
		_ = code_find_move(box, false)
	case .Selection:
		toggle_scope(box)
	case .Close:
		code_find_close(box)
	case .Replace_One:
		_ = code_find_replace(box, false)
	case .Replace_All:
		_ = code_find_replace(box, true)
	}
	gui_invalidate_draw(&box.object)
}

code_find_text :: proc(box: ^TextBox, value: string) {
	field_insert(active_field(box), value)
	box.caret_timer = 0
	if box.code.find.focus == .Find {query_changed(box, true)}
	gui_invalidate_draw(&box.object)
}

code_find_command :: proc(box: ^TextBox, name: string) -> bool {
	switch name {
	case "actions.find":
		code_find_open(box, false)
	case "startFindReplaceAction":
		code_find_open(box, true)
	case "nextMatchFindAction":
		_ = code_find_move(box, false)
	case "previousMatchFindAction":
		_ = code_find_move(box, true)
	case "nextSelectionMatchFindAction", "previousSelectionMatchFindAction":
		_ = seed(box, true)
		box.code.find.dirty = true
		_ = code_find_move(box, name == "previousSelectionMatchFindAction")
	case "closeFindWidget":
		code_find_close(box)
	case "replaceOne":
		_ = code_find_replace(box, false)
	case "replaceAll":
		_ = code_find_replace(box, true)
	case "selectAllMatches":
		select_matches(box)
	case "toggleFindCaseSensitive":
		press(box, .Case)
	case "toggleFindWholeWord":
		press(box, .Word)
	case "toggleFindRegex":
		press(box, .Regex)
	case "toggleFindInSelection":
		press(box, .Selection)
	case "togglePreserveCase":
		press(box, .Preserve_Case)
	case:
		return false
	}
	return true
}

code_find_key :: proc(box: ^TextBox, scancode: sdl3.Scancode, ctrl, shift, alt: bool) -> bool {
	find := &box.code.find
	if find.visible {
		if alt && !ctrl && !shift {
			#partial switch scancode {
			case .C:
				press(box, .Case)
				return true
			case .W:
				press(box, .Word)
				return true
			case .R:
				press(box, .Regex)
				return true
			case .L:
				press(box, .Selection)
				return true
			case .P:
				press(box, .Preserve_Case)
				return true
			case .RETURN, .KP_ENTER:
				select_matches(box)
				return true
			}
		}
		if ctrl && shift && !alt && scancode == ._1 {
			_ = code_find_replace(box, false)
			return true
		}
		if ctrl && alt && (scancode == .RETURN || scancode == .KP_ENTER) {
			_ = code_find_replace(box, true)
			return true
		}
		if scancode == .ESCAPE {
			code_find_close(box)
			return true
		}
	}
	command := ""
	if ctrl && !shift && !alt {
		if scancode == .F {command = "actions.find"}
		when ODIN_OS != .Darwin {if scancode == .H {command = "startFindReplaceAction"}}
		if scancode == .F3 {command = "nextSelectionMatchFindAction"}
	}
	if ctrl && shift && !alt && scancode == .F3 {command = "previousSelectionMatchFindAction"}
	when ODIN_OS == .Darwin {
		if ctrl && alt && !shift && scancode == .F {command = "startFindReplaceAction"}
		if ctrl && !alt && scancode == .G {
			command = "previousMatchFindAction" if shift else "nextMatchFindAction"
		}
	}
	if !ctrl && !alt && scancode == .F3 {
		command = "previousMatchFindAction" if shift else "nextMatchFindAction"
	}
	if len(command) > 0 {return code_find_command(box, command)}
	if find.focus == .None {return false}
	box.caret_timer = 0
	gui_invalidate_draw(&box.object)
	#partial switch scancode {
	case .RETURN, .KP_ENTER:
		if find.focus == .Replace {
			_ = code_find_replace(box, false)
		} else {
			_ = code_find_move(box, shift)
		}
		return true
	case .TAB:
		if find.replacing {set_focus(box, .Find if find.focus == .Replace else .Replace, true)}
		return true
	case .DOWN:
		if ctrl {set_focus(box, .None, false)}
		return true
	}
	field := active_field(box)
	before := strings.clone(field.text, context.temp_allocator)
	_ = field_key(field, scancode, ctrl, shift)
	if find.focus == .Find && before != field.text {query_changed(box, true)}
	return true
}

code_find_layout :: proc(box: ^TextBox, layout: Code_Layout) -> (widget: Code_Find_Layout) {
	find := &box.code.find
	reduced := 419 + 28 + layout.minimap_width >= layout.width
	narrow := 419 + 28 + layout.minimap_width - 69 >= layout.width
	collapsed := 419 + 28 + layout.minimap_width - 69 >= layout.width + 50
	widget.width = 419
	if reduced {widget.width = min(419, layout.width - 28 - layout.minimap_width - 15)}
	if narrow {widget.width = 257}
	if collapsed {widget.width = 170}
	widget.width = max(min(widget.width, layout.width - 4), 60)
	widget.height = code_find_height(box)
	widget.x = max(layout.width - 28 - layout.minimap_width - widget.width, 2)
	hidden := 1 - find.shown
	widget.y = 4 - hidden * (widget.height + 10)
	x, y := widget.x, widget.y
	tail: f32 = 178
	if reduced {tail -= 75}
	if collapsed {tail = 29}
	right := x + widget.width - tail
	parts := &widget.parts
	parts[.Expand] = {x + 5, y + 4, 18, widget.height - 8}
	parts[.Find_Input] = {x + 26, y + 3, right - x - 26, 25}
	parts[.Case] = {right - 66, y + 6, 20, 20}
	parts[.Word] = {right - 44, y + 6, 20, 20}
	parts[.Regex] = {right - 22, y + 6, 20, 20}
	parts[.Close] = {x + widget.width - 26, y + 5, 22, 22}
	if !collapsed {
		if !reduced {widget.count = {right + 3, y + 3, 72, 25}}
		next := x + widget.width - 100
		parts[.Previous] = {next, y + 4.5, 22, 22}
		parts[.Next] = {next + 25, y + 4.5, 22, 22}
		parts[.Selection] = {next + 49, y + 4.5, 22, 22}
	}
	if find.replacing {
		parts[.Replace_Input] = {x + 26, y + 31, right - x - 26, 25}
		parts[.Preserve_Case] = {right - 22, y + 34, 20, 20}
		if !collapsed {
			parts[.Replace_One] = {right + 3, y + 32.5, 22, 22}
			parts[.Replace_All] = {right + 28, y + 32.5, 22, 22}
		}
	}
	return
}

code_find_contains :: proc(box: ^TextBox, layout: Code_Layout, point: [2]f32) -> bool {
	if !box.code.find.visible {return false}
	widget := code_find_layout(box, layout)
	return(
		point.x >= widget.x &&
		point.x < widget.x + widget.width &&
		point.y >= widget.y &&
		point.y < widget.y + widget.height \
	)
}

@(private = "file")
part_at :: proc(widget: ^Code_Find_Layout, point: [2]f32) -> Code_Find_Part {
	#reverse for area, part in widget.parts {
		if part == .Find_Input || part == .Replace_Input {continue}
		if area[2] > 0 &&
		   point.x >= area[0] &&
		   point.x < area[0] + area[2] &&
		   point.y >= area[1] &&
		   point.y < area[1] + area[3] {
			return part
		}
	}
	for part in ([]Code_Find_Part{.Find_Input, .Replace_Input}) {
		area := widget.parts[part]
		if area[2] > 0 &&
		   point.x >= area[0] &&
		   point.x < area[0] + area[2] &&
		   point.y >= area[1] &&
		   point.y < area[1] + area[3] {
			return part
		}
	}
	return .None
}

code_find_cursor :: proc(box: ^TextBox, layout: Code_Layout, point: [2]f32) -> sdl3.SystemCursor {
	widget := code_find_layout(box, layout)
	part := part_at(&widget, point)
	if part == .None {return .DEFAULT}
	if part == .Find_Input || part == .Replace_Input {return .TEXT}
	return .POINTER if part_enabled(box, part) else .DEFAULT
}

@(private = "file")
field_width :: proc(box: ^TextBox, text: string, size: f32) -> f32 {
	total: f32
	for i := 0; i < len(text); {
		next := text_box_utf8_next_boundary(text, i)
		total += glyph_advance(box, text[i:next], size)
		i = next
	}
	return total
}

@(private = "file")
glyph_advance :: proc(box: ^TextBox, glyph: string, size: f32) -> f32 {
	if box.stored_typeface == nil {return math.floor(size * 0.6 + 0.5)}
	buffer: [16]u8
	copy(buffer[:15], glyph)
	return math.floor(
		kineffi.Kine_Skia_Typeface_MeasureText(box.stored_typeface, cstring(&buffer[0]), size) + 0.5,
	)
}

@(private = "file")
draw_text :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	text: string,
	x, baseline, size: f32,
	color: Code_Color,
) {
	left := x
	for i := 0; i < len(text); {
		next := text_box_utf8_next_boundary(text, i)
		buffer: [16]u8
		copy(buffer[:15], text[i:next])
		if text[i] != ' ' {code_draw_text(box, surface, cstring(&buffer[0]), left, baseline, size, color)}
		left += glyph_advance(box, text[i:next], size)
		i = next
	}
}

@(private = "file")
field_position :: proc(box: ^TextBox, field: ^Code_Field, x: f32) -> int {
	previous: f32
	for i := 0; i < len(field.text); {
		next := text_box_utf8_next_boundary(field.text, i)
		width := field_width(box, field.text[:next], 13)
		if x < (previous + width) * 0.5 {return i}
		previous = width
		i = next
	}
	return len(field.text)
}

code_find_mouse_down :: proc(box: ^TextBox, layout: Code_Layout, point: [2]f32, clicks: int, shift: bool) {
	widget := code_find_layout(box, layout)
	part := part_at(&widget, point)
	if part != .Find_Input && part != .Replace_Input {
		if part == .None {
			if box.code.find.focus == .None {set_focus(box, .Find, false)}
			return
		}
		if box.code.find.focus == .None && part != .Close {set_focus(box, .Find, false)}
		press(box, part)
		return
	}
	set_focus(box, .Find if part == .Find_Input else .Replace, false)
	field := active_field(box)
	position := field_position(box, field, point.x - widget.parts[part][0] - 7 + field.scroll)
	if clicks == 2 {
		first, last := position, position
		for first > 0 && code_word_class(field.text[first - 1]) == 0 {first -= 1}
		for last < len(field.text) && code_word_class(field.text[last]) == 0 {last += 1}
		field.anchor, field.cursor = first, last
		return
	}
	if clicks >= 3 {
		field.anchor, field.cursor = 0, len(field.text)
		return
	}
	field.cursor = position
	if !shift {field.anchor = position}
	box.code.drag = .Find_Text if part == .Find_Input else .Replace_Text
}

code_find_drag :: proc(box: ^TextBox, point: [2]f32) {
	widget := code_find_layout(box, code_layout(box))
	part := Code_Find_Part.Find_Input if box.code.drag == .Find_Text else .Replace_Input
	field := active_field(box)
	field.cursor = field_position(box, field, point.x - widget.parts[part][0] - 7 + field.scroll)
}

@(private = "file")
line_baseline :: proc(box: ^TextBox, size, height: f32) -> f32 {
	ascent, line := size * 1.02, size * 1.32
	if box.stored_typeface != nil {
		ascent = abs(kineffi.Kine_Skia_Typeface_GetAscent(box.stored_typeface, size))
		line = kineffi.Kine_Skia_Typeface_GetLineHeight(box.stored_typeface, size)
	}
	dpr := max(sdl3.UI_Scale, 0.5)
	return math.floor(((height - line) * 0.5 + ascent) * dpr + 0.5) / dpr
}

@(private = "file")
round_box :: proc(surface: ^kineffi.KineSkiaSurface, area: [4]f32, radius: f32, color: Code_Color, stroke: f32 = 0) {
	if color.a == 0 {return}
	inset := stroke * 0.5
	kineffi.Kine_Skia_Surface_DrawRoundRect(
		surface,
		area[0] + inset,
		area[1] + inset,
		area[2] - stroke,
		area[3] - stroke,
		radius - inset,
		radius - inset,
		color.r,
		color.g,
		color.b,
		color.a,
		stroke,
	)
}

@(private = "file")
draw_icon :: proc(surface: ^kineffi.KineSkiaSurface, icon: cstring, x, y: f32, color: Code_Color) {
	if icon_typeface == nil {
		data := CODE_ICON_FONT
		icon_typeface = kineffi.Kine_Skia_Typeface_LoadFromMemory(raw_data(data), uintptr(len(data)))
		if icon_typeface == nil {return}
	}
	ascent := abs(kineffi.Kine_Skia_Typeface_GetAscent(icon_typeface, 16))
	kineffi.Kine_Skia_Surface_DrawTextTypeface(
		surface, icon, x, y + ascent, 16, icon_typeface, color.r, color.g, color.b, color.a,
	)
}

@(private = "file")
draw_field :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	field: ^Code_Field,
	area: [4]f32,
	reserved: f32,
	placeholder: string,
	focused: bool,
) {
	theme := &box.code.theme
	round_box(surface, area, 4, theme.input_background)
	if focused {round_box(surface, area, 4, theme.focus_border, 1)}
	width := max(area[2] - 14 - reserved, 1)
	caret := field_width(box, field.text[:field.cursor], 13)
	total := field_width(box, field.text, 13)
	if caret - field.scroll > width - 1 {field.scroll = caret - width + 1}
	if caret < field.scroll {field.scroll = caret}
	field.scroll = clamp(field.scroll, 0, max(total - width + 1, 0))
	kineffi.Kine_Skia_Surface_Save(surface)
	code_clip(surface, area[0] + 7, area[1] + 1, width, area[3] - 2)
	x := area[0] + 7 - field.scroll
	top := area[1] + 3
	baseline := top + line_baseline(box, 13, 19)
	if focused && field.cursor != field.anchor {
		start, finish := min(field.cursor, field.anchor), max(field.cursor, field.anchor)
		left := field_width(box, field.text[:start], 13)
		right := field_width(box, field.text[:finish], 13)
		color := theme.selection
		color.a = 255
		code_fill(surface, x + left, top, right - left, 19, color)
	}
	if len(field.text) > 0 {
		draw_text(box, surface, field.text, x, baseline, 13, theme.widget_foreground)
	} else {
		draw_text(box, surface, placeholder, x, baseline, 13, code_faded(theme.widget_foreground, 0.5))
	}
	if focused && box.focused && box.caret_timer < 0.5 {
		code_fill(surface, x + caret, top + 1, 1, 17, theme.widget_foreground)
	}
	kineffi.Kine_Skia_Surface_Restore(surface)
}

code_find_draw :: proc(box: ^TextBox, surface: ^kineffi.KineSkiaSurface, layout: Code_Layout, dt: f32) {
	find := &box.code.find
	target: f32 = 1 if find.visible else 0
	step := dt / 0.2
	if find.shown < target {find.shown = min(find.shown + step, target)}
	if find.shown > target {find.shown = max(find.shown - step, target)}
	find.animation = target - find.shown
	if find.shown <= 0 {return}
	theme := &box.code.theme
	widget := code_find_layout(box, layout)
	kineffi.Kine_Skia_Surface_DrawUIShadow(
		surface, widget.x, widget.y, widget.width, widget.height, 0, 2, 0, 0, 4, 2,
		theme.widget_shadow.r, theme.widget_shadow.g, theme.widget_shadow.b, theme.widget_shadow.a,
	)
	code_fill(surface, widget.x, widget.y, widget.width, widget.height, theme.widget_background)
	code_fill(surface, widget.x, widget.y, 2, widget.height, theme.widget_border)
	draw_field(box, surface, &find.find, widget.parts[.Find_Input], 66, "Find", find.focus == .Find)
	if find.replacing {
		draw_field(box, surface, &find.replace, widget.parts[.Replace_Input], 22, "Replace", find.focus == .Replace)
	}
	if widget.count[2] > 0 {
		label := "No results"
		count := len(box.code.find_matches)
		color := theme.widget_foreground
		if count > 0 {
			total := "19999+" if count >= CODE_FIND_LIMIT else fmt.tprint(count)
			if box.code.find_current >= 0 {
				label = fmt.tprintf("%d of %s", box.code.find_current + 1, total)
			} else {
				label = fmt.tprintf("? of %s", total)
			}
		} else if len(find.find.text) > 0 {
			color = theme.widget_error
		}
		draw_text(
			box, surface, label, widget.count[0] + 2, widget.count[1] + 2 + line_baseline(box, 12, 23), 12, color,
		)
	}
	icons := [Code_Find_Part]cstring {
		.None          = "",
		.Expand        = "\ueab4" if find.replacing else "\ueab6",
		.Find_Input    = "",
		.Case          = "\ueab1",
		.Word          = "\ueb7e",
		.Regex         = "\ueb38",
		.Previous      = "\ueaa1",
		.Next          = "\uea9a",
		.Selection     = "\ueb85",
		.Close         = "\uea76",
		.Replace_Input = "",
		.Preserve_Case = "\ueb2e",
		.Replace_One   = "\ueb3d",
		.Replace_All   = "\ueb3c",
	}
	active := [Code_Find_Part]bool {
		.Case          = find.match_case,
		.Word          = find.whole_word,
		.Regex         = find.regex,
		.Selection     = len(find.scopes) > 0,
		.Preserve_Case = find.preserve_case,
		.None          = false,
		.Expand        = false,
		.Find_Input    = false,
		.Previous      = false,
		.Next          = false,
		.Close         = false,
		.Replace_Input = false,
		.Replace_One   = false,
		.Replace_All   = false,
	}
	hovered := Code_Find_Part.None
	if box.code.hovered && box.code.drag == .None {hovered = part_at(&widget, box.code.pointer)}
	for area, part in widget.parts {
		if area[2] <= 0 || len(icons[part]) == 0 {continue}
		enabled := part_enabled(box, part)
		radius: f32 = 3 if area[2] == 20 else 5
		if part == .Expand {radius = 0}
		color := theme.widget_foreground
		if active[part] {
			round_box(surface, area, radius, theme.option_active)
			round_box(surface, area, radius, theme.option_border, 1)
			if !theme.light {color = {255, 255, 255, 255}} else {color = {0, 0, 0, 255}}
		} else if hovered == part && enabled {
			round_box(surface, area, radius, theme.toolbar_hover)
		}
		if !enabled {color = code_faded(color, 0.5)}
		x := area[0] + (area[2] - 16) * 0.5
		y := area[1] + (area[3] - 16) * 0.5
		if part == .Expand {x = area[0] + 1}
		if part == .Selection {x, y = area[0] + 4, area[1] + 4}
		draw_icon(surface, icons[part], x, y, color)
	}
}
