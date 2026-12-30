package classes

import "core:encoding/json"
import "core:fmt"
import "core:hash/xxhash"
import "core:strings"
import "core:time"
import "core:unicode/utf8"

CODE_SYNTAX_LINE_LIMIT :: 512
CODE_SYNTAX_PASS_LIMIT :: 6 * time.Millisecond
CODE_SYNTAX_SLOW_LINE :: 100 * time.Millisecond

Code_Syntax_Token :: struct {
	start: u32,
	kind:  u32,
}

Code_Syntax_Tokenizer :: #type proc "c" (
	user_data: rawptr,
	line: [^]u8,
	length: u32,
	state: ^u64,
	tokens: [^]Code_Syntax_Token,
	capacity: u32,
	count: ^u32,
) -> bool

Code_Syntax_Span_Rule :: struct {
	open, close: string,
	escape:      u8,
	multiline:   bool,
	comment:     bool,
}

Code_Syntax :: struct {
	name:             string,
	line_comments:    [dynamic]string,
	spans:            [dynamic]Code_Syntax_Span_Rule,
	words:            map[string]Code_Token_Kind,
	annotations:      [dynamic]string,
	directives:       [dynamic]string,
	indent_after:     [dynamic]string,
	word_characters:  string,
	quotes:           string,
	case_insensitive: bool,
	tokenizer:        Code_Syntax_Tokenizer,
	tokenizer_data:   rawptr,
	tokenizer_failed: bool,
}

Code_Syntax_Line :: struct {
	hash:   u64,
	before: u64,
	after:  u64,
	length: int,
	spans:  []Code_Syntax_Token,
}

code_syntaxes: map[string]^Code_Syntax
code_syntax_revision: u64 = 1

code_syntax_find :: proc(name: string) -> ^Code_Syntax {return code_syntaxes[name]}

code_syntax_destroy :: proc(syntax: ^Code_Syntax) {
	if syntax == nil {return}
	delete(syntax.name)
	for text in syntax.line_comments {delete(text)}
	delete(syntax.line_comments)
	for rule in syntax.spans {delete(rule.open); delete(rule.close)}
	delete(syntax.spans)
	for word in syntax.words {delete(word)}
	delete(syntax.words)
	for text in syntax.annotations {delete(text)}
	delete(syntax.annotations)
	for text in syntax.directives {delete(text)}
	delete(syntax.directives)
	for text in syntax.indent_after {delete(text)}
	delete(syntax.indent_after)
	delete(syntax.word_characters)
	delete(syntax.quotes)
	free(syntax)
}

code_syntax_add :: proc(syntax: ^Code_Syntax) {
	code_syntax_remove(syntax.name)
	code_syntaxes[syntax.name] = syntax
	code_syntax_revision += 1
}

code_syntax_remove :: proc(name: string) {
	syntax := code_syntaxes[name]
	if syntax == nil {return}
	delete_key(&code_syntaxes, name)
	code_syntax_destroy(syntax)
	code_syntax_revision += 1
}

code_syntax_set_tokenizer :: proc(name: string, tokenizer: Code_Syntax_Tokenizer, data: rawptr) {
	syntax := code_syntaxes[name]
	if syntax == nil {
		if tokenizer == nil {return}
		syntax = new(Code_Syntax)
		syntax.name = strings.clone(name)
		code_syntaxes[syntax.name] = syntax
	}
	syntax.tokenizer = tokenizer
	syntax.tokenizer_data = data
	syntax.tokenizer_failed = false
	code_syntax_revision += 1
}

@(private = "file")
syntax_texts :: proc(value: json.Value, output: ^[dynamic]string) -> bool {
	#partial switch v in value {
	case nil:
		return true
	case json.String:
		rest := string(v)
		for word in strings.fields_iterator(&rest) {append(output, strings.clone(word))}
		return true
	case json.Array:
		for item in v {
			text, is_text := item.(json.String)
			if !is_text || len(text) == 0 || len(text) > 128 {return false}
			append(output, strings.clone(string(text)))
		}
		return true
	}
	return false
}

@(private = "file")
syntax_boolean :: proc(value: json.Value) -> bool {
	flag, _ := value.(json.Boolean)
	return bool(flag)
}

@(private = "file")
syntax_text :: proc(value: json.Value) -> string {
	text, _ := value.(json.String)
	return string(text)
}

code_syntax_parse :: proc(name: string, value: json.Value) -> (^Code_Syntax, string) {
	object, is_object := value.(json.Object)
	if !is_object {return nil, "syntax must be an object"}
	syntax := new(Code_Syntax)
	syntax.name = strings.clone(name)
	problem := syntax_fill(syntax, object)
	if problem != "" {
		code_syntax_destroy(syntax)
		return nil, problem
	}
	return syntax, ""
}

@(private = "file")
syntax_fill :: proc(syntax: ^Code_Syntax, object: json.Object) -> string {
	if !syntax_texts(object["lineComments"], &syntax.line_comments) ||
	   !syntax_texts(object["annotations"], &syntax.annotations) ||
	   !syntax_texts(object["directives"], &syntax.directives) ||
	   !syntax_texts(object["indentAfter"], &syntax.indent_after) {
		return "syntax lists must contain short texts"
	}
	syntax.word_characters = strings.clone(syntax_text(object["wordCharacters"]))
	syntax.case_insensitive = syntax_boolean(object["caseInsensitive"])
	if blocks, present := object["blockComments"]; present {
		list, is_list := blocks.(json.Array)
		if !is_list {return "syntax blockComments must be a list of pairs"}
		for item in list {
			pair, is_pair := item.(json.Array)
			if !is_pair || len(pair) != 2 {return "syntax blockComments must be a list of pairs"}
			open, close := syntax_text(pair[0]), syntax_text(pair[1])
			if open == "" || close == "" {return "syntax blockComments must be a list of pairs"}
			append(
				&syntax.spans,
				Code_Syntax_Span_Rule {
					open = strings.clone(open),
					close = strings.clone(close),
					multiline = true,
					comment = true,
				},
			)
		}
	}
	quotes: [dynamic]u8
	defer delete(quotes)
	if texts, present := object["strings"]; present {
		list, is_list := texts.(json.Array)
		if !is_list || len(list) > 32 {return "syntax strings must be a list"}
		for item in list {
			rule, is_rule := item.(json.Object)
			open, close := syntax_text(rule["open"]), syntax_text(rule["close"])
			if !is_rule || open == "" {return "every syntax string needs an open text"}
			if close == "" {close = open}
			escape := syntax_text(rule["escape"])
			append(
				&syntax.spans,
				Code_Syntax_Span_Rule {
					open = strings.clone(open),
					close = strings.clone(close),
					escape = len(escape) > 0 ? escape[0] : 0,
					multiline = syntax_boolean(rule["multiline"]),
				},
			)
			if len(open) == 1 && open == close {append(&quotes, open[0])}
		}
	}
	syntax.quotes = strings.clone(string(quotes[:]))
	words := [?]struct {
		key:  string,
		kind: Code_Token_Kind,
	}{{"keywords", .Keyword}, {"types", .Type}, {"globals", .Global}}
	for entry in words {
		list: [dynamic]string
		defer delete(list)
		ok := syntax_texts(object[entry.key], &list)
		for word in list {
			text := word
			if syntax.case_insensitive {
				text = strings.to_lower(word)
				delete(word)
			}
			if text in syntax.words {delete(text)} else {syntax.words[text] = entry.kind}
		}
		if !ok {return "syntax lists must contain short texts"}
	}
	return ""
}

code_syntax_lines_clear :: proc(state: ^Code_State) {
	for line in state.syntax_lines {delete(line.spans)}
	clear(&state.syntax_lines)
}

code_syntax_select :: proc(state: ^Code_State, name: string) {
	if state.syntax_name != name {
		delete(state.syntax_name)
		state.syntax_name = strings.clone(name)
	}
	state.syntax_seen = 0
	code_syntax_resolve(state)
}

code_syntax_resolve :: proc(state: ^Code_State) {
	if state.syntax_name == "" || state.syntax_seen == code_syntax_revision {return}
	state.syntax_seen = code_syntax_revision
	state.syntax = code_syntaxes[state.syntax_name]
	state.language = .Custom if state.syntax != nil else .Plain
	state.set_ready = false
	code_syntax_lines_clear(state)
}

code_syntax_current :: proc(box: ^TextBox) -> ^Code_Syntax {
	code_syntax_resolve(&box.code)
	return box.code.syntax
}

code_syntax_opens_block :: proc(syntax: ^Code_Syntax, source: string) -> bool {
	line := strings.trim_right_space(source)
	if len(line) == 0 {return false}
	if strings.index_byte("{([", line[len(line) - 1]) >= 0 {return true}
	for text in syntax.indent_after {
		if !strings.has_suffix(line, text) {continue}
		if !text_box_is_word_byte(text[0]) || !text_box_is_word_at(line, len(line) - len(text) - 1) {
			return true
		}
	}
	return false
}

@(private = "file")
syntax_starts :: proc(text: string, options: []string) -> bool {
	for option in options {if strings.has_prefix(text, option) {return true}}
	return false
}

@(private = "file")
syntax_word_byte :: proc(syntax: ^Code_Syntax, c: u8) -> bool {
	return(
		text_box_is_word_byte(c) ||
		c >= utf8.RUNE_SELF ||
		strings.index_byte(syntax.word_characters, c) >= 0 \
	)
}

@(private = "file")
syntax_span :: proc(
	set: ^Code_Token_Set,
	text: string,
	start, position, finish: int,
	rule: Code_Syntax_Span_Rule,
) -> (
	int,
	bool,
) {
	kind: Code_Token_Kind = .Comment if rule.comment else .String
	i := position
	if i < finish {code_emit(set, start, i, kind)}
	for i < finish {
		if rule.escape != 0 && text[i] == rule.escape {
			if i + 1 < finish || !strings.has_prefix(text[i:finish], rule.close) {
				append(&set.tokens, Code_Token{start = i, kind = .Escape})
				i = min(text_box_utf8_next_boundary(text, min(i + 1, finish)), finish)
				if i < finish {code_emit(set, start, i, kind)}
				continue
			}
		}
		if strings.has_prefix(text[i:finish], rule.close) {return i + len(rule.close), true}
		i += 1
	}
	return finish, false
}

@(private = "file")
syntax_scan_line :: proc(
	syntax: ^Code_Syntax,
	set: ^Code_Token_Set,
	text: string,
	start, finish: int,
	state: ^u64,
) {
	i := start
	if state^ > 0 && int(state^) <= len(syntax.spans) {
		closed: bool
		i, closed = syntax_span(set, text, start, i, finish, syntax.spans[int(state^) - 1])
		if !closed {return}
	}
	state^ = 0
	first := i
	for first < finish && (text[first] == ' ' || text[first] == '\t') {first += 1}
	if syntax_starts(text[first:finish], syntax.directives[:]) {
		code_emit(set, start, i, .Annotation)
		return
	}
	scan: for i < finish {
		rest := text[i:finish]
		c := text[i]
		if syntax_starts(rest, syntax.line_comments[:]) {
			code_emit(set, start, i, .Comment)
			return
		}
		for rule, index in syntax.spans {
			if !strings.has_prefix(rest, rule.open) {continue}
			opened := i
			code_emit(set, start, i, .Comment if rule.comment else .String)
			closed: bool
			i, closed = syntax_span(set, text, start, i + len(rule.open), finish, rule)
			if !closed {
				if rule.multiline {state^ = u64(index) + 1} else {
					for len(set.tokens) > 0 && set.tokens[len(set.tokens) - 1].start >= opened {
						pop(&set.tokens)
					}
					code_emit(set, start, opened, .Invalid_String)
				}
				return
			}
			continue scan
		}
		for option in syntax.annotations {
			if !strings.has_prefix(rest, option) {continue}
			code_emit(set, start, i, .Annotation)
			i += len(option)
			for i < finish && syntax_word_byte(syntax, text[i]) {i += 1}
			continue scan
		}
		if c >= '0' && c <= '9' {
			hex := len(rest) > 2 && c == '0' && (rest[1] == 'x' || rest[1] == 'X')
			code_emit(set, start, i, .Number_Hex if hex else .Number)
			i += 1
			for i < finish {
				if text_box_is_word_byte(text[i]) ||
				   (text[i] == '.' && i + 1 < finish && text[i + 1] >= '0' && text[i + 1] <= '9') ||
				   ((text[i] == '+' || text[i] == '-') && !hex && (text[i - 1] == 'e' || text[i - 1] == 'E')) {
					i += 1
					continue
				}
				break
			}
			continue
		}
		if syntax_word_byte(syntax, c) {
			from := i
			for i < finish && syntax_word_byte(syntax, text[i]) {i += 1}
			word := text[from:i]
			if syntax.case_insensitive {word = strings.to_lower(word, context.temp_allocator)}
			kind, known := syntax.words[word]
			code_emit(set, start, from, kind if known else .Identifier)
			continue
		}
		switch c {
		case '(', ')', '[', ']', '{', '}':
			code_emit_bracket(set, text, i)
		case ';', ',', '.':
			code_emit(set, start, i, .Delimiter)
		case '=', '>', '<', '!', '~', '?', ':', '&', '|', '+', '-', '*', '/', '^', '%':
			code_emit(set, start, i, .Operator)
		case:
			code_emit(set, start, i, .Plain)
		}
		i += 1
	}
}

@(private = "file")
syntax_rules_line :: proc(
	syntax: ^Code_Syntax,
	scratch: ^Code_Token_Set,
	line: string,
	state: u64,
) -> Code_Syntax_Line {
	clear(&scratch.tokens)
	clear(&scratch.brackets)
	clear(&scratch.stack)
	after := state
	syntax_scan_line(syntax, scratch, line, 0, len(line), &after)
	spans := make([]Code_Syntax_Token, len(scratch.tokens))
	for token, index in scratch.tokens {
		kind := token.kind == .Bracket_Unexpected ? Code_Token_Kind.Bracket : token.kind
		spans[index] = {u32(token.start), u32(kind)}
	}
	return {before = state, after = after, length = len(line), spans = spans}
}

@(private = "file")
syntax_call :: proc(
	syntax: ^Code_Syntax,
	line: string,
	state: u64,
) -> (
	result: Code_Syntax_Line,
	ok: bool,
) {
	buffer: [CODE_SYNTAX_LINE_LIMIT]Code_Syntax_Token = ---
	count := u32(0)
	after := state
	began := time.tick_now()
	ok = syntax.tokenizer(
		syntax.tokenizer_data,
		len(line) > 0 ? raw_data(line) : raw_data(string("\x00")),
		u32(len(line)),
		&after,
		raw_data(buffer[:]),
		CODE_SYNTAX_LINE_LIMIT,
		&count,
	)
	problem := ""
	if !ok {
		problem = "it reported a failure"
	} else if count > CODE_SYNTAX_LINE_LIMIT {
		problem = "it returned too many tokens"
	} else if time.tick_since(began) > CODE_SYNTAX_SLOW_LINE {
		problem = "it took too long on one line"
	} else {
		previous := -1
		for token in buffer[:count] {
			if int(token.start) <= previous ||
			   int(token.start) >= max(len(line), 1) ||
			   token.kind > u32(max(Code_Token_Kind)) {
				problem = "it returned tokens that are out of order or unknown"
				break
			}
			previous = int(token.start)
		}
	}
	if problem != "" {
		syntax.tokenizer_failed = true
		code_syntax_revision += 1
		fmt.eprintfln("The %s highlighter was turned off because %s.", syntax.name, problem)
		return {}, false
	}
	result.before = state
	result.after = after
	result.length = len(line)
	result.spans = make([]Code_Syntax_Token, count)
	copy(result.spans, buffer[:count])
	return result, true
}

@(private = "file")
syntax_place :: proc(set: ^Code_Token_Set, text: string, start, finish: int, spans: []Code_Syntax_Token) {
	if len(spans) == 0 || spans[0].start > 0 {code_emit(set, start, start, .Plain)}
	for span, index in spans {
		from := start + int(span.start)
		kind := Code_Token_Kind(span.kind)
		if kind != .Bracket {
			code_emit(set, start, from, kind)
			continue
		}
		last := start + int(spans[index + 1].start) if index + 1 < len(spans) else finish
		for i in from ..< last {
			switch text[i] {
			case '(', ')', '[', ']', '{', '}':
				code_emit_bracket(set, text, i)
			case:
				code_emit(set, start, i, .Plain)
			}
		}
	}
}

code_syntax_tokenize :: proc(state: ^Code_State, text: string, line_starts: []int) -> bool {
	set, syntax := &state.set, state.syntax
	clear(&set.tokens)
	clear(&set.line_tokens)
	clear(&set.brackets)
	clear(&set.stack)
	bounds :: proc(text: string, line_starts: []int, index: int) -> (int, int) {
		start, finish := line_starts[index], len(text)
		if index + 1 < len(line_starts) {finish = line_starts[index + 1] - 1}
		if finish > start && text[finish - 1] == '\r' {finish -= 1}
		return start, finish
	}
	uses_rules := syntax.tokenizer == nil || syntax.tokenizer_failed
	scratch: Code_Token_Set
	defer code_token_set_destroy(&scratch)
	previous := state.syntax_lines
	state.syntax_lines = make([dynamic]Code_Syntax_Line, 0, len(line_starts))
	hashes := make([]u64, len(line_starts), context.temp_allocator)
	for _, index in line_starts {
		start, finish := bounds(text, line_starts, index)
		if finish > start {hashes[index] = xxhash.XXH3_64(transmute([]u8)text[start:finish])}
	}
	head := 0
	for head < min(len(previous), len(hashes)) && previous[head].hash == hashes[head] {head += 1}
	shift := len(previous) - len(hashes)
	tail := len(hashes)
	for tail > head && tail + shift > head && previous[tail + shift - 1].hash == hashes[tail - 1] {
		tail -= 1
	}
	began := time.tick_now()
	mode := u64(0)
	complete := true
	for _, index in line_starts {
		append(&set.line_tokens, len(set.tokens))
		start, finish := bounds(text, line_starts, index)
		line: Code_Syntax_Line
		known := false
		old := index if index < head else index + shift
		if (index < head || index >= tail) &&
		   old < len(previous) &&
		   previous[old].before == mode &&
		   previous[old].length == finish - start &&
		   previous[old].hash == hashes[index] {
			line = previous[old]
			previous[old] = {}
			known = true
		}
		if !known && complete {
			if uses_rules {
				line = syntax_rules_line(syntax, &scratch, text[start:finish], mode)
				line.hash = hashes[index]
				known = true
			} else if time.tick_since(began) > CODE_SYNTAX_PASS_LIMIT {
				complete = false
			} else {
				line, known = syntax_call(syntax, text[start:finish], mode)
				if !known {
					for entry in previous {delete(entry.spans)}
					delete(previous)
					code_syntax_lines_clear(state)
					return code_syntax_tokenize(state, text, line_starts)
				}
				line.hash = hashes[index]
			}
		}
		if !known {
			line = {length = -1}
			append(&state.syntax_lines, line)
			code_emit(set, start, start, .Plain)
			continue
		}
		append(&state.syntax_lines, line)
		syntax_place(set, text, start, finish, line.spans)
		mode = line.after
	}
	append(&set.line_tokens, len(set.tokens))
	for entry in previous {delete(entry.spans)}
	delete(previous)
	return complete
}
