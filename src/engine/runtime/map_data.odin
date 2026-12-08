package engine_runtime

import services "../services"
import vm "../vm"
import "core:fmt"

Load_Map_From_Data :: proc(
	environment: ^Environment,
	script_vm: ^vm.VM,
	data: []u8,
	name: string,
) -> bool {
	if environment == nil || script_vm == nil || script_vm.L == nil {return false}
	if len(data) < 5 {
		fmt.eprintf(
			"Empty or invalid .kine map %s: expected a KINE header, received %d bytes\n",
			name,
			len(data),
		)
		return false
	}

	return services.Restore_Map(&environment.services, script_vm.L, data, name)
}
