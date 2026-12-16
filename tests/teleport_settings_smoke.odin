#+build !js
package main

import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	v := vm.New()
	env: runtime.Environment
	runtime.Environment_Init(&env, &v, nil, .Editor)
	defer {
		vm.Close(&v)
		runtime.Environment_Destroy(&env)
	}
	ok, err := vm.RunInternal(
		&v,
		`
local teleport = game:GetService("TeleportService")
assert(teleport:GetTeleportSetting("missing") == nil)
local history = { "help", "kill Player1" }
teleport:SetTeleportSetting("CMDR_COMMAND_HISTORY", history)
local loaded = teleport:GetTeleportSetting("CMDR_COMMAND_HISTORY")
assert(loaded == history)
assert(loaded[1] == "help" and loaded[2] == "kill Player1")
table.insert(loaded, "ping")
assert(teleport:GetTeleportSetting("CMDR_COMMAND_HISTORY")[3] == "ping")
teleport:SetTeleportSetting("CMDR_COMMAND_HISTORY", { "fresh" })
assert(teleport:GetTeleportSetting("CMDR_COMMAND_HISTORY")[1] == "fresh")
assert(teleport:GetTeleportSetting("CMDR_COMMAND_HISTORY")[2] == nil)
teleport:SetTeleportSetting("answer", 42)
assert(teleport:GetTeleportSetting("answer") == 42)
teleport:SetTeleportSetting("answer", nil)
assert(teleport:GetTeleportSetting("answer") == nil)
assert(not pcall(function() teleport:SetTeleportSetting("", 1) end))
assert(not pcall(function() teleport:GetTeleportSetting() end))
`,
		"teleport_settings",
	)
	if !ok {
		fmt.eprintln(err)
		panic("teleport settings smoke failed")
	}
	delete(err)
	fmt.println("TELEPORT_SETTINGS_SMOKE_PASSED")
}
