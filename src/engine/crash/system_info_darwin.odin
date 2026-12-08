#+build darwin
package crash

import "core:sys/unix"

system_info :: proc(allocator := context.allocator) -> (info: System_Info) {
	brand: [256]u8
	if unix.sysctlbyname("machdep.cpu.brand_string", &brand) {
		info.cpu = normalize_name(string(cstring(raw_data(brand[:]))), allocator)
	}
	memory: u64
	if unix.sysctlbyname("hw.memsize", &memory) {info.ram_bytes = memory}
	return
}
