package crash

import "core:fmt"
import "core:strings"


System_Info :: struct {
	cpu:       string,
	ram_bytes: u64,
}


format_ram :: proc(bytes: u64, allocator := context.allocator) -> string {
	if bytes == 0 {return ""}
	return fmt.aprintf("%.1f GB", f64(bytes) / f64(1 << 30), allocator = allocator)
}


@(private)
normalize_name :: proc(name: string, allocator := context.allocator) -> string {
	builder := strings.builder_make(0, len(name), allocator)
	pending_space := false
	for r in strings.trim_space(name) {
		if r == ' ' || r == '\t' {
			pending_space = true
			continue
		}
		if pending_space {strings.write_byte(&builder, ' ')}
		pending_space = false
		strings.write_rune(&builder, r)
	}
	return strings.to_string(builder)
}
