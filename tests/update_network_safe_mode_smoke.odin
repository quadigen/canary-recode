package main

import "core:fmt"
import "core:os"

import services "../src/engine/services"
import target "../src/engine/target"

main :: proc() {
	target.set_mode(.Editor)
	disabled := false
	for arg in os.args[1:] {
		if arg == "--no-update" {disabled = true}
	}
	assert(services.EditorService_Updates_Disabled() == disabled)
	assert(services.update_service_enabled() == !disabled)
	fmt.println("UPDATE_NETWORK_SAFE_MODE_PASSED", disabled)
}
