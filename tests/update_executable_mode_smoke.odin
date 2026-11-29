package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:time"

import services "../src/engine/services"

main :: proc() {
	directory, make_error := os.make_directory_temp(
		"",
		"kinemium-update-mode-test-*",
		context.allocator,
	)
	assert(make_error == nil)
	defer {
		_ = os.remove_all(directory)
		delete(directory)
	}

	executable, path_error := filepath.join([]string{directory, "kinemium"}, context.allocator)
	assert(path_error == nil)
	defer delete(executable)

	stub := "#!/bin/sh\nprintf 'HELPER_STARTED %s\\n' \"$1\"\n"
	assert(os.write_entire_file_from_string(executable, stub) == nil)
	assert(os.chmod(executable, transmute(os.Permissions)u32(0o644)) == nil)

	_, before_error := os.process_start(
		os.Process_Desc{command = []string{executable, "--apply-update"}},
	)
	assert(before_error == .Not_Exist)

	assert(services.Update_Ensure_Executable(executable))
	assert(services.Update_Ensure_Executable(executable))

	state, output, errors, run_error := os.process_exec(
		os.Process_Desc{command = []string{executable, "--apply-update"}},
		context.allocator,
	)
	defer delete(output)
	defer delete(errors)
	assert(run_error == nil)
	assert(state.exited && state.success && state.exit_code == 0)
	assert(strings.contains(string(output), "HELPER_STARTED --apply-update"))
	fmt.println("UPDATE_EXECUTABLE_MODE_SMOKE_PASSED")
}
