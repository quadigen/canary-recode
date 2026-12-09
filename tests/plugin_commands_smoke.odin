package main

// Plugin command API: PluginAction shortcuts dispatched from real key
// events, Trigger, and GetPluginActions/FindPluginAction.

import engine_runtime "../src/engine/runtime"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"
import "vendor:sdl3"

run :: proc(v: ^vm.VM, name, source: string) {
	ok, err := vm.RunInternal(v, source, name)
	if !ok {fmt.eprintln(name); fmt.eprintln(err); panic("plugin commands smoke failed")}
}

key :: proc(e: ^engine_runtime.Environment, v: ^vm.VM, code: sdl3.Scancode, down: bool) {
	event: sdl3.Event
	event.type = down ? .KEY_DOWN : .KEY_UP
	event.key.scancode = code
	engine_runtime.Environment_SetEvent(e, v, event)
}

chord :: proc(e: ^engine_runtime.Environment, v: ^vm.VM, mods: []sdl3.Scancode, code: sdl3.Scancode) {
	for m in mods {key(e, v, m, true)}
	key(e, v, code, true)
	key(e, v, code, false)
	#reverse for m in mods {key(e, v, m, false)}
}

main :: proc() {
	target.set_mode(.Editor)
	v := vm.New()
	e: engine_runtime.Environment
	engine_runtime.Environment_Init(&e, &v, nil, .Editor)

	run(&v, "setup", `
local plugin = game:GetService("Plugin")
fired = {}
began = {}
game:GetService("UserInputService").InputBegan:Connect(function(input)
	table.insert(began, input.KeyCode.Name)
end)
local format = plugin:CreatePluginAction("kinemium.format", "Format Selection", "Formats the selection", "", true)
format.Triggered:Connect(function() table.insert(fired, "format") end)
assert(format.Shortcut == "")
format.Shortcut = "Ctrl+Shift+F"
assert(format.Shortcut == "Ctrl+Shift+F")
local quick = plugin:CreatePluginAction("kinemium.quick", "Quick Action", "", "", true)
quick.Triggered:Connect(function() table.insert(fired, "quick") end)
quick.Shortcut = "alt+1"
assert(not pcall(function() quick.Shortcut = "Ctrl+Shift+F" end), "duplicate chords are rejected")
assert(not pcall(function() quick.Shortcut = "Ctrl+Banana" end), "unknown keys are rejected")
assert(not pcall(function() quick.Shortcut = "Ctrl+Shift" end), "a chord needs a non-modifier key")

local names = {}
for _, action in plugin:GetPluginActions() do names[action.ActionId] = action end
assert(names["kinemium.format"] == format and names["kinemium.quick"] == quick)
assert(plugin:FindPluginAction("kinemium.quick") == quick and plugin:FindPluginAction("missing") == nil)
quick:Trigger()
assert(fired[1] == "quick", "Trigger runs the action")
quickAction, formatAction = quick, format
`)
	chord(&e, &v, {.LCTRL, .LSHIFT}, .F)
	chord(&e, &v, {.LALT}, ._1)
	chord(&e, &v, {.LCTRL}, .F)
	run(&v, "check", `
assert(fired[2] == "format" and fired[3] == "quick" and #fired == 3, "shortcuts fire their actions: " .. table.concat(fired, ","))
local fCount = 0
for _, name in began do if name == "F" then fCount += 1 end end
assert(fCount == 1, "only the unclaimed Ctrl+F reaches InputBegan, got " .. fCount)
formatAction.Enabled = false
`)
	chord(&e, &v, {.LCTRL, .LSHIFT}, .F)
	run(&v, "disabled", `
assert(#fired == 3, "disabled actions ignore their shortcut")
local fCount = 0
for _, name in began do if name == "F" then fCount += 1 end end
assert(fCount == 2, "a disabled action's chord reaches the game")
quickAction.Shortcut = ""
`)
	chord(&e, &v, {.LALT}, ._1)
	run(&v, "cleared", `assert(#fired == 3, "a cleared shortcut no longer fires")`)

	fmt.println("PLUGIN_COMMANDS_SMOKE_PASSED")
	engine_runtime.Environment_Destroy(&e)
}
