package classes

import "core:strings"

Code_Language :: enum u8 {
	Kinemium,
	Cpp,
	CSharp,
	Json,
	Plain,
	Custom,
}

Code_Token_Kind :: enum u8 {
	Plain,
	Identifier,
	Keyword,
	Global,
	Type,
	String,
	Escape,
	Invalid_String,
	Comment,
	Number,
	Number_Hex,
	Operator,
	Delimiter,
	Bracket,
	Bracket_Unexpected,
	Annotation,
	Json_Key,
	Json_Value,
}

Code_Token :: struct {
	start: int,
	kind:  Code_Token_Kind,
	depth: u8,
}

Code_Bracket :: struct {
	position: int,
	match:    int,
	depth:    i32,
	open:     bool,
}

Code_Scan_Mode :: enum u8 {
	Root,
	Long_Comment,
	Long_String,
	Block_Comment,
	Raw_String,
	Verbatim_String,
}

Code_Token_Set :: struct {
	tokens:      [dynamic]Code_Token,
	line_tokens: [dynamic]int,
	brackets:    [dynamic]Code_Bracket,
	stack:       [dynamic]int,
}

code_words_ready: bool
code_words_kinemium: map[string]Code_Token_Kind
code_words_cpp: map[string]Code_Token_Kind
code_words_csharp: map[string]Code_Token_Kind

code_words_ensure :: proc() {
	if code_words_ready {return}
	code_words_ready = true
	for word in CODE_KINEMIUM_TYPES {code_words_kinemium[word] = .Type}
	for word in CODE_KINEMIUM_GLOBALS {code_words_kinemium[word] = .Global}
	keywords := [?]string {
		"and", "break", "continue", "do", "else", "elseif", "end", "export", "false", "for",
		"function", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true",
		"type", "until", "while",
	}
	for word in keywords {code_words_kinemium[word] = .Keyword}
	for word in CODE_CPP_KEYWORDS {code_words_cpp[word] = .Keyword}
	for word in CODE_CSHARP_KEYWORDS {code_words_csharp[word] = .Keyword}
}

code_language_from_name :: proc(name: string) -> Code_Language {
	switch name {
	case "", "kinemium", "luau", "lua":
		return .Kinemium
	case "cpp", "c", "hlsl", "glsl", "wgsl":
		return .Cpp
	case "csharp":
		return .CSharp
	case "json":
		return .Json
	}
	return .Plain
}

code_token_set_destroy :: proc(set: ^Code_Token_Set) {
	delete(set.tokens)
	delete(set.line_tokens)
	delete(set.brackets)
	delete(set.stack)
	set^ = {}
}

@(private = "file")
is_digit :: proc(c: u8) -> bool {return c >= '0' && c <= '9'}

@(private = "file")
is_hex :: proc(c: u8) -> bool {
	return is_digit(c) || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
}

@(private = "file")
is_alpha :: proc(c: u8) -> bool {
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

@(private = "file")
is_word :: proc(c: u8) -> bool {return is_alpha(c) || is_digit(c)}

@(private = "file")
is_symbol :: proc(c: u8) -> bool {
	switch c {
	case '=', '>', '<', '!', '~', '?', ':', '&', '|', '+', '-', '*', '/', '^', '%':
		return true
	}
	return false
}

@(private = "file")
emit :: proc(set: ^Code_Token_Set, line_start, start: int, kind: Code_Token_Kind) {
	count := len(set.tokens)
	if count > 0 && set.tokens[count - 1].start >= line_start {
		last := &set.tokens[count - 1]
		if last.start == start {last.kind = kind; return}
		if last.kind == kind {return}
	}
	append(&set.tokens, Code_Token{start = start, kind = kind})
}

code_emit :: proc(set: ^Code_Token_Set, line_start, start: int, kind: Code_Token_Kind) {
	emit(set, line_start, start, kind)
}

code_emit_bracket :: proc(set: ^Code_Token_Set, text: string, position: int) {
	emit_bracket(set, text, position)
}

@(private = "file")
emit_bracket :: proc(set: ^Code_Token_Set, text: string, position: int) {
	c := text[position]
	index := len(set.brackets)
	switch c {
	case '(', '[', '{':
		depth := len(set.stack)
		append(
			&set.brackets,
			Code_Bracket{position = position, match = -1, depth = i32(depth), open = true},
		)
		append(&set.stack, index)
		append(&set.tokens, Code_Token{position, .Bracket, u8(depth % 3)})
	case:
		open: u8 = '('
		if c == ']' {open = '['}
		if c == '}' {open = '{'}
		found := -1
		for i := len(set.stack) - 1; i >= 0; i -= 1 {
			if text[set.brackets[set.stack[i]].position] == open {found = i; break}
		}
		if found < 0 {
			append(&set.brackets, Code_Bracket{position = position, match = -1, depth = -1})
			append(&set.tokens, Code_Token{position, .Bracket_Unexpected, 0})
			return
		}
		opener := set.stack[found]
		resize(&set.stack, found)
		set.brackets[opener].match = index
		append(
			&set.brackets,
			Code_Bracket{position = position, match = opener, depth = i32(found)},
		)
		append(&set.tokens, Code_Token{position, .Bracket, u8(found % 3)})
	}
}

@(private = "file")
long_bracket_level :: proc(text: string, position, finish: int) -> int {
	if position >= finish || text[position] != '[' {return -1}
	i := position + 1
	for i < finish && text[i] == '=' {i += 1}
	if i < finish && text[i] == '[' {return i - position - 1}
	return -1
}

@(private = "file")
long_bracket_close :: proc(text: string, position, finish, level: int) -> int {
	i := position
	for i < finish {
		if text[i] == ']' {
			j := i + 1
			for j < finish && text[j] == '=' {j += 1}
			if j < finish && text[j] == ']' && j - i - 1 == level {return j + 1}
		}
		i += 1
	}
	return -1
}

@(private = "file")
scan_number :: proc(text: string, position, finish: int) -> int {
	i := position
	for i < finish && (is_digit(text[i]) || text[i] == '_') {i += 1}
	if i + 1 < finish && text[i] == '.' && is_digit(text[i + 1]) {
		i += 1
		for i < finish && (is_digit(text[i]) || text[i] == '_') {i += 1}
	}
	if i < finish && (text[i] == 'e' || text[i] == 'E') {
		j := i + 1
		if j < finish && (text[j] == '+' || text[j] == '-') {j += 1}
		if j < finish && is_digit(text[j]) {
			for j < finish && (is_digit(text[j]) || text[j] == '_') {j += 1}
			i = j
		}
	}
	return i
}

@(private = "file")
KINEMIUM_OPERATORS := [?]string {
	"//=", "..=", "+=", "-=", "*=", "/=", "%=", "^=", "==", "~=", "<=", ">=", "//", "..", "::",
	"->", "#", "=", "<", ">", "+", "-", "*", "/", "%", "^",
}

@(private = "file")
scan_quoted :: proc(
	set: ^Code_Token_Set,
	text: string,
	line_start, position, finish: int,
) -> int {
	quote := text[position]
	i := position + 1
	closed := false
	for i < finish {
		if text[i] == '\\' {i += 2; continue}
		if text[i] == quote {closed = true; break}
		i += 1
	}
	if !closed {
		emit(set, line_start, position, .Invalid_String)
		return finish
	}
	emit(set, line_start, position, .String)
	i = position + 1
	for text[i] != quote {
		if text[i] == '\\' {
			append(&set.tokens, Code_Token{start = i, kind = .Escape})
			i += 1
			i = min(text_box_utf8_next_boundary(text, i), finish)
			continue
		}
		emit(set, line_start, i, .String)
		i += 1
	}
	emit(set, line_start, i, .String)
	return i + 1
}

@(private = "file")
scan_template :: proc(text: string, position, finish: int) -> int {
	i := position + 1
	depth := 0
	for i < finish {
		c := text[i]
		if c == '\\' && depth == 0 {i += 2; continue}
		if c == '{' {depth += 1}
		if c == '}' && depth > 0 {depth -= 1}
		if c == '`' && depth == 0 {return i + 1}
		i += 1
	}
	close := strings.index_byte(text[position + 1:finish], '`')
	if close >= 0 {return position + 1 + close + 1}
	return -1
}

@(private = "file")
scan_kinemium_line :: proc(
	set: ^Code_Token_Set,
	text: string,
	start, finish: int,
	mode: ^Code_Scan_Mode,
	level: ^int,
) {
	i := start
	if mode^ == .Root && finish - start >= 2 && text[start] == '#' && text[start + 1] == '!' {
		emit(set, start, start, .Comment)
		return
	}
	for i < finish {
		if mode^ == .Long_Comment || mode^ == .Long_String {
			emit(set, start, i, .Comment if mode^ == .Long_Comment else .String)
			end := long_bracket_close(text, i, finish, level^)
			if end < 0 {return}
			i = end
			mode^ = .Root
			continue
		}
		c := text[i]
		if c == '-' && i + 1 < finish && text[i + 1] == '-' {
			emit(set, start, i, .Comment)
			long := long_bracket_level(text, i + 2, finish)
			if long < 0 {return}
			mode^ = .Long_Comment
			level^ = long
			i += 4 + long
			continue
		}
		if long := long_bracket_level(text, i, finish); long >= 0 {
			emit(set, start, i, .String)
			mode^ = .Long_String
			level^ = long
			i += 2 + long
			continue
		}
		if c == '`' {
			end := scan_template(text, i, finish)
			if end > 0 {
				emit(set, start, i, .String)
				i = end
				continue
			}
			emit(set, start, i, .Plain)
			i += 1
			continue
		}
		if c == '"' || c == '\'' {
			i = scan_quoted(set, text, start, i, finish)
			continue
		}
		if is_digit(c) {
			if c == '0' && i + 2 < finish {
				marker := text[i + 1]
				if (marker == 'x' || marker == 'X') && (is_hex(text[i + 2]) || text[i + 2] == '_') {
					emit(set, start, i, .Number_Hex)
					i += 2
					for i < finish && (is_hex(text[i]) || text[i] == '_') {i += 1}
					continue
				}
				if (marker == 'b' || marker == 'B') &&
				   (text[i + 2] == '0' || text[i + 2] == '1' || text[i + 2] == '_') {
					emit(set, start, i, .Number_Hex)
					i += 2
					for i < finish && (text[i] == '0' || text[i] == '1' || text[i] == '_') {i += 1}
					continue
				}
			}
			emit(set, start, i, .Number)
			i = scan_number(text, i, finish)
			continue
		}
		if is_alpha(c) {
			j := i + 1
			for j < finish && is_word(text[j]) {j += 1}
			kind, found := code_words_kinemium[text[i:j]]
			if !found {kind = .Identifier}
			emit(set, start, i, kind)
			i = j
			continue
		}
		switch c {
		case '(', ')', '[', ']', '{', '}':
			emit_bracket(set, text, i)
			i += 1
			continue
		}
		matched := false
		if c == '.' && i + 2 < finish && text[i + 1] == '.' && text[i + 2] == '.' {
			emit(set, start, i, .Plain)
			i += 3
			continue
		}
		if c == '#' {
			emit(set, start, i, .Operator)
			i += 1
			continue
		}
		for operator in KINEMIUM_OPERATORS {
			if strings.has_prefix(text[i:finish], operator) {
				emit(set, start, i, .Operator)
				i += len(operator)
				matched = true
				break
			}
		}
		if matched {continue}
		emit(set, start, i, .Plain)
		i += 1
	}
}

@(private = "file")
c_operator :: proc(symbols: string, csharp: bool) -> bool {
	switch symbols {
	case "=", ">", "<", "!", "~", "?", ":", "==", "<=", ">=", "!=", "&&", "||", "++", "--",
	     "+", "-", "*", "/", "&", "|", "^", "%", "<<", ">>", "+=", "-=", "*=", "/=", "&=",
	     "|=", "^=", "%=", "<<=", ">>=":
		return true
	case "??", "=>":
		return csharp
	}
	return false
}

@(private = "file")
scan_c_line :: proc(
	set: ^Code_Token_Set,
	text: string,
	start, finish: int,
	mode: ^Code_Scan_Mode,
	csharp: bool,
) {
	i := start
	if mode^ == .Root {
		j := start
		for j < finish && (text[j] == ' ' || text[j] == '\t') {j += 1}
		if j < finish && text[j] == '#' {
			if csharp {
				emit(set, start, start, .Plain)
				return
			}
			k := j + 1
			for k < finish && (text[k] == ' ' || text[k] == '\t') {k += 1}
			word_start := k
			for k < finish && is_word(text[k]) {k += 1}
			if k > word_start {
				emit(set, start, start, .Keyword)
				if text[word_start:k] == "include" {
					m := k
					for m < finish && (text[m] == ' ' || text[m] == '\t') {m += 1}
					if m < finish && (text[m] == '<' || text[m] == '"') {
						closer: u8 = '>' if text[m] == '<' else '"'
						end := strings.index_byte(text[m + 1:finish], closer)
						if end >= 0 {
							emit(set, start, k, .Plain)
							emit(set, start, m, .Keyword)
							emit(set, start, m + 1, .String)
							emit(set, start, m + 1 + end, .Keyword)
							k = m + end + 2
						}
					}
				}
				i = k
			}
		}
	}
	words := &code_words_csharp if csharp else &code_words_cpp
	for i < finish {
		if mode^ == .Block_Comment {
			emit(set, start, i, .Comment)
			end := strings.index(text[i:finish], "*/")
			if end < 0 {return}
			i += end + 2
			mode^ = .Root
			continue
		}
		if mode^ == .Verbatim_String {
			emit(set, start, i, .String)
			end := strings.index_byte(text[i:finish], '"')
			if end < 0 {return}
			i += end + 1
			mode^ = .Root
			continue
		}
		c := text[i]
		if c == '/' && i + 1 < finish && text[i + 1] == '/' {
			emit(set, start, i, .Comment)
			return
		}
		if c == '/' && i + 1 < finish && text[i + 1] == '*' {
			emit(set, start, i, .Comment)
			mode^ = .Block_Comment
			i += 2
			if i >= finish {return}
			continue
		}
		if csharp && (c == '@' || c == '$') && i + 1 < finish && text[i + 1] == '"' {
			if c == '@' {
				emit(set, start, i, .String)
				mode^ = .Verbatim_String
				i += 2
				if i >= finish {return}
				continue
			}
			i = scan_quoted(set, text, start, i + 1, finish)
			continue
		}
		if c == '"' {
			i = scan_quoted(set, text, start, i, finish)
			continue
		}
		if c == '\'' {
			j := i + 1
			if j < finish && text[j] == '\\' {
				j += 2
			} else if j < finish {
				j = text_box_utf8_next_boundary(text, j)
			}
			if j < finish && text[j] == '\'' {
				i = scan_quoted(set, text, start, i, finish)
			} else {
				emit(set, start, i, .Invalid_String)
				i += 1
			}
			continue
		}
		if is_digit(c) || (c == '.' && i + 1 < finish && is_digit(text[i + 1])) {
			if c == '0' && i + 2 < finish && (text[i + 1] == 'x' || text[i + 1] == 'X') {
				emit(set, start, i, .Number_Hex)
				i += 2
				for i < finish && (is_hex(text[i]) || text[i] == '\'' || text[i] == '_') {i += 1}
			} else {
				emit(set, start, i, .Number)
				i += 1
				for i < finish &&
				    (is_digit(text[i]) ||
						    text[i] == '\'' ||
						    text[i] == '_' ||
						    (text[i] == '.' && i + 1 < finish && is_digit(text[i + 1]))) {i += 1}
				if i < finish && (text[i] == 'e' || text[i] == 'E') {
					j := i + 1
					if j < finish && (text[j] == '+' || text[j] == '-') {j += 1}
					if j < finish && is_digit(text[j]) {
						for j < finish && is_digit(text[j]) {j += 1}
						i = j
					}
				}
			}
			for i < finish && strings.index_byte("fFlLuUdDmM", text[i]) >= 0 {i += 1}
			continue
		}
		if is_alpha(c) || (csharp && c == '@' && i + 1 < finish && is_alpha(text[i + 1])) {
			j := i + 1
			for j < finish && is_word(text[j]) {j += 1}
			kind: Code_Token_Kind = .Identifier
			if text[i:j] in words^ {kind = .Keyword}
			emit(set, start, i, kind)
			i = j
			continue
		}
		switch c {
		case '(', ')', '[', ']', '{', '}':
			emit_bracket(set, text, i)
			i += 1
			continue
		case ';', ',', '.':
			emit(set, start, i, .Delimiter)
			i += 1
			continue
		}
		if is_symbol(c) {
			j := i + 1
			for j < finish && is_symbol(text[j]) {
				if text[j] == '/' && j + 1 < finish && (text[j + 1] == '/' || text[j + 1] == '*') {
					break
				}
				j += 1
			}
			emit(set, start, i, .Delimiter if c_operator(text[i:j], csharp) else .Plain)
			i = j
			continue
		}
		emit(set, start, i, .Plain)
		i += 1
	}
}

@(private = "file")
scan_json_line :: proc(
	set: ^Code_Token_Set,
	text: string,
	start, finish: int,
	mode: ^Code_Scan_Mode,
) {
	i := start
	for i < finish {
		if mode^ == .Block_Comment {
			emit(set, start, i, .Comment)
			end := strings.index(text[i:finish], "*/")
			if end < 0 {return}
			i += end + 2
			mode^ = .Root
			continue
		}
		c := text[i]
		switch c {
		case '(', ')', '[', ']', '{', '}':
			emit_bracket(set, text, i)
			i += 1
			continue
		case ':', ',':
			emit(set, start, i, .Delimiter)
			i += 1
			continue
		case '"':
			j := i + 1
			for j < finish && text[j] != '"' {
				if text[j] == '\\' {j += 1}
				j += 1
			}
			j = min(j + 1, finish)
			k := j
			for k < finish && (text[k] == ' ' || text[k] == '\t') {k += 1}
			key := k < finish && text[k] == ':'
			append(
				&set.tokens,
				Code_Token{start = i, kind = .Json_Key if key else .Json_Value},
			)
			i = j
			continue
		case '/':
			if i + 1 < finish && text[i + 1] == '/' {
				emit(set, start, i, .Comment)
				return
			}
			if i + 1 < finish && text[i + 1] == '*' {
				mode^ = .Block_Comment
				emit(set, start, i, .Comment)
				i += 2
				if i >= finish {return}
				continue
			}
		}
		if is_digit(c) || (c == '-' && i + 1 < finish && is_digit(text[i + 1])) {
			emit(set, start, i, .Number)
			i = scan_number(text, i + 1, finish)
			continue
		}
		if is_alpha(c) {
			j := i + 1
			for j < finish && is_word(text[j]) {j += 1}
			word := text[i:j]
			emit(
				set,
				start,
				i,
				.Json_Value if word == "true" || word == "false" || word == "null" else .Plain,
			)
			i = j
			continue
		}
		emit(set, start, i, .Plain)
		i += 1
	}
}

code_tokenize :: proc(
	set: ^Code_Token_Set,
	text: string,
	line_starts: []int,
	language: Code_Language,
) {
	code_words_ensure()
	clear(&set.tokens)
	clear(&set.line_tokens)
	clear(&set.brackets)
	clear(&set.stack)
	mode: Code_Scan_Mode
	level := 0
	for start, index in line_starts {
		append(&set.line_tokens, len(set.tokens))
		finish := len(text)
		if index + 1 < len(line_starts) {finish = line_starts[index + 1] - 1}
		if finish > start && text[finish - 1] == '\r' {finish -= 1}
		if finish == start {continue}
		switch language {
		case .Kinemium:
			scan_kinemium_line(set, text, start, finish, &mode, &level)
		case .Cpp:
			scan_c_line(set, text, start, finish, &mode, false)
		case .CSharp:
			scan_c_line(set, text, start, finish, &mode, true)
		case .Json:
			scan_json_line(set, text, start, finish, &mode)
		case .Plain, .Custom:
			append(&set.tokens, Code_Token{start = start, kind = .Plain})
		}
	}
	append(&set.line_tokens, len(set.tokens))
}

code_line_token_range :: proc(set: ^Code_Token_Set, line: int) -> []Code_Token {
	if line < 0 || line + 1 >= len(set.line_tokens) {return nil}
	return set.tokens[set.line_tokens[line]:set.line_tokens[line + 1]]
}

code_token_kind_at :: proc(
	set: ^Code_Token_Set,
	line_starts: []int,
	text_length, position: int,
) -> Code_Token_Kind {
	line := text_box_line_upper_bound(line_starts, position) - 1
	result: Code_Token_Kind = .Plain
	for token in code_line_token_range(set, line) {
		if token.start >= position {break}
		result = token.kind
	}
	return result
}
