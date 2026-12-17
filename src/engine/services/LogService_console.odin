#+build !js
package services

import "core:os"
import "core:strings"
import "core:sync"

log_service_console_mutex: sync.Mutex


log_service_console_output :: proc(tag, message: string, force_stderr := false) {
	builder := strings.builder_make(0, len(tag) + len(message) + 4, context.temp_allocator)
	if tag != "" {
		strings.write_byte(&builder, '[')
		strings.write_string(&builder, tag)
		strings.write_string(&builder, "] ")
	}
	strings.write_string(&builder, message)
	strings.write_byte(&builder, '\n')
	stream := os.stderr if force_stderr || tag == "WARN" || tag == "ERROR" else os.stdout
	sync.mutex_lock(&log_service_console_mutex)
	defer sync.mutex_unlock(&log_service_console_mutex)
	_, _ = os.write(stream, builder.buf[:])
}
