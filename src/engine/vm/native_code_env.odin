#+build !js
package luau

import "core:os"

// KINE_LUAU_NATIVE=0 keeps every script on the bytecode interpreter, for
// comparing performance or isolating a suspected native-code problem.
native_code_disabled_by_env :: proc() -> bool {
	return os.get_env("KINE_LUAU_NATIVE", context.temp_allocator) == "0"
}
