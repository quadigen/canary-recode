#+build js
package services

import "core:fmt"

log_service_console_output :: proc(tag, message: string) {
	if tag == "" {
		fmt.println(message)
	} else if tag == "ERROR" || tag == "WARN" {
		fmt.eprintf("[%s] %s\n", tag, message)
	} else {
		fmt.printf("[%s] %s\n", tag, message)
	}
}
