package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

import kineffi "../src/engine/bindings"

MONACO_HTML :: `<!doctype html>
<html>
<head>
<meta charset="utf-8">
<link rel="stylesheet" href="monaco/vs/editor/editor.main.css">
<style>html,body,#editor{width:100%;height:100%;margin:0;padding:0;overflow:hidden;background:transparent}</style>
</head>
<body>
<div id="editor"></div>
<script>
window.__kinePendingText = window.__kinePendingText || "";
(function(){
    var map={8:"Backspace",9:"Tab",13:"Enter",27:"Escape",32:"Space",33:"PageUp",34:"PageDown",35:"End",36:"Home",37:"ArrowLeft",38:"ArrowUp",39:"ArrowRight",40:"ArrowDown",45:"Insert",46:"Delete",16:"ShiftLeft",17:"ControlLeft",18:"AltLeft",91:"MetaLeft",92:"MetaRight",93:"ContextMenu",20:"CapsLock",144:"NumLock",145:"ScrollLock",186:"Semicolon",187:"Equal",188:"Comma",189:"Minus",190:"Period",191:"Slash",192:"Backquote",219:"BracketLeft",220:"Backslash",221:"BracketRight",222:"Quote"};
    function fillCode(e){
        if(e.code)return;
        var code=map[e.keyCode];
        if(!code&&e.keyCode>=65&&e.keyCode<=90)code="Key"+String.fromCharCode(e.keyCode);
        else if(!code&&e.keyCode>=48&&e.keyCode<=57)code="Digit"+String.fromCharCode(e.keyCode);
        else if(!code&&e.keyCode>=112&&e.keyCode<=123)code="F"+(e.keyCode-111);
        if(code){try{Object.defineProperty(e,"code",{value:code});}catch(err){}}
    }
    window.addEventListener("keydown",function(e){
        fillCode(e);
        if(e.key!=="Enter"||e.ctrlKey||e.metaKey||e.altKey||e.shiftKey)return;
        if(!e.target||!e.target.classList||!e.target.classList.contains("inputarea"))return;
        var ed=window.__kineEditor;
        if(!ed)return;
        if(document.querySelector(".monaco-editor .suggest-widget.visible"))return;
        var model=ed.getModel();
        if(!model)return;
        var selection=ed.getSelection();
        var position=selection?selection.getStartPosition():ed.getPosition();
        var endPosition=selection?selection.getEndPosition():position;
        var line=model.getLineContent(position.lineNumber);
        var baseIndent=(line.match(/^\s*/) || [""])[0];
        var before=line.slice(0,position.column-1).replace(/\s+$/,"");
        var rest=model.getLineContent(endPosition.lineNumber).slice(endPosition.column-1);
        var restIndent=(rest.match(/^\s*/) || [""])[0].length;
        var options=model.getOptions();
        var tabSize=options.tabSize || 4;
        var indentUnit=options.insertSpaces ? new Array(tabSize+1).join(" ") : "\t";
        var opensBlock=/(?:\bfunction\b\s*[\w.:]*\s*\([^()]*\)|\bthen|\bdo|\brepeat|\belse|[{(\[])\s*(?:--.*)?$/.test(before);
        var closesBlock=opensBlock&&/^\s*(?:(?:end|until|else|elseif)\b|[}\)\]])/.test(rest);
        var nextIndent=baseIndent+(opensBlock?indentUnit:"");
        var startColumn=before.length>0?before.length+1:position.column;
        var range=new monaco.Range(position.lineNumber,startColumn,endPosition.lineNumber,endPosition.column+restIndent);
        var inserted="\n"+nextIndent+(closesBlock?"\n"+baseIndent:"");
        ed.executeEdits("kine-enter",[{range:range,text:inserted,forceMoveMarkers:true}]);
        var nextPosition={lineNumber:position.lineNumber+1,column:nextIndent.length+1};
        ed.setPosition(nextPosition);
        ed.revealPositionInCenterIfOutsideViewport(nextPosition);
        ed.focus();
        e.preventDefault();
        e.stopPropagation();
    },true);
    window.addEventListener("keyup",fillCode,true);
})();
</script>
<script src="kinemium-monaco.js"></script>
<script src="monaco/vs/loader.js"></script>
<script>
require.config({paths:{vs:"monaco/vs"}});
require(["vs/editor/editor.main"], function() {
    if (window.__kineRegisterKinemiumLanguage) window.__kineRegisterKinemiumLanguage(monaco);
    const editor = monaco.editor.create(document.getElementById("editor"), {
        value: window.__kinePendingText || "",
        language: monaco.languages.getLanguages().some(function(l){return l.id==="kinemium";}) ? "kinemium" : "lua",
        theme: "vs-dark",
        automaticLayout: true,
        minimap: {enabled: true},
        fontSize: 14
    });
    window.__kineEditor = editor;
    window.__kineSetLanguage = function(language) {
        monaco.editor.setModelLanguage(editor.getModel(), language);
        return true;
    };
    window.__kineEditorReady = true;
    window.__kineGetText = function() { return editor.getValue(); };
    window.__kineSetText = function(value) {
        var previous = editor.getValue();
        if (typeof value !== "string" || previous === value) return;
        var oldModel = editor.getModel(), pos = editor.getPosition(), sel = editor.getSelection();
        var anchorPosition = sel ? {lineNumber: sel.selectionStartLineNumber, column: sel.selectionStartColumn} : null;
        var activePosition = sel ? {lineNumber: sel.positionLineNumber, column: sel.positionColumn} : pos;
        var anchorOffset = oldModel && anchorPosition ? oldModel.getOffsetAt(anchorPosition) : null;
        var activeOffset = oldModel && activePosition && sel ? oldModel.getOffsetAt(activePosition) : null;
        var cursorOffset = oldModel && pos ? oldModel.getOffsetAt(pos) : null;
        var prefix = 0, prefixLimit = Math.min(previous.length, value.length);
        while (prefix < prefixLimit && previous.charCodeAt(prefix) === value.charCodeAt(prefix)) prefix++;
        function splitsSurrogatePair(text, offset) {
            if (offset <= 0 || offset >= text.length) return false;
            var before = text.charCodeAt(offset - 1), after = text.charCodeAt(offset);
            return before >= 0xD800 && before <= 0xDBFF && after >= 0xDC00 && after <= 0xDFFF;
        }
        if (splitsSurrogatePair(previous, prefix) || splitsSurrogatePair(value, prefix)) prefix--;
        var suffix = 0;
        while (suffix < previous.length - prefix && suffix < value.length - prefix && previous.charCodeAt(previous.length - suffix - 1) === value.charCodeAt(value.length - suffix - 1)) suffix++;
        while (suffix > 0 && (splitsSurrogatePair(previous, previous.length - suffix) || splitsSurrogatePair(value, value.length - suffix))) suffix--;
        var previousChangedEnd = previous.length - suffix, nextChangedEnd = value.length - suffix;
        function mapOffset(offset) {
            if (typeof offset !== "number") return null;
            offset = Math.min(Math.max(offset, 0), previous.length);
            if (offset <= prefix) return offset;
            if (offset >= previousChangedEnd) return Math.min(value.length, Math.max(0, offset + value.length - previous.length));
            return prefix + Math.min(offset - prefix, nextChangedEnd - prefix);
        }
        function countLineBreaks(text, start, end) {
            var count = 0;
            for (var i = start; i < end; i++) if (text.charCodeAt(i) === 10) count++;
            return count;
        }
        var lineDelta = countLineBreaks(value, prefix, nextChangedEnd) - countLineBreaks(previous, prefix, previousChangedEnd);
        function mapPosition(offset, original, model) {
            if (typeof offset !== "number") return null;
            if (lineDelta === 0 && offset > prefix && offset < previousChangedEnd && original) {
                var line = Math.min(Math.max(original.lineNumber, 1), model.getLineCount());
                return {lineNumber: line, column: Math.min(Math.max(original.column, 1), model.getLineMaxColumn(line))};
            }
            return model.getPositionAt(mapOffset(offset));
        }
        editor.setValue(value);
        var model = editor.getModel();
        if (model) {
            if (anchorOffset !== null && activeOffset !== null) {
                var anchor = mapPosition(anchorOffset, anchorPosition, model), active = mapPosition(activeOffset, activePosition, model);
                editor.setSelection({selectionStartLineNumber: anchor.lineNumber, selectionStartColumn: anchor.column, positionLineNumber: active.lineNumber, positionColumn: active.column});
            } else if (cursorOffset !== null) {
                editor.setPosition(mapPosition(cursorOffset, pos, model));
            }
        }
    };
});
</script>
</body>
</html>`

fail :: proc(message: string) {
	fmt.eprintln("MONACO_EMBEDDED_SMOKE_FAILED:", message)
	os.exit(1)
}

main :: proc() {
	if !kineffi.Kine_Html_Ensure_Embedded() {
		fail("embedded HTML assets were not registered")
	}
	if !kineffi.Kine_Html_Initialize(nil) {
		fail("HTML renderer initialization failed")
	}

	handle := kineffi.Kine_Html_Create_View(640, 400)
	if handle == 0 {fail("view creation failed")}

	html := strings.clone_to_cstring(MONACO_HTML)
	loaded := kineffi.Kine_Html_Load_HTML(
		handle,
		html,
		cstring("file:///__kine_monaco.html"),
	)
	delete(html)
	if !loaded {fail("monaco html load failed")}

	source := "local x = 1\nprint(x)\n"
	source_c := strings.clone_to_cstring(source)
	kineffi.Kine_Html_Set_Text(handle, source_c)
	delete(source_c)

	ready := false
	for _ in 0 ..< 600 {
		time.sleep(time.Millisecond * 10)
		if !kineffi.Kine_Html_Render_View(handle) {fail("render failed")}
		buffer: [8]u8
		if kineffi.Kine_Html_Evaluate(
			   handle,
			   cstring("window.__kineEditorReady === true ? '1' : '0'"),
			   &buffer[0],
			   u64(len(buffer)),
		   ) &&
		   buffer[0] == '1' {
			ready = true
			break
		}
	}
	if !ready {
		diag: [256]u8
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"(document.readyState) + ' monaco=' + typeof monaco + ' require=' + typeof require + ' ready=' + String(window.__kineEditorReady)",
			),
			&diag[0],
			u64(len(diag)),
		)
		fail(fmt.tprintf("monaco editor never became ready: %s", string(diag[:])))
	}

	for _ in 0 ..< 10 {
		if !kineffi.Kine_Html_Render_View(handle) {fail("render after ready failed")}
	}

	required := kineffi.Kine_Html_Get_Text(handle, nil, 0)
	if required == 0 {fail("monaco text is empty")}
	buffer := make([]u8, int(required) + 1)
	actual := kineffi.Kine_Html_Get_Text(handle, &buffer[0], u64(len(buffer)))
	actual = min(actual, required)
	value := string(buffer[:int(actual)])
	mismatch := value != source
	got := strings.clone(value)
	delete(buffer)
	if mismatch {fail(fmt.tprintf("monaco text round-trip mismatch: got %q want %q", got, source))}

	{
		setup_buffer: [64]u8
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"window.__kineEditor.setPosition({lineNumber:1,column:6}); window.__kineEditor.focus(); 'ok'",
			),
			&setup_buffer[0],
			u64(len(setup_buffer)),
		)
	}
	kineffi.Kine_Html_Focus(handle, true)
	kineffi.Kine_Html_Key(handle, 0, 40, 0)
	kineffi.Kine_Html_Key(handle, 1, 40, 0)
	for _ in 0 ..< 5 {
		time.sleep(time.Millisecond * 10)
		kineffi.Kine_Html_Render_View(handle)
	}
	{
		required_after := kineffi.Kine_Html_Get_Text(handle, nil, 0)
		after_buffer := make([]u8, int(required_after) + 1)
		actual_after := kineffi.Kine_Html_Get_Text(
			handle,
			&after_buffer[0],
			u64(len(after_buffer)),
		)
		actual_after = min(actual_after, required_after)
		after_value := string(after_buffer[:int(actual_after)])
		missing_newline := !strings.contains(after_value, "local\n")
		duplicate_newline := strings.contains(after_value, "local\n\n")
		after_clone := strings.clone(after_value)
		delete(after_buffer)
		if missing_newline {fail(fmt.tprintf("enter did not insert a newline: %q", after_clone))}
		if duplicate_newline {fail(fmt.tprintf("enter inserted duplicate newlines: %q", after_clone))}
		delete(after_clone)

		cursor_buffer: [32]u8
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"(()=>{const p=window.__kineEditor.getPosition();return p.lineNumber+','+p.column;})()",
			),
			&cursor_buffer[0],
			u64(len(cursor_buffer)),
		)
		cursor_end := strings.index_byte(string(cursor_buffer[:]), 0)
		if cursor_end < 0 {cursor_end = len(cursor_buffer)}
		cursor_value := string(cursor_buffer[:cursor_end])
		if cursor_value != "2,1" {
			fail(
				fmt.tprintf(
					"Enter moved caret to an unexpected position: %s (expected 2,1)",
					cursor_value,
				),
			)
		}

		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"(()=>{const e=window.__kineEditor;e.setValue('if true then');e.setPosition({lineNumber:1,column:13});const input=document.querySelector('.monaco-editor .inputarea');input.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',keyCode:13,which:13,bubbles:true,cancelable:true}));const p=e.getPosition();return p.lineNumber+','+p.column+','+e.getValue().endsWith('\\n    ');})()",
			),
			&cursor_buffer[0],
			u64(len(cursor_buffer)),
		)
		cursor_end = strings.index_byte(string(cursor_buffer[:]), 0)
		if cursor_end < 0 {cursor_end = len(cursor_buffer)}
		cursor_value = string(cursor_buffer[:cursor_end])
		if cursor_value != "2,5,true" {
			fail(
				fmt.tprintf(
					"Enter block indentation failed: %s (expected 2,5,true)",
					cursor_value,
				),
			)
		}
	}

	{
		restore_buffer: [96]u8
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"(()=>{const e=window.__kineEditor;e.setValue('first\\nsecond\\nlast');e.setPosition({lineNumber:3,column:5});window.__kineSetText('first\\nsecond\\nlatest');const p=e.getPosition();return p.lineNumber+','+p.column;})()",
			),
			&restore_buffer[0],
			u64(len(restore_buffer)),
		)
		restore_end := strings.index_byte(string(restore_buffer[:]), 0)
		if restore_end < 0 {restore_end = len(restore_buffer)}
		restore_value := string(restore_buffer[:restore_end])
		if restore_value != "3,7" {
			fail(fmt.tprintf("setText did not keep the caret after the unchanged suffix: %s (expected 3,7)", restore_value))
		}

		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"(()=>{const e=window.__kineEditor;e.setValue('first\\nsecond\\nlatest');e.setSelection({selectionStartLineNumber:2,selectionStartColumn:2,positionLineNumber:3,positionColumn:4});window.__kineSetText('first\\nsecond!\\nlatest!');const s=e.getSelection();return s.selectionStartLineNumber+','+s.selectionStartColumn+','+s.positionLineNumber+','+s.positionColumn;})()",
			),
			&restore_buffer[0],
			u64(len(restore_buffer)),
		)
		restore_end = strings.index_byte(string(restore_buffer[:]), 0)
		if restore_end < 0 {restore_end = len(restore_buffer)}
		restore_value = string(restore_buffer[:restore_end])
		if restore_value != "2,2,3,4" {
			fail(fmt.tprintf("setText lost a selection: %s (expected 2,2,3,4)", restore_value))
		}

		offset_buffer: [128]u8
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"(()=>{const e=window.__kineEditor,r=[];e.setValue('alpha\\nbeta\\ngamma');e.setPosition({lineNumber:2,column:3});window.__kineSetText('prefix\\nalpha\\nbeta\\ngamma');let p=e.getPosition();r.push(p.lineNumber+','+p.column);e.setValue('prefix\\nalpha\\nbeta\\ngamma');e.setPosition({lineNumber:3,column:3});window.__kineSetText('alpha\\nbeta\\ngamma');p=e.getPosition();r.push(p.lineNumber+','+p.column);e.setValue('alpha\\nbeta\\ngamma');e.setSelection({selectionStartLineNumber:3,selectionStartColumn:4,positionLineNumber:1,positionColumn:2});window.__kineSetText('prefix\\nalpha\\nbeta\\ngamma');let s=e.getSelection();r.push(s.selectionStartLineNumber+','+s.selectionStartColumn+','+s.positionLineNumber+','+s.positionColumn);e.setValue('alpha\\nbeta');e.setPosition({lineNumber:2,column:3});window.__kineSetText('\\uD83D\\uDE80\\nalpha\\nbeta');p=e.getPosition();r.push(p.lineNumber+','+p.column);return r.join('|');})()",
			),
			&offset_buffer[0],
			u64(len(offset_buffer)),
		)
		offset_end := strings.index_byte(string(offset_buffer[:]), 0)
		if offset_end < 0 {offset_end = len(offset_buffer)}
		offset_value := string(offset_buffer[:offset_end])
		if offset_value != "3,3|2,3|4,4,2,2|3,3" {
			fail(fmt.tprintf("setText did not map cursor/selection offsets across document edits: %s (expected 3,3|2,3|4,4,2,2|3,3)", offset_value))
		}

		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"(()=>{const e=window.__kineEditor;e.setValue('first\\nsecond\\nlatest');e.setPosition({lineNumber:3,column:7});const input=document.querySelector('.monaco-editor .inputarea');input.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',keyCode:13,which:13,bubbles:true,cancelable:true}));const p=e.getPosition();return p.lineNumber+','+p.column+','+e.getValue().endsWith('\\n');})()",
			),
			&restore_buffer[0],
			u64(len(restore_buffer)),
		)
		restore_end = strings.index_byte(string(restore_buffer[:]), 0)
		if restore_end < 0 {restore_end = len(restore_buffer)}
		restore_value = string(restore_buffer[:restore_end])
		if restore_value != "4,1,true" {
			fail(fmt.tprintf("Enter at end-of-file moved the cursor incorrectly: %s (expected 4,1,true)", restore_value))
		}
	}

	{
		language_buffer: [64]u8
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring("window.__kineEditor.getModel().getLanguageId()"),
			&language_buffer[0],
			u64(len(language_buffer)),
		)
		language_end := strings.index_byte(string(language_buffer[:]), 0)
		if language_end < 0 {language_end = len(language_buffer)}
		if string(language_buffer[:language_end]) != "kinemium" {
			fail(
				fmt.tprintf(
					"expected kinemium language, got %s",
					string(language_buffer[:language_end]),
				),
			)
		}
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring("window.__kineSetLanguage('cpp')"),
			nil,
			0,
		)
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring("window.__kineSetLanguage('kinemium')"),
			nil,
			0,
		)
		kineffi.Kine_Html_Render_View(handle)
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring("window.__kineEditor.getModel().getLanguageId()"),
			&language_buffer[0],
			u64(len(language_buffer)),
		)
		language_end = strings.index_byte(string(language_buffer[:]), 0)
		if language_end < 0 {language_end = len(language_buffer)}
		if string(language_buffer[:language_end]) != "kinemium" {
			fail("Monaco language switching did not restore Kinemium")
		}
	}

	{
		setup_buffer: [128]u8
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"window.__kineEditor.setValue(Array.from({length:80},(_,i)=>'line '+i).join('\\n')); String(window.__kineEditor.getModel().getLineCount())",
			),
			&setup_buffer[0],
			u64(len(setup_buffer)),
		)
		for _ in 0 ..< 8 {
			time.sleep(time.Millisecond * 10)
			kineffi.Kine_Html_Render_View(handle)
		}
		scroll_setup: [128]u8
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring(
				"window.__kineEditor.setScrollTop(300); String(window.__kineEditor.getScrollTop())",
			),
			&scroll_setup[0],
			u64(len(scroll_setup)),
		)
		kineffi.Kine_Html_Mouse(handle, 0, 200, 150, 0)
		kineffi.Kine_Html_Scroll(handle, 0, -2)
		for _ in 0 ..< 8 {
			time.sleep(time.Millisecond * 10)
			kineffi.Kine_Html_Render_View(handle)
		}
		scroll_buffer: [32]u8
		kineffi.Kine_Html_Evaluate(
			handle,
			cstring("String(window.__kineEditor.getScrollTop())"),
			&scroll_buffer[0],
			u64(len(scroll_buffer)),
		)
		scroll_end := strings.index_byte(string(scroll_buffer[:]), 0)
		if scroll_end < 0 {scroll_end = len(scroll_buffer)}
		scroll_top := 0
		for digit in string(scroll_buffer[:scroll_end]) {
			if digit >= '0' && digit <= '9' {scroll_top = scroll_top * 10 + int(digit - '0')}
		}
		if scroll_top < 330 || scroll_top > 400 {
			setup_end := strings.index_byte(string(scroll_setup[:]), 0)
			if setup_end < 0 {setup_end = len(scroll_setup)}
			fail(
				fmt.tprintf(
					"unexpected scroll delta: scrollTop=%d after 57px from 300; setup=%s",
					scroll_top,
					string(scroll_setup[:setup_end]),
				),
			)
		}
	}

	width: i32
	height: i32
	row_bytes: u32
	pixels := kineffi.Kine_Html_Get_Pixels(handle, &width, &height, &row_bytes)
	if pixels == nil || width != 1280 || height != 800 {fail("unexpected pixel dimensions")}
	visible := 0
	pixel_data := transmute([^]u8)pixels
	for y in 0 ..< int(height) {
		for x in 0 ..< int(width) {
			if pixel_data[int(row_bytes) * y + x * 4 + 3] > 16 {visible += 1}
		}
	}
	if visible < 500 {fail("monaco rendered too few visible pixels")}

	kineffi.Kine_Html_Focus(handle, true)
	kineffi.Kine_Html_Mouse(handle, 0, 24, 24, 0)
	kineffi.Kine_Html_Mouse(handle, 1, 24, 24, 0)
	kineffi.Kine_Html_Mouse(handle, 2, 24, 24, 0)
	kineffi.Kine_Html_Scroll(handle, 0, -1)
	kineffi.Kine_Html_Key(handle, 0, 40, 0)
	kineffi.Kine_Html_Key(handle, 1, 40, 0)
	kineffi.Kine_Html_Text(handle, cstring("y"))
	for _ in 0 ..< 5 {kineffi.Kine_Html_Render_View(handle)}

	if !kineffi.Kine_Html_Resize_View(handle, 320, 200) {fail("resize failed")}
	if !kineffi.Kine_Html_Render_View(handle) {fail("render after resize failed")}

	kineffi.Kine_Html_Destroy_View(handle)
	kineffi.Kine_Html_Shutdown()

	fmt.println("MONACO_EMBEDDED_SMOKE_PASSED visible_pixels:", visible)
	os.exit(0)
}
