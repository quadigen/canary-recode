#+build !js
package engine_runtime

import services "../services"
import vm "../vm"
import "core:fmt"
import "core:os"
import "core:strings"

Load_Map :: proc(environment: ^Environment, script_vm: ^vm.VM, path: string) -> bool {
	if environment == nil || script_vm == nil || script_vm.L == nil || path == "" {return false}
	if !strings.has_suffix(path, ".kine") && !strings.has_suffix(path, ".KINE") {
		fmt.eprintf("Map path must end in .kine: %s\n", path)
		return false
	}
	if !os.exists(path) {
		fmt.eprintf("Map file does not exist: %s\n", path)
		return false
	}
	data, err := os.read_entire_file(path, context.allocator)
	if err != nil {
		fmt.eprintf("Map file could not be read: %s\n", path)
		return false
	}
	defer delete(data)
	if len(data) < 5 {
		fmt.eprintf(
			"Empty or invalid .kine map %s: expected a KINE header, received %d bytes\n",
			path,
			len(data),
		)
		return false
	}
	return Load_Map_From_Data(environment, script_vm, data, path)
}
