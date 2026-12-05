#+build linux
#+build !js
package services

import "core:dynlib"
import "core:strings"
import posix "core:sys/posix"

// RTLD_DEEPBIND is a glibc/Linux extension (0x8). It gives a trusted plugin's
// own dependency group precedence over symbols already present in the process.
// Keep this opt-in: changing lookup order for every native extension is unsafe.
native_plugin_load_library_linux :: proc(path: string, deepbind: bool) -> (dynlib.Library, bool) {
	if !deepbind {
		return dynlib.load_library(path)
	}
	cpath, cpath_err := strings.clone_to_cstring(path, context.allocator)
	if cpath_err != nil {
		return nil, false
	}
	defer delete(cpath)

	flags := posix.RTLD_Flags{.NOW}
	flags += posix.RTLD_Flags{posix.RTLD_Flag_Bits(3)}
	handle := posix.dlopen(cpath, flags)
	return dynlib.Library(handle), handle != nil
}
