package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:time"

import services "../src/engine/services"

main :: proc() {
	base, temp_error := os.make_directory_temp(
		"",
		"kinemium-update-restart-test-*",
		context.allocator,
	)
	assert(temp_error == nil)
	defer {
		_ = os.remove_all(base)
		delete(base)
	}

	installed, installed_error := filepath.join([]string{base, "installed"}, context.allocator)
	assert(installed_error == nil)
	defer delete(installed)
	pending, pending_error := filepath.join([]string{base, "pending"}, context.allocator)
	assert(pending_error == nil)
	defer delete(pending)
	assert(os.make_directory(installed) == nil)
	assert(os.make_directory(pending) == nil)

	target, target_error := filepath.join(
		[]string{installed, "kinemium-update-test"},
		context.allocator,
	)
	assert(target_error == nil)
	defer delete(target)
	release, release_error := filepath.join([]string{pending, "kinemium"}, context.allocator)
	assert(release_error == nil)
	defer delete(release)
	marker, marker_error := filepath.join(
		[]string{installed, "kinemium-update-test.marker"},
		context.allocator,
	)
	assert(marker_error == nil)
	defer delete(marker)
	pending_version, version_error := filepath.join(
		[]string{pending, "pending.version"},
		context.allocator,
	)
	assert(version_error == nil)
	defer delete(pending_version)

	assert(os.write_entire_file_from_string(target, "#!/bin/sh\nexit 1\n") == nil)
	assert(
		os.write_entire_file_from_string(
			release,
			"#!/bin/sh\nprintf 'RESTARTED' > \"$0.marker\"\n",
		) ==
		nil,
	)
	assert(os.write_entire_file_from_string(pending_version, "v1.19.5") == nil)
	assert(os.chmod(release, transmute(os.Permissions)u32(0o644)) == nil)
	assert(services.Update_Ensure_Executable(release))
	assert(services.Update_Apply_Pending(pending, target, []string{"--smoke"}))

	found := false
	for _ in 0 ..< 80 {
		if os.exists(marker) {
			found = true
			break
		}
		time.sleep(25 * time.Millisecond)
	}
	assert(found)
	data, read_error := os.read_entire_file(marker, context.allocator)
	assert(read_error == nil)
	defer delete(data)
	assert(string(data) == "RESTARTED")
	assert(!os.exists(pending_version))
	assert(os.exists(target))
	assert(!os.exists(release))
	fmt.println("UPDATE_REPLACE_RESTART_SMOKE_PASSED")
}
