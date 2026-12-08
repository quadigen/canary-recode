

package crash_smoke

import "base:intrinsics"
import "base:runtime"
import "core:sys/posix"

import crash "../../../src/engine/crash"

foreign _ {
	@(link_name = "__$startup_runtime")
	odin_startup_runtime :: proc "odin" () ---
}

@(export, link_name = "Kine_CrashSmoke_Run")
crash_smoke_run :: proc "c" (dsn, database: cstring) -> bool {
	context = runtime.default_context()
	odin_startup_runtime()
	posix.setenv(crash.SENTRY_DSN_ENV, dsn, true)
	posix.setenv(crash.DATABASE_ENV, database, true)
	crash.scrub_process_strings()

	tags := [?]crash.Annotation{{"build_target", "android-smoke"}}
	if !crash.install(
		crash.Install_Options {
			release = "android-smoke-release",
			environment = "test",
			tags = tags[:],
		},
	) {
		return false
	}
	crash.set_gpu("Smoke Test GPU 9000", "Smoke Vendor", "OpenGL ES")
	return true
}

@(export, link_name = "Kine_CrashSmoke_Crash")
crash_smoke_crash :: proc "c" () {
	intrinsics.volatile_store((^int)(nil), 42)
}
