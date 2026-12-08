#+build linux
package crash

import "core:os"
import "core:strconv"
import "core:strings"

system_info :: proc(allocator := context.allocator) -> (info: System_Info) {
	if data, err := os.read_entire_file_from_path("/proc/cpuinfo", context.temp_allocator);
	   err == nil {

		fallback := ""
		text := string(data)
		for line in strings.split_lines_iterator(&text) {
			colon := strings.index_byte(line, ':')
			if colon < 0 {continue}
			key := strings.trim_space(line[:colon])
			value := strings.trim_space(line[colon + 1:])
			if value == "" {continue}
			if key == "model name" {
				info.cpu = normalize_name(value, allocator)
				break
			}
			if fallback == "" && (key == "Hardware" || key == "Model") {fallback = value}
		}
		if info.cpu == "" && fallback != "" {info.cpu = normalize_name(fallback, allocator)}
	}
	if data, err := os.read_entire_file_from_path("/proc/meminfo", context.temp_allocator);
	   err == nil {
		text := string(data)
		for line in strings.split_lines_iterator(&text) {
			if !strings.has_prefix(line, "MemTotal:") {continue}
			fields := strings.fields(line[len("MemTotal:"):], context.temp_allocator)
			if len(fields) >= 1 {
				if kib, ok := strconv.parse_u64(fields[0]); ok {info.ram_bytes = kib * 1024}
			}
			break
		}
	}
	return
}
