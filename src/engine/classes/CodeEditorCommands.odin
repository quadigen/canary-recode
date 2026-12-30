package classes

import sdl3 "../platform"
import "core:slice"
import "core:strings"

Code_Edit :: struct {
	start, finish: int,
	text:          string,
}

Code_Word :: struct {
	start, finish: int,
	class:         int,
	next_class:    int,
	ok:            bool,
}

code_cursors :: proc(box: ^TextBox) -> []Text_Cursor {
	all := make([]Text_Cursor, len(box.extra_cursors) + 1, context.temp_allocator)
	all[0] = text_box_primary_cursor(box)
	copy(all[1:], box.extra_cursors[:])
	return all
}

code_set_cursors :: proc(box: ^TextBox, source: []Text_Cursor) {
	if len(source) == 0 {return}
	Item :: struct {
		cursor: Text_Cursor,
		index:  int,
	}
	items := make([dynamic]Item, 0, len(source), context.temp_allocator)
	length := len(box.text)
	for cursor, index in source {
		item := Item{cursor, index}
		item.cursor.cursor = clamp(cursor.cursor, 0, length)
		item.cursor.anchor = clamp(cursor.anchor, 0, length)
		append(&items, item)
	}
	slice.stable_sort_by(items[:], proc(a, b: Item) -> bool {
		a1, a2 := text_box_cursor_bounds(a.cursor)
		b1, b2 := text_box_cursor_bounds(b.cursor)
		if a1 != b1 {return a1 < b1}
		return a2 < b2
	})
	for i := 0; i + 1 < len(items); {
		a, b := items[i], items[i + 1]
		a1, a2 := text_box_cursor_bounds(a.cursor)
		b1, b2 := text_box_cursor_bounds(b.cursor)
		merge := b1 < a2
		if a1 == a2 || b1 == b2 {merge = b1 <= a2}
		if !merge {i += 1; continue}
		winner := a if a.index < b.index else b
		first, last := min(a1, b1), max(a2, b2)
		if first != last {
			forward := winner.cursor.cursor >= winner.cursor.anchor
			winner.cursor.anchor = first if forward else last
			winner.cursor.cursor = last if forward else first
			winner.cursor.preferred_x_valid = false
		}
		items[i] = winner
		ordered_remove(&items, i + 1)
	}
	slice.sort_by(items[:], proc(a, b: Item) -> bool {return a.index < b.index})
	text_box_apply_primary_cursor(box, items[0].cursor)
	clear(&box.extra_cursors)
	for item in items[1:] {append(&box.extra_cursors, item.cursor)}
}

@(private = "file")
clone_cursors :: proc(source: []Text_Cursor) -> []Text_Cursor {
	result := make([]Text_Cursor, len(source))
	copy(result, source)
	return result
}

@(private = "file")
caret :: proc(position: int) -> Text_Cursor {
	return {cursor = position, anchor = position}
}

@(private = "file")
same_cursors :: proc(a, b: []Text_Cursor) -> bool {
	if len(a) != len(b) {return false}
	for cursor, i in a {
		if cursor.cursor != b[i].cursor || cursor.anchor != b[i].anchor {return false}
	}
	return true
}

code_shift_position :: proc(edits: []Code_Edit, position: int, after: bool) -> int {
	delta := 0
	for edit in edits {
		if edit.start > position {break}
		size := edit.finish - edit.start
		if edit.finish < position || (edit.finish == position && size > 0) {
			delta += len(edit.text) - size
			continue
		}
		if size == 0 {
			if after {delta += len(edit.text)}
			continue
		}
		return edit.start + delta + min(position - edit.start, len(edit.text))
	}
	return position + delta
}

code_shift_cursor :: proc(edits: []Code_Edit, cursor: Text_Cursor) -> Text_Cursor {
	if cursor.cursor == cursor.anchor {
		return caret(code_shift_position(edits, cursor.cursor, true))
	}
	forward := cursor.cursor > cursor.anchor
	return {
		cursor = code_shift_position(edits, cursor.cursor, !forward),
		anchor = code_shift_position(edits, cursor.anchor, forward),
	}
}

@(private = "file")
shift_all :: proc(edits: []Code_Edit, cursors: []Text_Cursor) -> []Text_Cursor {
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	for cursor, i in cursors {result[i] = code_shift_cursor(edits, cursor)}
	return result
}

@(private = "file")
sort_edits :: proc(edits: []Code_Edit) {
	slice.stable_sort_by(edits, proc(a, b: Code_Edit) -> bool {
		if a.start != b.start {return a.start < b.start}
		return a.finish < b.finish
	})
}

code_note_edit :: proc(box: ^TextBox, start, finish: int, inserted: string) {
	state := &box.code
	delta := len(inserted) - (finish - start)
	for i := 0; i < len(state.auto_closed); {
		pair := &state.auto_closed[i]
		if (start <= pair.start && finish > pair.start) ||
		   (start <= pair.finish && finish > pair.finish) {
			unordered_remove(&state.auto_closed, i)
			continue
		}
		if finish <= pair.start {pair.start += delta}
		if finish <= pair.finish {pair.finish += delta}
		i += 1
	}
	for &scope in state.find.scopes {
		if finish <= scope.start {scope.start += delta}
		if start <= scope.finish {scope.finish = max(scope.finish + delta, scope.start)}
	}
	if len(state.collapsed) == 0 {return}
	removed := strings.count(box.text[start:finish], "\n")
	added := strings.count(inserted, "\n")
	first := code_line_of(box, start)
	code_folds_ensure(box)
	for i := 0; i < len(state.collapsed); {
		header := state.collapsed[i]
		hidden := code_line_hidden_until(box, header)
		if (first > header && first <= hidden) ||
		   (first <= header && first + removed > header) ||
		   (first == header && removed + added > 0 && start < code_line_end(box, header)) {
			unordered_remove(&state.collapsed, i)
			box.visual_dirty = true
			continue
		}
		if first < header {state.collapsed[i] = header + added - removed}
		i += 1
	}
}

code_line_end :: proc(box: ^TextBox, line: int) -> int {
	_, finish := code_line_bounds(box, line)
	return finish
}

code_line_begin :: proc(box: ^TextBox, line: int) -> int {
	start, _ := code_line_bounds(box, line)
	return start
}

code_commit :: proc(
	box: ^TextBox,
	edits: []Code_Edit,
	cursors: []Text_Cursor,
	kind: Code_Edit_Kind = .Other,
	stop_before := true,
	stop_after := true,
) -> bool {
	if !box.text_editable {return false}
	state := &box.code
	changed := false
	added := 0
	for edit in edits {
		if box.text[edit.start:edit.finish] != edit.text {changed = true}
		added += text_box_utf8_count(edit.text) - text_box_utf8_count(box.text[edit.start:edit.finish])
	}
	if !changed {
		code_set_cursors(box, cursors)
		text_box_restart_caret(box)
		return true
	}
	if box.max_length >= 0 && added > 0 && text_box_utf8_count(box.text) + added > box.max_length {
		return false
	}
	group := box.undo_group
	if group == 0 {
		if stop_before || state.edit_group == 0 {
			box.undo_group_counter += 1
			state.edit_group = box.undo_group_counter
		}
		group = state.edit_group
	}
	if len(state.undo_marks) == 0 || state.undo_marks[len(state.undo_marks) - 1].group != group {
		append(
			&state.undo_marks,
			Code_Undo_Mark{group = group, before = clone_cursors(code_cursors(box))},
		)
	}
	mark := &state.undo_marks[len(state.undo_marks) - 1]
	undo_stack_clear(&box.redo_stack)
	#reverse for edit in edits {
		removed := box.text[edit.start:edit.finish]
		if removed == edit.text {continue}
		if !box.suppress_undo {
			top := text_box_undo_last(box)
			if len(edits) == 1 &&
			   len(removed) == 0 &&
			   top != nil &&
			   top.group == group &&
			   len(top.delete_text) == 0 &&
			   top.start + len(top.insert_text) == edit.start {
				joined := strings.concatenate({top.insert_text, edit.text})
				delete(top.insert_text)
				top.insert_text = joined
			} else {
				append(
					&box.undo_stack,
					Undo_Entry {
						start = edit.start,
						delete_text = strings.clone(removed) if len(removed) > 0 else "",
						insert_text = strings.clone(edit.text) if len(edit.text) > 0 else "",
						epoch = box.undo_epoch,
						group = group,
					},
				)
			}
		}
		text_box_buffer_replace(box, edit.start, edit.finish, edit.text)
	}
	text_box_undo_trim(box)
	code_set_cursors(box, cursors)
	if len(mark.after) > 0 {delete(mark.after)}
	mark.after = clone_cursors(code_cursors(box))
	state.edit_kind = kind
	if stop_after {state.edit_group = 0}
	text_box_restart_caret(box)
	text_box_fire_text_changed(box)
	return true
}

code_restore_mark :: proc(box: ^TextBox, group: int, after: bool) -> bool {
	#reverse for mark in box.code.undo_marks {
		if mark.group != group {continue}
		source := mark.after if after else mark.before
		if len(source) == 0 {return false}
		code_set_cursors(box, source)
		return true
	}
	return false
}

@(private = "file")
kind_stops :: proc(previous, next: Code_Edit_Kind) -> bool {
	normalize :: proc(kind: Code_Edit_Kind) -> Code_Edit_Kind {
		return .Typing_First_Space if kind == .Typing_Consecutive_Space else kind
	}
	if previous == .Typing_First_Space {return !(next == .Typing || normalize(next) == previous)}
	return normalize(previous) != normalize(next)
}

code_break_undo :: proc(box: ^TextBox) {
	box.code.edit_group = 0
	box.code.edit_kind = .Other
}

@(private = "file")
char_class :: proc(c: u8) -> int {
	if c == '\n' || c == '\r' {return 1}
	return code_word_class(c)
}

@(private = "file")
previous_word :: proc(text: string, begin, finish, position: int) -> (word: Code_Word) {
	end_of :: proc(text: string, class, from, finish: int) -> int {
		for i in from ..< finish {
			c := char_class(text[i])
			if c == 1 || c != class {return i}
		}
		return finish
	}
	make_word :: proc(text: string, start, finish, class: int) -> (word: Code_Word) {
		word.start = start
		word.finish = end_of(text, class, start, finish)
		word.class = class
		word.next_class = char_class(text[word.finish]) if word.finish < finish else 1
		word.ok = true
		return
	}
	class := -1
	for i := position - 1; i >= begin; i -= 1 {
		c := char_class(text[i])
		if c == 1 {
			if class >= 0 {return make_word(text, i + 1, finish, class)}
			continue
		}
		if class >= 0 && c != class {return make_word(text, i + 1, finish, class)}
		class = c
	}
	if class >= 0 {return make_word(text, begin, finish, class)}
	return
}

@(private = "file")
next_word :: proc(text: string, begin, finish, position: int) -> (word: Code_Word) {
	make_word :: proc(text: string, begin, finish, end, class: int) -> (word: Code_Word) {
		word.finish = end
		word.start = end
		for word.start > begin && char_class(text[word.start - 1]) == class {word.start -= 1}
		word.class = class
		word.next_class = char_class(text[end]) if end < finish else 1
		word.ok = true
		return
	}
	class := -1
	for i in position ..< finish {
		c := char_class(text[i])
		if c == 1 {
			if class >= 0 {return make_word(text, begin, finish, i, class)}
			continue
		}
		if class >= 0 && c != class {return make_word(text, begin, finish, i, class)}
		class = c
	}
	if class >= 0 {return make_word(text, begin, finish, finish, class)}
	return
}

code_word_left :: proc(box: ^TextBox, position: int, multi: bool) -> int {
	line := code_line_of(box, position)
	start, finish := code_line_bounds(box, line)
	at := position
	if position == start && line > 0 {
		start, finish = code_line_bounds(box, line - 1)
		at = finish
	}
	word := previous_word(box.text, start, finish, at)
	if !multi && word.ok && word.class == 2 && word.finish - word.start == 1 && word.start > start && char_class(box.text[word.start - 1]) == 0 {
		word = previous_word(box.text, start, finish, word.start)
	}
	return word.start if word.ok else start
}

code_word_right :: proc(box: ^TextBox, position: int) -> int {
	line := code_line_of(box, position)
	start, finish := code_line_bounds(box, line)
	at := position
	if position >= finish && line + 1 < len(box.line_starts) {
		start, finish = code_line_bounds(box, line + 1)
		at = start
	}
	word := next_word(box.text, start, finish, at)
	if word.ok && word.class == 2 && word.finish - word.start == 1 && word.next_class == 0 {
		word = next_word(box.text, start, finish, word.finish)
	}
	return word.finish if word.ok else finish
}

code_word_select_range :: proc(box: ^TextBox, position: int) -> (first, last: int) {
	start, finish := code_line_bounds(box, code_line_of(box, position))
	before := previous_word(box.text, start, finish, position)
	after := next_word(box.text, start, finish, position)
	if before.ok && before.class == 0 && before.start <= position && position <= before.finish {
		return before.start, before.finish
	}
	if after.ok && after.class == 0 && after.start <= position && position <= after.finish {
		return after.start, after.finish
	}
	first = before.finish if before.ok else start
	last = after.start if after.ok else finish
	if last < first {last = first}
	return
}

@(private = "file")
delete_word_left_range :: proc(box: ^TextBox, position: int) -> int {
	line := code_line_of(box, position)
	start, finish := code_line_bounds(box, line)
	i := position
	for i > start && char_class(box.text[i - 1]) == 1 {i -= 1}
	if position - i >= 2 {return i}
	word := previous_word(box.text, start, finish, position)
	if word.ok {return word.start}
	if position > start {return start}
	if line == 0 {return position}
	return code_line_end(box, line - 1)
}

@(private = "file")
delete_word_right_range :: proc(box: ^TextBox, position: int) -> int {
	line := code_line_of(box, position)
	start, finish := code_line_bounds(box, line)
	i := position
	for i < finish && char_class(box.text[i]) == 1 {i += 1}
	if i > position {return i}
	word := next_word(box.text, start, finish, position)
	if word.ok {return word.finish}
	if position < finish || line + 1 >= len(box.line_starts) {return finish}
	start, finish = code_line_bounds(box, line + 1)
	word = next_word(box.text, start, finish, start)
	return word.start if word.ok else finish
}

@(private = "file")
cluster_left :: proc(box: ^TextBox, position: int) -> int {
	if position <= 0 {return 0}
	line := code_line_of(box, position)
	start := code_line_begin(box, line)
	if position == start {return code_line_end(box, line - 1) if line > 0 else 0}
	previous := text_box_utf8_prev_boundary(box.text, position)
	if box.text[previous] < 0x80 {return previous}
	code_advances_ensure(box)
	i := start
	for i < position {
		next, _ := code_cluster(box, i, max(position, i + 1))
		if next >= position {return i}
		i = next
	}
	return previous
}

@(private = "file")
cluster_right :: proc(box: ^TextBox, position: int) -> int {
	if position >= len(box.text) {return len(box.text)}
	line := code_line_of(box, position)
	finish := code_line_end(box, line)
	if position >= finish {
		return code_line_begin(box, line + 1) if line + 1 < len(box.line_starts) else len(box.text)
	}
	code_advances_ensure(box)
	next, _ := code_cluster(box, position, finish)
	return next
}

@(private = "file")
delete_left_boundary :: proc(box: ^TextBox, position: int) -> int {
	first := cluster_left(box, position)
	one := text_box_utf8_prev_boundary(box.text, position)
	if first >= one {return first}
	for value in box.text[first:position] {
		if value >= 0x1f000 || value == 0x200d || value == 0xfe0f {return first}
	}
	return one
}

@(private = "file")
hidden_line :: proc(box: ^TextBox, line: int) -> (header, last: int, ok: bool) {
	code_folds_ensure(box)
	header = -1
	for candidate in box.code.collapsed {
		until := code_line_hidden_until(box, candidate)
		if line > candidate && line <= until {
			if header < 0 || candidate < header {header, last = candidate, until}
			ok = true
		}
	}
	return
}

@(private = "file")
skip_hidden :: proc(box: ^TextBox, position: int, forward: bool) -> int {
	if len(box.code.collapsed) == 0 {return position}
	header, last, ok := hidden_line(box, code_line_of(box, position))
	if !ok {return position}
	if forward && last + 1 < len(box.line_starts) {return code_line_begin(box, last + 1)}
	return code_line_end(box, header)
}

code_row_of :: proc(box: ^TextBox, lines: []Visual_Line, position: int) -> int {
	index := text_box_visual_index_at(lines, position)
	if index + 1 < len(lines) &&
	   lines[index + 1].chunk &&
	   lines[index + 1].start == position &&
	   box.code.row_end != position {
		index += 1
	}
	return index
}

@(private = "file")
move_rows :: proc(box: ^TextBox, cursor: Text_Cursor, from, amount: int) -> Text_Cursor {
	lines := code_visual_lines(box)
	row := code_row_of(box, lines, from)
	x := cursor.preferred_x
	if !cursor.preferred_x_valid {x = code_visual_x(box, lines[row], from)}
	target := row + amount
	result := cursor
	result.preferred_x = x
	result.preferred_x_valid = true
	if target < 0 {
		result.cursor = lines[0].start
		result.preferred_x_valid = false
	} else if target >= len(lines) {
		result.cursor = lines[len(lines) - 1].finish
		result.preferred_x_valid = false
	} else {
		line := lines[target]
		result.cursor = code_position_from_x(box, line.start, line.finish, x - line.x, false)
	}
	return result
}

code_page_lines :: proc(box: ^TextBox) -> int {
	return max(int(box.absolute_size.Y / code_line_height(box)) - 2, 1)
}

@(private = "file")
navigate :: proc(box: ^TextBox, name: string, selecting: bool) -> bool {
	cursors := code_cursors(box)
	multi := len(cursors) > 1
	row_end := -1
	for &cursor in cursors {
		start, finish := text_box_cursor_bounds(cursor)
		selected := start != finish
		position := cursor.cursor
		next := cursor
		next.preferred_x_valid = false
		switch name {
		case "Left":
			next.cursor = start if selected && !selecting else skip_hidden(box, cluster_left(box, position), false)
		case "Right":
			next.cursor = finish if selected && !selecting else skip_hidden(box, cluster_right(box, position), true)
		case "WordLeft":
			next.cursor = skip_hidden(box, code_word_left(box, position, multi), false)
		case "WordEndRight", "WordRight":
			next.cursor = skip_hidden(box, code_word_right(box, position), true)
		case "Up":
			next = move_rows(box, cursor, start if selected && !selecting else position, -1)
		case "Down":
			next = move_rows(box, cursor, finish if selected && !selecting else position, 1)
		case "PageUp":
			next = move_rows(box, cursor, position, -code_page_lines(box))
		case "PageDown":
			next = move_rows(box, cursor, position, code_page_lines(box))
		case "Top":
			next.cursor = 0
		case "Bottom":
			next.cursor = len(box.text)
		case "Home":
			lines := code_visual_lines(box)
			line := lines[code_row_of(box, lines, position)]
			target := line.start
			if !line.chunk {
				first := line.start
				for first < line.finish && char_class(box.text[first]) == 1 {first += 1}
				if first < line.finish && position != first {target = first}
			}
			next.cursor = target
		case "End":
			lines := code_visual_lines(box)
			next.cursor = lines[code_row_of(box, lines, position)].finish
			row_end = next.cursor
		case:
			return false
		}
		if !selecting {next.anchor = next.cursor}
		cursor = next
	}
	code_set_cursors(box, cursors)
	box.code.row_end = row_end
	code_break_undo(box)
	text_box_restart_caret(box)
	return true
}

@(private = "file")
is_quote :: proc(c: u8) -> bool {return c == '"' || c == '\'' || c == '`'}

@(private = "file")
closing_for :: proc(box: ^TextBox, c: u8) -> string {
	switch c {
	case '(':
		return ")"
	case '[':
		return "]"
	case '{':
		return "}"
	case '"':
		if box.code.language == .Custom {return custom_quote(box, c)}
		return "\"" if box.code.language != .Plain else ""
	case '\'':
		if box.code.language == .Custom {return custom_quote(box, c)}
		return "'" if box.code.language != .Plain && box.code.language != .Json else ""
	case '`':
		if box.code.language == .Custom {return custom_quote(box, c)}
		return "`" if box.code.language == .Kinemium || box.code.language == .Json else ""
	}
	return ""
}

@(private = "file")
custom_quote :: proc(box: ^TextBox, c: u8) -> string {
	syntax := code_syntax_current(box)
	if syntax == nil {return ""}
	at := strings.index_byte(syntax.quotes, c)
	return syntax.quotes[at:at + 1] if at >= 0 else ""
}

@(private = "file")
closes :: proc(box: ^TextBox, c: u8) -> bool {
	return box.auto_close_quotes if is_quote(c) else box.auto_close
}

@(private = "file")
can_auto_close :: proc(box: ^TextBox, cursors: []Text_Cursor, c: u8) -> bool {
	if !closes(box, c) || len(closing_for(box, c)) == 0 || box.code.language == .Plain {return false}
	code_tokens_ensure(box)
	quote := is_quote(c)
	for cursor in cursors {
		if cursor.cursor != cursor.anchor {return false}
		position := cursor.cursor
		if position < len(box.text) {
			next := box.text[position]
			allowed := " \t\r\n;:.,=}])>" if quote else " \t\r\n;:.,=}])>'\"`"
			if strings.index_byte(allowed, next) < 0 {return false}
		}
		if !quote {continue}
		if c != '`' && position > 0 && char_class(box.text[position - 1]) == 0 {return false}
		line_start := code_line_begin(box, code_line_of(box, position))
		if position == line_start {continue}
		kind := code_token_kind_at(
			&box.code.set,
			box.line_starts[:],
			len(box.text),
			position - 1,
		)
		#partial switch kind {
		case .Comment:
			if c == '\'' {return false}
		case .String, .Invalid_String, .Escape:
			return false
		}
	}
	return true
}

@(private = "file")
can_overtype :: proc(box: ^TextBox, cursors: []Text_Cursor, c: u8) -> bool {
	if !closes(box, c) || strings.index_byte(")]}\"'`", c) < 0 {return false}
	for cursor in cursors {
		if cursor.cursor != cursor.anchor {return false}
		position := cursor.cursor
		if position >= len(box.text) || box.text[position] != c {return false}
		if position > 0 && box.text[position - 1] == '\\' {return false}
		found := false
		for pair in box.code.auto_closed {
			if pair.finish == position {found = true; break}
		}
		if !found {return false}
	}
	return true
}

@(private = "file")
can_surround :: proc(box: ^TextBox, cursors: []Text_Cursor, c: u8) -> bool {
	if !closes(box, c) || len(closing_for(box, c)) == 0 {return false}
	for cursor in cursors {
		start, finish := text_box_cursor_bounds(cursor)
		if start == finish {return false}
		selected := box.text[start:finish]
		if len(strings.trim(selected, " \t")) == 0 {return false}
		if is_quote(c) && len(selected) == 1 && is_quote(selected[0]) {return false}
	}
	return true
}

@(private = "file")
electric_outdent :: proc(box: ^TextBox, cursors: []Text_Cursor, c: u8) -> bool {
	if len(cursors) != 1 || cursors[0].cursor != cursors[0].anchor {return false}
	if c != ')' && c != ']' && c != '}' {return false}
	position := cursors[0].cursor
	line := code_line_of(box, position)
	start := code_line_begin(box, line)
	for i in start ..< position {
		if char_class(box.text[i]) != 1 {return false}
	}
	code_tokens_ensure(box)
	opener := u8('(') if c == ')' else c - 2
	depth := 0
	target := -1
	for i := code_bracket_index_at(box, position) - 1; i >= 0; i -= 1 {
		bracket := box.code.set.brackets[i]
		value := box.text[bracket.position]
		if value == c {depth += 1}
		if value == opener {
			if depth == 0 {target = bracket.position; break}
			depth -= 1
		}
	}
	if target < 0 {return false}
	opener_line := code_line_of(box, target)
	if opener_line == line {return false}
	indent := text_box_indent(box.text, code_line_begin(box, opener_line))
	if indent == box.text[start:position] {return false}
	text := strings.concatenate({indent, string([]u8{c})}, context.temp_allocator)
	edits := []Code_Edit{{start, position, text}}
	return code_commit(
		box,
		edits,
		{caret(start + len(text))},
		.Typing,
		kind_stops(box.code.edit_kind, .Typing),
		false,
	)
}

code_insert_each :: proc(
	box: ^TextBox,
	cursors: []Text_Cursor,
	text: string,
	kind: Code_Edit_Kind,
	before, after: bool,
) -> bool {
	edits := make([]Code_Edit, len(cursors), context.temp_allocator)
	order := cursor_order(cursors)
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	delta := 0
	for index, i in order {
		start, finish := text_box_cursor_bounds(cursors[index])
		edits[i] = {start, finish, text}
		result[index] = caret(start + delta + len(text))
		delta += len(text) - (finish - start)
	}
	return code_commit(box, edits, result, kind, before, after)
}

@(private = "file")
cursor_order :: proc(cursors: []Text_Cursor) -> []int {
	Item :: struct {
		start, index: int,
	}
	items := make([]Item, len(cursors), context.temp_allocator)
	for cursor, i in cursors {
		start, _ := text_box_cursor_bounds(cursor)
		items[i] = {start, i}
	}
	slice.stable_sort_by(items, proc(a, b: Item) -> bool {return a.start < b.start})
	order := make([]int, len(cursors), context.temp_allocator)
	for item, i in items {order[i] = item.index}
	return order
}

code_type :: proc(box: ^TextBox, text: string) -> bool {
	if !box.text_editable || len(text) == 0 {return false}
	cursors := code_cursors(box)
	state := &box.code
	code_type_scope := code_scope_begin(box)
	defer code_scope_end(box, code_type_scope)
	if text == "\n" || text == "\r" || text == "\r\n" {return code_newline(box)}
	if len(text) > 1 {
		if text_box_utf8_next_boundary(text, 0) < len(text) {
			return code_insert_each(box, cursors, text, .Typing, kind_stops(state.edit_kind, .Typing), false)
		}
	}
	c := text[0]
	if can_overtype(box, cursors, c) {
		for &cursor in cursors {
			for pair, i in state.auto_closed {
				if pair.finish == cursor.cursor {unordered_remove(&state.auto_closed, i); break}
			}
			cursor = caret(cursor.cursor + 1)
		}
		code_set_cursors(box, cursors)
		text_box_restart_caret(box)
		return true
	}
	if can_auto_close(box, cursors, c) {
		pair := strings.concatenate({text, closing_for(box, c)}, context.temp_allocator)
		if !code_insert_each(box, cursors, pair, .Typing, true, false) {return false}
		inserted := code_cursors(box)
		for &cursor in inserted {cursor = caret(cursor.cursor - 1)}
		code_set_cursors(box, inserted)
		mark := &state.undo_marks[len(state.undo_marks) - 1]
		copy(mark.after, inserted)
		for cursor in inserted {
			append(&state.auto_closed, Code_Range{cursor.cursor - 1, cursor.cursor})
		}
		return true
	}
	if can_surround(box, cursors, c) {
		closer := closing_for(box, c)
		edits := make([dynamic]Code_Edit, 0, len(cursors) * 2, context.temp_allocator)
		result := make([]Text_Cursor, len(cursors), context.temp_allocator)
		delta := 0
		for index in cursor_order(cursors) {
			start, finish := text_box_cursor_bounds(cursors[index])
			append(&edits, Code_Edit{start, start, text}, Code_Edit{finish, finish, closer})
			result[index] = {
				anchor = start + delta + 1,
				cursor = finish + delta + 1,
			}
			delta += 2
		}
		return code_commit(box, edits[:], result, .Other)
	}
	if electric_outdent(box, cursors, c) {return true}
	if electric_word(box, cursors, c) {return true}
	kind := Code_Edit_Kind.Typing
	if text == " " {
		spacing := state.edit_kind == .Typing_First_Space || state.edit_kind == .Typing_Consecutive_Space
		kind = .Typing_Consecutive_Space if spacing else .Typing_First_Space
	}
	return code_insert_each(box, cursors, text, kind, kind_stops(state.edit_kind, kind), false)
}

@(private = "file")
box_opens_block :: proc(box: ^TextBox, source: string) -> bool {
	if box.code.language == .Custom {
		syntax := code_syntax_current(box)
		return syntax != nil && code_syntax_opens_block(syntax, source)
	}
	return opens_block(source)
}

@(private = "file")
opens_block :: proc(source: string) -> bool {
	quote: u8
	for index := 0; index < len(source); index += 1 {
		c := source[index]
		if quote != 0 {
			if c == '\\' {index += 1} else if c == quote {quote = 0}
			continue
		}
		if is_quote(c) {quote = c}
		if c == '-' && index + 1 < len(source) && source[index + 1] == '-' {
			return opens_block_end(source[:index])
		}
	}
	return opens_block_end(source)
}

@(private = "file")
opens_block_end :: proc(source: string) -> bool {
	line := strings.trim_right_space(source)
	if len(line) == 0 {return false}
	last := line[len(line) - 1]
	if last == '{' || last == '(' || last == '[' {return true}
	for word in ([]string{"then", "do", "repeat", "else"}) {
		if strings.has_suffix(line, word) &&
		   !text_box_is_word_at(line, len(line) - len(word) - 1) {
			return true
		}
	}
	return ends_with_function_header(line)
}

// True for a line whose last function has its parameters and maybe a return type, but
// no body yet: "function a.b<T>(call: () -> ()): (number, string)".
@(private = "file")
ends_with_function_header :: proc(line: string) -> bool {
	KEYWORD :: "function"
	at := len(line)
	for {
		at = strings.last_index(line[:at], KEYWORD)
		if at < 0 {return false}
		if !text_box_is_word_at(line, at - 1) && !text_box_is_word_at(line, at + len(KEYWORD)) {break}
	}
	rest := line[at + len(KEYWORD):]
	open := strings.index_byte(rest, '(')
	if open < 0 {return false}
	for i in 0 ..< open {
		c := rest[i]
		if !text_box_is_word_byte(c) && strings.index_byte(" \t.:<>,", c) < 0 {return false}
	}
	depth := 0
	for i in open ..< len(rest) {
		switch rest[i] {
		case '(', '{', '[':
			depth += 1
		case ')', '}', ']':
			depth -= 1
		}
		if depth > 0 {continue}
		result := strings.trim_left_space(rest[i + 1:])
		if len(result) == 0 {return true}
		if result[0] != ':' {return false}
		// Anything after the type is a body on the same line.
		for word in ([]string{"end", "return"}) {
			found := strings.index(result, word)
			if found >= 0 &&
			   !text_box_is_word_at(result, found - 1) &&
			   !text_box_is_word_at(result, found + len(word)) {return false}
		}
		return result[len(result) - 1] != ':'
	}
	return false
}

// The indentation of the block that "word" closes or continues when it is typed at the
// start of "line".
@(private = "file")
block_indent :: proc(box: ^TextBox, line: int, word: string) -> (string, bool) {
	code_tokens_ensure(box)
	depth, inline_else := 0, 0
	for current := line - 1; current >= 0; current -= 1 {
		start, _ := code_line_bounds(box, current)
		indent := text_box_indent(box.text, start)
		tokens := code_line_token_range(&box.code.set, current)
		#reverse for token in tokens {
			if token.kind != .Keyword {continue}
			finish := token.start
			for text_box_is_word_at(box.text, finish) {finish += 1}
			first := token.start == start + len(indent)
			switch box.text[token.start:finish] {
			case "end", "until":
				depth += 1
			case "function", "do":
				if depth == 0 {return indent, word == "end"}
				depth -= 1
			case "repeat":
				if depth == 0 {return indent, word == "until"}
				depth -= 1
			case "else":
				if depth == 0 && !first {inline_else += 1}
			case "if":
				// "local a = if b then c else d" is a value and has no "end".
				before := strings.trim_right_space(box.text[start:token.start])
				statement := first || strings.has_suffix(before, ";")
				for opener in ([]string{"then", "do", "else", "repeat", "end"}) {
					statement ||=
						strings.has_suffix(before, opener) &&
						!text_box_is_word_at(before, len(before) - len(opener) - 1)
				}
				if !statement {
					if depth > 0 {continue}
					if inline_else == 0 {return "", false}
					inline_else -= 1
					continue
				}
				if depth == 0 {return indent, word != "until"}
				depth -= 1
			}
		}
	}
	return "", false
}

// Lines up "end", "else", "elseif" and "until" with their block as soon as the word is
// complete, and puts the line back when it turns out to be a longer name.
@(private = "file")
electric_word :: proc(box: ^TextBox, cursors: []Text_Cursor, c: u8) -> bool {
	state := &box.code
	if state.language != .Kinemium || !text_box_is_word_byte(c) {return false}
	if len(cursors) != 1 || cursors[0].cursor != cursors[0].anchor {return false}
	position := cursors[0].cursor
	if text_box_is_word_at(box.text, position) {return false}
	line := code_line_of(box, position)
	start := code_line_begin(box, line)
	indent := text_box_indent(box.text, start)
	if start + len(indent) >= position {return false}
	typed := strings.concatenate(
		{box.text[start + len(indent):position], string([]u8{c})},
		context.temp_allocator,
	)
	target := indent
	restored :=
		len(state.outdent_indent) > 0 &&
		state.outdent_position == position &&
		state.outdent_revision == box.text_revision
	if restored {target = strings.clone(state.outdent_indent, context.temp_allocator)}
	outdented := false
	switch typed {
	case "end", "else", "elseif", "until":
		if found, ok := block_indent(box, line, typed); ok {
			outdented = true
			if !restored {
				delete(state.outdent_indent)
				state.outdent_indent = strings.clone(indent)
			}
			target = found
		}
	}
	if target == indent && !restored {return false}
	text := strings.concatenate({target, typed}, context.temp_allocator)
	edits := []Code_Edit{{start, position, text}}
	if !code_commit(
		box,
		edits,
		{caret(start + len(text))},
		.Typing,
		kind_stops(state.edit_kind, .Typing),
		false,
	) {return false}
	state.outdent_position = start + len(text) if outdented else -1
	state.outdent_revision = box.text_revision
	return true
}

// Follows the file: a script that is already indented with tabs keeps getting tabs.
code_indent_unit :: proc(box: ^TextBox) -> string {
	if !box.tab_spaces {return "\t"}
	for start in box.line_starts {
		if start + 1 >= len(box.text) {break}
		if box.text[start] == '\t' {return "\t"}
		if box.text[start] == ' ' && box.text[start + 1] == ' ' {break}
	}
	return strings.repeat(" ", max(box.tab_size, 1), context.temp_allocator)
}

code_newline :: proc(box: ^TextBox) -> bool {
	cursors := code_cursors(box)
	edits := make([dynamic]Code_Edit, 0, len(cursors), context.temp_allocator)
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	delta := 0
	floor := 0
	for index in cursor_order(cursors) {
		start, finish := text_box_cursor_bounds(cursors[index])
		line_start := code_line_begin(box, code_line_of(box, start))
		line_finish := code_line_end(box, code_line_of(box, finish))
		indent := text_box_indent(box.text, line_start)
		before := strings.trim_right_space(box.text[line_start:start])
		rest := box.text[finish:line_finish]
		trimmed := strings.trim_left_space(rest)
		opens := box_opens_block(box, before)
		closes := false
		if opens && len(trimmed) > 0 {
			closes = strings.index_byte("})]", trimmed[0]) >= 0
			for word in ([]string{"end", "until", "else", "elseif"}) {
				if box.code.language == .Custom {break}
				if strings.has_prefix(trimmed, word) && !text_box_is_word_at(trimmed, len(word)) {
					closes = true
				}
			}
		}
		next_indent := indent
		if opens {
			next_indent = strings.concatenate({indent, code_indent_unit(box)}, context.temp_allocator)
		}
		first := start
		if len(before) > 0 {first = line_start + len(before)}
		first = max(first, floor)
		last := max(finish + len(rest) - len(trimmed), first)
		parts := []string{"\n", next_indent, "\n" if closes else "", indent if closes else ""}
		text := strings.concatenate(parts, context.temp_allocator)
		append(&edits, Code_Edit{first, last, text})
		result[index] = caret(first + delta + 1 + len(next_indent))
		delta += len(text) - (last - first)
		floor = last
	}
	return code_commit(box, edits[:], result, .Typing, true, false)
}

@(private = "file")
delete_ranges :: proc(
	box: ^TextBox,
	ranges: []Code_Range,
	kind: Code_Edit_Kind,
	stop: bool,
) -> bool {
	edits := make([]Code_Edit, len(ranges), context.temp_allocator)
	for range, i in ranges {edits[i] = {range.start, range.finish, ""}}
	sort_edits(edits)
	for i in 1 ..< len(edits) {
		if edits[i].start < edits[i - 1].finish {edits[i].start = edits[i - 1].finish}
		edits[i].finish = max(edits[i].finish, edits[i].start)
	}
	result := make([]Text_Cursor, len(ranges), context.temp_allocator)
	for range, i in ranges {result[i] = caret(code_shift_position(edits, range.start, false))}
	return code_commit(box, edits, result, kind, stop, kind == .Other)
}

@(private = "file")
delete_command :: proc(box: ^TextBox, name: string) -> bool {
	if !box.text_editable {return true}
	cursors := code_cursors(box)
	ranges := make([]Code_Range, len(cursors), context.temp_allocator)
	kind := Code_Edit_Kind.Delete_Left
	if name == "deleteRight" || name == "deleteWordRight" || name == "deleteAllRight" {
		kind = .Delete_Right
	}
	pairs := name == "deleteLeft" || name == "deleteWordLeft"
	for cursor in cursors {
		if !pairs {break}
		found := false
		if cursor.cursor == cursor.anchor {
			for pair in box.code.auto_closed {
				if pair.start + 1 == cursor.cursor && pair.finish == cursor.cursor {found = true}
			}
		}
		pairs = found
	}
	any := false
	selected := false
	for cursor, i in cursors {
		start, finish := text_box_cursor_bounds(cursor)
		if start != finish {
			selected = true
		} else if pairs {
			start, finish = cursor.cursor - 1, cursor.cursor + 1
		} else {
			line := code_line_of(box, start)
			line_start, line_finish := code_line_bounds(box, line)
			switch name {
			case "deleteLeft":
				first := line_start
				for first < line_finish && char_class(box.text[first]) == 1 {first += 1}
				if start > line_start && start <= first && box.smart_backspace {
					column := code_visible_column(box, line_start, start)
					target := (column - 1) / max(box.tab_size, 1) * max(box.tab_size, 1)
					for start > line_start && code_visible_column(box, line_start, start) > target {
						start -= 1
					}
				} else {
					start = delete_left_boundary(box, start)
				}
			case "deleteRight":
				finish = cluster_right(box, finish)
			case "deleteWordLeft":
				start = delete_word_left_range(box, start)
			case "deleteWordRight":
				finish = delete_word_right_range(box, finish)
			case "deleteAllLeft":
				start = line_start if start > line_start else (code_line_end(box, line - 1) if line > 0 else 0)
			case "deleteAllRight":
				finish = line_finish
				if start == line_finish && line + 1 < len(box.line_starts) {
					finish = code_line_begin(box, line + 1)
				}
			}
		}
		ranges[i] = {start, finish}
		any = any || start != finish
	}
	if !any {return true}
	return delete_ranges(box, ranges, kind, box.code.edit_kind != kind || selected)
}

@(private = "file")
Line_Span :: struct {
	first, last: int,
}

@(private = "file")
cursor_lines :: proc(box: ^TextBox, cursor: Text_Cursor) -> Line_Span {
	start, finish := text_box_cursor_bounds(cursor)
	span := Line_Span{code_line_of(box, start), code_line_of(box, finish)}
	if span.last > span.first && finish == code_line_begin(box, span.last) {span.last -= 1}
	return span
}

@(private = "file")
shift_lines :: proc(box: ^TextBox, outdent: bool) -> bool {
	cursors := code_cursors(box)
	Line_Edit :: struct {
		line, width: int,
	}
	done := make(map[int]Line_Edit, context.temp_allocator)
	edits := make([dynamic]Code_Edit, 0, 16, context.temp_allocator)
	size := max(box.tab_size, 1)
	tabs_only := code_indent_unit(box) == "	"
	for cursor in cursors {
		span := cursor_lines(box, cursor)
		for line in span.first ..= span.last {
			if line in done {continue}
			start, finish := code_line_bounds(box, line)
			if start == finish && span.first != span.last {continue}
			end := start
			for end < finish && char_class(box.text[end]) == 1 {end += 1}
			column := code_visible_column(box, start, end)
			target := (column / size + 1) * size
			if outdent {target = max((column - 1) / size * size, 0)}
			text: string
			if !tabs_only {
				text = strings.repeat(" ", target, context.temp_allocator)
			} else {
				tabs := strings.repeat("\t", target / size, context.temp_allocator)
				text = strings.concatenate({tabs, strings.repeat(" ", target % size, context.temp_allocator)}, context.temp_allocator)
			}
			done[line] = {line, end - start}
			append(&edits, Code_Edit{start, end, text})
		}
	}
	sort_edits(edits[:])
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	map_one :: proc(edits: []Code_Edit, position: int, collapsed: bool) -> int {
		delta := 0
		for edit in edits {
			if edit.start > position {break}
			width := edit.finish - edit.start
			offset := position - edit.start
			if offset > width || (collapsed && offset == width) {
				delta += len(edit.text) - width
				continue
			}
			return edit.start + delta + min(offset, len(edit.text))
		}
		return position + delta
	}
	for cursor, i in cursors {
		collapsed := cursor.cursor == cursor.anchor
		result[i] = {
			cursor = map_one(edits[:], cursor.cursor, collapsed),
			anchor = map_one(edits[:], cursor.anchor, collapsed),
		}
	}
	return code_commit(box, edits[:], result)
}

@(private = "file")
tab_command :: proc(box: ^TextBox) -> bool {
	if !box.text_editable {return true}
	cursors := code_cursors(box)
	shift := false
	for cursor in cursors {
		start, finish := text_box_cursor_bounds(cursor)
		line_start, line_finish := code_line_bounds(box, code_line_of(box, start))
		if start != finish && (finish > line_finish || (start == line_start && finish == line_finish)) {
			shift = true
		}
	}
	if shift {return shift_lines(box, false)}
	size := max(box.tab_size, 1)
	edits := make([]Code_Edit, len(cursors), context.temp_allocator)
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	delta := 0
	for index, i in cursor_order(cursors) {
		start, finish := text_box_cursor_bounds(cursors[index])
		line_start, line_finish := code_line_bounds(box, code_line_of(box, start))
		content := box.text[line_start:line_finish]
		unit := code_indent_unit(box)
		text := unit
		if start == finish &&
		   len(strings.trim(content, " \t")) == 0 &&
		   !strings.has_prefix(content, unit) {
			start, finish = line_start, line_finish
		} else if unit != "	" {
			column := code_visible_column(box, line_start, start)
			text = strings.repeat(" ", size - column % size, context.temp_allocator)
		}
		edits[i] = {start, finish, text}
		result[index] = caret(start + delta + len(text))
		delta += len(text) - (finish - start)
	}
	return code_commit(box, edits, result)
}

@(private = "file")
line_comment_token :: proc(box: ^TextBox) -> string {
	switch box.code.language {
	case .Kinemium:
		return "--"
	case .Cpp, .CSharp, .Json:
		return "//"
	case .Custom:
		if syntax := code_syntax_current(box); syntax != nil && len(syntax.line_comments) > 0 {
			return syntax.line_comments[0]
		}
	case .Plain:
	}
	return ""
}

@(private = "file")
Comment_Mode :: enum {
	Toggle,
	Add,
	Remove,
}

@(private = "file")
comment_lines :: proc(box: ^TextBox, mode: Comment_Mode) -> bool {
	token := line_comment_token(box)
	if len(token) == 0 {return true}
	cursors := code_cursors(box)
	edits := make([dynamic]Code_Edit, 0, 16, context.temp_allocator)
	spans := make([dynamic]Line_Span, 0, len(cursors), context.temp_allocator)
	previous := -1
	for index in cursor_order(cursors) {
		span := cursor_lines(box, cursors[index])
		span.first = max(span.first, previous + 1)
		if span.first > span.last {continue}
		previous = span.last
		append(&spans, span)
	}
	for span in spans {
		only_blank := true
		commented := true
		column := max(int)
		for line in span.first ..= span.last {
			start, finish := code_line_bounds(box, line)
			indent := start
			for indent < finish && char_class(box.text[indent]) == 1 {indent += 1}
			blank := indent == finish
			if !blank {
				if only_blank {column = max(int)}
				only_blank = false
				if !strings.has_prefix(box.text[indent:finish], token) {commented = false}
			}
			if !blank || only_blank {column = min(column, code_visible_column(box, start, indent))}
		}
		if only_blank {commented = false}
		remove := mode == .Remove || (mode == .Toggle && commented)
		for line in span.first ..= span.last {
			start, finish := code_line_bounds(box, line)
			indent := start
			for indent < finish && char_class(box.text[indent]) == 1 {indent += 1}
			if indent == finish && !only_blank {continue}
			if remove {
				if !strings.has_prefix(box.text[indent:finish], token) {continue}
				end := indent + len(token)
				if end < finish && box.text[end] == ' ' {end += 1}
				append(&edits, Code_Edit{indent, end, ""})
				continue
			}
			at := start
			for at < indent && code_visible_column(box, start, at) < column {at += 1}
			append(&edits, Code_Edit{at, at, strings.concatenate({token, " "}, context.temp_allocator)})
		}
	}
	if len(edits) == 0 {return true}
	return code_commit(box, edits[:], shift_all(edits[:], cursors))
}

@(private = "file")
block_comment :: proc(box: ^TextBox) -> bool {
	open, close := "--[[", "]]"
	#partial switch box.code.language {
	case .Cpp, .CSharp, .Json:
		open, close = "/*", "*/"
	case .Custom:
		found := false
		if syntax := code_syntax_current(box); syntax != nil {
			for rule in syntax.spans {
				if rule.comment {
					open, close = rule.open, rule.close
					found = true
					break
				}
			}
		}
		if !found {return true}
	case .Plain:
		return true
	}
	cursors := code_cursors(box)
	edits := make([dynamic]Code_Edit, 0, len(cursors) * 2, context.temp_allocator)
	for index in cursor_order(cursors) {
		start, finish := text_box_cursor_bounds(cursors[index])
		line_start := code_line_begin(box, code_line_of(box, start))
		line_finish := code_line_end(box, code_line_of(box, finish))
		a := strings.last_index(box.text[line_start:min(start + len(open), line_finish)], open)
		from := max(finish - len(close), line_start)
		b := strings.index(box.text[from:line_finish], close)
		if a >= 0 && b >= 0 {
			first, last := line_start + a, from + b
			inner := first + len(open)
			if inner <= last && !strings.contains(box.text[inner:last], close) {
				inner_end := last
				if inner < last && box.text[inner] == ' ' {inner += 1}
				if inner_end > inner && box.text[inner_end - 1] == ' ' {inner_end -= 1}
				append(&edits, Code_Edit{first, inner, ""}, Code_Edit{inner_end, last + len(close), ""})
				continue
			}
		}
		if start == finish {
			text := strings.concatenate({open, "  ", close}, context.temp_allocator)
			append(&edits, Code_Edit{start, start, text})
		} else {
			append(
				&edits,
				Code_Edit{start, start, strings.concatenate({open, " "}, context.temp_allocator)},
				Code_Edit{finish, finish, strings.concatenate({" ", close}, context.temp_allocator)},
			)
		}
	}
	result := shift_all(edits[:], cursors)
	for &cursor, i in result {
		if cursors[i].cursor != cursors[i].anchor {continue}
		removed := false
		for edit, j in edits {
			if edit.start == cursors[i].cursor && edit.finish == edit.start {
				cursor = caret(cursor.cursor - len(close) - 1)
			}
			if len(edit.text) == 0 && j % 2 == 0 && j + 1 < len(edits) &&
			   edit.start <= cursors[i].cursor && edits[j + 1].finish >= cursors[i].cursor {
				removed = true
				cursor.anchor = code_shift_position(edits[:], edit.finish, false)
				cursor.cursor = code_shift_position(edits[:], edits[j + 1].start, false)
			}
		}
		_ = removed
	}
	return code_commit(box, edits[:], result)
}

@(private = "file")
merged_spans :: proc(box: ^TextBox, cursors: []Text_Cursor, join_adjacent: bool) -> []Line_Span {
	spans := make([dynamic]Line_Span, 0, len(cursors), context.temp_allocator)
	for index in cursor_order(cursors) {
		span := cursor_lines(box, cursors[index])
		if len(spans) > 0 {
			last := &spans[len(spans) - 1]
			if span.first <= last.last + (1 if join_adjacent else 0) {
				last.last = max(last.last, span.last)
				continue
			}
		}
		append(&spans, span)
	}
	return spans[:]
}

@(private = "file")
move_lines :: proc(box: ^TextBox, down: bool) -> bool {
	cursors := code_cursors(box)
	spans := merged_spans(box, cursors, true)
	edits := make([dynamic]Code_Edit, 0, len(spans), context.temp_allocator)
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	copy(result, cursors)
	for span in spans {
		if down && span.last + 1 >= len(box.line_starts) {continue}
		if !down && span.first == 0 {continue}
		first := span.first if down else span.first - 1
		last := span.last + 1 if down else span.last
		block := box.text[code_line_begin(box, span.first):code_line_end(box, span.last)]
		other_line := span.last + 1 if down else span.first - 1
		other := box.text[code_line_begin(box, other_line):code_line_end(box, other_line)]
		text := strings.concatenate({other, "\n", block} if down else {block, "\n", other}, context.temp_allocator)
		append(&edits, Code_Edit{code_line_begin(box, first), code_line_end(box, last), text})
		delta := len(other) + 1 if down else -(len(other) + 1)
		low := code_line_begin(box, span.first)
		high := code_line_end(box, span.last)
		for cursor, i in cursors {
			start, _ := text_box_cursor_bounds(cursor)
			if start < low || start > high {continue}
			result[i].cursor = clamp(cursor.cursor + delta, 0, len(box.text))
			result[i].anchor = clamp(cursor.anchor + delta, 0, len(box.text))
		}
	}
	if len(edits) == 0 {return true}
	return code_commit(box, edits[:], result)
}

@(private = "file")
copy_lines :: proc(box: ^TextBox, down: bool) -> bool {
	cursors := code_cursors(box)
	spans := merged_spans(box, cursors, false)
	edits := make([]Code_Edit, len(spans), context.temp_allocator)
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	copy(result, cursors)
	delta := 0
	for span, i in spans {
		start, finish := code_line_begin(box, span.first), code_line_end(box, span.last)
		text := strings.concatenate({box.text[start:finish], "\n"}, context.temp_allocator)
		edits[i] = {start, start, text}
		for cursor, j in cursors {
			first, _ := text_box_cursor_bounds(cursor)
			if first < start || first > finish {continue}
			move := delta + (len(text) if down else 0)
			result[j].cursor = cursor.cursor + move
			result[j].anchor = cursor.anchor + move
		}
		delta += len(text)
	}
	return code_commit(box, edits, result)
}

@(private = "file")
delete_lines :: proc(box: ^TextBox) -> bool {
	cursors := code_cursors(box)
	spans := merged_spans(box, cursors, true)
	edits := make([]Code_Edit, len(spans), context.temp_allocator)
	result := make([]Text_Cursor, len(spans), context.temp_allocator)
	columns := make([]int, len(spans), context.temp_allocator)
	for &column in columns {column = -1}
	for cursor in cursors {
		first := cursor_lines(box, cursor).first
		for span, i in spans {
			if first >= span.first && first <= span.last && columns[i] < 0 {
				columns[i] = cursor.cursor - code_line_begin(box, code_line_of(box, cursor.cursor))
			}
		}
	}
	for span, i in spans {
		start, finish := code_line_begin(box, span.first), code_line_end(box, span.last)
		target_line := span.last + 1
		if span.last + 1 < len(box.line_starts) {
			finish = code_line_begin(box, span.last + 1)
		} else if span.first > 0 {
			start = code_line_end(box, span.first - 1)
			target_line = span.first - 1
		} else {target_line = -1}
		if i > 0 && edits[i - 1].finish > start {start = edits[i - 1].finish}
		edits[i] = {start, finish, ""}
		position := start
		if target_line >= 0 {
			a, b := code_line_bounds(box, target_line)
			position = min(a + max(columns[i], 0), b)
		}
		result[i] = caret(position)
	}
	for &cursor in result {cursor = caret(code_shift_position(edits, cursor.cursor, false))}
	return code_commit(box, edits, result)
}

@(private = "file")
insert_line :: proc(box: ^TextBox, below: bool) -> bool {
	cursors := code_cursors(box)
	edits := make([]Code_Edit, len(cursors), context.temp_allocator)
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	delta := 0
	for index, i in cursor_order(cursors) {
		line := code_line_of(box, cursors[index].cursor)
		source := line if below else line - 1
		indent := ""
		at := 0
		if source >= 0 {
			start, finish := code_line_bounds(box, source)
			at = finish
			indent = text_box_indent(box.text, start)
			content := strings.trim_right_space(box.text[start:finish])
			if box_opens_block(box, content) {
				indent = strings.concatenate({indent, code_indent_unit(box)}, context.temp_allocator)
			}
			text := strings.concatenate({"\n", indent}, context.temp_allocator)
			edits[i] = {at, at, text}
			result[index] = caret(at + delta + len(text))
			delta += len(text)
		} else {
			edits[i] = {0, 0, "\n"}
			result[index] = caret(delta)
			delta += 1
		}
	}
	return code_commit(box, edits, result)
}

@(private = "file")
join_lines :: proc(box: ^TextBox) -> bool {
	cursors := code_cursors(box)
	edits := make([dynamic]Code_Edit, 0, len(cursors), context.temp_allocator)
	result := make([dynamic]Text_Cursor, 0, len(cursors), context.temp_allocator)
	shift := 0
	covered := -1
	for index in cursor_order(cursors) {
		start, finish := text_box_cursor_bounds(cursors[index])
		first, last := code_line_of(box, start), code_line_of(box, finish)
		if first <= covered {continue}
		collapsed := start == finish
		single := first == last
		end_offset := code_line_end(box, last) - finish
		if single && last + 1 < len(box.line_starts) {last += 1}
		covered = last
		builder := strings.builder_make(context.temp_allocator)
		line_start := code_line_begin(box, first)
		strings.write_string(&builder, box.text[line_start:code_line_end(box, first)])
		tail := 0
		for line in first + 1 ..= last {
			content := strings.trim_left_space(box.text[code_line_begin(box, line):code_line_end(box, line)])
			if len(content) == 0 {tail = 0; continue}
			current := strings.to_string(builder)
			space := len(current) > 0
			if space && char_class(current[len(current) - 1]) == 1 {
				space = false
				trimmed := strings.clone(strings.trim_right_space(current), context.temp_allocator)
				strings.builder_reset(&builder)
				strings.write_string(&builder, trimmed)
				strings.write_byte(&builder, ' ')
			}
			if space {strings.write_byte(&builder, ' ')}
			strings.write_string(&builder, content)
			tail = len(content) + (1 if space else 0)
		}
		text := strings.to_string(builder)
		append(&edits, Code_Edit{line_start, code_line_end(box, last), text})
		base := line_start + shift
		if collapsed {
			append(&result, caret(base + len(text) - tail))
		} else if single {
			append(&result, Text_Cursor{anchor = start + shift, cursor = finish + shift})
		} else {
			append(&result, Text_Cursor{anchor = start + shift, cursor = base + len(text) - end_offset})
		}
		shift += len(text) - (code_line_end(box, last) - line_start)
	}
	return code_commit(box, edits[:], result[:])
}

@(private = "file")
trim_trailing :: proc(box: ^TextBox) -> bool {
	edits := make([dynamic]Code_Edit, 0, 16, context.temp_allocator)
	for line in 0 ..< len(box.line_starts) {
		start, finish := code_line_bounds(box, line)
		end := finish
		for end > start && char_class(box.text[end - 1]) == 1 {end -= 1}
		if end < finish {append(&edits, Code_Edit{end, finish, ""})}
	}
	if len(edits) == 0 {return true}
	return code_commit(box, edits[:], shift_all(edits[:], code_cursors(box)))
}

@(private = "file")
transform_text :: proc(box: ^TextBox, name: string) -> bool {
	cursors := code_cursors(box)
	edits := make([dynamic]Code_Edit, 0, len(cursors), context.temp_allocator)
	for index in cursor_order(cursors) {
		start, finish := text_box_cursor_bounds(cursors[index])
		if start == finish {
			ok: bool
			start, finish, ok = code_word_at(box, start)
			if !ok {continue}
		}
		source := box.text[start:finish]
		text: string
		switch name {
		case "Uppercase":
			text = strings.to_upper(source, context.temp_allocator)
		case "Lowercase":
			text = strings.to_lower(source, context.temp_allocator)
		case:
			bytes := transmute([]u8)strings.to_lower(source, context.temp_allocator)
			for &c, i in bytes {
				if c >= 'a' && c <= 'z' && (i == 0 || !text_box_is_word_byte(bytes[i - 1])) {c -= 32}
			}
			text = string(bytes)
		}
		if len(text) != len(source) {continue}
		append(&edits, Code_Edit{start, finish, text})
	}
	if len(edits) == 0 {return true}
	return code_commit(box, edits[:], cursors)
}

@(private = "file")
sort_lines :: proc(box: ^TextBox, descending: bool) -> bool {
	cursors := code_cursors(box)
	edits := make([dynamic]Code_Edit, 0, len(cursors), context.temp_allocator)
	for span in merged_spans(box, cursors, false) {
		if span.first == span.last {continue}
		lines := make([]string, span.last - span.first + 1, context.temp_allocator)
		for &line, i in lines {
			line = box.text[code_line_begin(box, span.first + i):code_line_end(box, span.first + i)]
		}
		slice.stable_sort(lines)
		if descending {slice.reverse(lines)}
		text := strings.join(lines, "\n", context.temp_allocator)
		append(&edits, Code_Edit{code_line_begin(box, span.first), code_line_end(box, span.last), text})
	}
	if len(edits) == 0 {return true}
	return code_commit(box, edits[:], cursors)
}

@(private = "file")
transpose_letters :: proc(box: ^TextBox) -> bool {
	cursors := code_cursors(box)
	edits := make([dynamic]Code_Edit, 0, len(cursors), context.temp_allocator)
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	copy(result, cursors)
	for index in cursor_order(cursors) {
		cursor := cursors[index]
		if cursor.cursor != cursor.anchor {continue}
		start, finish := code_line_bounds(box, code_line_of(box, cursor.cursor))
		middle := cursor.cursor
		if middle >= finish {middle = text_box_utf8_prev_boundary(box.text, finish)}
		if middle <= start {continue}
		a := text_box_utf8_prev_boundary(box.text, middle)
		b := text_box_utf8_next_boundary(box.text, middle)
		text := strings.concatenate({box.text[middle:b], box.text[a:middle]}, context.temp_allocator)
		if len(edits) > 0 && edits[len(edits) - 1].finish > a {continue}
		append(&edits, Code_Edit{a, b, text})
		result[index] = caret(b)
	}
	if len(edits) == 0 {return true}
	return code_commit(box, edits[:], result)
}

@(private = "file")
reindent :: proc(box: ^TextBox) -> bool {
	edits := make([dynamic]Code_Edit, 0, 16, context.temp_allocator)
	contains_word :: proc(line: string, words: []string) -> bool {
		for word in words {
			offset := 0
			for {
				found := strings.index(line[offset:], word)
				if found < 0 {break}
				at := offset + found
				if !text_box_is_word_at(line, at - 1) && !text_box_is_word_at(line, at + len(word)) {return true}
				offset = at + 1
			}
		}
		return false
	}
	starts_word :: proc(line: string, words: []string) -> bool {
		for word in words {
			if strings.has_prefix(line, word) && !text_box_is_word_at(line, len(word)) {return true}
		}
		return false
	}
	if box.code.language != .Kinemium {return true}
	level := -1
	unit := code_indent_unit(box)
	for line in 0 ..< len(box.line_starts) {
		start, finish := code_line_bounds(box, line)
		content := strings.trim_left_space(box.text[start:finish])
		if len(content) == 0 {continue}
		if level < 0 {level = max(code_indent_level(box, line), 0) / max(box.tab_size, 1)}
		if line > 0 && starts_word(content, {"end", "until", "else", "elseif"}) {level = max(level - 1, 0)}
		text := strings.repeat(unit, level, context.temp_allocator)
		append(&edits, Code_Edit{start, finish - len(content), text})
		if contains_word(content, {"function", "then", "do", "repeat"}) {level += 1}
	}
	if len(edits) == 0 {return true}
	return code_commit(box, edits[:], shift_all(edits[:], code_cursors(box)))
}

@(private = "file")
find_match :: proc(
	box: ^TextBox,
	needle: string,
	from: int,
	whole, sensitive, backward: bool,
) -> int {
	text := box.text
	if len(needle) == 0 || len(needle) > len(text) {return -1}
	matches :: proc(text, needle: string, at: int, whole, sensitive: bool) -> bool {
		part := text[at:at + len(needle)]
		if part != needle {
			if sensitive {return false}
			for i in 0 ..< len(needle) {if code_lower(part[i]) != code_lower(needle[i]) {return false}}
		}
		return !whole || (!text_box_is_word_at(text, at - 1) && !text_box_is_word_at(text, at + len(needle)))
	}
	limit := len(text) - len(needle)
	if backward {
		for i := min(from - len(needle), limit); i >= 0; i -= 1 {
			if matches(text, needle, i, whole, sensitive) {return i}
		}
		for i := limit; i >= 0; i -= 1 {
			if matches(text, needle, i, whole, sensitive) {return i}
		}
		return -1
	}
	for i := max(from, 0); i <= limit; i += 1 {
		if matches(text, needle, i, whole, sensitive) {return i}
	}
	for i := 0; i <= min(from, limit); i += 1 {
		if matches(text, needle, i, whole, sensitive) {return i}
	}
	return -1
}

code_next_occurrence :: proc(box: ^TextBox, replace, backward: bool) -> bool {
	cursors := code_cursors(box)
	last := cursors[len(cursors) - 1]
	start, finish := text_box_cursor_bounds(last)
	if start == finish {
		ok: bool
		start, finish, ok = code_word_at(box, last.cursor)
		if !ok {return true}
		cursors[len(cursors) - 1] = {anchor = start, cursor = finish}
		box.occurrence_whole_word = true
		code_set_cursors(box, cursors)
		text_box_restart_caret(box)
		return true
	}
	if len(cursors) == 1 {
		word_start, word_finish, ok := code_word_at(box, start)
		if !(box.occurrence_whole_word && ok && word_start == start && word_finish == finish) {
			box.occurrence_whole_word = false
		}
	}
	whole := box.occurrence_whole_word
	at := find_match(box, box.text[start:finish], start if backward else finish, whole, whole, backward)
	if at < 0 {return true}
	next := Text_Cursor{anchor = at, cursor = at + finish - start}
	if replace {
		cursors[len(cursors) - 1] = next
		code_set_cursors(box, cursors)
	} else {
		for cursor in cursors {
			a, _ := text_box_cursor_bounds(cursor)
			if a == at {return true}
		}
		extended := make([]Text_Cursor, len(cursors) + 1, context.temp_allocator)
		copy(extended, cursors)
		extended[len(cursors)] = next
		code_set_cursors(box, extended)
	}
	code_reveal_center(box, next.cursor, true)
	text_box_restart_caret(box)
	box.caret_needs_scroll = replace
	return true
}

code_select_occurrences :: proc(box: ^TextBox, change_all: bool) -> bool {
	primary := text_box_primary_cursor(box)
	start, finish := text_box_cursor_bounds(primary)
	whole := false
	if start == finish {
		ok: bool
		start, finish, ok = code_word_at(box, start)
		if !ok {return true}
		whole = !change_all
	} else {
		whole = box.occurrence_whole_word && !change_all
	}
	needle := strings.clone(box.text[start:finish], context.temp_allocator)
	all := make([dynamic]Text_Cursor, 0, 32, context.temp_allocator)
	append(&all, Text_Cursor{anchor = start, cursor = finish})
	offset := 0
	for len(all) < 10000 {
		at := code_find_fold(box.text, needle, offset)
		if at < 0 {break}
		offset = at + len(needle)
		if at == start {continue}
		if whole &&
		   (box.text[at:offset] != needle ||
				   text_box_is_word_at(box.text, at - 1) ||
				   text_box_is_word_at(box.text, offset)) {continue}
		append(&all, Text_Cursor{anchor = at, cursor = offset})
	}
	code_set_cursors(box, all[:])
	text_box_restart_caret(box)
	box.caret_needs_scroll = false
	return true
}

@(private = "file")
insert_cursor :: proc(box: ^TextBox, amount: int) -> bool {
	cursors := code_cursors(box)
	all := make([dynamic]Text_Cursor, 0, len(cursors) * 2, context.temp_allocator)
	lines := code_visual_lines(box)
	for cursor in cursors {
		append(&all, cursor)
		row := code_row_of(box, lines, cursor.cursor)
		if row + amount < 0 || row + amount >= len(lines) {continue}
		moved := move_rows(box, cursor, cursor.cursor, amount)
		if cursor.anchor == cursor.cursor {
			moved.anchor = moved.cursor
		} else {
			anchor := Text_Cursor {
				cursor = cursor.anchor,
			}
			moved.anchor = move_rows(box, anchor, cursor.anchor, amount).cursor
		}
		append(&all, moved)
	}
	code_set_cursors(box, all[:])
	text_box_restart_caret(box)
	return true
}

@(private = "file")
cursors_at_line_ends :: proc(box: ^TextBox) -> bool {
	all := make([dynamic]Text_Cursor, 0, 16, context.temp_allocator)
	for cursor in code_cursors(box) {
		start, finish := text_box_cursor_bounds(cursor)
		if start == finish {continue}
		first, last := code_line_of(box, start), code_line_of(box, finish)
		for line in first ..< last {append(&all, caret(code_line_end(box, line)))}
		if finish > code_line_begin(box, last) {append(&all, caret(finish))}
	}
	if len(all) > 0 {code_set_cursors(box, all[:]); text_box_restart_caret(box)}
	return true
}

code_column_select :: proc(box: ^TextBox, anchor_line, anchor_x, line, x: f32) {
	lines := code_visual_lines(box)
	from := clamp(int(anchor_line), 0, len(lines) - 1)
	to := clamp(int(line), 0, len(lines) - 1)
	step := 1 if to >= from else -1
	all := make([dynamic]Text_Cursor, 0, abs(to - from) + 1, context.temp_allocator)
	for row := from;; row += step {
		visual := lines[row]
		append(
			&all,
			Text_Cursor {
				anchor = code_position_from_x(box, visual.start, visual.finish, anchor_x - visual.x, false),
				cursor = code_position_from_x(box, visual.start, visual.finish, x - visual.x, false),
			},
		)
		if row == to {break}
	}
	code_set_cursors(box, all[:])
	text_box_restart_caret(box)
}

@(private = "file")
column_step :: proc(box: ^TextBox, dx, dy: int) -> bool {
	lines := code_visual_lines(box)
	unit := box.code.advances[' ']
	if !box.column_selecting {
		primary := text_box_primary_cursor(box)
		anchor_row := code_row_of(box, lines, primary.anchor)
		row := code_row_of(box, lines, primary.cursor)
		box.column_anchor_line = f32(anchor_row)
		box.column_anchor_x = code_visual_x(box, lines[anchor_row], primary.anchor)
		box.column_line = f32(row)
		box.column_x = code_visual_x(box, lines[row], primary.cursor)
		box.column_selecting = true
	}
	box.column_line = clamp(box.column_line + f32(dy), 0, f32(len(lines) - 1))
	if dx != 0 {
		widest: f32
		longest := int(box.column_line)
		low := int(min(box.column_line, box.column_anchor_line))
		high := int(max(box.column_line, box.column_anchor_line))
		for row in low ..= high {
			width := code_visual_x(box, lines[row], lines[row].finish)
			if width > widest {widest, longest = width, row}
		}
		line := lines[longest]
		for at := line.start; at < line.finish; {
			next := min(text_box_utf8_next_boundary(box.text, at), line.finish)
			left, right := code_visual_x(box, line, at), code_visual_x(box, line, next)
			inside := box.column_x >= left - 0.01 && box.column_x < right - 0.01
			if dx < 0 {inside = box.column_x > left + 0.01 && box.column_x <= right + 0.01}
			if inside {
				if box.text[at] != '\t' {unit = right - left}
				break
			}
			at = next
		}
		box.column_x = clamp(box.column_x + f32(dx) * unit, 0, widest)
	}
	code_column_select(box, box.column_anchor_line, box.column_anchor_x, box.column_line, box.column_x)
	return true
}

@(private = "file")
jump_bracket :: proc(box: ^TextBox, selecting: bool) -> bool {
	cursors := code_cursors(box)
	for &cursor in cursors {
		position := cursor.cursor
		a, b, ok := code_match_bracket(box, position, false)
		if ok {
			if selecting {
				if box.text[a] == ')' || box.text[a] == ']' || box.text[a] == '}' {
					cursor = {anchor = a + 1, cursor = b}
				} else {
					cursor = {anchor = a, cursor = b + 1}
				}
			} else {cursor = caret(b)}
			continue
		}
		a, b, ok = code_match_bracket(box, position, true)
		if ok {
			cursor = {anchor = a, cursor = b + 1} if selecting else caret(b)
			continue
		}
		index := code_bracket_index_at(box, position)
		if index < len(box.code.set.brackets) && !selecting {
			cursor = caret(box.code.set.brackets[index].position)
		}
	}
	code_set_cursors(box, cursors)
	code_break_undo(box)
	text_box_restart_caret(box)
	return true
}

@(private = "file")
remove_brackets :: proc(box: ^TextBox) -> bool {
	edits := make([dynamic]Code_Edit, 0, 4, context.temp_allocator)
	cursors := code_cursors(box)
	for cursor in cursors {
		a, b, ok := code_match_bracket(box, cursor.cursor, true)
		if !ok {continue}
		append(&edits, Code_Edit{a, a + 1, ""}, Code_Edit{b, b + 1, ""})
	}
	if len(edits) == 0 {return true}
	sort_edits(edits[:])
	for i := 0; i + 1 < len(edits); {
		if edits[i].start == edits[i + 1].start {ordered_remove(&edits, i + 1)} else {i += 1}
	}
	return code_commit(box, edits[:], shift_all(edits[:], cursors))
}

@(private = "file")
smart_expand :: proc(box: ^TextBox) -> bool {
	start, finish := text_box_cursor_bounds(text_box_primary_cursor(box))
	best := Code_Range{0, len(box.text)}
	consider :: proc(best: ^Code_Range, start, finish, a, b: int) {
		if a > start || b < finish || (a == start && b == finish) || b - a >= best.finish - best.start {return}
		best^ = {a, b}
	}
	if a, b, ok := code_word_at(box, start); ok {consider(&best, start, finish, a, b)}
	code_tokens_ensure(box)
	for bracket in box.code.set.brackets {
		if bracket.position > start {break}
		if !bracket.open || bracket.match < 0 {continue}
		end := box.code.set.brackets[bracket.match].position
		consider(&best, start, finish, bracket.position + 1, end)
		consider(&best, start, finish, bracket.position, end + 1)
	}
	first, last := code_line_of(box, start), code_line_of(box, finish)
	a, _ := code_line_bounds(box, first)
	_, b := code_line_bounds(box, last)
	trimmed := a
	for trimmed < b && char_class(box.text[trimmed]) == 1 {trimmed += 1}
	consider(&best, start, finish, trimmed, b)
	consider(&best, start, finish, a, b)
	if last + 1 < len(box.line_starts) {consider(&best, start, finish, a, b + 1)}
	if best.start == start && best.finish == finish {return true}
	append(&box.code.expand_stack, Code_Range{box.selection_anchor, box.cursor_byte}, best)
	code_set_cursors(box, {{anchor = best.start, cursor = best.finish}})
	text_box_restart_caret(box)
	return true
}

@(private = "file")
smart_shrink :: proc(box: ^TextBox) -> bool {
	stack := &box.code.expand_stack
	if len(stack) < 2 {return true}
	current := pop(stack)
	previous := pop(stack)
	if current.start != box.selection_anchor || current.finish != box.cursor_byte {
		clear(stack)
		return true
	}
	code_set_cursors(box, {{anchor = previous.start, cursor = previous.finish}})
	text_box_restart_caret(box)
	return true
}

@(private = "file")
expand_lines :: proc(box: ^TextBox) -> bool {
	cursors := code_cursors(box)
	for &cursor in cursors {
		start, finish := text_box_cursor_bounds(cursor)
		last := code_line_of(box, finish)
		end := len(box.text)
		if last + 1 < len(box.line_starts) {end = code_line_begin(box, last + 1)}
		cursor = {anchor = code_line_begin(box, code_line_of(box, start)), cursor = end}
	}
	code_set_cursors(box, cursors)
	code_break_undo(box)
	text_box_restart_caret(box)
	return true
}

@(private = "file")
duplicate_selection :: proc(box: ^TextBox) -> bool {
	cursors := code_cursors(box)
	for cursor in cursors {if cursor.cursor == cursor.anchor {return copy_lines(box, true)}}
	edits := make([]Code_Edit, len(cursors), context.temp_allocator)
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	delta := 0
	for index, i in cursor_order(cursors) {
		start, finish := text_box_cursor_bounds(cursors[index])
		edits[i] = {finish, finish, box.text[start:finish]}
		delta += finish - start
		result[index] = {
			anchor = cursors[index].anchor + delta,
			cursor = cursors[index].cursor + delta,
		}
	}
	return code_commit(box, edits, result)
}

code_paste :: proc(box: ^TextBox, text: string, whole_lines: bool) -> bool {
	if !box.text_editable || len(text) == 0 {return true}
	cursors := code_cursors(box)
	pieces: []string
	if len(cursors) > 1 {
		trimmed := strings.trim_suffix(text, "\n")
		parts := strings.split(trimmed, "\n", context.temp_allocator)
		if len(parts) == len(cursors) {pieces = parts}
	}
	line_mode := whole_lines && len(pieces) == 0
	for cursor in cursors {if cursor.cursor != cursor.anchor {line_mode = false}}
	edits := make([]Code_Edit, len(cursors), context.temp_allocator)
	result := make([]Text_Cursor, len(cursors), context.temp_allocator)
	delta := 0
	for index, i in cursor_order(cursors) {
		start, finish := text_box_cursor_bounds(cursors[index])
		value := pieces[i] if len(pieces) > 0 else text
		caret_at := start + delta + len(value)
		if line_mode {
			at := code_line_begin(box, code_line_of(box, start))
			caret_at = start + delta + len(value)
			start, finish = at, at
		}
		edits[i] = {start, finish, value}
		result[index] = caret(caret_at)
		delta += len(value) - (finish - start)
	}
	return code_commit(box, edits, result)
}

code_cut :: proc(box: ^TextBox) -> bool {
	if !box.text_editable {return true}
	if !text_box_copy_all(box) {return true}
	cursors := code_cursors(box)
	ranges := make([dynamic]Code_Range, 0, len(cursors), context.temp_allocator)
	any := false
	for cursor in cursors {any = any || cursor.cursor != cursor.anchor}
	previous := -1
	for index in cursor_order(cursors) {
		start, finish := text_box_cursor_bounds(cursors[index])
		if !any {
			line := code_line_of(box, start)
			if line == previous {continue}
			previous = line
			start, finish = code_line_bounds(box, line)
			if line + 1 < len(box.line_starts) {
				finish = code_line_begin(box, line + 1)
			} else if line > 0 {
				start = code_line_end(box, line - 1)
			}
		}
		append(&ranges, Code_Range{start, finish})
	}
	return delete_ranges(box, ranges[:], .Other, true)
}

@(private = "file")
next_diagnostic :: proc(box: ^TextBox, backward: bool) -> bool {
	best, wrap := -1, -1
	for diagnostic in box.diagnostics {
		start, _ := text_box_diagnostic_span(box, diagnostic)
		if backward {
			if start < box.cursor_byte && start > best {best = start}
			wrap = max(wrap, start)
		} else {
			if start > box.cursor_byte && (best < 0 || start < best) {best = start}
			if wrap < 0 || start < wrap {wrap = start}
		}
	}
	if best < 0 {best = wrap}
	if best < 0 {return true}
	code_set_cursors(box, {caret(best)})
	code_reveal_center(box, best, true)
	text_box_restart_caret(box)
	return true
}

@(private = "file")
next_word_highlight :: proc(box: ^TextBox, backward: bool) -> bool {
	ranges := box.code.word_ranges[:]
	if len(ranges) == 0 {return true}
	current := 0
	for range, i in ranges {
		if range.start <= box.cursor_byte && box.cursor_byte <= range.finish {current = i}
	}
	current = (current + (len(ranges) - 1 if backward else 1)) % len(ranges)
	code_set_cursors(box, {caret(ranges[current].start)})
	code_reveal_center(box, ranges[current].start, true)
	text_box_restart_caret(box)
	return true
}

code_fold_changed :: proc(box: ^TextBox) {
	box.visual_dirty = true
	cursors := code_cursors(box)
	moved := false
	for &cursor in cursors {
		if header, _, ok := hidden_line(box, code_line_of(box, cursor.cursor)); ok {
			cursor = caret(code_line_end(box, header))
			moved = true
		} else if other, _, hidden := hidden_line(box, code_line_of(box, cursor.anchor)); hidden {
			cursor.anchor = code_line_end(box, other)
			moved = true
		}
	}
	if moved {code_set_cursors(box, cursors)}
	gui_invalidate_draw(&box.object)
}

@(private = "file")
fold_is_collapsed :: proc(box: ^TextBox, line: int) -> bool {
	for header in box.code.collapsed {if header == line {return true}}
	return false
}

@(private = "file")
set_collapsed :: proc(box: ^TextBox, line: int, collapsed: bool) {
	for header, i in box.code.collapsed {
		if header != line {continue}
		if !collapsed {unordered_remove(&box.code.collapsed, i)}
		return
	}
	if collapsed {append(&box.code.collapsed, line)}
}

code_reveal_hidden :: proc(box: ^TextBox) {
	if len(box.code.collapsed) == 0 {return}
	for cursor in code_cursors(box) {
		for _ in 0 ..< 64 {
			header, _, ok := hidden_line(box, code_line_of(box, cursor.cursor))
			if !ok {break}
			set_collapsed(box, header, false)
			box.visual_dirty = true
		}
	}
}

@(private = "file")
fold_command :: proc(box: ^TextBox, name: string) -> bool {
	code_folds_ensure(box)
	folds := box.code.folds[:]
	level_of :: proc(folds: []Code_Fold_Range, index: int) -> int {
		level := 1
		for fold, i in folds {
			if i != index && fold.start < folds[index].start && fold.finish >= folds[index].finish {level += 1}
		}
		return level
	}
	innermost :: proc(folds: []Code_Fold_Range, line: int) -> int {
		best := -1
		for fold, i in folds {
			if fold.start <= line && line <= fold.finish {best = i}
		}
		return best
	}
	switch name {
	case "foldAll", "unfoldAll":
		clear(&box.code.collapsed)
		if name == "foldAll" {for fold in folds {append(&box.code.collapsed, fold.start)}}
	case "foldAllBlockComments":
		code_tokens_ensure(box)
		for fold in folds {
			kind := code_token_kind_at(&box.code.set, box.line_starts[:], len(box.text), code_line_end(box, fold.start) - 1)
			if kind == .Comment {set_collapsed(box, fold.start, true)}
		}
	case "foldAllMarkerRegions", "unfoldAllMarkerRegions":
		return true
	case "foldLevel1", "foldLevel2", "foldLevel3", "foldLevel4", "foldLevel5", "foldLevel6", "foldLevel7":
		wanted := int(name[len(name) - 1] - '0')
		for fold, i in folds {
			inside := false
			for cursor in code_cursors(box) {
				line := code_line_of(box, cursor.cursor)
				inside = inside || (fold.start <= line && line <= fold.finish)
			}
			if level_of(folds, i) == wanted && !inside {set_collapsed(box, fold.start, true)}
		}
	case "foldAllExcept", "unfoldAllExcept":
		clear(&box.code.collapsed)
		for fold in folds {
			inside := false
			for cursor in code_cursors(box) {
				line := code_line_of(box, cursor.cursor)
				inside = inside || (fold.start <= line && line <= fold.finish)
			}
			if inside == (name == "unfoldAllExcept") {append(&box.code.collapsed, fold.start)}
		}
	case "fold", "unfold", "toggleFold", "foldRecursively", "unfoldRecursively", "toggleFoldRecursively":
		for cursor in code_cursors(box) {
			line := code_line_of(box, cursor.cursor)
			index := innermost(folds, line)
			if index < 0 {continue}
			target := folds[index]
			if name == "fold" {
				for fold_is_collapsed(box, target.start) {
					parent := -1
					for fold, i in folds {
						if fold.start < target.start && fold.finish >= target.finish {parent = i}
					}
					if parent < 0 {break}
					target = folds[parent]
				}
			}
			collapse := strings.has_prefix(name, "fold")
			if strings.has_prefix(name, "toggle") {collapse = !fold_is_collapsed(box, target.start)}
			set_collapsed(box, target.start, collapse)
			if strings.has_suffix(name, "Recursively") {
				for fold in folds {
					if fold.start > target.start && fold.finish <= target.finish {
						set_collapsed(box, fold.start, collapse)
					}
				}
			}
		}
	case:
		return false
	}
	code_fold_changed(box)
	return true
}

Code_Scope :: struct {
	revision: u64,
	cursors:  []Text_Cursor,
	depth:    int,
}

code_scope_begin :: proc(box: ^TextBox) -> Code_Scope {
	box.code.scope_depth += 1
	box.text_change_batch += 1
	box.code.row_end = -1
	return {box.text_revision, code_cursors(box), box.code.scope_depth}
}

code_scope_end :: proc(box: ^TextBox, scope: Code_Scope) {
	state := &box.code
	state.scope_depth = scope.depth - 1
	box.text_change_batch = max(box.text_change_batch - 1, 0)
	defer if box.text_change_batch == 0 && box.text_change_pending {
		box.text_change_pending = false
		text_box_fire_text_changed(box)
	}
	if scope.depth > 1 {return}
	cursors := code_cursors(box)
	for i := 0; i < len(state.auto_closed); {
		pair := state.auto_closed[i]
		inside := false
		for cursor in cursors {
			inside = inside || (cursor.cursor > pair.start && cursor.cursor <= pair.finish)
		}
		if inside {i += 1} else {unordered_remove(&state.auto_closed, i)}
	}
	if scope.revision != box.text_revision {
		code_reveal_hidden(box)
		for entry in state.cursor_history {delete(entry)}
		clear(&state.cursor_history)
		for entry in state.cursor_future {delete(entry)}
		clear(&state.cursor_future)
		clear(&state.expand_stack)
		return
	}
	if same_cursors(scope.cursors, cursors) {return}
	append(&state.cursor_history, clone_cursors(scope.cursors))
	for entry in state.cursor_future {delete(entry)}
	clear(&state.cursor_future)
	if len(state.cursor_history) > 50 {
		delete(state.cursor_history[0])
		ordered_remove(&state.cursor_history, 0)
	}
}

@(private = "file")
cursor_undo :: proc(box: ^TextBox, redo: bool) -> bool {
	from := &box.code.cursor_future if redo else &box.code.cursor_history
	to := &box.code.cursor_history if redo else &box.code.cursor_future
	if len(from) == 0 {return true}
	entry := pop(from)
	append(to, clone_cursors(code_cursors(box)))
	code_set_cursors(box, entry)
	delete(entry)
	text_box_restart_caret(box)
	return true
}

code_run_command :: proc(box: ^TextBox, id: string) -> bool {
	if box == nil || !box.code_editor {return false}
	if id == "undo" || id == "redo" {
		if id == "undo" {text_box_undo(box)} else {text_box_redo(box)}
		code_reveal_hidden(box)
		code_break_undo(box)
		return true
	}
	if id == "cursorUndo" || id == "cursorRedo" {return cursor_undo(box, id == "cursorRedo")}
	scope := code_scope_begin(box)
	defer code_scope_end(box, scope)
	name := strings.trim_prefix(strings.trim_prefix(id, "editor.action."), "editor.")
	if !strings.has_prefix(id, "cursorColumnSelect") {box.column_selecting = false}
	if strings.has_prefix(id, "cursorColumnSelect") {
		switch id[len("cursorColumnSelect"):] {
		case "Up":
			return column_step(box, 0, -1)
		case "Down":
			return column_step(box, 0, 1)
		case "Left":
			return column_step(box, -1, 0)
		case "Right":
			return column_step(box, 1, 0)
		case "PageUp":
			return column_step(box, 0, -code_page_lines(box))
		case "PageDown":
			return column_step(box, 0, code_page_lines(box))
		}
		return false
	}
	if strings.has_prefix(id, "cursor") {
		motion := id[len("cursor"):]
		selecting := strings.has_suffix(motion, "Select")
		return navigate(box, strings.trim_suffix(motion, "Select"), selecting)
	}
	if strings.has_prefix(id, "delete") {return delete_command(box, id)}
	if strings.has_prefix(id, "editor.") && !strings.has_prefix(id, "editor.action.") {
		return fold_command(box, name)
	}
	layout := code_layout(box)
	switch name {
	case "tab":
		return tab_command(box)
	case "outdent", "outdentLines":
		return shift_lines(box, true)
	case "indentLines":
		return shift_lines(box, false)
	case "scrollLineUp":
		code_scroll_to(box, box.scroll_target_x, box.scroll_target_y - layout.line_height)
	case "scrollLineDown":
		code_scroll_to(box, box.scroll_target_x, box.scroll_target_y + layout.line_height)
	case "scrollPageUp":
		code_scroll_to(box, box.scroll_target_x, box.scroll_target_y - f32(code_page_lines(box)) * layout.line_height)
	case "scrollPageDown":
		code_scroll_to(box, box.scroll_target_x, box.scroll_target_y + f32(code_page_lines(box)) * layout.line_height)
	case "selectAll":
		code_set_cursors(box, {{anchor = 0, cursor = len(box.text)}})
		code_break_undo(box)
		box.caret_timer = 0
		gui_invalidate_draw(&box.object)
	case "expandLineSelection":
		return expand_lines(box)
	case "cancelSelection":
		code_set_cursors(box, {caret(box.cursor_byte)})
		text_box_restart_caret(box)
	case "removeSecondaryCursors":
		code_set_cursors(box, {text_box_primary_cursor(box)})
		text_box_restart_caret(box)
	case "clipboardCopyAction":
		_ = text_box_copy_all(box)
	case "clipboardCutAction":
		return code_cut(box)
	case "clipboardPasteAction":
		text_box_paste_all(box)
	case "commentLine":
		return comment_lines(box, .Toggle)
	case "addCommentLine":
		return comment_lines(box, .Add)
	case "removeCommentLine":
		return comment_lines(box, .Remove)
	case "blockComment":
		return block_comment(box)
	case "moveLinesUpAction":
		return move_lines(box, false)
	case "moveLinesDownAction":
		return move_lines(box, true)
	case "copyLinesUpAction":
		return copy_lines(box, false)
	case "copyLinesDownAction":
		return copy_lines(box, true)
	case "duplicateSelection":
		return duplicate_selection(box)
	case "deleteLines":
		return delete_lines(box)
	case "insertLineAfter":
		return insert_line(box, true)
	case "insertLineBefore":
		return insert_line(box, false)
	case "joinLines":
		return join_lines(box)
	case "trimTrailingWhitespace":
		return trim_trailing(box)
	case "transformToUppercase":
		return transform_text(box, "Uppercase")
	case "transformToLowercase":
		return transform_text(box, "Lowercase")
	case "transformToTitlecase":
		return transform_text(box, "Titlecase")
	case "sortLinesAscending":
		return sort_lines(box, false)
	case "sortLinesDescending":
		return sort_lines(box, true)
	case "transposeLetters":
		return transpose_letters(box)
	case "reindentlines":
		return reindent(box)
	case "addSelectionToNextFindMatch":
		return code_next_occurrence(box, false, false)
	case "addSelectionToPreviousFindMatch":
		return code_next_occurrence(box, false, true)
	case "moveSelectionToNextFindMatch":
		return code_next_occurrence(box, true, false)
	case "moveSelectionToPreviousFindMatch":
		return code_next_occurrence(box, true, true)
	case "selectHighlights":
		return code_select_occurrences(box, false)
	case "changeAll":
		return code_select_occurrences(box, true)
	case "insertCursorAbove":
		return insert_cursor(box, -1)
	case "insertCursorBelow":
		return insert_cursor(box, 1)
	case "insertCursorAtEndOfEachLineSelected":
		return cursors_at_line_ends(box)
	case "jumpToBracket":
		return jump_bracket(box, false)
	case "selectToBracket":
		return jump_bracket(box, true)
	case "removeBrackets":
		return remove_brackets(box)
	case "smartSelect.expand":
		return smart_expand(box)
	case "smartSelect.shrink":
		return smart_shrink(box)
	case "wordHighlight.next":
		return next_word_highlight(box, false)
	case "wordHighlight.prev":
		return next_word_highlight(box, true)
	case "marker.next", "marker.nextInFiles":
		return next_diagnostic(box, false)
	case "marker.prev", "marker.prevInFiles":
		return next_diagnostic(box, true)
	case "setSelectionAnchor":
		box.code.selection_anchor = box.cursor_byte
		box.code.selection_anchored = true
	case "goToSelectionAnchor":
		if box.code.selection_anchored {
			code_set_cursors(box, {caret(box.code.selection_anchor)})
			text_box_restart_caret(box)
		}
	case "selectFromAnchorToCursor":
		if box.code.selection_anchored {
			code_set_cursors(box, {{anchor = box.code.selection_anchor, cursor = box.cursor_byte}})
			box.code.selection_anchored = false
			text_box_restart_caret(box)
		}
	case "cancelSelectionAnchor":
		box.code.selection_anchored = false
	case "toggleWordWrap":
		box.wrap = !box.wrap
		box.visual_dirty = true
		text_box_restart_caret(box)
	case:
		return code_find_command(box, name)
	}
	return true
}

Code_Key :: struct {
	key:              sdl3.Scancode,
	ctrl, shift, alt: bool,
	command:          string,
}

@(private = "file")
CODE_KEYS := []Code_Key {
	{.LEFT, false, false, false, "cursorLeft"},
	{.LEFT, false, true, false, "cursorLeftSelect"},
	{.RIGHT, false, false, false, "cursorRight"},
	{.RIGHT, false, true, false, "cursorRightSelect"},
	{.UP, false, false, false, "cursorUp"},
	{.UP, false, true, false, "cursorUpSelect"},
	{.DOWN, false, false, false, "cursorDown"},
	{.DOWN, false, true, false, "cursorDownSelect"},
	{.HOME, false, false, false, "cursorHome"},
	{.HOME, false, true, false, "cursorHomeSelect"},
	{.END, false, false, false, "cursorEnd"},
	{.END, false, true, false, "cursorEndSelect"},
	{.PAGEUP, false, false, false, "cursorPageUp"},
	{.PAGEUP, false, true, false, "cursorPageUpSelect"},
	{.PAGEDOWN, false, false, false, "cursorPageDown"},
	{.PAGEDOWN, false, true, false, "cursorPageDownSelect"},
	{.HOME, true, false, false, "cursorTop"},
	{.HOME, true, true, false, "cursorTopSelect"},
	{.END, true, false, false, "cursorBottom"},
	{.END, true, true, false, "cursorBottomSelect"},
	{.LEFT, true, false, false, "cursorWordLeft"},
	{.LEFT, true, true, false, "cursorWordLeftSelect"},
	{.RIGHT, true, false, false, "cursorWordEndRight"},
	{.RIGHT, true, true, false, "cursorWordEndRightSelect"},
	{.UP, true, false, false, "scrollLineUp"},
	{.DOWN, true, false, false, "scrollLineDown"},
	{.PAGEUP, false, false, true, "scrollPageUp"},
	{.PAGEDOWN, false, false, true, "scrollPageDown"},
	{.BACKSPACE, false, false, false, "deleteLeft"},
	{.BACKSPACE, false, true, false, "deleteLeft"},
	{.BACKSPACE, true, false, false, "deleteWordLeft"},
	{.BACKSPACE, true, false, true, "editor.action.removeBrackets"},
	{.DELETE, false, false, false, "deleteRight"},
	{.DELETE, true, false, false, "deleteWordRight"},
	{.DELETE, false, true, false, "editor.action.clipboardCutAction"},
	{.INSERT, true, false, false, "editor.action.clipboardCopyAction"},
	{.INSERT, false, true, false, "editor.action.clipboardPasteAction"},
	{.TAB, false, false, false, "tab"},
	{.TAB, false, true, false, "outdent"},
	{.A, true, false, false, "editor.action.selectAll"},
	{.C, true, false, false, "editor.action.clipboardCopyAction"},
	{.X, true, false, false, "editor.action.clipboardCutAction"},
	{.V, true, false, false, "editor.action.clipboardPasteAction"},
	{.Z, true, false, false, "undo"},
	{.Z, true, true, false, "redo"},
	{.Y, true, false, false, "redo"},
	{.U, true, false, false, "cursorUndo"},
	{.L, true, false, false, "expandLineSelection"},
	{.L, true, true, false, "editor.action.selectHighlights"},
	{.F2, true, false, false, "editor.action.changeAll"},
	{.D, true, false, false, "editor.action.addSelectionToNextFindMatch"},
	{.SLASH, true, false, false, "editor.action.commentLine"},
	{.K, true, true, false, "editor.action.deleteLines"},
	{.RETURN, true, false, false, "editor.action.insertLineAfter"},
	{.RETURN, true, true, false, "editor.action.insertLineBefore"},
	{.RIGHTBRACKET, true, false, false, "editor.action.indentLines"},
	{.LEFTBRACKET, true, false, false, "editor.action.outdentLines"},
	{.RIGHTBRACKET, true, true, false, "editor.unfold"},
	{.LEFTBRACKET, true, true, false, "editor.fold"},
	{.BACKSLASH, true, true, false, "editor.action.jumpToBracket"},
	{.UP, false, false, true, "editor.action.moveLinesUpAction"},
	{.DOWN, false, false, true, "editor.action.moveLinesDownAction"},
	{.I, false, true, true, "editor.action.insertCursorAtEndOfEachLineSelected"},
	{.LEFT, false, true, true, "editor.action.smartSelect.shrink"},
	{.RIGHT, false, true, true, "editor.action.smartSelect.expand"},
	{.F7, false, false, false, "editor.action.wordHighlight.next"},
	{.F7, false, true, false, "editor.action.wordHighlight.prev"},
	{.F8, false, false, false, "editor.action.marker.nextInFiles"},
	{.F8, false, true, false, "editor.action.marker.prevInFiles"},
	{.F8, false, false, true, "editor.action.marker.next"},
	{.F8, false, true, true, "editor.action.marker.prev"},
	{.Z, false, false, true, "editor.action.toggleWordWrap"},
}

@(private = "file")
CODE_LINUX_KEYS := []Code_Key {
	{.UP, true, true, false, "editor.action.insertCursorAbove"},
	{.DOWN, true, true, false, "editor.action.insertCursorBelow"},
	{.UP, false, true, true, "editor.action.insertCursorAbove"},
	{.DOWN, false, true, true, "editor.action.insertCursorBelow"},
	{.UP, true, true, true, "editor.action.copyLinesUpAction"},
	{.DOWN, true, true, true, "editor.action.copyLinesDownAction"},
	{.A, true, true, false, "editor.action.blockComment"},
}

@(private = "file")
CODE_OTHER_KEYS := []Code_Key {
	{.UP, true, false, true, "editor.action.insertCursorAbove"},
	{.DOWN, true, false, true, "editor.action.insertCursorBelow"},
	{.UP, false, true, true, "editor.action.copyLinesUpAction"},
	{.DOWN, false, true, true, "editor.action.copyLinesDownAction"},
	{.A, false, true, true, "editor.action.blockComment"},
	{.UP, true, true, true, "cursorColumnSelectUp"},
	{.DOWN, true, true, true, "cursorColumnSelectDown"},
	{.LEFT, true, true, true, "cursorColumnSelectLeft"},
	{.RIGHT, true, true, true, "cursorColumnSelectRight"},
	{.PAGEUP, true, true, true, "cursorColumnSelectPageUp"},
	{.PAGEDOWN, true, true, true, "cursorColumnSelectPageDown"},
}

@(private = "file")
CODE_CHORDS := []Code_Key {
	{.C, true, false, false, "editor.action.addCommentLine"},
	{.U, true, false, false, "editor.action.removeCommentLine"},
	{.D, true, false, false, "editor.action.moveSelectionToNextFindMatch"},
	{.X, true, false, false, "editor.action.trimTrailingWhitespace"},
	{.B, true, false, false, "editor.action.setSelectionAnchor"},
	{.K, true, false, false, "editor.action.selectFromAnchorToCursor"},
	{._0, true, false, false, "editor.foldAll"},
	{._1, true, false, false, "editor.foldLevel1"},
	{._2, true, false, false, "editor.foldLevel2"},
	{._3, true, false, false, "editor.foldLevel3"},
	{._4, true, false, false, "editor.foldLevel4"},
	{._5, true, false, false, "editor.foldLevel5"},
	{._6, true, false, false, "editor.foldLevel6"},
	{._7, true, false, false, "editor.foldLevel7"},
	{._8, true, false, false, "editor.foldAllMarkerRegions"},
	{._9, true, false, false, "editor.unfoldAllMarkerRegions"},
	{.J, true, false, false, "editor.unfoldAll"},
	{.L, true, false, false, "editor.toggleFold"},
	{.L, true, true, false, "editor.toggleFoldRecursively"},
	{.LEFTBRACKET, true, false, false, "editor.foldRecursively"},
	{.RIGHTBRACKET, true, false, false, "editor.unfoldRecursively"},
	{.MINUS, true, false, false, "editor.foldAllExcept"},
	{.EQUALS, true, false, false, "editor.unfoldAllExcept"},
	{.SLASH, true, false, false, "editor.foldAllBlockComments"},
}

code_handle_key :: proc(
	box: ^TextBox,
	scancode: sdl3.Scancode,
	ctrl, shift, alt: bool,
) -> bool {
	find :: proc(keys: []Code_Key, scancode: sdl3.Scancode, ctrl, shift, alt: bool) -> string {
		for key in keys {
			if key.key == scancode && key.ctrl == ctrl && key.shift == shift && key.alt == alt {
				return key.command
			}
		}
		return ""
	}
	#partial switch scancode {
	case .LCTRL, .RCTRL, .LSHIFT, .RSHIFT, .LALT, .RALT, .LGUI, .RGUI:
		return true
	}
	if box.code.chord {
		box.code.chord = false
		if command := find(CODE_CHORDS, scancode, ctrl, shift, alt); len(command) > 0 {
			_ = code_run_command(box, command)
		}
		return true
	}
	if scancode == .K && ctrl && !shift && !alt {
		box.code.chord = true
		return true
	}
	key := scancode
	if key == .KP_ENTER {key = .RETURN}
	if key == .RETURN && !ctrl && !alt {return code_type(box, "\n")}
	if key == .ESCAPE {
		if len(box.extra_cursors) > 0 {return code_run_command(box, "removeSecondaryCursors")}
		if box.cursor_byte != box.selection_anchor {return code_run_command(box, "cancelSelection")}
		if box.code.selection_anchored {box.code.selection_anchored = false}
		return true
	}
	command := ""
	when ODIN_OS == .Linux {
		command = find(CODE_LINUX_KEYS, key, ctrl, shift, alt)
	} else {
		command = find(CODE_OTHER_KEYS, key, ctrl, shift, alt)
	}
	if len(command) == 0 {command = find(CODE_KEYS, key, ctrl, shift, alt)}
	if len(command) == 0 {return false}
	return code_run_command(box, command)
}

code_text_reset :: proc(box: ^TextBox) {
	state := &box.code
	for mark in state.undo_marks {delete(mark.before); delete(mark.after)}
	clear(&state.undo_marks)
	for entry in state.cursor_history {delete(entry)}
	clear(&state.cursor_history)
	for entry in state.cursor_future {delete(entry)}
	clear(&state.cursor_future)
	clear(&state.auto_closed)
	clear(&state.collapsed)
	clear(&state.expand_stack)
	clear(&state.find.scopes)
	state.selection_anchored = false
	state.chord = false
	state.max_width = 0
	state.drag = .None
	code_break_undo(box)
	box.visual_dirty = true
}

code_replace :: proc(box: ^TextBox, start, finish: int, value: string) -> bool {
	first := clamp(min(start, finish), 0, len(box.text))
	last := clamp(max(start, finish), first, len(box.text))
	inserted := strings.clone(value, context.temp_allocator)
	if box.max_length >= 0 {
		room := box.max_length - text_box_utf8_count(box.text) + text_box_utf8_count(box.text[first:last])
		inserted = inserted[:text_box_utf8_prefix_bytes(inserted, max(room, 0))]
	}
	scope := code_scope_begin(box)
	defer code_scope_end(box, scope)
	edits := []Code_Edit{{first, last, inserted}}
	cursors := code_cursors(box)
	for &cursor in cursors {cursor = code_shift_cursor(edits, cursor)}
	at := first + len(inserted)
	cursors[0] = {anchor = at, cursor = at}
	return code_commit(box, edits, cursors)
}
