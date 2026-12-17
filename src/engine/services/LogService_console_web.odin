#+build js
package services

import "core:fmt"

log_service_console_output :: proc(tag, message: string, force_stderr := false) {
	if tag == "" {
		if force_stderr {
			fmt.eprintln(message)
		} else {
			fmt.println(message)
		}
	} else if force_stderr || tag == "ERROR" || tag == "WARN" {
		fmt.eprintf("[%s] %s\n", tag, message)
	} else {
		fmt.printf("[%s] %s\n", tag, message)
	}
}
