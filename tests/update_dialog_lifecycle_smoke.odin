package main

import "core:fmt"
import "core:os"
import "core:strings"

import vm "../src/engine/vm"

main :: proc() {
	L := vm.New()
	defer vm.Close(&L)

	source, source_error := os.read_entire_file(
		"kinemium-editor/internal/update_detector.luau",
		context.allocator,
	)
	if source_error != nil {
		source, source_error = os.read_entire_file(
			"../kinemium-editor/internal/update_detector.luau",
			context.allocator,
		)
	}
	assert(source_error == nil, "could not locate editor update detector")
	defer delete(source)

	fixture, fixture_error := os.read_entire_file(
		"tests/update_dialog_lifecycle_fixture.luau",
		context.allocator,
	)
	assert(fixture_error == nil)
	defer delete(fixture)

	parts := strings.split(string(fixture), "--INSERT_UPDATER_SOURCE--")
	defer delete(parts)
	assert(len(parts) == 2)

	script := strings.concatenate({parts[0], string(source), parts[1]})
	defer delete(script)

	ok, script_error := vm.RunInternal(&L, script, "update_dialog_lifecycle")
	if !ok {
		fmt.eprintln(script_error)
		delete(script_error)
		panic("Update dialog lifecycle smoke failed")
	}
	fmt.println("UPDATE_DIALOG_SMOKE_PASSED")
}
