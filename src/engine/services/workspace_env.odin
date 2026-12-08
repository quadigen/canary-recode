#+build !js
package services

import "core:os"


workspace_env_flag :: proc(name: string) -> bool {
	value := os.get_env_alloc(name, context.temp_allocator)
	return value != "" && value != "0"
}
