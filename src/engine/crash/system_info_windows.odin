#+build windows
package crash

import win "core:sys/windows"

system_info :: proc(allocator := context.allocator) -> (info: System_Info) {
	name: [256]u16
	size := win.DWORD(size_of(name))
	status := win.RegGetValueW(
		win.HKEY_LOCAL_MACHINE,
		win.L("HARDWARE\\DESCRIPTION\\System\\CentralProcessor\\0"),
		win.L("ProcessorNameString"),
		win.RRF_RT_REG_SZ,
		nil,
		raw_data(name[:]),
		&size,
	)
	if status == 0 {
		if utf8, err := win.wstring_to_utf8(
			win.wstring(raw_data(name[:])),
			-1,
			context.temp_allocator,
		); err == nil {
			info.cpu = normalize_name(utf8, allocator)
		}
	}
	memory := win.MEMORYSTATUSEX {
		dwLength = size_of(win.MEMORYSTATUSEX),
	}
	if win.GlobalMemoryStatusEx(&memory) {info.ram_bytes = u64(memory.ullTotalPhys)}
	return
}
