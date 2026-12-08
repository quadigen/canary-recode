#+build !js
package crash

import "core:c"
import "core:fmt"
import "core:os"
import "core:strings"

import fsutil "../fsutil"


ANDROID :: #config(KINE_ANDROID, false)
SUPPORTED :: ODIN_OS == .Linux || ODIN_OS == .Windows || ODIN_OS == .Darwin

when SUPPORTED {
	when ANDROID {


		foreign import kine_crashpad "system:kine_crashpad"
	} else when ODIN_OS == .Windows {
		foreign import kine_crashpad {"../../../vendor/build/lib/kine_crashpad.lib", "system:advapi32.lib", "system:dbghelp.lib", "system:powrprof.lib", "system:rpcrt4.lib", "system:user32.lib", "system:version.lib", "system:winhttp.lib"}
	} else when ODIN_OS == .Darwin {
		foreign import kine_crashpad {"../../../vendor/build/lib/KinemiumLibs.a", "system:c++", "system:bsm", "system:ApplicationServices.framework", "system:CoreFoundation.framework", "system:Foundation.framework", "system:IOKit.framework", "system:Security.framework"}
	} else {
		foreign import kine_crashpad {"../../../vendor/build/lib/KinemiumLibs.a", "system:curl", "system:z", "system:stdc++", "system:pthread"}
	}

	@(default_calling_convention = "c")
	foreign kine_crashpad {
		kine_crashpad_start :: proc(handler_path, database_dir, upload_url: cstring, annotation_keys, annotation_values: [^]cstring, annotation_count: c.int) -> bool ---
		kine_crashpad_set_annotation :: proc(key, value: cstring) ---
		kine_crashpad_is_started :: proc() -> bool ---
		kine_crashpad_handler_main :: proc(argc: c.int, argv: [^]cstring) -> c.int ---
	}
}


run_watchdog :: proc(args: []string) -> int {
	when SUPPORTED {
		if !is_watchdog_invocation(args) {return 1}


		argv := make([]cstring, len(args), context.temp_allocator)
		argc := 0
		for arg, index in args {
			if index == 1 {continue}
			argv[argc] = strings.clone_to_cstring(arg, context.temp_allocator)
			argc += 1
		}
		argv[argc] = nil
		return int(kine_crashpad_handler_main(c.int(argc), raw_data(argv)))
	} else {
		return 1
	}
}


database_directory :: proc(allocator := context.allocator) -> (dir: string, ok: bool) {
	if override, found := os.lookup_env(DATABASE_ENV, allocator); found {
		if override != "" {return override, true}
		delete(override, allocator)
	}
	data_dir, dir_err := os.user_data_dir(context.temp_allocator)
	if dir_err != nil {return "", false}
	joined, join_err := os.join_path({data_dir, "Kinemium", "Crashpad"}, allocator)
	if join_err != nil {return "", false}
	return joined, true
}


upload_url :: proc(allocator := context.allocator) -> (url: string, ok: bool) {
	dsn := SENTRY_DSN
	if value, found := os.lookup_env(SENTRY_DSN_ENV, context.temp_allocator); found {
		dsn = value
	}
	if strings.trim_space(dsn) == "" {return "", false}
	url, ok = sentry_minidump_url(dsn, allocator)
	if !ok {
		fmt.eprintln("[Crashpad] ignoring malformed Sentry DSN; crash reports will stay local")
	}
	return
}


install :: proc(options: Install_Options) -> bool {
	when SUPPORTED {
		if kine_crashpad_is_started() {return true}
		if value, found := os.lookup_env(DISABLE_ENV, context.temp_allocator);
		   found && value != "" && value != "0" {
			return false
		}

		exe_path, exe_err := os.get_executable_path(context.temp_allocator)
		if exe_err != nil {
			fmt.eprintln(
				"[Crashpad] could not resolve the executable path; crash reporting disabled",
			)
			return false
		}
		database, database_ok := database_directory(context.temp_allocator)
		if !database_ok {
			fmt.eprintln(
				"[Crashpad] could not resolve the crash database directory; crash reporting disabled",
			)
			return false
		}
		if fsutil.Make_Directory_All(database) != nil && !os.is_directory(database) {
			fmt.eprintf("[Crashpad] could not create %s; crash reporting disabled\n", database)
			return false
		}
		url, _ := upload_url(context.temp_allocator)

		annotations := make([dynamic]Annotation, 0, len(options.tags) + 2, context.temp_allocator)
		if options.release !=
		   "" {append(&annotations, Annotation{"sentry[release]", options.release})}
		if options.environment !=
		   "" {append(&annotations, Annotation{"sentry[environment]", options.environment})}
		for tag in options.tags {
			if tag.key == "" || tag.value == "" {continue}
			append(&annotations, Annotation{fmt.tprintf("sentry[tags][%s]", tag.key), tag.value})
		}


		hardware := system_info(context.temp_allocator)
		if hardware.cpu != "" {
			append(&annotations, Annotation{"sentry[tags][cpu]", hardware.cpu})
			append(
				&annotations,
				Annotation{"sentry[contexts][device][cpu_description]", hardware.cpu},
			)
		}
		if ram := format_ram(hardware.ram_bytes, context.temp_allocator); ram != "" {
			append(&annotations, Annotation{"sentry[tags][ram]", ram})
		}
		keys := make([]cstring, len(annotations), context.temp_allocator)
		values := make([]cstring, len(annotations), context.temp_allocator)
		for annotation, index in annotations {
			keys[index] = strings.clone_to_cstring(annotation.key, context.temp_allocator)
			values[index] = strings.clone_to_cstring(annotation.value, context.temp_allocator)
		}

		started := kine_crashpad_start(
			strings.clone_to_cstring(exe_path, context.temp_allocator),
			strings.clone_to_cstring(database, context.temp_allocator),
			strings.clone_to_cstring(url, context.temp_allocator),
			raw_data(keys),
			raw_data(values),
			c.int(len(annotations)),
		)
		if !started {
			fmt.eprintln("[Crashpad] could not start the watchdog; crash reporting disabled")
		}
		return started
	} else {
		return false
	}
}


set_annotation :: proc(key, value: string) {
	when SUPPORTED {
		kine_crashpad_set_annotation(
			strings.clone_to_cstring(key, context.temp_allocator),
			strings.clone_to_cstring(value, context.temp_allocator),
		)
	}
}


set_gpu :: proc(name, vendor, api: string) {
	set_annotation("sentry[tags][gpu]", name)
	set_annotation("sentry[contexts][gpu][name]", name)
	set_annotation("sentry[contexts][gpu][vendor_name]", vendor)
	set_annotation("sentry[contexts][gpu][api_type]", api)
}

is_installed :: proc() -> bool {
	when SUPPORTED {
		return kine_crashpad_is_started()
	} else {
		return false
	}
}
