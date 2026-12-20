package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	source := `
local box = Instance.new("TextBox")
box.Text = "hello world"

-- SetSelection(start, end) uses 1-based character positions, like the
-- SelectionStart/SelectionEnd properties.
box:SetSelection(1, 6)
assert(box.SelectionStart == 1, "SelectionStart after SetSelection(1, 6): " .. tostring(box.SelectionStart))
assert(box.SelectionEnd == 6, "SelectionEnd after SetSelection(1, 6): " .. tostring(box.SelectionEnd))
assert(box.SelectedText == "hello", "SelectedText after SetSelection(1, 6): " .. tostring(box.SelectedText))

-- Selecting to one past the last character selects everything.
box:SetSelection(1, 12)
assert(box.SelectedText == "hello world", "SelectedText after full SetSelection: " .. tostring(box.SelectedText))

-- Reversed ranges select the same span.
box:SetSelection(7, 1)
assert(box.SelectedText == "hello ", "SelectedText after reversed SetSelection: " .. tostring(box.SelectedText))

-- Out-of-range positions clamp instead of raising.
box:SetSelection(0, 1000)
assert(box.SelectedText == "hello world", "SelectedText after clamped SetSelection: " .. tostring(box.SelectedText))

-- The editor rename flow: CaptureFocus + SelectAll must not raise
-- "unknown method" from a deferred task.
box:CaptureFocus()
box:SelectAll()
assert(box.SelectedText == "hello world", "SelectedText after SelectAll: " .. tostring(box.SelectedText))

box:ClearSelection()
assert(box.SelectedText == "", "SelectedText after ClearSelection: " .. tostring(box.SelectedText))

box:SetSelection(2, 6)
box:ReleaseFocus()
box:CaptureFocus()
assert(box:IsFocused(), "CaptureFocus did not focus the box")
assert(box.CursorPosition == 6, "CaptureFocus moved the cursor: " .. tostring(box.CursorPosition))
assert(box.SelectedText == "ello", "CaptureFocus collapsed the selection: " .. tostring(box.SelectedText))

box:ReleaseFocus()
box.CursorPosition = 3
box:CaptureFocus()
assert(box.CursorPosition == 3, "CaptureFocus moved a preset cursor: " .. tostring(box.CursorPosition))

box:Destroy()
`
	ok, err := vm.Run(&script_vm, source, "textbox_set_selection_smoke")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("TextBox SetSelection smoke failed")
	}
	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("TEXTBOX_SET_SELECTION_SMOKE_PASSED")
}
