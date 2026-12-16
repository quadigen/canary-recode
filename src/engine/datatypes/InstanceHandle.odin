package datatypes

import "core:fmt"

InstanceHandle :: struct {
	target_id:  UniqueId,
	network_id: u32,
}

InstanceHandle_IsEmpty :: proc(handle: InstanceHandle) -> bool {
	return handle.target_id == UniqueId{} && handle.network_id == 0
}

InstanceHandle_Equal :: proc(a, b: InstanceHandle) -> bool {
	if InstanceHandle_IsEmpty(a) && InstanceHandle_IsEmpty(b) {
		return true
	}
	if a.target_id != (UniqueId{}) && b.target_id != (UniqueId{}) {
		return a.target_id == b.target_id
	}
	if a.network_id != 0 && b.network_id != 0 {
		return a.network_id == b.network_id
	}
	return false
}

InstanceHandle_ToString :: proc(handle: InstanceHandle) -> string {
	if InstanceHandle_IsEmpty(handle) {
		return "InstanceHandle(nil)"
	}
	if handle.target_id != (UniqueId{}) {
		return fmt.aprintf("InstanceHandle(%s)", UniqueId_ToString(handle.target_id))
	}
	return fmt.aprintf("InstanceHandle(net:%d)", handle.network_id)
}
