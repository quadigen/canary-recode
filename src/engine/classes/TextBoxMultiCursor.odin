package classes

import sdl3 "../platform"
import vm "../vm"
import "core:slice"
import "core:strings"

Text_Cursor :: struct {
	cursor:            int,
	anchor:            int,
	preferred_x:       f32,
	preferred_x_valid: bool,
}

Text_Edit_Record :: struct {
	start:      int,
	finish:     int,
	new_length: int,
}

text_box_has_extra_cursors :: proc(box: ^TextBox) -> bool {
	return box != nil && len(box.extra_cursors) > 0
}

text_box_cursor_count :: proc(box: ^TextBox) -> int {
	if box == nil {return 0}
	return len(box.extra_cursors) + 1
}

text_box_primary_cursor :: proc(box: ^TextBox) -> Text_Cursor {
	return Text_Cursor {
		cursor = box.cursor_byte,
		anchor = box.selection_anchor,
		preferred_x = box.preferred_x,
		preferred_x_valid = box.preferred_x_valid,
	}
}

text_box_apply_primary_cursor :: proc(box: ^TextBox, cursor: Text_Cursor) {
	box.cursor_byte = clamp(cursor.cursor, 0, len(box.text))
	box.selection_anchor = clamp(cursor.anchor, 0, len(box.text))
	box.preferred_x = cursor.preferred_x
	box.preferred_x_valid = cursor.preferred_x_valid
}

text_box_cursor_bounds :: proc(cursor: Text_Cursor) -> (start, finish: int) {
	return min(cursor.cursor, cursor.anchor), max(cursor.cursor, cursor.anchor)
}

text_box_collapse_cursors :: proc(box: ^TextBox) -> bool {
	if box == nil || len(box.extra_cursors) == 0 {return false}
	clear(&box.extra_cursors)
	gui_invalidate_draw(&box.object)
	return true
}

// Makes `cursor` the primary cursor and keeps the previous primary as an extra
// one, like Monaco does when a cursor is added.
text_box_push_cursor :: proc(box: ^TextBox, cursor: Text_Cursor) {
	if box == nil {return}
	append(&box.extra_cursors, text_box_primary_cursor(box))
	text_box_apply_primary_cursor(box, cursor)
	text_box_normalize_cursors(box)
	text_box_restart_caret(box)
}

// Removes the most recently added cursor (Monaco "Cursor Undo", Ctrl+U).
text_box_pop_cursor :: proc(box: ^TextBox) -> bool {
	if box == nil || len(box.extra_cursors) == 0 {return false}
	previous := pop(&box.extra_cursors)
	text_box_apply_primary_cursor(box, previous)
	text_box_restart_caret(box)
	return true
}

// Clamps every cursor to the text and merges cursors whose selections touch or
// overlap. The primary cursor survives a merge.
text_box_normalize_cursors :: proc(box: ^TextBox) {
	if box == nil {return}
	length := len(box.text)
	box.cursor_byte = clamp(box.cursor_byte, 0, length)
	box.selection_anchor = clamp(box.selection_anchor, 0, length)
	if len(box.extra_cursors) == 0 {return}

	primary_start, primary_finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	for i := 0; i < len(box.extra_cursors); {
		c := &box.extra_cursors[i]
		c.cursor = clamp(c.cursor, 0, length)
		c.anchor = clamp(c.anchor, 0, length)
		start, finish := text_box_cursor_bounds(c^)
		if text_box_ranges_collide(start, finish, primary_start, primary_finish) {
			text_box_absorb_cursor(box, c^)
			primary_start, primary_finish = text_box_cursor_bounds(text_box_primary_cursor(box))
			ordered_remove(&box.extra_cursors, i)
			i = 0
			continue
		}
		merged := false
		for j := 0; j < i; j += 1 {
			other := &box.extra_cursors[j]
			other_start, other_finish := text_box_cursor_bounds(other^)
			if text_box_ranges_collide(start, finish, other_start, other_finish) {
				new_start := min(start, other_start)
				new_finish := max(finish, other_finish)
				forward := other.cursor >= other.anchor
				other.anchor = forward ? new_start : new_finish
				other.cursor = forward ? new_finish : new_start
				merged = true
				break
			}
		}
		if merged {
			ordered_remove(&box.extra_cursors, i)
			continue
		}
		i += 1
	}
}

text_box_ranges_collide :: proc(a_start, a_finish, b_start, b_finish: int) -> bool {
	if a_start == a_finish && b_start == b_finish {return a_start == b_start}
	if a_start == a_finish {return a_start > b_start && a_start < b_finish || a_start == b_start}
	if b_start == b_finish {return b_start > a_start && b_start < a_finish || a_start == b_start}
	return a_start < b_finish && b_start < a_finish
}

text_box_absorb_cursor :: proc(box: ^TextBox, other: Text_Cursor) {
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	other_start, other_finish := text_box_cursor_bounds(other)
	new_start := min(start, other_start)
	new_finish := max(finish, other_finish)
	if new_start == start && new_finish == finish {return}
	forward := box.cursor_byte >= box.selection_anchor
	box.selection_anchor = forward ? new_start : new_finish
	box.cursor_byte = forward ? new_finish : new_start
}

text_box_record_edit :: proc(box: ^TextBox, start, finish, new_length: int) {
	if box == nil || !box.edit_log_active {return}
	append(
		&box.edit_log,
		Text_Edit_Record{start = start, finish = finish, new_length = new_length},
	)
}

text_box_map_position :: proc(position: int, edit: Text_Edit_Record) -> int {
	if position <= edit.start {return position}
	if position >= edit.finish {return position + edit.new_length - (edit.finish - edit.start)}
	return edit.start + edit.new_length
}

Text_Cursor_Op :: proc(box: ^TextBox, data: rawptr)

// Begins a block in which several edits count as one undo step and fire a
// single TextChanged.
text_box_begin_batch :: proc(box: ^TextBox) {
	if box.text_change_batch == 0 {
		box.undo_group_counter += 1
		box.undo_group = box.undo_group_counter
	}
	box.text_change_batch += 1
}

text_box_end_batch :: proc(box: ^TextBox) {
	box.text_change_batch = max(box.text_change_batch - 1, 0)
	if box.text_change_batch > 0 {return}
	box.undo_group = 0
	if box.text_change_pending {
		box.text_change_pending = false
		text_box_fire_text_changed(box)
	}
}

// Runs `op` once for every cursor, as if each one were the only cursor.
text_box_for_each_cursor :: proc(box: ^TextBox, op: Text_Cursor_Op, data: rawptr) {
	if box == nil {return}
	if len(box.extra_cursors) == 0 {
		op(box, data)
		return
	}

	Indexed_Cursor :: struct {
		cursor:  Text_Cursor,
		primary: bool,
	}
	all := make([dynamic]Indexed_Cursor, 0, len(box.extra_cursors) + 1, context.temp_allocator)
	for c in box.extra_cursors {append(&all, Indexed_Cursor{cursor = c})}
	append(&all, Indexed_Cursor{cursor = text_box_primary_cursor(box), primary = true})

	// Edit from the end of the text backwards so earlier edits rarely move the
	// cursors still waiting their turn. The edit log makes it exact either way.
	order := make([]int, len(all), context.temp_allocator)
	for i in 0 ..< len(order) {order[i] = i}
	positions := make([]int, len(all), context.temp_allocator)
	for i in 0 ..< len(all) {positions[i], _ = text_box_cursor_bounds(all[i].cursor)}
	Sort_Context :: struct {
		positions: []int,
	}
	sort_context := Sort_Context{positions}
	slice.sort_by_with_data(order, proc(a, b: int, data: rawptr) -> bool {
			ctx := cast(^Sort_Context)data
			return ctx.positions[a] > ctx.positions[b]
		}, &sort_context)

	text_box_begin_batch(box)
	saved_log_active := box.edit_log_active
	box.edit_log_active = true
	for index in order {
		clear(&box.edit_log)
		text_box_apply_primary_cursor(box, all[index].cursor)
		op(box, data)
		all[index].cursor = text_box_primary_cursor(box)
		for edit in box.edit_log {
			for &other, other_index in all {
				if other_index == index {continue}
				other.cursor.cursor = text_box_map_position(other.cursor.cursor, edit)
				other.cursor.anchor = text_box_map_position(other.cursor.anchor, edit)
			}
		}
	}
	clear(&box.edit_log)
	box.edit_log_active = saved_log_active

	clear(&box.extra_cursors)
	for item in all {
		if item.primary {
			text_box_apply_primary_cursor(box, item.cursor)
		} else {
			append(&box.extra_cursors, item.cursor)
		}
	}
	text_box_normalize_cursors(box)
	text_box_end_batch(box)
	text_box_restart_caret(box)
}

Text_Key_Op_Data :: struct {
	scancode: sdl3.Scancode,
	shift:    bool,
	shortcut: bool,
}

text_box_key_op :: proc(box: ^TextBox, data: rawptr) {
	key := cast(^Text_Key_Op_Data)data
	text_box_handle_edit_key(box, key.scancode, key.shift, key.shortcut)
}

text_box_text_op :: proc(box: ^TextBox, data: rawptr) {
	text_box_handle_text(box, (cast(^string)data)^)
}

// Keys that make sense once per cursor.
text_box_is_per_cursor_key :: proc(scancode: sdl3.Scancode) -> bool {
	#partial switch scancode {
	case .LEFT,
	     .RIGHT,
	     .UP,
	     .DOWN,
	     .HOME,
	     .END,
	     .PAGEUP,
	     .PAGEDOWN,
	     .BACKSPACE,
	     .DELETE,
	     .RETURN,
	     .KP_ENTER,
	     .TAB:
		return true
	}
	return false
}

// ---------------------------------------------------------------------------
// Adding cursors
// ---------------------------------------------------------------------------

// Alt+Click: add a cursor, or remove the one already there.
// Alt+click. Returns true when a cursor was added (the caller then lets a
// drag extend it into a selection), false when one was removed.
text_box_toggle_cursor_at :: proc(box: ^TextBox, position: int) -> bool {
	if box == nil {return false}
	position := clamp(position, 0, len(box.text))
	for c, i in box.extra_cursors {
		if c.cursor == position && c.anchor == position {
			ordered_remove(&box.extra_cursors, i)
			gui_invalidate_draw(&box.object)
			return false
		}
	}
	if box.cursor_byte == position &&
	   box.selection_anchor == position &&
	   len(box.extra_cursors) > 0 {
		_ = text_box_pop_cursor(box)
		return false
	}
	text_box_push_cursor(box, Text_Cursor{cursor = position, anchor = position})
	return true
}

// Ctrl+Alt+Up / Ctrl+Alt+Down: add a cursor on the line above the top-most
// cursor or below the bottom-most one, at the same horizontal position.
text_box_add_cursor_vertical :: proc(box: ^TextBox, direction: int) {
	if box == nil || direction == 0 {return}
	content_width := text_box_editor_content_width(box, box.absolute_size.X)
	lines := text_box_visual_lines(box, content_width)
	if len(lines) == 0 {return}

	source := text_box_primary_cursor(box)
	for c in box.extra_cursors {
		if (direction < 0 && c.cursor < source.cursor) ||
		   (direction > 0 && c.cursor > source.cursor) {
			source = c
		}
	}
	current := text_box_visual_index_at(lines[:], source.cursor)
	target := current + direction
	if target < 0 || target >= len(lines) {return}
	x := source.preferred_x
	if !source.preferred_x_valid {
		x = text_box_measure_range(box, lines[current].start, source.cursor)
	}
	position := text_box_cursor_on_line_from_x(box, lines[target].start, lines[target].finish, x)
	text_box_push_cursor(
		box,
		Text_Cursor {
			cursor = position,
			anchor = position,
			preferred_x = x,
			preferred_x_valid = true,
		},
	)
}

// Selects the word under the primary cursor when nothing is selected. Returns
// true when it did so.
text_box_select_word_if_empty :: proc(box: ^TextBox) -> bool {
	if box.cursor_byte != box.selection_anchor {return false}
	start, finish := text_box_word_range_at(box.text, box.cursor_byte)
	if start == finish {return false}
	box.selection_anchor = start
	box.cursor_byte = finish
	text_box_restart_caret(box)
	return true
}

text_box_cursor_selects :: proc(box: ^TextBox, start, finish: int) -> bool {
	a, b := text_box_cursor_bounds(text_box_primary_cursor(box))
	if a == start && b == finish {return true}
	for c in box.extra_cursors {
		a, b = text_box_cursor_bounds(c)
		if a == start && b == finish {return true}
	}
	return false
}

text_box_find_occurrence :: proc(text, needle: string, from: int, whole_word: bool) -> int {
	if len(needle) == 0 || len(needle) > len(text) {return -1}
	offset := clamp(from, 0, len(text))
	for pass in 0 ..< 2 {
		limit := len(text) if pass == 0 else min(from + len(needle), len(text))
		for offset <= limit - len(needle) {
			found := strings.index(text[offset:limit], needle)
			if found < 0 {break}
			start := offset + found
			if !whole_word ||
			   (!text_box_is_word_at(text, start - 1) &&
					   !text_box_is_word_at(text, start + len(needle))) {
				return start
			}
			offset = start + 1
		}
		offset = 0
	}
	return -1
}

// Ctrl+D: select the word under the cursor, or add the next occurrence of the
// current selection as a new cursor.
text_box_add_next_occurrence :: proc(box: ^TextBox) {
	if box == nil {return}
	if text_box_select_word_if_empty(box) {
		box.occurrence_whole_word = true
		return
	}
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	if start == finish {return}
	needle := box.text[start:finish]
	if len(box.extra_cursors) == 0 {box.occurrence_whole_word = false}
	search_from := finish
	for attempt := 0; attempt < len(box.extra_cursors) + 2; attempt += 1 {
		found := text_box_find_occurrence(box.text, needle, search_from, box.occurrence_whole_word)
		if found < 0 {return}
		if !text_box_cursor_selects(box, found, found + len(needle)) {
			text_box_push_cursor(box, Text_Cursor{cursor = found + len(needle), anchor = found})
			return
		}
		search_from = found + len(needle)
		if found + len(needle) == finish {return}
	}
}

// Ctrl+K Ctrl+D: move the newest selection to the next occurrence.
text_box_move_to_next_occurrence :: proc(box: ^TextBox) {
	if box == nil {return}
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	if start == finish {
		text_box_add_next_occurrence(box)
		return
	}
	needle := box.text[start:finish]
	found := text_box_find_occurrence(box.text, needle, finish, box.occurrence_whole_word)
	if found < 0 || found == start {return}
	box.selection_anchor = found
	box.cursor_byte = found + len(needle)
	text_box_normalize_cursors(box)
	text_box_restart_caret(box)
}

// Ctrl+Shift+L / Ctrl+F2: a cursor on every occurrence of the selection.
text_box_select_all_occurrences :: proc(box: ^TextBox) {
	if box == nil {return}
	whole_word := text_box_select_word_if_empty(box) || box.occurrence_whole_word
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	if start == finish {return}
	needle := strings.clone(box.text[start:finish], context.temp_allocator)
	primary_start := start
	clear(&box.extra_cursors)
	offset := 0
	for offset <= len(box.text) - len(needle) {
		found := strings.index(box.text[offset:], needle)
		if found < 0 {break}
		match := offset + found
		offset = match + max(len(needle), 1)
		if whole_word &&
		   (text_box_is_word_at(box.text, match - 1) ||
				   text_box_is_word_at(box.text, match + len(needle))) {
			continue
		}
		if match == primary_start {continue}
		append(&box.extra_cursors, Text_Cursor{cursor = match + len(needle), anchor = match})
	}
	text_box_normalize_cursors(box)
	text_box_restart_caret(box)
}

// Shift+Alt+I: a cursor at the end of every line touched by the selections.
text_box_cursors_at_line_ends :: proc(box: ^TextBox) {
	if box == nil {return}
	ranges := make([dynamic]Text_Cursor, 0, len(box.extra_cursors) + 1, context.temp_allocator)
	append(&ranges, text_box_primary_cursor(box))
	for c in box.extra_cursors {append(&ranges, c)}
	ends := make([dynamic]int, 0, 16, context.temp_allocator)
	for r in ranges {
		start, finish := text_box_cursor_bounds(r)
		if start == finish {continue}
		position := start
		for {
			line_end := text_box_line_end(box.text, position)
			// A selection ending at column 0 does not include that line.
			if line_end >= finish &&
			   finish > start &&
			   finish == text_box_line_start(box.text, finish) &&
			   position >= finish {break}
			append(&ends, line_end)
			if line_end >= finish || line_end >= len(box.text) {break}
			position = line_end + 1
		}
	}
	if len(ends) == 0 {return}
	clear(&box.extra_cursors)
	box.cursor_byte = ends[len(ends) - 1]
	box.selection_anchor = box.cursor_byte
	for i in 0 ..< len(ends) - 1 {
		append(&box.extra_cursors, Text_Cursor{cursor = ends[i], anchor = ends[i]})
	}
	text_box_normalize_cursors(box)
	text_box_restart_caret(box)
}

// Column (box) selection between two points, used by Shift+Alt+drag and
// Ctrl+Shift+Alt+arrows.
text_box_column_select :: proc(box: ^TextBox, anchor_line, anchor_x, line, x: f32) {
	if box == nil {return}
	content_width := text_box_editor_content_width(box, box.absolute_size.X)
	lines := text_box_visual_lines(box, content_width)
	if len(lines) == 0 {return}
	first := clamp(int(min(anchor_line, line)), 0, len(lines) - 1)
	last := clamp(int(max(anchor_line, line)), 0, len(lines) - 1)
	downward := line >= anchor_line
	clear(&box.extra_cursors)
	have_primary := false
	for index := first; index <= last; index += 1 {
		visual := lines[index]
		a := text_box_cursor_on_line_from_x(box, visual.start, visual.finish, anchor_x)
		b := text_box_cursor_on_line_from_x(box, visual.start, visual.finish, x)
		cursor := Text_Cursor {
			cursor            = b,
			anchor            = a,
			preferred_x       = x,
			preferred_x_valid = true,
		}
		is_primary := (downward && index == last) || (!downward && index == first)
		if is_primary {
			text_box_apply_primary_cursor(box, cursor)
			have_primary = true
		} else {
			append(&box.extra_cursors, cursor)
		}
	}
	if !have_primary && len(box.extra_cursors) > 0 {
		text_box_apply_primary_cursor(box, pop(&box.extra_cursors))
	}
	text_box_restart_caret(box)
}

text_box_column_point :: proc(box: ^TextBox, position: int) -> (line: f32, x: f32) {
	content_width := text_box_editor_content_width(box, box.absolute_size.X)
	lines := text_box_visual_lines(box, content_width)
	if len(lines) == 0 {return 0, 0}
	index := text_box_visual_index_at(lines[:], position)
	return f32(index), text_box_measure_range(box, lines[index].start, position)
}

// Ctrl+Shift+Alt+Arrow: grow the column selection by one line or character.
text_box_column_select_step :: proc(box: ^TextBox, dx, dy: int) {
	if box == nil {return}
	if !box.column_selecting ||
	   len(box.extra_cursors) == 0 && box.cursor_byte == box.selection_anchor {
		box.column_anchor_line, box.column_anchor_x = text_box_column_point(
			box,
			box.selection_anchor,
		)
		box.column_line, box.column_x = text_box_column_point(box, box.cursor_byte)
		box.column_selecting = true
	}
	box.column_line += f32(dy)
	if dx != 0 {
		char_width := max(text_box_measure_text(box, " "), 1)
		box.column_x = max(box.column_x + f32(dx) * char_width, 0)
	}
	text_box_column_select(
		box,
		box.column_anchor_line,
		box.column_anchor_x,
		box.column_line,
		box.column_x,
	)
}

// Ctrl+L: select the current line, then keep extending by a line.
text_box_expand_line_selection :: proc(box: ^TextBox, data: rawptr) {
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	line_start := text_box_line_start(box.text, start)
	line_end := text_box_line_end(box.text, finish)
	if start == line_start && finish > start && finish == text_box_line_start(box.text, finish) {
		// Already whole lines: extend by one more.
		line_end = text_box_line_end(box.text, finish)
	}
	next := line_end
	if next < len(box.text) {next += 1}
	box.selection_anchor = line_start
	box.cursor_byte = next
	text_box_restart_caret(box)
}

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

text_box_sorted_cursors :: proc(
	box: ^TextBox,
	allocator := context.temp_allocator,
) -> []Text_Cursor {
	all := make([dynamic]Text_Cursor, 0, len(box.extra_cursors) + 1, allocator)
	append(&all, text_box_primary_cursor(box))
	for c in box.extra_cursors {append(&all, c)}
	slice.sort_by(all[:], proc(a, b: Text_Cursor) -> bool {
		a_start, _ := text_box_cursor_bounds(a)
		b_start, _ := text_box_cursor_bounds(b)
		return a_start < b_start
	})
	return all[:]
}

// Copy text for Monaco semantics: every selection joined by newlines, or the
// whole line of each empty cursor ("copy line" when nothing is selected).
text_box_clipboard_text :: proc(
	box: ^TextBox,
	allocator := context.allocator,
) -> (
	text: string,
	whole_lines: bool,
) {
	builder := strings.builder_make(allocator)
	cursors := text_box_sorted_cursors(box)
	any_selected := false
	for c in cursors {
		if c.cursor != c.anchor {any_selected = true; break}
	}
	whole_lines = !any_selected && box.code_editor
	last_line_start := -1
	for c, i in cursors {
		start, finish := text_box_cursor_bounds(c)
		if whole_lines {
			line_start := text_box_line_start(box.text, start)
			if line_start == last_line_start {continue}
			last_line_start = line_start
			line_end := text_box_line_end(box.text, start)
			strings.write_string(&builder, box.text[line_start:line_end])
			strings.write_byte(&builder, '\n')
			continue
		}
		if start == finish {continue}
		if i > 0 && strings.builder_len(builder) > 0 {strings.write_byte(&builder, '\n')}
		strings.write_string(&builder, box.text[start:finish])
	}
	return strings.to_string(builder), whole_lines
}

text_box_copy_all :: proc(box: ^TextBox) -> bool {
	if box == nil {return false}
	text, whole_lines := text_box_clipboard_text(box)
	defer delete(text)
	if len(text) == 0 {return false}
	value := strings.clone_to_cstring(text)
	defer delete(value)
	_ = sdl3.SetClipboardText(value)
	box.clipboard_whole_lines = whole_lines
	if len(box.clipboard_whole_lines_text) > 0 {delete(box.clipboard_whole_lines_text)}
	box.clipboard_whole_lines_text = strings.clone(text) if whole_lines else ""
	return true
}

text_box_cut_line_op :: proc(box: ^TextBox, data: rawptr) {
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	if start != finish {
		text_box_erase(box, start, finish)
		return
	}
	line_start := text_box_line_start(box.text, start)
	line_end := text_box_line_end(box.text, start)
	if line_end < len(box.text) {
		line_end += 1
	} else if line_start > 0 {
		line_start -= 1
	}
	text_box_erase(box, line_start, line_end)
}

text_box_cut_all :: proc(box: ^TextBox) {
	if box == nil || !box.text_editable {return}
	if !text_box_copy_all(box) {return}
	text_box_for_each_cursor(box, text_box_cut_line_op, nil)
}

Text_Paste_Data :: struct {
	pieces:      []string,
	whole:       string,
	whole_lines: bool,
	next:        int,
	count:       int,
}

text_box_paste_op :: proc(box: ^TextBox, data: rawptr) {
	paste := cast(^Text_Paste_Data)data
	value := paste.whole
	// Cursors are visited from the bottom up, so hand pieces out in reverse.
	if len(paste.pieces) == paste.count {
		paste.next -= 1
		value = paste.pieces[paste.next]
	}
	if paste.whole_lines && box.cursor_byte == box.selection_anchor {
		// Pasting a copied line inserts it above the current line.
		line_start := text_box_line_start(box.text, box.cursor_byte)
		column := box.cursor_byte - line_start
		box.cursor_byte = line_start
		box.selection_anchor = line_start
		text_box_insert(box, value)
		box.cursor_byte += column
		box.selection_anchor = box.cursor_byte
		return
	}
	text_box_insert(box, value)
}

text_box_paste_all :: proc(box: ^TextBox) {
	if box == nil || !box.text_editable {return}
	clipboard := sdl3.GetClipboardText()
	if clipboard == nil {return}
	defer sdl3.free(rawptr(clipboard))
	text, _ := strings.replace_all(
		string(cstring(clipboard)),
		"\r\n",
		"\n",
		context.temp_allocator,
	)
	if len(text) == 0 {return}

	data := Text_Paste_Data {
		whole = text,
		count = text_box_cursor_count(box),
	}
	data.whole_lines = box.clipboard_whole_lines && text == box.clipboard_whole_lines_text
	if data.count > 1 {
		trimmed := strings.trim_suffix(text, "\n") if data.whole_lines else text
		pieces := strings.split(trimmed, "\n", context.temp_allocator)
		if len(pieces) == data.count {
			if data.whole_lines {
				for &piece in pieces {piece = strings.concatenate({piece, "\n"}, context.temp_allocator)}
			}
			data.pieces = pieces
			data.next = len(pieces)
		}
	}
	text_box_for_each_cursor(box, text_box_paste_op, &data)
}

// ---------------------------------------------------------------------------
// Key handling
// ---------------------------------------------------------------------------

// Monaco keybindings handled by the engine. Returns true when the key was used.
text_box_handle_monaco_key :: proc(
	box: ^TextBox,
	scancode: sdl3.Scancode,
	shift, shortcut, alt: bool,
) -> bool {
	if box == nil || !box.code_editor {return false}

	if !(shortcut && shift && alt) {box.column_selecting = false}

	if shortcut && alt && !shift {
		#partial switch scancode {
		case .UP:
			text_box_add_cursor_vertical(box, -1)
			return true
		case .DOWN:
			text_box_add_cursor_vertical(box, 1)
			return true
		}
	}
	if shortcut && shift && alt {
		#partial switch scancode {
		case .UP:
			text_box_column_select_step(box, 0, -1)
			return true
		case .DOWN:
			text_box_column_select_step(box, 0, 1)
			return true
		case .LEFT:
			text_box_column_select_step(box, -1, 0)
			return true
		case .RIGHT:
			text_box_column_select_step(box, 1, 0)
			return true
		}
	}
	if shift && alt && !shortcut && scancode == .I {
		text_box_cursors_at_line_ends(box)
		return true
	}
	if shortcut && !alt {
		#partial switch scancode {
		case .D:
			if !shift {
				text_box_add_next_occurrence(box)
				return true
			}
		case .U:
			if !shift {
				_ = text_box_pop_cursor(box)
				return true
			}
		case .L:
			if shift {
				text_box_select_all_occurrences(box)
			} else {
				text_box_for_each_cursor(box, text_box_expand_line_selection, nil)
			}
			return true
		case .F2:
			text_box_select_all_occurrences(box)
			return true
		case .A:
			text_box_collapse_cursors(box)
			text_box_select_all(box)
			return true
		case .C:
			_ = text_box_copy_all(box)
			return true
		case .X:
			text_box_cut_all(box)
			return true
		case .V:
			text_box_paste_all(box)
			return true
		case .Z:
			if shift {text_box_redo(box)} else {text_box_undo(box)}
			return true
		case .Y:
			text_box_redo(box)
			return true
		case .UP, .DOWN:
			// Scroll by a line without moving the cursor.
			direction: f32 = -1 if scancode == .UP else 1
			box.scroll_target_y = max(
				box.scroll_target_y + direction * text_box_line_height(box),
				0,
			)
			gui_invalidate_draw(&box.object)
			return true
		}
	}
	if alt && !shortcut && !shift {
		#partial switch scancode {
		case .PAGEUP, .PAGEDOWN:
			direction: f32 = -1 if scancode == .PAGEUP else 1
			box.scroll_target_y = max(
				box.scroll_target_y +
				direction * max(box.absolute_size.Y - text_box_line_height(box), 0),
				0,
			)
			gui_invalidate_draw(&box.object)
			return true
		}
	}
	if scancode == .ESCAPE && len(box.extra_cursors) > 0 {
		text_box_collapse_cursors(box)
		return true
	}
	if scancode == .ESCAPE {
		// Monaco never drops focus on Escape: it closes find, then clears the
		// selection.
		if box.find_visible {
			text_box_close_find(box)
		} else if box.cursor_byte != box.selection_anchor {
			box.selection_anchor = box.cursor_byte
			gui_invalidate_draw(&box.object)
		}
		return true
	}

	if len(box.extra_cursors) > 0 && !alt && text_box_is_per_cursor_key(scancode) {
		data := Text_Key_Op_Data {
			scancode = scancode,
			shift    = shift,
			shortcut = shortcut,
		}
		text_box_for_each_cursor(box, text_box_key_op, &data)
		return true
	}
	return false
}

// Visual line index and content-space x for a point inside the editor. The x
// is not clamped to the line, so column selections keep their width across
// short lines like Monaco's.
text_box_editor_point_column :: proc(box: ^TextBox, point_x, point_y: f32) -> (line: f32, x: f32) {
	content_x := box.absolute_position.X + box.editor_padding + text_box_gutter_width(box)
	line_height := max(text_box_line_height(box), 1)
	local_y := point_y - box.absolute_position.Y - box.editor_padding + box.scroll_y
	content_width := text_box_editor_content_width(box, box.absolute_size.X)
	count := text_box_visual_line_count(box, content_width)
	line = clamp(f32(int(max(local_y, 0) / line_height)), 0, f32(max(count - 1, 0)))
	x = max(point_x - content_x + box.scroll_x, 0)
	return
}

// ---------------------------------------------------------------------------
// Luau API
// ---------------------------------------------------------------------------

TEXT_BOX_MULTI_CURSOR_METHODS :: []string {
	"GetCursors",
	"SetCursors",
	"AddNextOccurrence",
	"MoveToNextOccurrence",
	"SelectAllOccurrences",
	"AddCursorAbove",
	"AddCursorBelow",
	"InsertCursorsAtLineEnds",
	"CursorUndo",
	"RemoveSecondaryCursors",
	"ExpandLineSelection",
}

text_box_is_multi_cursor_method :: proc(method: string) -> bool {
	for name in TEXT_BOX_MULTI_CURSOR_METHODS {
		if name == method {return true}
	}
	return false
}

text_box_push_cursor_table :: proc(L: ^vm.State, box: ^TextBox, cursor: Text_Cursor) {
	vm.NewTable(L, 0, 2)
	vm.PushNumber(L, f64(text_box_utf8_index_at(box.text, cursor.cursor) + 1))
	vm.SetField(L, -2, "Position")
	vm.PushNumber(L, f64(text_box_utf8_index_at(box.text, cursor.anchor) + 1))
	vm.SetField(L, -2, "Anchor")
}

text_box_read_cursor_table :: proc(
	L: ^vm.State,
	box: ^TextBox,
	index: int,
) -> (
	cursor: Text_Cursor,
	ok: bool,
) {
	if !vm.IsTable(L, index) {return {}, false}
	if vm.GetField(L, index, "Position") != .Number {vm.Pop(L, 1); return {}, false}
	position, _ := vm.ToNumber(L, -1)
	vm.Pop(L, 1)
	anchor := position
	if vm.GetField(L, index, "Anchor") == .Number {anchor, _ = vm.ToNumber(L, -1)}
	vm.Pop(L, 1)
	cursor.cursor = text_box_character_offset(box, position)
	cursor.anchor = text_box_character_offset(box, anchor)
	return cursor, true
}

// Handles the multi-cursor methods. The first entry of GetCursors/SetCursors
// is the primary cursor, like Monaco's getSelections().
text_box_multi_cursor_namecall :: proc(
	L: ^vm.State,
	box: ^TextBox,
	method: string,
) -> (
	i32,
	bool,
) {
	switch method {
	case "GetCursors":
		vm.NewTable(L, len(box.extra_cursors) + 1, 0)
		text_box_push_cursor_table(L, box, text_box_primary_cursor(box))
		vm.RawSetIndex(L, -2, 1)
		for c, i in box.extra_cursors {
			text_box_push_cursor_table(L, box, c)
			vm.RawSetIndex(L, -2, i + 2)
		}
		return 1, true
	case "SetCursors":
		if !vm.IsTable(L, 2) {return 0, true}
		count := vm.RawLen(L, 2)
		if count == 0 {return 0, true}
		clear(&box.extra_cursors)
		for i in 1 ..= count {
			vm.RawGetIndex(L, 2, i)
			cursor, ok := text_box_read_cursor_table(L, box, vm.StackTop(L))
			vm.Pop(L, 1)
			if !ok {continue}
			if i == 1 {
				text_box_apply_primary_cursor(box, cursor)
				box.preferred_x_valid = false
			} else {
				append(&box.extra_cursors, cursor)
			}
		}
		text_box_normalize_cursors(box)
		text_box_restart_caret(box)
		return 0, true
	case "AddNextOccurrence":
		text_box_add_next_occurrence(box)
		return 0, true
	case "MoveToNextOccurrence":
		text_box_move_to_next_occurrence(box)
		return 0, true
	case "SelectAllOccurrences":
		text_box_select_all_occurrences(box)
		return 0, true
	case "AddCursorAbove":
		text_box_add_cursor_vertical(box, -1)
		return 0, true
	case "AddCursorBelow":
		text_box_add_cursor_vertical(box, 1)
		return 0, true
	case "InsertCursorsAtLineEnds":
		text_box_cursors_at_line_ends(box)
		return 0, true
	case "CursorUndo":
		vm.PushBoolean(L, text_box_pop_cursor(box))
		return 1, true
	case "RemoveSecondaryCursors":
		vm.PushBoolean(L, text_box_collapse_cursors(box))
		return 1, true
	case "ExpandLineSelection":
		text_box_for_each_cursor(box, text_box_expand_line_selection, nil)
		return 0, true
	}
	return 0, false
}
