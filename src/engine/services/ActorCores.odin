#+build !js
package services

import "core:os"

parallel_core_count :: proc() -> int {
	return os.get_processor_core_count()
}
