package classes

import "core:fmt"
import sdl3 "../platform"
import signals "../signals"
import vm "../vm"
import "core:math"
import "core:strings"

Code_Region :: enum u8 {
	Content,
	Line_Number,
	Sticky,
	Minimap,
	Vertical_Bar,
	Horizontal_Bar,
	Find,
}

code_hovered_box: ^TextBox
code_editor_used: bool

code_region_at :: proc(box: ^TextBox, layout: Code_Layout, point: [2]f32) -> Code_Region {
	if code_find_contains(box, layout, point) {return .Find}
	vertical, horizontal := code_sliders(box, layout)
	if vertical.needed && point.x >= layout.bar_left {return .Vertical_Bar}
	if layout.minimap_width > 0 && point.x >= layout.minimap_left && point.x < layout.bar_left {
		return .Minimap
	}
	if horizontal.needed &&
	   point.y >= layout.height - layout.bar_height &&
	   point.x >= layout.content_left &&
	   point.x < layout.content_left + layout.text_width {
		return .Horizontal_Bar
	}
	if point.x < layout.minimap_left {
		_, height := code_sticky_lines(box, layout)
		if point.y >= 0 && point.y < height {return .Sticky}
	}
	if point.x < layout.content_left {return .Line_Number}
	return .Content
}

code_point_row :: proc(box: ^TextBox, layout: Code_Layout, y: f32) -> int {
	return int(math.floor((y + box.scroll_y - box.code.suggest_space_top) / layout.line_height))
}

code_point_position :: proc(box: ^TextBox, point: [2]f32, hit_glyph := false) -> int {
	layout := code_layout(box)
	lines := code_visual_lines(box)
	row := code_point_row(box, layout, point.y)
	if row >= len(lines) {return lines[len(lines) - 1].finish}
	line := lines[max(row, 0)]
	x := point.x - layout.content_left + box.scroll_x - line.x
	return code_position_from_x(box, line.start, line.finish, x, hit_glyph)
}

@(private = "file")
is_selected :: proc(box: ^TextBox, position: int) -> bool {
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	return start != finish && position >= start && position <= finish
}

@(private = "file")
over_text :: proc(box: ^TextBox, layout: Code_Layout, point: [2]f32) -> bool {
	lines := code_visual_lines(box)
	row := code_point_row(box, layout, point.y)
	if row < 0 || row >= len(lines) {return false}
	x := point.x - layout.content_left + box.scroll_x
	return x >= 0 && x <= code_visual_x(box, lines[row], lines[row].finish)
}

code_cursor_kind :: proc(box: ^TextBox, x, y: f32) -> sdl3.SystemCursor {
	point := [2]f32{x - box.absolute_position.X, y - box.absolute_position.Y}
	if box.drag_selecting {return .TEXT}
	#partial switch box.code.drag {
	case .Vertical_Slider, .Horizontal_Slider, .Minimap_Slider, .Text_Move:
		return .DEFAULT
	case .Find_Text, .Replace_Text:
		return .TEXT
	}
	layout := code_layout(box)
	switch code_region_at(box, layout, point) {
	case .Content:
		if code_swatch_at(box, layout, point) >= 0 {return .POINTER}
		return .TEXT
	case .Sticky:
		return .POINTER
	case .Find:
		return code_find_cursor(box, layout, point)
	case .Line_Number, .Minimap, .Vertical_Bar, .Horizontal_Bar:
	}
	return .DEFAULT
}

@(private = "file")
place :: proc(box: ^TextBox, cursors: []Text_Cursor) {
	code_set_cursors(box, cursors)
	code_break_undo(box)
	text_box_restart_caret(box)
	box.code.minimal_reveal = true
}

@(private = "file")
place_last :: proc(box: ^TextBox, cursor: Text_Cursor, keep: bool) {
	if !keep {
		place(box, {cursor})
		return
	}
	cursors := code_cursors(box)
	cursors[0] = cursor
	place(box, cursors)
}

@(private = "file")
line_range :: proc(box: ^TextBox, position: int) -> (start, finish: int) {
	line := code_line_of(box, position)
	start = code_line_begin(box, line)
	finish = code_line_begin(box, line + 1) if line + 1 < len(box.line_starts) else len(box.text)
	return
}

@(private = "file")
drag_words :: proc(box: ^TextBox, position: int) -> Text_Cursor {
	first, last := position, position
	if position > 0 &&
	   position < len(box.text) &&
	   box.text[position - 1] != '\n' &&
	   box.text[position] != '\n' &&
	   code_word_class(box.text[position - 1]) == 0 &&
	   code_word_class(box.text[position]) == 0 {
		first, last = code_word_select_range(box, position)
	}
	start, finish := box.drag_origin_start, box.drag_origin_end
	contains := proc(start, finish, position: int) -> bool {return position >= start && position <= finish}
	target := finish
	if !contains(start, finish, position) {
		target = first if position <= start else last
		if contains(start, finish, target) {target = finish}
	}
	return {anchor = finish if target < start else start, cursor = target}
}

@(private = "file")
drag_lines :: proc(box: ^TextBox, position: int) -> Text_Cursor {
	first, last := line_range(box, position)
	start, finish := box.drag_origin_start, box.drag_origin_end
	origin := code_line_of(box, start)
	line := code_line_of(box, position)
	if line < origin {return {anchor = finish, cursor = first}}
	if line > origin {return {anchor = start, cursor = last}}
	return {anchor = start, cursor = finish}
}

@(private = "file")
drag_select :: proc(box: ^TextBox, position: int) {
	keep := len(box.extra_cursors) > 0
	switch box.drag_unit {
	case .Word:
		place_last(box, drag_words(box, position), keep)
	case .Line:
		place_last(box, drag_lines(box, position), keep)
	case .Character:
		place_last(box, {anchor = box.selection_anchor, cursor = position}, keep)
	}
}

code_mouse_down :: proc(box: ^TextBox, x, y: f32, clicks: int, ctrl, shift, alt: bool) {
	state := &box.code
	scope := code_scope_begin(box)
	defer code_scope_end(box, scope)
	point := [2]f32{x - box.absolute_position.X, y - box.absolute_position.Y}
	state.pointer = point
	state.hovered = true
	state.drag = .None
	state.chord = false
	box.drag_selecting = false
	box.column_dragging = false
	layout := code_layout(box)
	region := code_region_at(box, layout, point)
	vertical, horizontal := code_sliders(box, layout)
	defer gui_invalidate_draw(&box.object)
	if region != .Find {code_find_blur(box)}
	if region == .Content && clicks <= 1 && !ctrl && !shift && !alt {
		if index := code_swatch_at(box, layout, point); index >= 0 {
			swatch := box.code.swatches[index]
			activated := box.color_activated if swatch.kind == .Color else box.value_activated
			if activated != nil {
				fire_swatch(box, activated, swatch)
				return
			}
		}
	}
	switch region {
	case .Find:
		code_find_mouse_down(box, layout, point, clicks, shift)
		return
	case .Vertical_Bar:
		if point.y < vertical.position || point.y >= vertical.position + vertical.size {
			code_scroll_to(
				box,
				box.scroll_target_x,
				math.floor((point.y - vertical.size * 0.5) / max(vertical.ratio, 0.0001) + 0.5),
				true,
			)
		}
		state.drag = .Vertical_Slider
		state.drag_start = point
		state.drag_scroll = box.scroll_y
		state.drag_ratio = vertical.ratio
		return
	case .Horizontal_Bar:
		local := point.x - layout.content_left
		if local < horizontal.position || local >= horizontal.position + horizontal.size {
			code_scroll_to(
				box,
				math.floor((local - horizontal.size * 0.5) / max(horizontal.ratio, 0.0001) + 0.5),
				box.scroll_target_y,
				true,
			)
		}
		state.drag = .Horizontal_Slider
		state.drag_start = point
		state.drag_scroll = box.scroll_x
		state.drag_ratio = horizontal.ratio
		return
	case .Minimap:
		info := code_minimap_layout(box, layout)
		if info.slider_needed &&
		   point.y >= info.slider_top &&
		   point.y < info.slider_top + info.slider_height {
			state.drag = .Minimap_Slider
			state.drag_start = point
			state.drag_scroll = box.scroll_y
			state.drag_ratio = info.ratio
			return
		}
		scale := code_minimap_scale(layout.dpr)
		ratio := layout.dpr if layout.dpr <= 2 else f32(scale)
		lines := code_visual_lines(box)
		row := info.first + int(point.y * ratio / f32(2 * scale))
		code_reveal_center(box, lines[clamp(row, 0, len(lines) - 1)].start, false)
		return
	case .Sticky:
		lines, _ := code_sticky_lines(box, layout)
		for item in lines {
			if point.y < item.y || point.y >= item.y + layout.line_height {continue}
			start, finish := code_line_bounds(box, item.line)
			position := start
			if point.x >= layout.content_left {
				position = code_position_from_x(
					box, start, finish, point.x - layout.content_left + box.scroll_x, false,
				)
			}
			place(box, {{anchor = position, cursor = position}})
			state.minimal_reveal = false
			return
		}
		return
	case .Line_Number, .Content:
	}
	position := code_point_position(box, point)
	keep := alt && !ctrl
	if region == .Line_Number || clicks == 3 {
		if shift && region == .Line_Number {
			start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
			box.drag_origin_start, box.drag_origin_end = start, finish
			if box.cursor_byte < box.selection_anchor {box.drag_origin_start = finish}
			box.drag_unit = .Line
			box.drag_selecting = true
			place_last(box, drag_lines(box, position), keep)
			return
		}
		start, finish := line_range(box, position)
		box.drag_origin_start, box.drag_origin_end = start, finish
		box.drag_unit = .Line
		box.drag_selecting = true
		cursor := Text_Cursor{anchor = start, cursor = finish}
		if keep && clicks <= 1 {
			cursors := make([dynamic]Text_Cursor, 0, len(box.extra_cursors) + 2, context.temp_allocator)
			append(&cursors, cursor)
			append(&cursors, ..code_cursors(box))
			place(box, cursors[:])
		} else {
			place_last(box, cursor, keep)
		}
		return
	}
	if clicks >= 4 {
		place(box, {{anchor = 0, cursor = len(box.text)}})
		return
	}
	if clicks == 2 {
		start, finish := code_word_select_range(box, position)
		box.drag_origin_start, box.drag_origin_end = start, finish
		box.drag_unit = .Word
		box.drag_selecting = true
		place_last(box, {anchor = start, cursor = finish}, keep)
		return
	}
	if alt && shift && !ctrl {
		lines := code_visual_lines(box)
		row := f32(code_row_of(box, lines, box.cursor_byte))
		box.column_anchor_line = row
		box.column_anchor_x = code_visual_x(box, lines[int(row)], box.cursor_byte)
		box.column_dragging = true
		box.column_selecting = true
		code_column_drag(box, point)
		return
	}
	box.column_selecting = false
	box.drag_unit = .Character
	if keep {
		box.drag_selecting = text_box_toggle_cursor_at(box, position)
		code_set_cursors(box, code_cursors(box))
		state.minimal_reveal = true
		return
	}
	row := code_point_row(box, layout, point.y)
	lines := code_visual_lines(box)
	if row >= 0 && row < len(lines) {
		line := lines[row]
		_, finish := code_line_bounds(box, line.line)
		if line.finish == finish && code_line_hidden_until(box, line.line) > line.line {
			end := code_visual_x(box, line, finish)
			local := point.x - layout.content_left + box.scroll_x
			if local >= end && local < end + box.text_size * 1.3 {
				place(box, {{anchor = finish, cursor = finish}})
				_ = code_run_command(box, "editor.unfold")
				return
			}
		}
	}
	if !shift &&
	   box.text_editable &&
	   len(box.extra_cursors) == 0 &&
	   is_selected(box, position) &&
	   over_text(box, layout, point) {
		state.drag = .Text_Move
		state.drag_moved = false
		state.drag_start = point
		state.drop_position = position
		return
	}
	box.drag_selecting = true
	anchor := box.selection_anchor if shift else position
	place(box, {{anchor = anchor, cursor = position}})
}

code_column_drag :: proc(box: ^TextBox, point: [2]f32) {
	layout := code_layout(box)
	lines := code_visual_lines(box)
	box.column_line = f32(clamp(code_point_row(box, layout, point.y), 0, len(lines) - 1))
	unit := max(box.code.advances[' '], 1)
	x := max(point.x - layout.content_left + box.scroll_x, 0)
	box.column_x = math.floor(x / unit + 0.5) * unit
	code_column_select(
		box, box.column_anchor_line, box.column_anchor_x, box.column_line, box.column_x,
	)
	box.code.minimal_reveal = true
}

code_mouse_move :: proc(box: ^TextBox, x, y: f32) {
	state := &box.code
	point := [2]f32{x - box.absolute_position.X, y - box.absolute_position.Y}
	previous := state.pointer
	state.pointer = point
	if point != previous {gui_invalidate_draw(&box.object)}
	switch state.drag {
	case .None:
	case .Vertical_Slider, .Minimap_Slider:
		delta := point.y - state.drag_start.y
		if ODIN_OS == .Windows && abs(point.x - state.drag_start.x) > 140 {delta = 0}
		target := state.drag_scroll
		if state.drag_ratio > 0 {target += math.floor(delta / state.drag_ratio + 0.5)}
		code_scroll_to(box, box.scroll_target_x, target, true)
		return
	case .Horizontal_Slider:
		delta := point.x - state.drag_start.x
		if ODIN_OS == .Windows && abs(point.y - state.drag_start.y) > 140 {delta = 0}
		target := state.drag_scroll
		if state.drag_ratio > 0 {target += math.floor(delta / state.drag_ratio + 0.5)}
		code_scroll_to(box, target, box.scroll_target_y, true)
		return
	case .Text_Move:
		if !state.drag_moved && point == state.drag_start {return}
		state.drag_moved = true
		state.drop_position = code_point_position(box, point)
		return
	case .Find_Text, .Replace_Text:
		code_find_drag(box, point)
		return
	}
	if box.column_dragging {
		code_column_drag(box, point)
		return
	}
	if !box.drag_selecting {return}
	if point.y < 0 || point.y > box.absolute_size.Y {return}
	drag_select(box, code_point_position(box, point))
}

code_drag_tick :: proc(box: ^TextBox, dt: f32) {
	if !box.drag_selecting || dt <= 0 {return}
	point := box.code.pointer
	height := box.absolute_size.Y
	if point.y >= 0 && point.y <= height {return}
	layout := code_layout(box)
	distance := (-point.y if point.y < 0 else point.y - height) / layout.line_height
	visible := height / layout.line_height
	speed := max(200, visible * (7 + distance))
	if distance <= 1.5 {
		speed = max(30, visible * (1 + distance))
	} else if distance <= 3 {
		speed = max(60, visible * (2 + distance))
	}
	step := speed * dt * layout.line_height
	if point.y < 0 {step = -step}
	code_scroll_to(box, box.scroll_target_x, box.scroll_target_y + step, true)
	edge := [2]f32{point.x, 0 if point.y < 0 else height - 1}
	drag_select(box, code_point_position(box, edge))
	box.caret_needs_scroll = false
	gui_invalidate_draw(&box.object)
}

@(private = "file")
drop_text :: proc(box: ^TextBox, duplicate: bool) {
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	target := box.code.drop_position
	inside := target >= start && target <= finish
	if inside && !(duplicate && (target == start || target == finish)) {return}
	value := strings.clone(box.text[start:finish], context.temp_allocator)
	length := finish - start
	if duplicate {
		code_commit(box, {{target, target, value}}, {{anchor = target, cursor = target + length}})
		return
	}
	if target > finish {
		at := target - length
		code_commit(
			box, {{start, finish, ""}, {target, target, value}}, {{anchor = at, cursor = at + length}},
		)
	} else {
		code_commit(
			box,
			{{target, target, value}, {start, finish, ""}},
			{{anchor = target, cursor = target + length}},
		)
	}
}

code_mouse_up :: proc(box: ^TextBox, ctrl, alt: bool) {
	state := &box.code
	drag := state.drag
	state.drag = .None
	box.drag_selecting = false
	box.column_dragging = false
	gui_invalidate_draw(&box.object)
	if drag != .Text_Move {return}
	scope := code_scope_begin(box)
	defer code_scope_end(box, scope)
	if !state.drag_moved {
		place(box, {{anchor = state.drop_position, cursor = state.drop_position}})
		return
	}
	state.drag_moved = false
	duplicate := ctrl
	when ODIN_OS == .Darwin {duplicate = alt}
	drop_text(box, duplicate)
	state.minimal_reveal = true
}

code_context_click :: proc(box: ^TextBox, x, y: f32) {
	point := [2]f32{x - box.absolute_position.X, y - box.absolute_position.Y}
	layout := code_layout(box)
	if code_region_at(box, layout, point) != .Content {return}
	position := code_point_position(box, point)
	for cursor in code_cursors(box) {
		start, finish := text_box_cursor_bounds(cursor)
		if start != finish && position >= start && position <= finish {return}
	}
	scope := code_scope_begin(box)
	defer code_scope_end(box, scope)
	place(box, {{anchor = position, cursor = position}})
}

code_wheel :: proc(box: ^TextBox, x, y: f32, shift, alt: bool) {
	delta_x, delta_y := x, y
	if shift && delta_x == 0 && ODIN_OS != .Darwin {delta_x, delta_y = -delta_y, 0}
	unit := f32(50) * box.mouse_wheel_scroll_lines / 3
	if alt {unit *= 5}
	code_scroll_to(
		box,
		box.scroll_target_x + delta_x * unit,
		box.scroll_target_y - delta_y * unit,
	)
}

code_hover :: proc(box: ^TextBox, x, y: f32) {
	if code_hovered_box != box {
		if code_hovered_box != nil {
			code_hovered_box.code.hovered = false
			gui_invalidate_draw(&code_hovered_box.object)
		}
		code_hovered_box = box
	}
	if box == nil {return}
	box.code.hovered = true
	code_mouse_move(box, x, y)
}

code_diagnostic_at :: proc(box: ^TextBox, point: [2]f32) -> ^TextBox_Diagnostic {
	layout := code_layout(box)
	if code_region_at(box, layout, point) != .Content {return nil}
	lines := code_visual_lines(box)
	row := code_point_row(box, layout, point.y)
	if row < 0 || row >= len(lines) {return nil}
	line := lines[row]
	x := point.x - layout.content_left + box.scroll_x
	for &diagnostic in box.diagnostics {
		start, finish := text_box_diagnostic_span(box, diagnostic)
		if finish <= start {finish = min(start + 1, len(box.text))}
		if start > line.finish || finish < line.start {continue}
		left := code_visual_x(box, line, max(start, line.start))
		right := max(code_visual_x(box, line, min(finish, line.finish)), left + layout.char_width)
		if x >= left && x <= right {return &diagnostic}
	}
	return nil
}

code_swatch_at :: proc(box: ^TextBox, layout: Code_Layout, point: [2]f32) -> int {
	if len(box.code.swatches) == 0 || box.code.set_revision != box.text_revision {return -1}
	lines := code_visual_lines(box)
	row := code_point_row(box, layout, point.y)
	if row < 0 || row >= len(lines) {return -1}
	x := point.x - layout.content_left + box.scroll_x
	for swatch, index in box.code.swatches {
		if swatch.position < lines[row].start {continue}
		if swatch.position >= lines[row].finish {break}
		left := code_visual_x(box, lines[row], swatch.position)
		if x >= left && x < left + box.text_size * CODE_SWATCH_ADVANCE_EM {return index}
	}
	return -1
}

@(private = "file")
fire_swatch :: proc(box: ^TextBox, signal: ^signals.Signal, swatch: Code_Swatch) {
	if box.object.signal_registry == nil {return}
	if box.object.signal_registry.signal_registry == nil {return}
	L := box.object.signal_registry.signal_registry.L
	if L == nil {return}
	vm.PushNumber(L, f64(text_box_utf8_index_cached(box, swatch.position) + 1))
	vm.PushNumber(L, f64(text_box_utf8_index_cached(box, swatch.finish) + 1))
	if swatch.kind == .Color {
		signals.Fire(L, signal, 2)
		vm.Pop(L, 2)
		return
	}
	vm.PushString(L, fmt.tprint(swatch.kind))
	signals.Fire(L, signal, 3)
	vm.Pop(L, 3)
}
