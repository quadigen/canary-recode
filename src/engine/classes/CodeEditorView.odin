package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import guilib "../gui"
import sdl3 "../platform"
import "core:encoding/json"
import "core:math"
import "core:slice"
import "core:strconv"
import "core:strings"

Code_Color :: [4]u8

Code_Theme :: struct {
	light:                    bool,
	foreground:               Code_Color,
	tokens:                   [Code_Token_Kind]Code_Color,
	brackets:                 [3]Code_Color,
	selection:                Code_Color,
	inactive_selection:       Code_Color,
	selection_highlight:      Code_Color,
	word_highlight:           Code_Color,
	line_highlight:           Code_Color,
	cursor:                   Code_Color,
	line_number:              Code_Color,
	line_number_active:       Code_Color,
	whitespace:               Code_Color,
	guide:                    Code_Color,
	guide_active:             Code_Color,
	bracket_match:            Code_Color,
	bracket_match_border:     Code_Color,
	overview_border:          Code_Color,
	overview_cursor:          Code_Color,
	overview_word:            Code_Color,
	overview_find:            Code_Color,
	overview_error:           Code_Color,
	overview_warning:         Code_Color,
	minimap_background:       Code_Color,
	minimap_error:            Code_Color,
	minimap_warning:          Code_Color,
	minimap_find:             Code_Color,
	minimap_selection:        Code_Color,
	slider:                   Code_Color,
	slider_hover:             Code_Color,
	slider_active:            Code_Color,
	find_match:               Code_Color,
	find_current:             Code_Color,
	error:                    Code_Color,
	warning:                  Code_Color,
	fold_background:          Code_Color,
	fold_ellipsis:            Code_Color,
	shadow:                   Code_Color,
	sticky_hover:             Code_Color,
	widget_background:        Code_Color,
	widget_foreground:        Code_Color,
	widget_border:            Code_Color,
	widget_shadow:            Code_Color,
	widget_error:             Code_Color,
	input_background:         Code_Color,
	focus_border:             Code_Color,
	toolbar_hover:            Code_Color,
	option_active:            Code_Color,
	option_border:            Code_Color,
	find_scope:               Code_Color,
}

Code_Swatch_Kind :: enum {
	Color,
	CFrame,
	Vector3,
	ColorSequence,
	NumberSequence,
	TweenInfo,
	Ray,
	Region3,
	Font,
	Asset,
}

Code_Swatch :: struct {
	position: int,
	color:    Code_Color,
	finish:   int,
	kind:     Code_Swatch_Kind,
	last:     Code_Color,
}

Code_Range :: struct {
	start, finish: int,
}

Code_Fold_Range :: struct {
	start, finish: int,
	indent:        int,
}

Code_Drag :: enum u8 {
	None,
	Vertical_Slider,
	Horizontal_Slider,
	Minimap_Slider,
	Text_Move,
	Find_Text,
	Replace_Text,
}

Code_Minimap_Layout :: struct {
	slider_needed: bool,
	ratio:         f32,
	slider_top:    f32,
	slider_height: f32,
	first, last:   int,
	scroll_top:    f32,
	scroll_height: f32,
	valid:         bool,
}

Code_Undo_Mark :: struct {
	group:  int,
	before: []Text_Cursor,
	after:  []Text_Cursor,
}

Code_Edit_Kind :: enum u8 {
	Other,
	Delete_Left,
	Delete_Right,
	Typing,
	Typing_First_Space,
	Typing_Consecutive_Space,
}

Code_State :: struct {
	theme:              Code_Theme,
	theme_ready:        bool,
	language:           Code_Language,
	language_set:       bool,
	syntax_name:        string,
	syntax:             ^Code_Syntax,
	syntax_seen:        u64,
	syntax_lines:       [dynamic]Code_Syntax_Line,
	rules:              ^SyntaxHighlighter,
	set:                Code_Token_Set,
	set_revision:       u64,
	set_language:       Code_Language,
	set_ready:          bool,
	swatches:           [dynamic]Code_Swatch,
	links:              [dynamic]Code_Range,
	advances:           [128]f32,
	advance_size:       f32,
	advance_typeface:   ^kineffi.KineSkiaTypeface,
	wide_advances:      map[rune]f32,
	max_width:          f32,
	folds:              [dynamic]Code_Fold_Range,
	folds_revision:     u64,
	folds_ready:        bool,
	collapsed:          [dynamic]int,
	scroll_from:        [2]f32,
	scroll_goal:        [2]f32,
	scroll_time:        f32,
	bar_alpha:          f32,
	bar_timer:          f32,
	minimap_alpha:      f32,
	pointer:            [2]f32,
	hovered:            bool,
	drag:               Code_Drag,
	drag_start:         [2]f32,
	drag_scroll:        f32,
	drag_ratio:         f32,
	drop_position:      int,
	drag_moved:         bool,
	line_drag:          bool,
	minimap:            Code_Minimap_Layout,
	minimap_pixels:     [dynamic]u8,
	minimap_size:       [2]int,
	minimap_first:      int,
	minimap_revision:   u64,
	minimap_visual:     u64,
	minimap_theme:      u64,
	minimap_drawn:      bool,
	theme_revision:     u64,
	visual_revision:    u64,
	word_ranges:        [dynamic]Code_Range,
	selection_ranges:   [dynamic]Code_Range,
	highlight_revision: u64,
	highlight_cursor:   int,
	highlight_anchor:   int,
	highlight_ready:    bool,
	find_matches:       [dynamic]Code_Range,
	find_current:       int,
	auto_closed:        [dynamic]Code_Range,
	outdent_indent:     string,
	outdent_position:   int,
	outdent_revision:   u64,
	row_end:            int,
	scope_depth:        int,
	cursor_future:      [dynamic][]Text_Cursor,
	undo_marks:         [dynamic]Code_Undo_Mark,
	edit_kind:          Code_Edit_Kind,
	edit_group:         int,
	cursor_history:     [dynamic][]Text_Cursor,
	selection_anchor:   int,
	selection_anchored: bool,
	chord:              bool,
	expand_stack:       [dynamic]Code_Range,
	registered:         bool,
	suggest_space_top:  f32,
	minimal_reveal:     bool,
	find:               Code_Find,
	carets:             [dynamic]Code_Caret_Motion,
}

Code_Caret_Motion :: struct {
	from, position, goal: [2]f32,
	time:                 f32,
}

CODE_CARET_MOVE_SECONDS :: f32(0.08)

Code_Layout :: struct {
	width, height:   f32,
	line_height:     f32,
	digit_width:     f32,
	number_left:     f32,
	number_width:    f32,
	content_left:    f32,
	content_width:   f32,
	text_width:      f32,
	minimap_left:    f32,
	minimap_width:   f32,
	bar_width:       f32,
	bar_left:        f32,
	overview_width:  f32,
	bar_height:      f32,
	scroll_width:    f32,
	scroll_height:   f32,
	horizontal:      bool,
	char_width:      f32,
	dpr:             f32,
	space_top:       f32,
}

CODE_SWATCH_ADVANCE_EM :: f32(1.2)

code_state_destroy :: proc(state: ^Code_State) {
	code_token_set_destroy(&state.set)
	code_syntax_lines_clear(state)
	delete(state.syntax_lines)
	delete(state.syntax_name)
	delete(state.swatches)
	delete(state.carets)
	delete(state.links)
	delete(state.wide_advances)
	delete(state.folds)
	delete(state.outdent_indent)
	delete(state.collapsed)
	delete(state.minimap_pixels)
	delete(state.word_ranges)
	delete(state.selection_ranges)
	delete(state.find_matches)
	delete(state.auto_closed)
	delete(state.expand_stack)
	for mark in state.undo_marks {delete(mark.before); delete(mark.after)}
	delete(state.undo_marks)
	for entry in state.cursor_history {delete(entry)}
	delete(state.cursor_history)
	for entry in state.cursor_future {delete(entry)}
	delete(state.cursor_future)
	code_find_destroy(&state.find)
	state^ = {}
}

@(private = "file")
hex_color :: proc(value: string, alpha: u8 = 255) -> (color: Code_Color, ok: bool) {
	if len(value) != 7 || value[0] != '#' {return {}, false}
	number, parsed := strconv.parse_u64_of_base(value[1:], 16)
	if !parsed {return {}, false}
	return {u8(number >> 16), u8(number >> 8), u8(number), alpha}, true
}

@(private = "file")
with_alpha :: proc(color: Code_Color, alpha: u8) -> Code_Color {
	return {color.r, color.g, color.b, alpha}
}

code_theme_build :: proc(box: ^TextBox, source: string) {
	state := &box.code
	parsed: json.Value
	has_theme := false
	if len(source) > 0 {
		value, err := json.parse_string(source, allocator = context.temp_allocator)
		if err == nil {parsed = value; has_theme = true}
	}
	colors: json.Object
	light := false
	if has_theme {
		if root, ok := parsed.(json.Object); ok {
			if value, found := root["colors"].(json.Object); found {colors = value}
			if base, found := root["base"].(json.String); found {light = base == "vs"}
			if font, found := root["font"].(json.Object); found {code_theme_font(box, font)}
		}
	}
	pick :: proc(colors: json.Object, name, fallback: string) -> Code_Color {
		if colors != nil {
			if value, ok := colors[name].(json.String); ok {
				if color, valid := hex_color(value); valid {return color}
			}
		}
		color, _ := hex_color(fallback)
		return color
	}
	panel := pick(colors, "panel", "#252526")
	surface_alt := pick(colors, "surfaceAlt", "#3a3a3e")
	border := pick(colors, "border", "#45454a")
	text := pick(colors, "text", "#cccccc")
	subtext := pick(colors, "subtext", "#aaaaaa")
	muted := pick(colors, "muted", "#858585")
	accent := pick(colors, "accent", "#569cd6")
	selection := pick(colors, "selection", "#264f78")
	focus := pick(colors, "focus", "#007acc")
	warning := pick(colors, "warning", "#e0a84a")
	error := pick(colors, "error", "#e75b5b")
	success := pick(colors, "success", "#51b87a")
	plain := pick(colors, "syntaxPlain", "#cccccc")
	local := pick(colors, "syntaxLocal", "#75beff")
	type := pick(colors, "syntaxType", "#ee9d28")

	theme := &state.theme
	theme.light = light
	theme.foreground = plain
	theme.tokens = {
		.Plain              = plain,
		.Identifier         = plain,
		.Keyword            = accent,
		.Global             = local,
		.Type               = type,
		.String             = success,
		.Escape             = success,
		.Invalid_String     = success,
		.Comment            = muted,
		.Number             = warning,
		.Number_Hex         = Code_Color{48, 48, 192, 255} if light else {91, 180, 152, 255},
		.Operator           = subtext,
		.Delimiter          = Code_Color{0, 0, 0, 255} if light else {220, 220, 220, 255},
		.Bracket            = plain,
		.Bracket_Unexpected = {255, 18, 18, 204},
		.Annotation         = Code_Color{128, 128, 128, 255} if light else {204, 102, 102, 255},
		.Json_Key           = Code_Color{163, 21, 21, 255} if light else {156, 220, 254, 255},
		.Json_Value         = Code_Color{4, 81, 165, 255} if light else {206, 145, 120, 255},
	}
	theme.brackets = {{255, 215, 0, 255}, {218, 112, 214, 255}, {23, 159, 255, 255}}
	if light {theme.brackets = {{4, 49, 250, 255}, {49, 147, 49, 255}, {123, 56, 20, 255}}}
	theme.selection = with_alpha(selection, 0x88)
	theme.inactive_selection = with_alpha(selection, 0x55)
	theme.selection_highlight = with_alpha(selection, 0x33)
	theme.word_highlight = {87, 87, 87, 0xb8}
	if light {theme.word_highlight = {87, 87, 87, 0x40}}
	theme.line_highlight = with_alpha(surface_alt, 0x66)
	theme.cursor = text
	theme.line_number = muted
	theme.line_number_active = text
	theme.whitespace = border
	theme.guide = {64, 64, 64, 255}
	theme.guide_active = {112, 112, 112, 255}
	if light {theme.guide = {211, 211, 211, 255}; theme.guide_active = {147, 147, 147, 255}}
	theme.bracket_match = with_alpha(selection, 0x33)
	theme.bracket_match_border = focus
	theme.overview_border = border
	theme.overview_cursor = with_alpha(text, 178)
	theme.overview_word = {160, 160, 160, 204}
	theme.overview_find = {209, 134, 22, 126}
	theme.overview_error = {255, 18, 18, 178}
	theme.overview_warning = {204, 167, 0, 255}
	if light {theme.overview_warning = {191, 136, 3, 255}}
	theme.minimap_background = panel
	theme.minimap_error = with_alpha(error, 0x66)
	theme.minimap_warning = with_alpha(warning, 0x55)
	theme.minimap_find = {209, 134, 22, 204}
	theme.minimap_selection = with_alpha(selection, 0x88)
	theme.slider = with_alpha(muted, 0x44)
	theme.slider_hover = with_alpha(muted, 0x77)
	theme.slider_active = with_alpha(accent, 0x88)
	theme.find_match = {234, 92, 0, 0x55}
	theme.find_current = {81, 92, 106, 255}
	if light {theme.find_current = {168, 172, 148, 255}}
	theme.error = {241, 76, 76, 255}
	theme.warning = {204, 167, 0, 255}
	if light {theme.error = {229, 20, 0, 255}; theme.warning = {191, 136, 3, 255}}
	theme.fold_background = with_alpha(selection, 41)
	theme.fold_ellipsis = {128, 128, 128, 255}
	theme.shadow = {0, 0, 0, 255}
	if light {theme.shadow = {221, 221, 221, 255}}
	theme.sticky_hover = {42, 45, 46, 255}
	if light {theme.sticky_hover = {240, 240, 240, 255}}
	theme.widget_background = pick(colors, "panelRaised", "#2d2d30")
	theme.widget_foreground = text
	theme.widget_border = border
	theme.widget_shadow = {0, 0, 0, 92}
	if light {theme.widget_shadow = {0, 0, 0, 41}}
	theme.widget_error = {244, 135, 113, 255}
	if light {theme.widget_error = {161, 38, 13, 255}}
	theme.input_background = {60, 60, 60, 255}
	if light {theme.input_background = {255, 255, 255, 255}}
	theme.focus_border = {0, 127, 212, 255}
	if light {theme.focus_border = {0, 144, 241, 255}}
	theme.toolbar_hover = {90, 93, 94, 79}
	if light {theme.toolbar_hover = {184, 184, 184, 79}}
	theme.option_active = {0, 127, 212, 102}
	if light {theme.option_active = {0, 144, 241, 51}}
	theme.option_border = {0, 122, 204, 255}
	theme.find_scope = {58, 61, 65, 102}
	if light {theme.find_scope = {180, 180, 180, 77}}
	if has_theme {
		if root, ok := parsed.(json.Object); ok {
			if overrides, found := root["tokens"].(json.Object); found {code_theme_overrides(theme, overrides)}
		}
	}
	state.theme_ready = true
	state.theme_revision += 1
}

@(private = "file")
code_theme_overrides :: proc(theme: ^Code_Theme, overrides: json.Object) {
	for name, value in overrides {
		text, is_string := value.(json.String)
		if !is_string {continue}
		color, valid := hex_color(text)
		if !valid {continue}
		switch name {
		case "background":
			theme.minimap_background = color
		case "text":
			theme.foreground = color
			theme.tokens[.Plain] = color
			theme.tokens[.Identifier] = color
			theme.tokens[.Bracket] = color
		case "keyword":
			theme.tokens[.Keyword] = color
		case "global":
			theme.tokens[.Global] = color
			theme.tokens[.Json_Key] = color
		case "type":
			theme.tokens[.Type] = color
		case "string":
			theme.tokens[.String] = color
			theme.tokens[.Escape] = color
			theme.tokens[.Invalid_String] = color
			theme.tokens[.Json_Value] = color
		case "number":
			theme.tokens[.Number] = color
			theme.tokens[.Number_Hex] = color
		case "comment":
			theme.tokens[.Comment] = color
		case "operator":
			theme.tokens[.Operator] = color
			theme.tokens[.Delimiter] = color
		case "bracket1":
			theme.brackets[0] = color
		case "bracket2":
			theme.brackets[1] = color
		case "bracket3":
			theme.brackets[2] = color
		case "cursor":
			theme.cursor = color
			theme.overview_cursor = with_alpha(color, 178)
		case "selection":
			theme.selection = with_alpha(color, 0x88)
			theme.inactive_selection = with_alpha(color, 0x55)
			theme.selection_highlight = with_alpha(color, 0x33)
			theme.minimap_selection = with_alpha(color, 0x88)
		case "lineNumber":
			theme.line_number = color
		}
	}
}

@(private = "file")
code_theme_font :: proc(box: ^TextBox, font: json.Object) {
	family, has_family := font["family"].(json.String)
	if !has_family || !strings.has_prefix(family, "builtin://") {return}
	requested := datatypes.Font_New(family, box.font_face.Weight, box.font_face.Style)
	defer datatypes.Font_Destroy(&requested)
	if weight, ok := font["weight"].(json.String); ok {
		switch weight {
		case "Thin": requested.Weight = .Thin
		case "ExtraLight": requested.Weight = .ExtraLight
		case "Light": requested.Weight = .Light
		case "Regular": requested.Weight = .Regular
		case "Medium": requested.Weight = .Medium
		case "SemiBold": requested.Weight = .SemiBold
		case "Bold": requested.Weight = .Bold
		case "ExtraBold": requested.Weight = .ExtraBold
		case "Heavy", "Black": requested.Weight = .Heavy
		}
	}
	TextBox_Set_Font_Face(box, requested)
}

code_theme_ensure :: proc(box: ^TextBox) {
	if !box.code.theme_ready {code_theme_build(box, "")}
}

code_advances_ensure :: proc(box: ^TextBox) {
	state := &box.code
	if state.advance_size == box.text_size && state.advance_typeface == box.stored_typeface {return}
	state.advance_size = box.text_size
	state.advance_typeface = box.stored_typeface
	clear(&state.wide_advances)
	for c in 32 ..< 127 {
		buffer := [2]u8{u8(c), 0}
		width := text_box_measure_at_size(box, cstring(&buffer[0]), box.text_size)
		state.advances[c] = max(math.floor(width + 0.5), 1)
	}
}

@(private = "file")
is_joining_rune :: proc(r: rune) -> bool {
	return(
		(r >= 0x300 && r <= 0x36f) ||
		(r >= 0xfe00 && r <= 0xfe0f) ||
		(r >= 0x1f3fb && r <= 0x1f3ff) ||
		r == 0x200d ||
		(r >= 0x20d0 && r <= 0x20ff) \
	)
}

@(private = "file")
decode_rune :: proc(text: string, position: int) -> (r: rune, size: int) {
	for value, index in text[position:] {
		if index > 0 {return r, index}
		r = value
	}
	return r, len(text) - position
}

code_cluster :: proc(box: ^TextBox, position, finish: int) -> (next: int, width: f32) {
	c := box.text[position]
	if c < 0x80 && (position + 1 >= finish || box.text[position + 1] < 0x80) {
		if c < 32 || c == 127 {return position + 1, 0}
		return position + 1, box.code.advances[c]
	}
	first, size := decode_rune(box.text, position)
	next = position + size
	joined := false
	for next < finish {
		following, following_size := decode_rune(box.text, next)
		if !is_joining_rune(following) && !(joined) {break}
		joined = following == 0x200d
		next += following_size
	}
	if next == position + 1 {return next, box.code.advances[c] if c >= 32 && c != 127 else 0}
	simple := next == position + size
	if simple {
		if cached, ok := box.code.wide_advances[first]; ok {return next, cached}
	}
	buffer := strings.clone_to_cstring(box.text[position:next], context.temp_allocator)
	width = math.floor(text_box_measure_at_size(box, buffer, box.text_size) + 0.5)
	if simple {box.code.wide_advances[first] = width}
	return
}

code_tab_advance :: proc(box: ^TextBox, column: int) -> (columns: int, width: f32) {
	size := max(box.tab_size, 1)
	columns = size - column % size
	return columns, f32(columns) * box.code.advances[' ']
}

@(private = "file")
swatch_lower_bound :: proc(swatches: []Code_Swatch, position: int) -> int {
	low, high := 0, len(swatches)
	for low < high {
		mid := (low + high) / 2
		if swatches[mid].position < position {low = mid + 1} else {high = mid}
	}
	return low
}

code_measure_range :: proc(box: ^TextBox, start, finish: int) -> f32 {
	code_advances_ensure(box)
	x: f32
	column := 0
	i := start
	for i < finish {
		if box.text[i] == '\t' {
			columns, width := code_tab_advance(box, column)
			column += columns
			x += width
			i += 1
			continue
		}
		next, width := code_cluster(box, i, finish)
		x += width
		column += 1
		i = next
	}
	if len(box.code.swatches) > 0 && box.code.set_revision == box.text_revision {
		index := swatch_lower_bound(box.code.swatches[:], start)
		for index < len(box.code.swatches) && box.code.swatches[index].position < finish {
			x += box.text_size * CODE_SWATCH_ADVANCE_EM
			index += 1
		}
	}
	return x
}

code_position_from_x :: proc(
	box: ^TextBox,
	start, finish: int,
	target: f32,
	hit_glyph: bool,
) -> int {
	code_advances_ensure(box)
	if target <= 0 {return start}
	x: f32
	column := 0
	i := start
	swatch := 0
	has_swatches := len(box.code.swatches) > 0 && box.code.set_revision == box.text_revision
	if has_swatches {swatch = swatch_lower_bound(box.code.swatches[:], start)}
	for i < finish {
		if has_swatches &&
		   swatch < len(box.code.swatches) &&
		   box.code.swatches[swatch].position == i {
			x += box.text_size * CODE_SWATCH_ADVANCE_EM
			swatch += 1
			if target < x {return i}
		}
		next := i + 1
		width: f32
		if box.text[i] == '\t' {
			columns: int
			columns, width = code_tab_advance(box, column)
			column += columns
		} else {
			next, width = code_cluster(box, i, finish)
			column += 1
		}
		if target < x + width {
			if hit_glyph || target < x + width * 0.5 {return i}
			return next
		}
		x += width
		i = next
	}
	if hit_glyph && finish > start {return text_box_utf8_prev_boundary(box.text, finish)}
	return finish
}

code_visible_column :: proc(box: ^TextBox, start, position: int) -> int {
	column := 0
	i := start
	for i < position {
		if box.text[i] == '\t' {
			columns, _ := code_tab_advance(box, column)
			column += columns
			i += 1
		} else {
			i = text_box_utf8_next_boundary(box.text, i)
			column += 1
		}
	}
	return column
}

code_line_height :: proc(box: ^TextBox) -> f32 {
	if box.editor_line_height > 0 {return max(math.floor(box.editor_line_height + 0.5), 8)}
	ratio: f32 = 1.35
	when ODIN_OS == .Darwin {ratio = 1.5}
	return max(math.floor(box.text_size * ratio + 0.5), 8)
}

code_layout_base :: proc(box: ^TextBox, width, height: f32) -> (layout: Code_Layout) {
	code_advances_ensure(box)
	layout.width, layout.height = width, height
	layout.space_top = box.code.suggest_space_top
	layout.dpr = max(sdl3.UI_Scale, 0.5)
	layout.line_height = code_line_height(box)
	layout.digit_width = box.code.advances['0']
	layout.char_width = box.code.advances['n']
	layout.number_left = layout.line_height
	if box.show_line_numbers {
		digits := text_box_decimal_digits(text_box_cached_line_count(box))
		layout.number_width = f32(max(digits, 5)) * layout.digit_width
	}
	layout.content_left = layout.number_left + layout.number_width + 10
	remaining := max(width - layout.content_left, 0)
	if box.show_scrollbar {layout.bar_width = 14; layout.overview_width = 14; layout.bar_height = 12}
	layout.bar_left = width - layout.bar_width
	if box.show_minimap {
		scale := code_minimap_scale(layout.dpr)
		character := f32(1)
		if layout.dpr <= 2 {character = f32(scale) / layout.dpr}
		mini :=
			max(
				math.floor(
					(remaining - layout.bar_width - 2) * character / (layout.char_width + character),
				),
				0,
			) +
			8
		if mini / character > 120 {mini = math.floor(120 * character)}
		if remaining > layout.bar_width + 2 {layout.minimap_width = mini}
	}
	layout.minimap_left = layout.bar_left - layout.minimap_width
	layout.content_width = max(width - layout.content_left - layout.minimap_width, 0)
	layout.text_width = max(layout.content_width - layout.bar_width, 0)
	return
}

code_layout :: proc(box: ^TextBox) -> Code_Layout {
	layout := code_layout_base(box, box.absolute_size.X, box.absolute_size.Y)
	lines := code_visual_lines(box)
	layout.scroll_width = layout.content_width
	if !box.wrap {
		layout.scroll_width = max(
			layout.content_width,
			box.code.max_width + 4 * layout.char_width + layout.bar_width,
		)
	}
	layout.horizontal = layout.scroll_width > layout.content_width && layout.bar_height > 0
	layout.scroll_height = f32(len(lines)) * layout.line_height + box.code.suggest_space_top
	if layout.horizontal {layout.scroll_height += layout.bar_height}
	return layout
}

code_max_scroll :: proc(layout: Code_Layout) -> [2]f32 {
	return {
		max(layout.scroll_width - layout.content_width, 0),
		max(layout.scroll_height - layout.height, 0),
	}
}

code_minimap_scale :: proc(dpr: f32) -> int {
	return 2 if dpr >= 1.5 else 1
}

@(private = "file")
break_after :: proc(c: u8) -> bool {
	return strings.index_byte(" \t})]?|/&.,;", c) >= 0
}

@(private = "file")
break_before :: proc(c: u8) -> bool {
	return strings.index_byte("([{", c) >= 0
}

code_line_hidden_until :: proc(box: ^TextBox, line: int) -> int {
	for header in box.code.collapsed {
		if header != line {continue}
		for fold in box.code.folds {
			if fold.start == header {return fold.finish}
		}
	}
	return -1
}

code_visual_lines :: proc(box: ^TextBox) -> []Visual_Line {
	base := code_layout_base(box, box.absolute_size.X, box.absolute_size.Y)
	width: f32 = 0
	if box.wrap {
		width =
			max(math.floor((base.text_width - 2) / max(base.char_width, 1)), 1) * base.char_width
	}
	if !box.visual_dirty &&
	   abs(box.visual_cached_width - width) < 0.5 &&
	   box.visual_cached_wrap == box.wrap &&
	   box.visual_cached_text_size == box.text_size &&
	   box.visual_cached_tab_size == box.tab_size &&
	   box.visual_cached_typeface == box.stored_typeface {
		return box.visual_lines[:]
	}
	code_tokens_ensure(box)
	code_folds_ensure(box)
	clear(&box.visual_lines)
	line := 0
	for line < len(box.line_starts) {
		start, finish := code_line_bounds(box, line)
		if !box.wrap {
			append(&box.visual_lines, Visual_Line{start = start, finish = finish, line = line})
		} else {
			code_wrap_line(box, line, start, finish, width)
		}
		hidden := code_line_hidden_until(box, line)
		line = hidden + 1 if hidden > line else line + 1
	}
	if len(box.visual_lines) == 0 {append(&box.visual_lines, Visual_Line{})}
	box.visual_cached_width = width
	box.visual_cached_wrap = box.wrap
	box.visual_cached_text_size = box.text_size
	box.visual_cached_tab_size = box.tab_size
	box.visual_cached_typeface = box.stored_typeface
	box.visual_dirty = false
	box.code.visual_revision += 1
	return box.visual_lines[:]
}

@(private = "file")
code_wrap_line :: proc(box: ^TextBox, line, start, finish: int, width: f32) {
	if code_measure_range(box, start, finish) <= width {
		append(&box.visual_lines, Visual_Line{start = start, finish = finish, line = line})
		return
	}
	indent_end := start
	for indent_end < finish && (box.text[indent_end] == ' ' || box.text[indent_end] == '\t') {
		indent_end += 1
	}
	indent := code_measure_range(box, start, indent_end)
	if indent > width * 0.5 {indent = 0}
	chunk := start
	offset: f32 = 0
	for chunk < finish {
		x := offset
		i := chunk
		best := -1
		for i < finish {
			next, advance := i + 1, f32(0)
			if box.text[i] == '\t' {
				_, advance = code_tab_advance(box, int(x / max(box.code.advances[' '], 1)))
			} else {
				next, advance = code_cluster(box, i, finish)
			}
			if x + advance > width && i > chunk {break}
			x += advance
			if i > indent_end || chunk > start {
				if next < finish &&
				   ((break_after(box.text[i]) && box.text[next] != ' ') ||
						   (break_before(box.text[next]) && !break_before(box.text[i]))) {
					best = next
				}
			}
			i = next
		}
		end := i
		if i < finish && best > chunk {end = best}
		append(
			&box.visual_lines,
			Visual_Line{start = chunk, finish = end, line = line, x = offset, chunk = chunk != start},
		)
		chunk = end
		offset = indent
	}
}

code_line_bounds :: proc(box: ^TextBox, line: int) -> (start, finish: int) {
	text_box_line_index_ensure(box)
	index := clamp(line, 0, len(box.line_starts) - 1)
	start = box.line_starts[index]
	finish = len(box.text)
	if index + 1 < len(box.line_starts) {finish = box.line_starts[index + 1] - 1}
	if finish > start && box.text[finish - 1] == '\r' {finish -= 1}
	return
}

code_line_of :: proc(box: ^TextBox, position: int) -> int {
	return text_box_cached_line_number(box, position) - 1
}

code_tokens_ensure :: proc(box: ^TextBox) {
	state := &box.code
	code_syntax_resolve(state)
	if state.set_ready &&
	   state.set_revision == box.text_revision &&
	   state.set_language == state.language {return}
	text_box_line_index_ensure(box)
	language := state.language
	if box.syntax_highlight_max_bytes > 0 && len(box.text) > box.syntax_highlight_max_bytes {
		language = .Plain
	}
	complete := true
	if language == .Custom {
		complete = code_syntax_tokenize(state, box.text, box.line_starts[:])
	} else {
		code_tokenize(&state.set, box.text, box.line_starts[:], language)
	}
	state.set_ready = complete
	if !complete {gui_invalidate_draw(&box.object)}
	state.set_revision = box.text_revision
	state.set_language = state.language
	code_scan_decorations(box)
}

@(private = "file")
parse_channels :: proc(source: string) -> (values: [3]f32, count: int) {
	rest := source
	for part in strings.split_iterator(&rest, ",") {
		if count >= 3 {return values, 4}
		number, ok := strconv.parse_f64(strings.trim_space(part))
		if !ok {return values, -1}
		values[count] = f32(number)
		count += 1
	}
	return
}

@(private = "file")
channel :: proc(value: f32) -> u8 {
	return u8(clamp(math.floor(value + 0.5), 0, 255))
}

@(private = "file")
skip_blanks :: proc(text: string, position: int) -> int {
	i := position
	for i < len(text) && (text[i] == ' ' || text[i] == '\t') {i += 1}
	return i
}

@(private = "file")
previous_is_access :: proc(text: string, position: int) -> bool {
	i := position - 1
	for i >= 0 && (text[i] == ' ' || text[i] == '\t') {i -= 1}
	if i < 0 {return false}
	return text[i] == ':' || (text[i] == '.' && !(i > 0 && text[i - 1] == '.'))
}

@(private = "file")
index_from :: proc(text, word: string, offset: int) -> int {
	found := strings.index(text[min(offset, len(text)):], word)
	return offset + found if found >= 0 else -1
}

@(private = "file")
literal_word_allowed :: proc(word: string, kind: Code_Swatch_Kind) -> bool {
	switch word {
	case "math.rad", "math.deg", "math.pi":
		return true
	case "Vector3.new", "Vector3.zero", "Vector3.one", "Vector3.xAxis", "Vector3.yAxis", "Vector3.zAxis":
		return kind == .CFrame || kind == .Vector3 || kind == .Ray || kind == .Region3
	case "Color3.new", "Color3.fromRGB", "Color3.fromHSV", "Color3.fromHex", "ColorSequenceKeypoint.new":
		return kind == .ColorSequence
	case "NumberSequenceKeypoint.new":
		return kind == .NumberSequence
	case "true", "false", "nil":
		return kind == .TweenInfo || kind == .Font
	}
	if kind == .TweenInfo {return strings.has_prefix(word, "Enum.Easing")}
	if kind == .Font {return strings.has_prefix(word, "Enum.Font")}
	return false
}

@(private = "file")
literal_arguments :: proc(
	text: string,
	open: int,
	kind: Code_Swatch_Kind,
) -> (
	finish, count, vectors: int,
) {
	if open >= len(text) || text[open] != '(' {return -1, 0, 0}
	i := open
	depth, commas := 0, 0
	empty := true
	tables := kind == .ColorSequence || kind == .NumberSequence
	scan: for i < len(text) && i - open < 16384 {
		c := text[i]
		switch c {
		case '(', '{':
			if c == '{' {
				if !tables {return -1, 0, 0}
				empty = false
			}
			depth += 1
			i += 1
		case ')', '}':
			depth -= 1
			i += 1
			if depth == 0 {break scan}
		case ',':
			if depth == 1 {commas += 1}
			i += 1
		case '-':
			if i + 1 < len(text) && text[i + 1] == '-' {return -1, 0, 0}
			i += 1
		case ' ', '\t', '\r', '\n', '+', '*', '/':
			i += 1
		case '"', '\'':
			if kind != .Font && kind != .ColorSequence {return -1, 0, 0}
			empty = false
			i += 1
			for i < len(text) && text[i] != c {
				if text[i] == '\n' || text[i] == '\\' {return -1, 0, 0}
				i += 1
			}
			i += 1
		case '0' ..= '9', '.':
			empty = false
			i += 1
			for i < len(text) &&
			    (text_box_is_word_byte(text[i]) ||
					    text[i] == '.' ||
					    ((text[i] == '-' || text[i] == '+') && (text[i - 1] == 'e' || text[i - 1] == 'E'))) {i += 1}
		case:
			if !text_box_is_word_byte(c) {return -1, 0, 0}
			empty = false
			word_start := i
			for i < len(text) && (text_box_is_word_byte(text[i]) || text[i] == '.') {i += 1}
			word := text[word_start:i]
			if !literal_word_allowed(word, kind) {return -1, 0, 0}
			if strings.has_prefix(word, "Vector3") {vectors += 1}
		}
	}
	if depth != 0 || i <= open || i > len(text) {return -1, 0, 0}
	return i, 0 if empty else commas + 1, vectors
}

@(private = "file")
literal_call_end :: proc(text: string, start, length: int, kind: Code_Swatch_Kind) -> int {
	i := skip_blanks(text, start + length)
	if i >= len(text) || text[i] != '.' {return -1}
	i = skip_blanks(text, i + 1)
	name_start := i
	for i < len(text) && text_box_is_word_byte(text[i]) {i += 1}
	name := text[name_start:i]
	if kind == .Font {
		if name != "new" && name != "fromEnum" && name != "fromName" && name != "fromId" {return -1}
	} else if name != "new" {return -1}
	finish, count, vectors := literal_arguments(text, skip_blanks(text, i), kind)
	if finish < 0 {return -1}
	next := skip_blanks(text, finish)
	if next < len(text) && text[next] == ':' {return -1}
	#partial switch kind {
	case .TweenInfo:
		if count <= 6 {return finish}
	case .Ray, .Region3:
		if count == 2 && vectors >= 2 {return finish}
	case .ColorSequence, .NumberSequence:
		if count == 1 || count == 2 {return finish}
	case .Font:
		if count >= 1 && count <= 3 {return finish}
	}
	return -1
}

@(private = "file")
asset_string_bounds :: proc(text: string, at: int) -> (start, finish: int) {
	scheme := at
	for scheme > 0 && text_box_is_word_byte(text[scheme - 1]) {scheme -= 1}
	if scheme == 0 || (text[scheme - 1] != '"' && text[scheme - 1] != '\'') {return -1, -1}
	quote := text[scheme - 1]
	i := at + 3
	for i < len(text) && text[i] != quote {
		if text[i] == '\n' || text[i] == '\\' {return -1, -1}
		i += 1
	}
	if i >= len(text) || i <= at + 3 {return -1, -1}
	switch text[scheme:at] {
	case "rbxassetid", "rbxasset", "project", "builtin", "kineasset", "file":
		return scheme - 1, i + 1
	case "http", "https":
		path := text[at + 3:i]
		if query := strings.index_any(path, "?#"); query >= 0 {path = path[:query]}
		for extension in ([]string {
				".png",
				".jpg",
				".jpeg",
				".webp",
				".gif",
				".svg",
				".bmp",
				".wav",
				".mp3",
				".ogg",
				".glb",
				".gltf",
				".obj",
				".fbx",
			}) {
			if len(path) > len(extension) &&
			   strings.equal_fold(path[len(path) - len(extension):], extension) {return scheme - 1, i + 1}
		}
	}
	return -1, -1
}

@(private = "file")
Code_Literal :: struct {
	name: string,
	kind: Code_Swatch_Kind,
}

@(private = "file")
code_literals := [?]Code_Literal {
	{"CFrame", .CFrame},
	{"Vector3", .Vector3},
	{"ColorSequence", .ColorSequence},
	{"NumberSequence", .NumberSequence},
	{"TweenInfo", .TweenInfo},
	{"Ray", .Ray},
	{"Region3", .Region3},
	{"Font", .Font},
	{"://", .Asset},
}

@(private = "file")
code_scan_literals :: proc(state: ^Code_State, text: string) {
	colors := len(state.swatches)
	next: [len(code_literals)]int
	for literal, index in code_literals {next[index] = index_from(text, literal.name, 0)}
	offset := 0
	for len(state.swatches) < 2000 {
		best := -1
		for literal, index in code_literals {
			if next[index] >= 0 && next[index] < offset {next[index] = index_from(text, literal.name, offset)}
			if next[index] >= 0 && (best < 0 || next[index] < next[best]) {best = index}
		}
		if best < 0 {break}
		literal := code_literals[best]
		start := next[best]
		offset = start + len(literal.name)
		finish := -1
		if literal.kind == .Asset {
			start, finish = asset_string_bounds(text, start)
		} else {
			if text_box_is_word_at(text, start - 1) || previous_is_access(text, start) {continue}
			#partial switch literal.kind {
			case .CFrame:
				finish = cframe_value_end(text, start)
			case .Vector3:
				finish = vector3_value_end(text, start)
			case:
				finish = literal_call_end(text, start, len(literal.name), literal.kind)
			}
		}
		if finish <= start {continue}
		swatch := Code_Swatch {
			position = start,
			finish   = finish,
			kind     = literal.kind,
			color    = {238, 238, 238, 255},
			last     = {238, 238, 238, 255},
		}
		if literal.kind == .ColorSequence {
			first := true
			for item in state.swatches[:colors] {
				if item.position < start || item.position >= finish {continue}
				if first {swatch.color = item.color}
				first = false
				swatch.last = item.color
			}
		}
		append(&state.swatches, swatch)
		offset = finish
	}
	if colors > 0 && len(state.swatches) > colors {
		slice.sort_by(state.swatches[:], proc(a, b: Code_Swatch) -> bool {return a.position < b.position})
	}
}

@(private = "file")
vector3_value_end :: proc(text: string, start: int) -> int {
	i := skip_blanks(text, start + 7)
	if i >= len(text) || text[i] != '.' {return -1}
	i = skip_blanks(text, i + 1)
	name_start := i
	for i < len(text) && text_box_is_word_byte(text[i]) {i += 1}
	switch text[name_start:i] {
	case "zero", "one", "xAxis", "yAxis", "zAxis":
		return i
	case "new":
		finish, count, vectors := literal_arguments(text, skip_blanks(text, i), .Vector3)
		if vectors == 0 && (count == 0 || count == 3) {return finish}
	}
	return -1
}

@(private = "file")
cframe_factor_end :: proc(text: string, start: int) -> int {
	if !strings.has_prefix(text[start:], "CFrame") {return -1}
	i := skip_blanks(text, start + 6)
	if i >= len(text) || text[i] != '.' {return -1}
	i = skip_blanks(text, i + 1)
	name_start := i
	for i < len(text) && text_box_is_word_byte(text[i]) {i += 1}
	name := text[name_start:i]
	if name == "identity" {return i}
	count, vector: int
	i, count, vector = literal_arguments(text, skip_blanks(text, i), .CFrame)
	if i < 0 {return -1}
	switch name {
	case "new":
		if count == 1 || count == 2 {return i if vector > 0 else -1}
		if count == 0 || count == 3 || count == 7 || count == 12 {return i}
	case "Angles", "fromEulerAngles", "fromEulerAnglesXYZ", "fromEulerAnglesYXZ", "fromOrientation":
		if count == 3 {return i}
	case "lookAt", "lookAlong":
		if vector > 0 && (count == 2 || count == 3) {return i}
	case "fromAxisAngle":
		if vector > 0 && count == 2 {return i}
	case "fromMatrix":
		if vector > 0 && (count == 3 || count == 4) {return i}
	}
	return -1
}

@(private = "file")
cframe_value_end :: proc(text: string, start: int) -> int {
	best := -1
	i := start
	for {
		finish := cframe_factor_end(text, i)
		if finish < 0 {return best}
		next := skip_blanks(text, finish)
		if next < len(text) && (text[next] == ':' || text[next] == '[') {return best}
		if next < len(text) && text[next] == '.' && !strings.has_prefix(text[next:], "..") {return best}
		best = finish
		if next >= len(text) || text[next] != '*' {return best}
		i = skip_blanks(text, next + 1)
	}
}

@(private = "file")
code_scan_decorations :: proc(box: ^TextBox) {
	state := &box.code
	clear(&state.swatches)
	clear(&state.links)
	if state.language == .Kinemium {
		offset := 0
		for len(state.swatches) < 1000 {
			found := strings.index(box.text[offset:], "Color3")
			if found < 0 {break}
			start := offset + found
			offset = start + 6
			if text_box_is_word_at(box.text, start - 1) {continue}
			i := offset
			for i < len(box.text) && (box.text[i] == ' ' || box.text[i] == '\t') {i += 1}
			if i >= len(box.text) || box.text[i] != '.' {continue}
			i += 1
			name_start := i
			for i < len(box.text) && text_box_is_word_byte(box.text[i]) {i += 1}
			name := box.text[name_start:i]
			if i >= len(box.text) || box.text[i] != '(' {continue}
			close := strings.index_any(box.text[i + 1:], "()\n")
			if close < 0 || box.text[i + 1 + close] != ')' {continue}
			arguments := box.text[i + 1:i + 1 + close]
			color := Code_Color{0, 0, 0, 255}
			switch name {
			case "new", "fromRGB", "fromHSV":
				values, count := parse_channels(arguments)
				if count != 3 && !(name == "new" && count == 0) {continue}
				if name == "fromRGB" {
					color = {channel(values[0]), channel(values[1]), channel(values[2]), 255}
				} else if name == "new" {
					color = {
						channel(values[0] * 255),
						channel(values[1] * 255),
						channel(values[2] * 255),
						255,
					}
				} else {
					h := (values[0] - math.floor(values[0])) * 6
					s, v := values[1], values[2]
					f := h - math.floor(h)
					p, q, t := v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
					rgb: [3]f32
					switch int(h) % 6 {
					case 0: rgb = {v, t, p}
					case 1: rgb = {q, v, p}
					case 2: rgb = {p, v, t}
					case 3: rgb = {p, q, v}
					case 4: rgb = {t, p, v}
					case: rgb = {v, p, q}
					}
					color = {channel(rgb.r * 255), channel(rgb.g * 255), channel(rgb.b * 255), 255}
				}
			case "fromHex":
				hex := strings.trim(strings.trim_space(arguments), "\"'")
				hex = strings.trim_prefix(hex, "#")
				if len(hex) != 6 {continue}
				number, ok := strconv.parse_u64_of_base(hex, 16)
				if !ok {continue}
				color = {u8(number >> 16), u8(number >> 8), u8(number), 255}
			case:
				continue
			}
			append(&state.swatches, Code_Swatch{position = start, color = color, finish = i + close + 2})
		}
		code_scan_literals(state, box.text)
	}
	offset := 0
	for len(state.links) < 1000 {
		found := strings.index(box.text[offset:], "://")
		if found < 0 {break}
		at := offset + found
		offset = at + 3
		start := at
		if strings.has_suffix(box.text[:at], "https") {
			start = at - 5
		} else if strings.has_suffix(box.text[:at], "http") || strings.has_suffix(box.text[:at], "file") {
			start = at - 4
		} else {continue}
		if text_box_is_word_at(box.text, start - 1) {continue}
		finish := at + 3
		for finish < len(box.text) && strings.index_byte(" \t\r\n<>'\"`{}|^()[]", box.text[finish]) < 0 {
			finish += 1
		}
		for finish > at + 3 && strings.index_byte(".,;:", box.text[finish - 1]) >= 0 {finish -= 1}
		if finish == at + 3 {continue}
		append(&state.links, Code_Range{start, finish})
		offset = finish
	}
}

code_indent_level :: proc(box: ^TextBox, line: int) -> int {
	start, finish := code_line_bounds(box, line)
	column := 0
	size := max(box.tab_size, 1)
	for i in start ..< finish {
		switch box.text[i] {
		case ' ':
			column += 1
		case '\t':
			column += size - column % size
		case:
			return column
		}
	}
	return -1
}

code_folds_ensure :: proc(box: ^TextBox) {
	state := &box.code
	if state.folds_ready && state.folds_revision == box.text_revision {return}
	state.folds_ready = true
	state.folds_revision = box.text_revision
	clear(&state.folds)
	text_box_line_index_ensure(box)
	Region :: struct {
		indent, end_above: int,
	}
	stack := make([dynamic]Region, 0, 32, context.temp_allocator)
	count := len(box.line_starts)
	append(&stack, Region{-1, count})
	for line := count - 1; line >= 0; line -= 1 {
		indent := code_indent_level(box, line)
		if indent < 0 {continue}
		previous := stack[len(stack) - 1]
		if previous.indent > indent {
			for previous.indent > indent {
				pop(&stack)
				previous = stack[len(stack) - 1]
			}
			finish := previous.end_above - 1
			if finish - line >= 1 {append(&state.folds, Code_Fold_Range{line, finish, indent})}
		}
		if stack[len(stack) - 1].indent == indent {
			stack[len(stack) - 1].end_above = line
		} else {
			append(&stack, Region{indent, line})
		}
	}
	slice.reverse(state.folds[:])
	for i := 0; i < len(state.collapsed); {
		found := false
		for fold in state.folds {if fold.start == state.collapsed[i] {found = true; break}}
		if found {i += 1} else {unordered_remove(&state.collapsed, i)}
	}
}

code_word_class :: proc(c: u8) -> int {
	if c == ' ' || c == '\t' {return 1}
	if strings.index_byte("`~!@#$%^&*()-=+[{]}\\|;:'\",.<>/?", c) >= 0 {return 2}
	return 0
}

code_word_at :: proc(box: ^TextBox, position: int) -> (start, finish: int, ok: bool) {
	start, finish = position, position
	for start > 0 && text_box_is_word_at(box.text, start - 1) {start -= 1}
	for text_box_is_word_at(box.text, finish) {finish += 1}
	return start, finish, finish > start
}

@(private = "file")
code_highlights_ensure :: proc(box: ^TextBox) {
	state := &box.code
	if state.highlight_ready &&
	   state.highlight_revision == box.text_revision &&
	   state.highlight_cursor == box.cursor_byte &&
	   state.highlight_anchor == box.selection_anchor {return}
	state.highlight_ready = true
	state.highlight_revision = box.text_revision
	state.highlight_cursor = box.cursor_byte
	state.highlight_anchor = box.selection_anchor
	clear(&state.word_ranges)
	clear(&state.selection_ranges)
	if state.find.focus != .None {return}
	a, b := text_box_cursor_bounds(text_box_primary_cursor(box))
	start, finish, ok := code_word_at(box, a)
	if ok && start <= a && b <= finish {
		word := box.text[start:finish]
		offset := 0
		for len(state.word_ranges) < 2000 {
			found := strings.index(box.text[offset:], word)
			if found < 0 {break}
			at := offset + found
			offset = at + len(word)
			if text_box_is_word_at(box.text, at - 1) || text_box_is_word_at(box.text, at + len(word)) {
				continue
			}
			append(&state.word_ranges, Code_Range{at, at + len(word)})
		}
	}
	if a == b || b - a > 200 {return}
	selected := box.text[a:b]
	if strings.contains(selected, "\n") || len(strings.trim_space(selected)) == 0 {return}
	for extra in box.extra_cursors {
		x, y := text_box_cursor_bounds(extra)
		if !strings.equal_fold(box.text[x:y], selected) {return}
	}
	offset := 0
	for len(state.selection_ranges) < 1000 {
		found := code_find_fold(box.text, selected, offset)
		if found < 0 {break}
		offset = found + len(selected)
		if found == a {continue}
		taken := false
		for extra in box.extra_cursors {
			x, _ := text_box_cursor_bounds(extra)
			if x == found {taken = true; break}
		}
		if !taken {append(&state.selection_ranges, Code_Range{found, found + len(selected)})}
	}
}

code_lower :: proc(c: u8) -> u8 {return c + 32 if c >= 'A' && c <= 'Z' else c}

code_find_fold :: proc(text, needle: string, from: int) -> int {
	if len(needle) == 0 {return -1}
	first := code_lower(needle[0])
	outer: for i := from; i + len(needle) <= len(text); i += 1 {
		if code_lower(text[i]) != first {continue}
		for j in 1 ..< len(needle) {
			if code_lower(text[i + j]) != code_lower(needle[j]) {continue outer}
		}
		return i
	}
	return -1
}

code_bracket_index_at :: proc(box: ^TextBox, position: int) -> int {
	brackets := box.code.set.brackets[:]
	low, high := 0, len(brackets)
	for low < high {
		mid := (low + high) / 2
		if brackets[mid].position < position {low = mid + 1} else {high = mid}
	}
	return low
}

code_match_bracket :: proc(
	box: ^TextBox,
	position: int,
	enclosing: bool,
) -> (
	first, second: int,
	ok: bool,
) {
	code_tokens_ensure(box)
	brackets := box.code.set.brackets[:]
	index := code_bracket_index_at(box, position)
	if index < len(brackets) &&
	   brackets[index].position == position &&
	   brackets[index].match >= 0 {
		return brackets[index].position, brackets[brackets[index].match].position, true
	}
	if index > 0 &&
	   brackets[index - 1].position == position - 1 &&
	   brackets[index - 1].match >= 0 {
		return brackets[index - 1].position, brackets[brackets[index - 1].match].position, true
	}
	if !enclosing {return -1, -1, false}
	i := index - 1
	for i >= 0 {
		bracket := brackets[i]
		if bracket.open {
			if bracket.match >= index {
				return bracket.position, brackets[bracket.match].position, true
			}
			i -= 1
		} else if bracket.match >= 0 {
			i = bracket.match - 1
		} else {
			i -= 1
		}
	}
	return -1, -1, false
}

code_active_guide :: proc(box: ^TextBox, line: int) -> (first, last, level: int) {
	count := len(box.line_starts)
	unit := max(box.tab_size, 1)
	up, down := true, true
	initial := 0
	for distance := 0; up || down; distance += 1 {
		above, below := line - distance, line + distance
		if distance > 1 && above < 0 {up = false}
		if distance > 1 && below >= count {down = false}
		if distance > 5000 {break}
		above_level, below_level := -1, -1
		if up && above >= 0 {above_level = code_guide_level(box, above, unit)}
		if down && below < count {below_level = code_guide_level(box, below, unit)}
		if distance == 0 {initial = above_level; continue}
		if distance == 1 {
			if below < count && below_level >= 0 && initial + 1 == below_level {
				up = false
				first, last, level = below, below, below_level
				continue
			}
			if above >= 0 && above_level >= 0 && above_level - 1 == initial {
				down = false
				first, last, level = above, above, above_level
				continue
			}
			first, last, level = line, line, initial
			if level == 0 {return}
		}
		if up {if above >= 0 && above_level >= level {first = above} else {up = false}}
		if down {if below < count && below_level >= level {last = below} else {down = false}}
	}
	return
}

code_guide_level :: proc(box: ^TextBox, line, unit: int) -> int {
	indent := code_indent_level(box, line)
	if indent >= 0 {return (indent + unit - 1) / unit}
	above, below := -1, -1
	for i := line - 1; i >= 0; i -= 1 {
		above = code_indent_level(box, i)
		if above >= 0 {break}
	}
	for i := line + 1; i < len(box.line_starts); i += 1 {
		below = code_indent_level(box, i)
		if below >= 0 {break}
	}
	if above < 0 || below < 0 {return 0}
	if above < below {return 1 + above / unit}
	if above == below {return (below + unit - 1) / unit}
	return 1 + below / unit
}

code_fill :: proc(surface: ^kineffi.KineSkiaSurface, x, y, width, height: f32, color: Code_Color) {
	if width <= 0 || height <= 0 || color.a == 0 {return}
	kineffi.Kine_Skia_Surface_DrawRect(
		surface, x, y, width, height, color.r, color.g, color.b, color.a, 0,
	)
}

code_clip :: proc(surface: ^kineffi.KineSkiaSurface, x, y, width, height: f32) {
	kineffi.Kine_Skia_Surface_ClipRect(surface, x, y, max(width, 0), max(height, 0))
}

code_faded :: proc(color: Code_Color, alpha: f32) -> Code_Color {
	return {color.r, color.g, color.b, u8(f32(color.a) * clamp(alpha, 0, 1) + 0.5)}
}

code_draw_text :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	text: cstring,
	x, baseline, size: f32,
	color: Code_Color,
) {
	if box.stored_typeface != nil {
		kineffi.Kine_Skia_Surface_DrawTextTypeface(
			surface, text, x, baseline, size, box.stored_typeface, color.r, color.g, color.b, color.a,
		)
	} else {
		kineffi.Kine_Skia_Surface_DrawText(
			surface, text, x, baseline, size, "", color.r, color.g, color.b, color.a,
		)
	}
}

@(private = "file")
code_token_color :: proc(theme: ^Code_Theme, token: Code_Token) -> Code_Color {
	if token.kind == .Bracket {return theme.brackets[token.depth % 3]}
	return theme.tokens[token.kind]
}

@(private = "file")
code_rules_ensure :: proc(box: ^TextBox) {
	box.code.rules = nil
	if box.code.language_set ||
	   (box.syntax_highlight_max_bytes > 0 && len(box.text) > box.syntax_highlight_max_bytes) {
		return
	}
	highlighter := syntax_highlighter_for_box(box)
	if highlighter == nil || !highlighter.enabled || len(highlighter.rules) == 0 {return}
	syntax_highlighter_ensure(highlighter, box.text)
	box.code.rules = highlighter
}

@(private = "file")
code_rule_color :: proc(box: ^TextBox, position: int) -> Code_Color {
	spans := box.code.rules.spans[:]
	low, high := 0, len(spans)
	for low < high {
		middle := (low + high) / 2
		if spans[middle].finish <= position {low = middle + 1} else {high = middle}
	}
	if low < len(spans) && spans[low].start <= position {
		r, g, b := guilib.colorToU8(spans[low].color3)
		return {r, g, b, 255}
	}
	return box.code.theme.foreground
}

@(private = "file")
draw_code_line :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	visual: Visual_Line,
	origin_x, top, baseline_offset, left, right: f32,
) {
	tokens := code_line_token_range(&box.code.set, visual.line)
	token := 0
	for token + 1 < len(tokens) && tokens[token + 1].start <= visual.start {token += 1}
	color := box.code.theme.foreground
	x := origin_x + visual.x
	column := 0
	swatch := swatch_lower_bound(box.code.swatches[:], visual.start)
	buffer: [128]u8
	i := visual.start
	for i < visual.finish {
		if x > right {break}
		for token < len(tokens) && tokens[token].start <= i {
			color = code_token_color(&box.code.theme, tokens[token])
			token += 1
		}
		if box.code.rules != nil {color = code_rule_color(box, i)}
		if swatch < len(box.code.swatches) && box.code.swatches[swatch].position == i {
			em := box.text_size
			size := em * 0.8
			sx, sy := x + em * 0.2, top + 1.52 + em * 0.1
			if box.code.swatches[swatch].kind != .Color {
				draw_value_icon(surface, box.code.swatches[swatch], sx, sy, size)
			} else {
				code_fill(surface, sx, sy, size, size, {238, 238, 238, 255})
				code_fill(surface, sx + 1, sy + 1, size - 2, size - 2, box.code.swatches[swatch].color)
			}
			x += em * CODE_SWATCH_ADVANCE_EM
			swatch += 1
		}
		if box.text[i] == '\t' {
			columns, width := code_tab_advance(box, column)
			column += columns
			x += width
			i += 1
			continue
		}
		next, width := code_cluster(box, i, visual.finish)
		if width > 0 && box.text[i] != ' ' && x + width >= left && next - i < len(buffer) {
			copy(buffer[:], box.text[i:next])
			buffer[next - i] = 0
			code_draw_text(
				box,
				surface,
				cstring(&buffer[0]),
				x,
				top + baseline_offset,
				box.text_size,
				color,
			)
		}
		x += width
		column += 1
		i = next
	}
	for link in box.code.links {
		if link.start >= visual.finish {break}
		if link.finish <= visual.start {continue}
		a, b := max(link.start, visual.start), min(link.finish, visual.finish)
		x1 := origin_x + visual.x + code_measure_range(box, visual.start, a)
		x2 := origin_x + visual.x + code_measure_range(box, visual.start, b)
		kind := code_token_kind_at(&box.code.set, box.line_starts[:], len(box.text), a + 1)
		code_fill(surface, x1, top + baseline_offset + 2, x2 - x1, 1, box.code.theme.tokens[kind])
	}
}

code_visual_x :: proc(box: ^TextBox, visual: Visual_Line, position: int) -> f32 {
	return visual.x + code_measure_range(box, visual.start, clamp(position, visual.start, visual.finish))
}

@(private = "file")
Selection_Row :: struct {
	index:       int,
	left, right: f32,
}

@(private = "file")
draw_corner :: proc(
	surface: ^kineffi.KineSkiaSurface,
	x, y, direction_x, direction_y: f32,
	color: Code_Color,
) {
	points: [22]f32
	points[0], points[1] = x, y
	for i in 0 ..= 9 {
		angle := f32(i) / 9 * math.PI * 0.5
		points[2 + i * 2] = x + direction_x * (3 - 3 * math.sin(angle))
		points[3 + i * 2] = y + direction_y * (3 - 3 * math.cos(angle))
	}
	kineffi.Kine_Skia_Surface_DrawPolygon(
		surface, &points[0], 11, 1, color.r, color.g, color.b, color.a, 0,
	)
}

@(private = "file")
draw_selection :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	lines: []Visual_Line,
	first, last: int,
	start, finish: int,
	origin_x, origin_y, line_height: f32,
	color: Code_Color,
) {
	rows := make([dynamic]Selection_Row, 0, 64, context.temp_allocator)
	begin := max(text_box_visual_index_at(lines, start), first - 1)
	for index := max(begin, 0); index < min(last + 1, len(lines)); index += 1 {
		line := lines[index]
		if line.start > finish {break}
		if line.finish < start {continue}
		left := code_visual_x(box, line, max(start, line.start))
		right := code_visual_x(box, line, min(finish, line.finish))
		next_same := index + 1 < len(lines) && lines[index + 1].line == line.line
		if finish > line.finish && !next_same {right += box.code.advances['n']}
		append(&rows, Selection_Row{index, left, right})
	}
	for row, i in rows {
		if row.index < first {continue}
		y := origin_y + f32(row.index) * line_height
		left, right := origin_x + row.left, origin_x + row.right
		if right <= left {continue}
		tl, tr, br, bl: f32 = 3, 3, 3, 3
		if i > 0 {
			previous := rows[i - 1]
			if previous.right > previous.left {
				if row.left == previous.left {
					tl = 0
				} else if row.left > previous.left && row.left < previous.right {
					tl = 0
					draw_corner(surface, left, y, -1, 1, color)
				}
				if row.right == previous.right {
					tr = 0
				} else if previous.left < row.right && row.right < previous.right {
					tr = 0
					draw_corner(surface, right, y, 1, 1, color)
				}
			}
		}
		if i + 1 < len(rows) {
			next := rows[i + 1]
			if next.right > next.left {
				if row.left == next.left {
					bl = 0
				} else if next.left < row.left && row.left < next.right {
					bl = 0
					draw_corner(surface, left, y + line_height, -1, -1, color)
				}
				if row.right == next.right {
					br = 0
				} else if next.left < row.right && row.right < next.right {
					br = 0
					draw_corner(surface, right, y + line_height, 1, -1, color)
				}
			}
		}
		if tl == 0 && tr == 0 && br == 0 && bl == 0 {
			code_fill(surface, left, y, right - left, line_height, color)
			continue
		}
		limit := min((right - left) * 0.5, 3)
		kineffi.Kine_Skia_Surface_DrawSquircleCorners(
			surface, left, y, right - left, line_height,
			min(tl, limit), min(tr, limit), min(br, limit), min(bl, limit),
			2, color.r, color.g, color.b, color.a, 0,
		)
	}
}

@(private = "file")
draw_range :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	lines: []Visual_Line,
	first, last: int,
	range: Code_Range,
	origin_x, origin_y, line_height: f32,
	color: Code_Color,
) {
	if range.finish < lines[first].start || range.start > lines[last - 1].finish {return}
	for index := max(text_box_visual_index_at(lines, range.start), first); index < last; index += 1 {
		line := lines[index]
		if line.start > range.finish {return}
		a, b := max(range.start, line.start), min(range.finish, line.finish)
		if b <= a {continue}
		x1, x2 := code_visual_x(box, line, a), code_visual_x(box, line, b)
		code_fill(surface, origin_x + x1, origin_y + f32(index) * line_height, x2 - x1, line_height, color)
	}
}

@(private = "file")
draw_squiggle :: proc(
	surface: ^kineffi.KineSkiaSurface,
	x1, x2, bottom: f32,
	color: Code_Color,
) {
	kineffi.Kine_Skia_Surface_Save(surface)
	defer kineffi.Kine_Skia_Surface_Restore(surface)
	top := bottom - 3
	code_clip(surface, x1, top, x2 - x1, 3)
	for x := x1; x < x2; x += 6 {
		a := [?]f32{x + 5.5, top, x + 2.5, top + 3, x + 1.1, top + 3, x + 4.1, top}
		b := [?]f32{x + 4, top, x + 6, top + 2, x + 6, top + 0.6, x + 5.4, top}
		c := [?]f32{x, top + 2, x + 1, top + 3, x + 2.4, top + 3, x, top + 0.6}
		kineffi.Kine_Skia_Surface_DrawPolygon(surface, &a[0], 4, 1, color.r, color.g, color.b, color.a, 0)
		kineffi.Kine_Skia_Surface_DrawPolygon(surface, &b[0], 4, 1, color.r, color.g, color.b, color.a, 0)
		kineffi.Kine_Skia_Surface_DrawPolygon(surface, &c[0], 4, 1, color.r, color.g, color.b, color.a, 0)
	}
}

code_scroll_to :: proc(box: ^TextBox, x, y: f32, immediate := false) {
	limit := code_max_scroll(code_layout(box))
	box.scroll_target_x = clamp(x, 0, limit.x)
	box.scroll_target_y = clamp(y, 0, limit.y)
	if immediate || !box.smooth_scrolling {
		box.scroll_x = box.scroll_target_x
		box.scroll_y = box.scroll_target_y
		box.code.scroll_goal = {box.scroll_x, box.scroll_y}
		box.code.scroll_time = 1
	}
	box.code.bar_timer = 0.5
	gui_invalidate_draw(&box.object)
}

@(private = "file")
minimum_scroll :: proc(view_start, view_end, box_start, box_end: f32) -> f32 {
	size := view_end - view_start
	if box_end - box_start < size {
		if box_start < view_start {return box_start}
		if box_end > view_end {return max(box_end - size, 0)}
		return view_start
	}
	return box_start
}

code_reveal_caret :: proc(box: ^TextBox, layout: Code_Layout) {
	lines := code_visual_lines(box)
	index := code_row_of(box, lines, box.cursor_byte)
	line_height := layout.line_height
	visible_lines := layout.height / line_height
	surrounding := min(visible_lines / 2, 5)
	top := f32(index) * line_height - surrounding * line_height + box.code.suggest_space_top
	bottom :=
		f32(index + 1) * line_height + max(surrounding - 1, 0) * line_height + line_height
	bottom += box.code.suggest_space_top
	if box.drag_selecting || box.code.drag != .None || box.code.minimal_reveal {
		top = f32(index) * line_height + box.code.suggest_space_top
		bottom = top + line_height
	}
	target_y := box.scroll_target_y
	if bottom - top <= layout.height {
		target_y = minimum_scroll(target_y, target_y + layout.height, top, bottom)
	} else {
		target_y = max(top, 0)
	}
	code_scroll_to(box, box.scroll_target_x, target_y)
	target_y = box.scroll_target_y
	line := lines[index]
	box.code.max_width = max(box.code.max_width, code_visual_x(box, line, line.finish))
	x := code_visual_x(box, line, box.cursor_byte)
	left, right := max(x - 30, 0), x + 15
	target_x := minimum_scroll(
		box.scroll_target_x,
		box.scroll_target_x + layout.text_width,
		left,
		right,
	)
	if box.wrap {target_x = 0}
	code_scroll_to(box, target_x, target_y)
}

code_reveal_center :: proc(box: ^TextBox, position: int, only_outside: bool) {
	layout := code_layout(box)
	lines := code_visual_lines(box)
	index := text_box_visual_index_at(lines, position)
	top := f32(index) * layout.line_height + box.code.suggest_space_top
	if only_outside &&
	   top >= box.scroll_target_y &&
	   top + layout.line_height <= box.scroll_target_y + layout.height {
		return
	}
	code_scroll_to(
		box,
		box.scroll_target_x,
		top + layout.line_height * 0.5 - layout.height * 0.5,
	)
}

code_animate_scroll :: proc(box: ^TextBox, dt: f32) -> bool {
	state := &box.code
	goal := [2]f32{box.scroll_target_x, box.scroll_target_y}
	if !box.smooth_scrolling {
		moved := box.scroll_x != goal.x || box.scroll_y != goal.y
		box.scroll_x, box.scroll_y = goal.x, goal.y
		state.scroll_goal = goal
		return moved
	}
	if state.scroll_goal != goal {
		state.scroll_goal = goal
		state.scroll_from = {box.scroll_x, box.scroll_y}
		state.scroll_time = 0
		if box.scroll_x != goal.x || box.scroll_y != goal.y {state.bar_timer = 0.5}
	}
	if box.scroll_x == goal.x && box.scroll_y == goal.y {return false}
	state.scroll_time = min(state.scroll_time + dt / 0.125, 1)
	t := 1 - state.scroll_time
	eased := 1 - t * t * t
	box.scroll_x = state.scroll_from.x + (goal.x - state.scroll_from.x) * eased
	box.scroll_y = state.scroll_from.y + (goal.y - state.scroll_from.y) * eased
	if state.scroll_time >= 1 {box.scroll_x, box.scroll_y = goal.x, goal.y}
	return true
}

Code_Slider :: struct {
	needed:         bool,
	position, size: f32,
	ratio:          f32,
}

code_slider :: proc(track, visible, total, scroll: f32) -> (slider: Code_Slider) {
	if total <= visible || total <= 0 {return}
	slider.needed = true
	slider.size = math.floor(max(20, math.floor(visible * track / total)) + 0.5)
	slider.ratio = (track - slider.size) / (total - visible)
	slider.position = math.floor(scroll * slider.ratio + 0.5)
	return
}

code_sliders :: proc(box: ^TextBox, layout: Code_Layout) -> (vertical, horizontal: Code_Slider) {
	if layout.bar_width <= 0 {return}
	vertical = code_slider(layout.height, layout.height, layout.scroll_height, box.scroll_y)
	horizontal = code_slider(
		layout.text_width,
		layout.content_width,
		layout.scroll_width,
		box.scroll_x,
	)
	return
}

code_minimap_layout :: proc(box: ^TextBox, layout: Code_Layout) -> Code_Minimap_Layout {
	lines := len(code_visual_lines(box))
	scale := code_minimap_scale(layout.dpr)
	ratio := layout.dpr if layout.dpr <= 2 else f32(scale)
	row := f32(2 * scale)
	fitting := int(math.floor(math.floor(layout.height * ratio) / row))
	result: Code_Minimap_Layout
	result.valid = true
	result.scroll_top, result.scroll_height = box.scroll_y, layout.scroll_height
	result.slider_height = math.floor(layout.height / layout.line_height * row / ratio)
	maximum := max(0, f32(lines) * row / ratio - result.slider_height)
	maximum = min(layout.height - result.slider_height, maximum)
	if layout.scroll_height > layout.height {
		result.ratio = maximum / (layout.scroll_height - layout.height)
	}
	slider := box.scroll_y * result.ratio
	if fitting >= lines {
		result.slider_needed = maximum > 0
		result.slider_top = slider
		result.last = lines
		return result
	}
	view_first := int(box.scroll_y / layout.line_height) + 1
	first := max(1, int(math.floor(f32(view_first) - slider * ratio / row)))
	previous := box.code.minimap
	if previous.valid && previous.scroll_height == layout.scroll_height {
		if previous.scroll_top > box.scroll_y {first = min(first, previous.first + 1)}
		if previous.scroll_top < box.scroll_y {first = max(first, previous.first + 1)}
	}
	last := min(lines, first + fitting - 1)
	fraction := box.scroll_y / layout.line_height - math.floor(box.scroll_y / layout.line_height)
	result.slider_needed = true
	result.slider_top = (f32(view_first - first) + fraction) * row / ratio
	result.first = first - 1
	result.last = last
	return result
}

@(private = "file")
render_minimap_pixels :: proc(box: ^TextBox, layout: Code_Layout, map_layout: Code_Minimap_Layout) {
	state := &box.code
	scale := code_minimap_scale(layout.dpr)
	ratio := layout.dpr if layout.dpr <= 2 else f32(scale)
	width := int(math.floor(layout.minimap_width * ratio))
	height := int(math.floor(layout.height * ratio))
	if width <= 0 || height <= 0 {return}
	if state.minimap_drawn &&
	   state.minimap_size == {width, height} &&
	   state.minimap_first == map_layout.first &&
	   state.minimap_revision == box.text_revision &&
	   state.minimap_visual == state.visual_revision &&
	   state.minimap_theme == state.theme_revision {return}
	state.minimap_drawn = true
	state.minimap_size = {width, height}
	state.minimap_first = map_layout.first
	state.minimap_revision = box.text_revision
	state.minimap_visual = state.visual_revision
	state.minimap_theme = state.theme_revision
	resize(&state.minimap_pixels, width * height * 4)
	background := state.theme.minimap_background
	for i in 0 ..< width * height {
		state.minimap_pixels[i * 4] = background.r
		state.minimap_pixels[i * 4 + 1] = background.g
		state.minimap_pixels[i * 4 + 2] = background.b
		state.minimap_pixels[i * 4 + 3] = 255
	}
	glyphs := CODE_MINIMAP_GLYPHS_2X[:] if scale == 2 else CODE_MINIMAP_GLYPHS_1X[:]
	intensity: f32 = 0.8
	if state.theme.light {intensity = 50.0 / 60.0}
	lines := code_visual_lines(box)
	for index in map_layout.first ..< map_layout.last {
		y := (index - map_layout.first) * 2 * scale
		if y + 2 * scale > height {break}
		line := lines[index]
		tokens := code_line_token_range(&state.set, line.line)
		token := 0
		color := state.theme.foreground
		column := int(line.x / max(state.advances[' '], 1))
		i := line.start
		for i < line.finish {
			x := 8 + column * scale
			if x + scale > width {break}
			for token < len(tokens) && tokens[token].start <= i {
				color = state.theme.tokens[tokens[token].kind]
				if tokens[token].kind == .Bracket || tokens[token].kind == .Bracket_Unexpected {
					color = state.theme.foreground
				}
				token += 1
			}
			c := box.text[i]
			if c == '\t' {
				columns, _ := code_tab_advance(box, column)
				column += columns
				i += 1
				continue
			}
			if c == ' ' {column += 1; i += 1; continue}
			glyph := int(c) - 32
			next := i + 1
			repeat := 1
			if c >= 0x80 {
				value, size := decode_rune(box.text, i)
				next = i + size
				glyph = (int(value) - 32) % 96 if scale <= 2 else 95
				if value >= 0x2e80 {repeat = 2}
			} else if c < 32 || c > 126 {glyph = 95}
			for _ in 0 ..< repeat {
				x = 8 + column * scale
				if x + scale > width {break}
				for gy in 0 ..< 2 * scale {
					for gx in 0 ..< scale {
						level :=
							math.floor(f32(glyphs[(glyph * 2 * scale + gy) * scale + gx]) * intensity) /
							255
						at := ((y + gy) * width + x + gx) * 4
						for part in 0 ..< 3 {
							base := f32(background[part])
							state.minimap_pixels[at + part] = u8(
								base + (f32(color[part]) - base) * level + 0.5,
							)
						}
					}
				}
				column += 1
			}
			i = next
		}
	}
}

@(private = "file")
minimap_row :: proc(
	surface: ^kineffi.KineSkiaSurface,
	layout: Code_Layout,
	map_layout: Code_Minimap_Layout,
	index: int,
	x1, x2: f32,
	color: Code_Color,
) {
	if index < map_layout.first || index >= map_layout.last {return}
	scale := code_minimap_scale(layout.dpr)
	ratio := layout.dpr if layout.dpr <= 2 else f32(scale)
	row := f32(2 * scale) / ratio
	code_fill(surface, x1, f32(index - map_layout.first) * row, x2 - x1, row, color)
}

@(private = "file")
draw_minimap :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	layout: Code_Layout,
	lines: []Visual_Line,
) {
	state := &box.code
	map_layout := code_minimap_layout(box, layout)
	state.minimap = map_layout
	render_minimap_pixels(box, layout, map_layout)
	left, width := layout.minimap_left, layout.minimap_width
	code_fill(surface, left, 0, width, layout.height, state.theme.minimap_background)
	scale := code_minimap_scale(layout.dpr)
	ratio := layout.dpr if layout.dpr <= 2 else f32(scale)
	if state.minimap_drawn && len(state.minimap_pixels) > 0 {
		kineffi.Kine_Skia_Surface_DrawPixels(
			surface,
			raw_data(state.minimap_pixels),
			i32(state.minimap_size.x),
			i32(state.minimap_size.y),
			u32(state.minimap_size.x * 4),
			left,
			0,
			f32(state.minimap_size.x) / ratio,
			f32(state.minimap_size.y) / ratio,
			0,
			255,
		)
	}
	kineffi.Kine_Skia_Surface_Save(surface)
	code_clip(surface, left, 0, width, layout.height)
	text_left := left + 8 / ratio
	character := f32(scale) / ratio
	marks :: proc(
		box: ^TextBox,
		surface: ^kineffi.KineSkiaSurface,
		layout: Code_Layout,
		map_layout: Code_Minimap_Layout,
		lines: []Visual_Line,
		range: Code_Range,
		text_left, character: f32,
		color: Code_Color,
		inline_only: bool,
		extend: bool,
	) {
		if range.finish < lines[map_layout.first].start {return}
		if range.start > lines[map_layout.last - 1].finish {return}
		for index := max(text_box_visual_index_at(lines, range.start), map_layout.first);
		    index < map_layout.last;
		    index += 1 {
			line := lines[index]
			if line.start > range.finish {break}
			space := max(box.code.advances[' '], 1)
			x1 := code_visual_x(box, line, max(range.start, line.start)) / space * character
			x2 := code_visual_x(box, line, min(range.finish, line.finish)) / space * character
			if !inline_only {
				minimap_row(
					surface, layout, map_layout, index, text_left,
					layout.minimap_left + layout.minimap_width, code_faded(color, 0.5),
				)
			}
			if x2 > x1 {
				minimap_row(surface, layout, map_layout, index, text_left + x1, text_left + x2, color)
			}
		}
	}
	if map_layout.last > map_layout.first {
		a, b := text_box_cursor_bounds(text_box_primary_cursor(box))
		if a != b {
			marks(box, surface, layout, map_layout, lines, {a, b}, text_left, character, state.theme.minimap_selection, false, true)
		}
		for extra in box.extra_cursors {
			x, y := text_box_cursor_bounds(extra)
			if x != y {
				marks(box, surface, layout, map_layout, lines, {x, y}, text_left, character, state.theme.minimap_selection, false, true)
			}
		}
		for range in state.word_ranges {
			marks(box, surface, layout, map_layout, lines, range, text_left, character, state.theme.selection_highlight, false, false)
		}
		for range in state.find_matches {
			marks(box, surface, layout, map_layout, lines, range, text_left, character, state.theme.minimap_find, false, false)
		}
		for diagnostic in box.diagnostics {
			start, finish := text_box_diagnostic_span(box, diagnostic)
			color := state.theme.minimap_warning if diagnostic.warning else state.theme.minimap_error
			marks(box, surface, layout, map_layout, lines, {start, finish}, text_left, character, color, false, false)
		}
	}
	kineffi.Kine_Skia_Surface_Restore(surface)
	if map_layout.slider_needed && state.minimap_alpha > 0.001 {
		color := state.theme.slider
		if state.drag == .Minimap_Slider {
			color = state.theme.slider_active
		} else if state.hovered &&
		   state.pointer.x >= left &&
		   state.pointer.x < left + width &&
		   state.pointer.y >= map_layout.slider_top &&
		   state.pointer.y < map_layout.slider_top + map_layout.slider_height {
			color = state.theme.slider_hover
		}
		code_fill(
			surface,
			left,
			map_layout.slider_top,
			width,
			map_layout.slider_height,
			code_faded(color, state.minimap_alpha * 0.5),
		)
	}
}

@(private = "file")
draw_overview :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	layout: Code_Layout,
	lines: []Visual_Line,
) {
	state := &box.code
	if layout.overview_width <= 0 {return}
	unit := 1 / layout.dpr
	left := layout.bar_left
	total := max(layout.scroll_height, 1)
	Pending :: struct {
		y1, y2, x, width: f32,
		color:            Code_Color,
		used:             bool,
	}
	flush :: proc(surface: ^kineffi.KineSkiaSurface, pending: ^Pending) {
		if pending.used {
			code_fill(surface, pending.x, pending.y1, pending.width, pending.y2 - pending.y1, pending.color)
		}
		pending.used = false
	}
	mark :: proc(
		surface: ^kineffi.KineSkiaSurface,
		layout: Code_Layout,
		lines: []Visual_Line,
		pending: ^Pending,
		start, finish: int,
		x, width, total: f32,
		color: Code_Color,
	) {
		ratio := layout.height / max(layout.height, total) * layout.dpr
		space := layout.space_top
		height := math.floor(layout.height * layout.dpr)
		minimum := math.floor(6 * layout.dpr)
		first := text_box_visual_index_at(lines, start)
		last := text_box_visual_index_at(lines, finish)
		y1 := math.floor((f32(first) * layout.line_height + space) * ratio)
		y2 := math.floor((f32(last + 1) * layout.line_height + space) * ratio)
		if y2 - y1 < minimum {
			center := math.floor((y1 + y2) * 0.5)
			half := math.floor(minimum * 0.5)
			center = clamp(center, half, height - half)
			y1, y2 = center - half, center + half
		}
		y1 /= layout.dpr
		y2 /= layout.dpr
		if pending.used && pending.color == color && y1 <= pending.y2 {
			pending.y2 = max(pending.y2, y2)
			return
		}
		flush(surface, pending)
		pending^ = {y1, y2, x, width, color, true}
	}
	pending: Pending
	lane := math.floor((layout.overview_width - unit) * 0.5 * layout.dpr) / layout.dpr
	first_lane := left + unit
	second_lane := first_lane + lane
	second_width := layout.overview_width - unit - lane
	for range in state.word_ranges {
		mark(surface, layout, lines, &pending, range.start, range.finish, first_lane, lane, total, state.theme.overview_word)
	}
	flush(surface, &pending)
	for range in state.find_matches {
		mark(surface, layout, lines, &pending, range.start, range.finish, first_lane, lane, total, state.theme.overview_find)
	}
	flush(surface, &pending)
	for diagnostic in box.diagnostics {
		start, finish := text_box_diagnostic_span(box, diagnostic)
		color := state.theme.overview_warning if diagnostic.warning else state.theme.overview_error
		mark(surface, layout, lines, &pending, start, finish, second_lane, second_width, total, color)
	}
	flush(surface, &pending)
	cursor_mark :: proc(
		box: ^TextBox,
		surface: ^kineffi.KineSkiaSurface,
		layout: Code_Layout,
		lines: []Visual_Line,
		position: int,
		total: f32,
	) {
		ratio := layout.height / max(layout.height, total)
		index := text_box_visual_index_at(lines, position)
		half := math.floor(layout.dpr) / layout.dpr
		y := math.floor(f32(index) * layout.line_height * ratio * layout.dpr) / layout.dpr
		y = clamp(y, half, layout.height - half)
		code_fill(surface, layout.bar_left, y - half, layout.overview_width, 2 * half, box.code.theme.overview_cursor)
	}
	cursor_mark(box, surface, layout, lines, box.cursor_byte, total)
	for extra in box.extra_cursors {cursor_mark(box, surface, layout, lines, extra.cursor, total)}
	code_fill(surface, left, 0, unit, layout.height, code_faded(state.theme.overview_border, 0.5))
	code_fill(surface, left, 0, layout.overview_width, unit, code_faded(state.theme.overview_border, 0.5))
}

Code_Sticky_Line :: struct {
	line: int,
	y:    f32,
}

code_sticky_lines :: proc(
	box: ^TextBox,
	layout: Code_Layout,
) -> (
	lines: [dynamic]Code_Sticky_Line,
	height: f32,
) {
	lines = make([dynamic]Code_Sticky_Line, 0, 5, context.temp_allocator)
	if box.scroll_y <= box.code.suggest_space_top {return}
	scroll_y := box.scroll_y - box.code.suggest_space_top
	visual := code_visual_lines(box)
	line_height := layout.line_height
	limit := min(5, int(layout.height * 0.25 / line_height))
	after := -1
	for fold in box.code.folds {
		if len(lines) >= limit {break}
		if fold.start <= after {continue}
		start, _ := code_line_bounds(box, fold.start)
		end, _ := code_line_bounds(box, fold.finish)
		first := text_box_visual_index_at(visual, start)
		if visual[first].line != fold.start {continue}
		top := f32(first) * line_height - scroll_y
		element_top := f32(len(lines)) * line_height
		if top >= element_top {break}
		bottom := f32(text_box_visual_index_at(visual, end) + 1) * line_height - scroll_y
		if element_top > bottom {continue}
		y := element_top
		if element_top + line_height > bottom {y = bottom - line_height}
		append(&lines, Code_Sticky_Line{fold.start, y})
		after = fold.start
		height = y + line_height
	}
	return
}

@(private = "file")
draw_sticky :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	layout: Code_Layout,
	baseline: f32,
) {
	sticky, height := code_sticky_lines(box, layout)
	if len(sticky) == 0 || height <= 0 {return}
	state := &box.code
	right := layout.minimap_left
	kineffi.Kine_Skia_Surface_Save(surface)
	defer kineffi.Kine_Skia_Surface_Restore(surface)
	code_clip(surface, 0, 0, right, height + 4)
	for step in 0 ..< 4 {
		alpha := (1 - (f32(step) + 0.5) / 4)
		code_fill(surface, 2, height + f32(step), right - 4, 1, code_faded(state.theme.shadow, alpha * alpha))
	}
	r, g, b := guilib.colorToU8(box.bg_color)
	#reverse for item in sticky {
		over :=
			state.hovered &&
			state.drag == .None &&
			state.pointer.x < right &&
			state.pointer.y >= item.y &&
			state.pointer.y < item.y + layout.line_height
		background := Code_Color{r, g, b, 255}
		if over {background = state.theme.sticky_hover}
		code_fill(surface, 0, item.y, right, layout.line_height, background)
		draw_line_number(box, surface, layout, item.line, item.y + baseline, item.line == code_line_of(box, box.cursor_byte))
		start, finish := code_line_bounds(box, item.line)
		kineffi.Kine_Skia_Surface_Save(surface)
		code_clip(surface, layout.content_left, item.y, right - layout.content_left, layout.line_height)
		draw_code_line(
			box,
			surface,
			Visual_Line{start = start, finish = finish, line = item.line},
			layout.content_left - box.scroll_x,
			item.y,
			baseline,
			layout.content_left,
			right,
		)
		kineffi.Kine_Skia_Surface_Restore(surface)
	}
}

@(private = "file")
draw_line_number :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	layout: Code_Layout,
	line: int,
	baseline: f32,
	active: bool,
) {
	if !box.show_line_numbers {return}
	number := line + 1
	if box.relative_line_numbers && !active {
		number = abs(line - code_line_of(box, box.cursor_byte))
	}
	digits: [24]u8
	text := strconv.write_int(digits[:], i64(number), 10)
	color := box.code.theme.line_number_active if active else box.code.theme.line_number
	if line == len(box.line_starts) - 1 && line > 0 && box.line_starts[line] == len(box.text) {
		if !active {color = code_faded(color, 0.4)}
	}
	x := layout.number_left + layout.number_width - f32(len(text)) * layout.digit_width
	for i in 0 ..< len(text) {
		buffer := [2]u8{text[i], 0}
		code_draw_text(box, surface, cstring(&buffer[0]), x, baseline, box.text_size, color)
		x += layout.digit_width
	}
}

code_baseline :: proc(box: ^TextBox, line_height: f32) -> f32 {
	ascent := box.text_size * 1.02
	height := box.text_size * 1.32
	if box.stored_typeface != nil {
		ascent = abs(kineffi.Kine_Skia_Typeface_GetAscent(box.stored_typeface, box.text_size))
		height = kineffi.Kine_Skia_Typeface_GetLineHeight(box.stored_typeface, box.text_size)
	}
	dpr := max(sdl3.UI_Scale, 0.5)
	return math.floor(((line_height - height) * 0.5 + ascent) * dpr + 0.5) / dpr
}

@(private = "file")
draw_value_icon :: proc(
	surface: ^kineffi.KineSkiaSurface,
	swatch: Code_Swatch,
	x, y, size: f32,
) {
	stroke := max(size * 0.13, 1.25)
	thin := max(size * 0.09, 1)
	Point :: [2]f32
	path :: proc(
		surface: ^kineffi.KineSkiaSurface,
		x, y, size, stroke: f32,
		points: []Point,
		color: [3]u8,
	) {
		for index in 1 ..< len(points) {
			a, b := points[index - 1], points[index]
			kineffi.Kine_Skia_Surface_DrawLine(
				surface,
				x + a.x * size,
				y + a.y * size,
				x + b.x * size,
				y + b.y * size,
				stroke,
				color.r,
				color.g,
				color.b,
				255,
			)
		}
	}
	red, green, blue, frame := [3]u8{244, 92, 86}, [3]u8{115, 192, 101}, [3]u8{82, 139, 245}, [3]u8{150, 155, 165}
	switch swatch.kind {
	case .Color:
	case .CFrame, .Vector3:
		path(surface, x, y, size, stroke, {{0.5, 0.58}, {0.96, 0.88}}, red)
		path(surface, x, y, size, stroke, {{0.5, 0.58}, {0.04, 0.88}}, blue)
		path(surface, x, y, size, stroke, {{0.5, 0.58}, {0.5, 0.04}}, green)
		kineffi.Kine_Skia_Surface_DrawCircle(
			surface,
			x + size * 0.5,
			y + size * 0.58,
			stroke * 0.9,
			238,
			238,
			238,
			255,
			0,
		)
	case .ColorSequence:
		code_fill(surface, x, y, size, size, {238, 238, 238, 255})
		STRIPS :: 6
		for index in 0 ..< STRIPS {
			alpha := f32(index) / (STRIPS - 1)
			mix :: proc(a, b: u8, alpha: f32) -> u8 {return u8(f32(a) + (f32(b) - f32(a)) * alpha)}
			code_fill(
				surface,
				x + 1 + (size - 2) * f32(index) / STRIPS,
				y + 1,
				(size - 2) / STRIPS,
				size - 2,
				{
					mix(swatch.color.r, swatch.last.r, alpha),
					mix(swatch.color.g, swatch.last.g, alpha),
					mix(swatch.color.b, swatch.last.b, alpha),
					255,
				},
			)
		}
	case .NumberSequence:
		path(surface, x, y, size, thin, {{0.04, 0.04}, {0.04, 0.96}, {0.96, 0.96}}, frame)
		path(surface, x, y, size, stroke, {{0.12, 0.8}, {0.4, 0.3}, {0.65, 0.6}, {0.94, 0.14}}, red)
	case .TweenInfo:
		path(surface, x, y, size, thin, {{0.04, 0.04}, {0.04, 0.96}, {0.96, 0.96}}, frame)
		path(
			surface,
			x,
			y,
			size,
			stroke,
			{{0.12, 0.88}, {0.38, 0.82}, {0.5, 0.52}, {0.62, 0.22}, {0.94, 0.12}},
			blue,
		)
	case .Ray:
		path(surface, x, y, size, stroke, {{0.1, 0.9}, {0.9, 0.1}}, red)
		path(surface, x, y, size, stroke, {{0.45, 0.1}, {0.9, 0.1}, {0.9, 0.55}}, red)
	case .Region3:
		path(
			surface,
			x,
			y,
			size,
			thin,
			{{0.04, 0.32}, {0.68, 0.32}, {0.68, 0.96}, {0.04, 0.96}, {0.04, 0.32}, {0.32, 0.04}, {0.96, 0.04}, {0.96, 0.68}, {0.68, 0.96}},
			green,
		)
		path(surface, x, y, size, thin, {{0.68, 0.32}, {0.96, 0.04}}, green)
	case .Font:
		path(surface, x, y, size, stroke, {{0.1, 0.95}, {0.5, 0.06}, {0.9, 0.95}}, blue)
		path(surface, x, y, size, thin, {{0.25, 0.64}, {0.75, 0.64}}, blue)
	case .Asset:
		path(surface, x, y, size, thin, {{0.04, 0.1}, {0.96, 0.1}, {0.96, 0.9}, {0.04, 0.9}, {0.04, 0.1}}, frame)
		path(surface, x, y, size, thin, {{0.12, 0.8}, {0.4, 0.45}, {0.58, 0.66}, {0.72, 0.52}, {0.9, 0.8}}, green)
		kineffi.Kine_Skia_Surface_DrawCircle(surface, x + size * 0.7, y + size * 0.32, thin, 235, 190, 80, 255, 0)
	}
}

@(private = "file")
draw_whitespace_mark :: proc(
	box: ^TextBox,
	surface: ^kineffi.KineSkiaSurface,
	tab: bool,
	x, middle, width: f32,
) {
	color := box.code.theme.whitespace
	em := box.text_size
	if !tab {
		kineffi.Kine_Skia_Surface_DrawCircle(
			surface, x + width * 0.5, middle, max(em * 0.065, 0.75), color.r, color.g, color.b, color.a, 0,
		)
		return
	}
	stroke := max(em / 14, 1)
	left := x + em * 0.08
	right := x + min(em * 0.6, width - em * 0.08)
	if right <= left {return}
	head := min(em * 0.17, (right - left) * 0.5)
	y := math.floor(middle) + 0.5
	kineffi.Kine_Skia_Surface_DrawLine(surface, left, y, right, y, stroke, color.r, color.g, color.b, color.a)
	kineffi.Kine_Skia_Surface_DrawLine(surface, right - head, y - head, right, y, stroke, color.r, color.g, color.b, color.a)
	kineffi.Kine_Skia_Surface_DrawLine(surface, right - head, y + head, right, y, stroke, color.r, color.g, color.b, color.a)
}

@(private = "file")
css_ease :: proc(progress: f32) -> f32 {
	bezier :: proc(t, a, b: f32) -> f32 {
		u := 1 - t
		return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
	}
	if progress <= 0 {return 0}
	if progress >= 1 {return 1}
	low, high: f32 = 0, 1
	for _ in 0 ..< 14 {
		middle := (low + high) * 0.5
		if bezier(middle, 0.25, 0.25) < progress {low = middle} else {high = middle}
	}
	return bezier((low + high) * 0.5, 0.1, 1)
}

code_caret_opacity :: proc(box: ^TextBox) -> f32 {
	if !box.smooth_caret {return 1 if box.caret_timer < 0.5 else 0}
	phase := box.caret_timer * 2
	if phase > 1 {phase = 2 - phase}
	t := clamp((phase - 0.2) / 0.4, 0, 1)
	return 1 - t * t * (3 - 2 * t)
}

code_animate_carets :: proc(box: ^TextBox, lines: []Visual_Line, line_height, dt: f32) {
	carets := &box.code.carets
	previous := len(carets) if box.smooth_caret && box.caret_visual_valid else 0
	resize(carets, len(box.extra_cursors) + 1)
	for &caret, i in carets {
		position := box.cursor_byte if i == 0 else box.extra_cursors[i - 1].cursor
		row := code_row_of(box, lines, position)
		goal := [2]f32{code_visual_x(box, lines[row], position), f32(row) * line_height}
		if i >= previous {
			caret = {from = goal, position = goal, goal = goal, time = 1}
			continue
		}
		if caret.goal != goal {
			caret.from = caret.position
			caret.goal = goal
			caret.time = 0
		}
		if caret.time >= 1 {continue}
		caret.time = min(caret.time + dt / CODE_CARET_MOVE_SECONDS, 1)
		caret.position = caret.from + (goal - caret.from) * css_ease(caret.time)
		if caret.time >= 1 {caret.position = goal}
	}
	box.caret_visual_valid = true
}

code_render :: proc(box: ^TextBox, rect: guilib.Rect, ctx: ^Class_Step_Context, dt: f32) {
	surface := ctx.renderer.SkiaSurface
	state := &box.code
	code_editor_used = true
	if rect.width <= 0 || rect.height <= 0 {return}
	code_theme_ensure(box)
	code_rules_ensure(box)
	code_tokens_ensure(box)
	lines := code_visual_lines(box)
	layout := code_layout(box)
	if box.caret_needs_scroll {
		if box.focused {code_reveal_caret(box, layout)}
		box.caret_needs_scroll = false
		state.minimal_reveal = false
	}
	code_drag_tick(box, dt)
	code_find_update(box)
	limit := code_max_scroll(layout)
	box.scroll_target_x = clamp(box.scroll_target_x, 0, limit.x)
	box.scroll_target_y = clamp(box.scroll_target_y, 0, limit.y)
	animating := code_animate_scroll(box, dt)
	if box.focused {
		box.caret_timer += dt
		for box.caret_timer >= 1 {box.caret_timer -= 1}
	}
	state.bar_timer = max(state.bar_timer - dt, 0)
	bar_goal: f32 = 0
	if state.hovered ||
	   state.drag == .Vertical_Slider ||
	   state.drag == .Horizontal_Slider ||
	   state.bar_timer > 0 {bar_goal = 1}
	approach :: proc(value, goal, dt: f32) -> f32 {
		if value < goal {return min(value + dt / 0.1, goal)}
		return max(value - dt / 0.8, goal)
	}
	state.bar_alpha = approach(state.bar_alpha, bar_goal, dt)
	over_minimap :=
		state.hovered &&
		state.pointer.x >= layout.minimap_left &&
		state.pointer.x < layout.minimap_left + layout.minimap_width
	map_goal: f32 = 1 if over_minimap || state.drag == .Minimap_Slider else 0
	if state.minimap_alpha < map_goal {
		state.minimap_alpha = min(state.minimap_alpha + dt / 0.1, map_goal)
	} else {
		state.minimap_alpha = max(state.minimap_alpha - dt / 0.1, map_goal)
	}
	ctx.gui_dynamic =
		ctx.gui_dynamic ||
		animating ||
		state.bar_timer > 0 ||
		state.bar_alpha != bar_goal ||
		state.minimap_alpha != map_goal
	code_highlights_ensure(box)

	line_height := layout.line_height
	scroll_x := math.floor(box.scroll_x * layout.dpr + 0.5) / layout.dpr
	scroll_y := math.floor(box.scroll_y * layout.dpr + 0.5) / layout.dpr
	scroll_y -= state.suggest_space_top
	baseline := code_baseline(box, line_height)
	first := clamp(int(max(scroll_y, 0) / line_height), 0, len(lines) - 1)
	last := clamp(int((scroll_y + rect.height) / line_height) + 1, first + 1, len(lines))
	origin_x := layout.content_left - scroll_x
	origin_y := -scroll_y
	if !box.wrap {
		widest: f32
		for index in first ..< last {
			widest = max(widest, code_visual_x(box, lines[index], lines[index].finish))
		}
		if first == 0 && last == len(lines) {state.max_width = 0}
		if widest > state.max_width {
			state.max_width = widest
			layout = code_layout(box)
		}
	}
	caret_line := code_row_of(box, lines, box.cursor_byte)
	box.caret_screen_position = datatypes.Vector2 {
		rect.x + origin_x + code_visual_x(box, lines[caret_line], box.cursor_byte),
		rect.y + origin_y + f32(caret_line) * line_height,
	}

	guilib.save(surface)
	defer guilib.restore(surface)
	guilib.clipRect(surface, rect)
	kineffi.Kine_Skia_Surface_Translate(surface, rect.x, rect.y)

	for index in first ..< last {
		if lines[index].chunk {continue}
		line := lines[index].line
		active := line == code_line_of(box, box.cursor_byte)
		draw_line_number(box, surface, layout, line, origin_y + f32(index) * line_height + baseline, active)
	}

	guilib.save(surface)
	code_clip(surface, layout.content_left, 0, rect.width - layout.content_left, rect.height)
	selected := box.cursor_byte != box.selection_anchor
	for extra in box.extra_cursors {selected = selected || extra.cursor != extra.anchor}
	if box.highlight_current_line && !selected {
		highlight_line :: proc(
			box: ^TextBox,
			surface: ^kineffi.KineSkiaSurface,
			lines: []Visual_Line,
			position: int,
			layout: Code_Layout,
			origin_y: f32,
		) {
			index := text_box_visual_index_at(lines, position)
			for index > 0 && lines[index].chunk {index -= 1}
			line := lines[index].line
			for ; index < len(lines) && lines[index].line == line; index += 1 {
				code_fill(
					surface,
					layout.content_left,
					origin_y + f32(index) * layout.line_height,
					layout.width - layout.content_left if layout.horizontal else layout.minimap_left - layout.content_left,
					layout.line_height,
					box.code.theme.line_highlight,
				)
			}
		}
		highlight_line(box, surface, lines, box.cursor_byte, layout, origin_y)
		for extra in box.extra_cursors {
			if code_line_of(box, extra.cursor) != code_line_of(box, box.cursor_byte) {
				highlight_line(box, surface, lines, extra.cursor, layout, origin_y)
			}
		}
	}
	for header in state.collapsed {
		start, _ := code_line_bounds(box, header)
		index := text_box_visual_index_at(lines, start)
		if index < first || index >= last || lines[index].line != header {continue}
		code_fill(surface, layout.content_left, origin_y + f32(index) * line_height, rect.width - layout.content_left, line_height, state.theme.fold_background)
	}
	text_focus := box.focused && state.find.focus == .None
	selection_color := state.theme.selection if text_focus else state.theme.inactive_selection
	if box.cursor_byte != box.selection_anchor {
		a, b := text_box_cursor_bounds(text_box_primary_cursor(box))
		draw_selection(box, surface, lines, first, last, a, b, origin_x, origin_y, line_height, selection_color)
	}
	for extra in box.extra_cursors {
		a, b := text_box_cursor_bounds(extra)
		if a != b {
			draw_selection(box, surface, lines, first, last, a, b, origin_x, origin_y, line_height, selection_color)
		}
	}
	if box.show_indent_guides {
		unit := max(box.tab_size, 1)
		active_first, active_last, active_level := 0, -1, 0
		if box.highlight_active_indent_guide {
			active_first, active_last, active_level = code_active_guide(box, code_line_of(box, box.cursor_byte))
		}
		for index in first ..< last {
			line := lines[index].line
			levels := code_guide_level(box, line, unit)
			for level in 1 ..= levels {
				color := state.theme.guide
				if level == active_level && line >= active_first && line <= active_last {
					color = state.theme.guide_active
				}
				x := origin_x + f32((level - 1) * unit) * state.advances[' ']
				code_fill(surface, x, origin_y + f32(index) * line_height, 1, line_height, color)
			}
		}
	}
	for range in state.word_ranges {
		draw_range(box, surface, lines, first, last, range, origin_x, origin_y, line_height, state.theme.word_highlight)
	}
	for range in state.selection_ranges {
		draw_range(box, surface, lines, first, last, range, origin_x, origin_y, line_height, state.theme.selection_highlight)
	}
	for scope in state.find.scopes {
		for index := max(text_box_visual_index_at(lines, scope.start), first); index < last; index += 1 {
			if lines[index].start > scope.finish {break}
			code_fill(surface, layout.content_left, origin_y + f32(index) * line_height, rect.width - layout.content_left, line_height, state.theme.find_scope)
		}
	}
	for range, index in state.find_matches {
		color := state.theme.find_current if index == state.find.highlight else state.theme.find_match
		draw_range(box, surface, lines, first, last, range, origin_x, origin_y, line_height, color)
	}
	if box.bracket_matching && text_focus {
		pair :: proc(
			box: ^TextBox,
			surface: ^kineffi.KineSkiaSurface,
			lines: []Visual_Line,
			first, last, position: int,
			origin_x, origin_y, line_height: f32,
		) {
			index := text_box_visual_index_at(lines, position + 1)
			if index < first || index >= last || lines[index].start > position {return}
			x := origin_x + code_visual_x(box, lines[index], position)
			width := box.code.advances[box.text[position]]
			y := origin_y + f32(index) * line_height
			theme := &box.code.theme
			code_fill(surface, x, y, width, line_height, theme.bracket_match)
			code_fill(surface, x, y, width, 1, theme.bracket_match_border)
			code_fill(surface, x, y + line_height - 1, width, 1, theme.bracket_match_border)
			code_fill(surface, x, y + 1, 1, line_height - 2, theme.bracket_match_border)
			code_fill(surface, x + width - 1, y + 1, 1, line_height - 2, theme.bracket_match_border)
		}
		cursors := text_box_sorted_cursors(box)
		for cursor in cursors {
			if cursor.cursor != cursor.anchor {continue}
			a, b, ok := code_match_bracket(box, cursor.cursor, true)
			if !ok {continue}
			pair(box, surface, lines, first, last, a, origin_x, origin_y, line_height)
			pair(box, surface, lines, first, last, b, origin_x, origin_y, line_height)
		}
	}
	for diagnostic in box.diagnostics {
		start, finish := text_box_diagnostic_span(box, diagnostic)
		if finish <= start {finish = min(start + 1, len(box.text))}
		if finish < lines[first].start || start > lines[last - 1].finish {continue}
		color := state.theme.warning if diagnostic.warning else state.theme.error
		for index := max(text_box_visual_index_at(lines, start), first); index < last; index += 1 {
			line := lines[index]
			if line.start > finish {break}
			x1 := code_visual_x(box, line, max(start, line.start))
			x2 := code_visual_x(box, line, min(finish, line.finish))
			if x2 <= x1 {
				if line.line != code_line_of(box, start) {continue}
				x2 = x1 + layout.char_width
			}
			draw_squiggle(surface, origin_x + x1, origin_x + x2, origin_y + f32(index + 1) * line_height, color)
		}
	}
	if box.show_whitespace && selected {
		cursors := text_box_sorted_cursors(box)
		for cursor in cursors {
			a, b := text_box_cursor_bounds(cursor)
			if a == b {continue}
			for index := max(text_box_visual_index_at(lines, a), first); index < last; index += 1 {
				line := lines[index]
				if line.start > b {break}
				x := origin_x + line.x
				column := 0
				swatch := swatch_lower_bound(state.swatches[:], line.start)
				for i := line.start; i < min(line.finish, b); {
					next, width := i + 1, f32(0)
					if swatch < len(state.swatches) && state.swatches[swatch].position == i {
						x += box.text_size * CODE_SWATCH_ADVANCE_EM
						swatch += 1
					}
					if box.text[i] == '\t' {
						columns: int
						columns, width = code_tab_advance(box, column)
						column += columns
					} else {
						next, width = code_cluster(box, i, line.finish)
						column += 1
					}
					if i >= a && (box.text[i] == ' ' || box.text[i] == '\t') {
						draw_whitespace_mark(
							box, surface, box.text[i] == '\t', x,
							origin_y + (f32(index) + 0.5) * line_height, width,
						)
					}
					x += width
					i = next
				}
			}
		}
	}
	for index in first ..< last {
		draw_code_line(box, surface, lines[index], origin_x, origin_y + f32(index) * line_height, baseline, layout.content_left, rect.width)
	}
	for header in state.collapsed {
		start, finish := code_line_bounds(box, header)
		index := text_box_visual_index_at(lines, finish)
		if index < first || index >= last || lines[index].line != header {continue}
		x := origin_x + code_visual_x(box, lines[index], finish)
		y := origin_y + f32(index) * line_height + line_height * 0.5
		_ = start
		em := box.text_size / 14
		for dot in 0 ..< 3 {
			kineffi.Kine_Skia_Surface_DrawCircle(
				surface, x + (5.8 + f32(dot) * 4) * em, y, 0.9 * em,
				state.theme.fold_ellipsis.r, state.theme.fold_ellipsis.g, state.theme.fold_ellipsis.b, 255, 0,
			)
		}
	}
	if len(box.text) == 0 && len(box.placeholder_text) > 0 {
		placeholder := strings.clone_to_cstring(text_box_localized_placeholder(box), context.temp_allocator)
		color := Code_Color{255, 255, 255, 86}
		if state.theme.light {color = {0, 0, 0, 119}}
		code_draw_text(box, surface, placeholder, layout.content_left, origin_y + baseline, box.text_size, color)
	}
	code_animate_carets(box, lines, line_height, dt)
	if opacity := code_caret_opacity(box); text_focus && opacity > 0 {
		width := state.advances['n'] if box.block_caret else 2
		color := state.theme.cursor
		if box.block_caret {color.a = 128}
		for caret in state.carets {
			code_fill(
				surface,
				origin_x + caret.position.x,
				origin_y + caret.position.y,
				width,
				line_height,
				code_faded(color, opacity),
			)
		}
	}
	if state.drag == .Text_Move && state.drag_moved {
		index := text_box_visual_index_at(lines, state.drop_position)
		x := origin_x + code_visual_x(box, lines[index], state.drop_position)
		code_fill(surface, x, origin_y + f32(index) * line_height, 2, line_height, state.theme.cursor)
	}
	guilib.restore(surface)

	draw_sticky(box, surface, layout, baseline)
	if layout.minimap_width > 0 {draw_minimap(box, surface, layout, lines)}
	draw_overview(box, surface, layout, lines)
	if box.scroll_y > 0 {
		for step in 0 ..< 6 {
			alpha := 1 - f32(step) / 6
			code_fill(surface, 0, f32(step), layout.minimap_left, 1, code_faded(state.theme.shadow, alpha * alpha * 0.5))
		}
	}
	vertical, horizontal := code_sliders(box, layout)
	if state.bar_alpha > 0.001 {
		slider_color :: proc(state: ^Code_State, active, over: bool) -> Code_Color {
			color := state.theme.slider
			if active {color = state.theme.slider_active} else if over {color = state.theme.slider_hover}
			return code_faded(color, state.bar_alpha)
		}
		if vertical.needed {
			over :=
				state.hovered &&
				state.pointer.x >= layout.bar_left &&
				state.pointer.y >= vertical.position &&
				state.pointer.y < vertical.position + vertical.size
			code_fill(surface, layout.bar_left, vertical.position, layout.bar_width, vertical.size, slider_color(state, state.drag == .Vertical_Slider, over))
		}
		if horizontal.needed {
			top := layout.height - layout.bar_height
			left := layout.content_left + horizontal.position
			over :=
				state.hovered &&
				state.pointer.y >= top &&
				state.pointer.x >= left &&
				state.pointer.x < left + horizontal.size
			code_fill(surface, left, top, horizontal.size, layout.bar_height, slider_color(state, state.drag == .Horizontal_Slider, over))
		}
	}
	code_find_draw(box, surface, layout, dt)
	if state.find.animation != 0 {ctx.gui_dynamic = true}
}

code_point_at :: proc(box: ^TextBox, position: int) -> (point: datatypes.Vector2, height: f32) {
	if !box.code_editor {return box.caret_screen_position, box.text_size}
	lines := code_visual_lines(box)
	layout := code_layout(box)
	row := code_row_of(box, lines, position)
	point = datatypes.Vector2 {
		box.absolute_position.X + layout.content_left - box.scroll_x + code_visual_x(box, lines[row], position),
		box.absolute_position.Y + f32(row) * layout.line_height - box.scroll_y + layout.space_top,
	}
	return point, layout.line_height
}
