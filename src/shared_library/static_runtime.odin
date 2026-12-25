package shared_library

import odin_runtime "base:runtime"

runtime_started := runtime_mark_started()

runtime_mark_started :: proc "contextless" () -> bool {
	return true
}

ensure_runtime :: proc "contextless" () {
	if runtime_started {return}
	context = odin_runtime.default_context()
	odin_runtime._startup_runtime()
}

when ODIN_BUILD_MODE == .Static {
	static_runtime_initialized: bool

	@(export)
	Kinemium_StaticInitialize :: proc "c" () -> bool {
		if static_runtime_initialized {return true}
		context = odin_runtime.default_context()
		odin_runtime._startup_runtime()
		static_runtime_initialized = true
		return true
	}

	@(export)
	Kinemium_StaticShutdown :: proc "c" () {
		if !static_runtime_initialized {return}
		context = odin_runtime.default_context()
		odin_runtime._cleanup_runtime()
		static_runtime_initialized = false
	}
} else {
	@(export)
	Kinemium_StaticInitialize :: proc "c" () -> bool {
		return false
	}

	@(export)
	Kinemium_StaticShutdown :: proc "c" () {
	}
}
