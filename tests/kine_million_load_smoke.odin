package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:path/filepath"

MILLION_INSTANCES :: 1_000_000

main :: proc() {
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm)

	temp_dir, temp_err := os.make_directory_temp("", "kine-million-load-*", context.allocator)
	assert(temp_err == nil)
	defer {
		_ = os.remove_all(temp_dir)
		delete(temp_dir)
	}
	file_path, path_err := filepath.join([]string{temp_dir, "million.kine"}, context.allocator)
	assert(path_err == nil)
	defer delete(file_path)

	root, root_ok := classes.Push_New(&env.classes, &script_vm, "Model")
	assert(root_ok && root != nil)
	vm.Pop(script_vm.L)
	classes.Set_Name(root, "MillionInstanceWorld")

	for _ in 0 ..< MILLION_INSTANCES {
		child, child_ok := classes.Push_New(&env.classes, &script_vm, "Folder")
		assert(child_ok && child != nil)
		vm.Pop(script_vm.L)
		classes.Set_Parent(child, root)
	}
	assert(len(root.children) == MILLION_INSTANCES)
	fmt.printf("created %d source instances\n", MILLION_INSTANCES + 1)

	data, encode_err := serializer.Serialize(&env.classes, script_vm.L, root)
	if !serializer.Error_Is_None(encode_err) {
		serializer.Error_Print(encode_err, "million-instance serialize: ")
		panic("million-instance serialization failed")
	}
	defer delete(data)
	fmt.printf("serialized .kine payload: %.2f MiB\n", f64(len(data)) / (1024.0 * 1024.0))
	write_err := serializer.Write_File_Data(file_path, data)
	if !serializer.Error_Is_None(write_err) {
		serializer.Error_Print(write_err, "million-instance file write: ")
		panic("million-instance .kine file write failed")
	}
	serializer.Error_Delete(&write_err)

	loaded, decode_err := serializer.Deserialize_From_File(
		&env.classes,
		script_vm.L,
		nil,
		file_path,
	)
	if !serializer.Error_Is_None(decode_err) {
		serializer.Error_Print(decode_err, "million-instance deserialize: ")
		panic("million-instance deserialization failed")
	}
	assert(loaded != nil)
	assert(loaded.name == "MillionInstanceWorld")
	assert(len(loaded.children) == MILLION_INSTANCES)
	assert(loaded.children[0] != nil)
	assert(loaded.children[MILLION_INSTANCES - 1] != nil)
	assert(classes.Is_A(loaded.children[0], "Folder"))
	assert(loaded.children[0].parent == loaded)
	assert(loaded.children[MILLION_INSTANCES - 1].parent == loaded)
	fmt.printf("loaded and verified %d instances\n", MILLION_INSTANCES + 1)

	// This process-local stress fixture is intentionally reclaimed by process
	// exit. Destroy_Hierarchy currently removes siblings one at a time, which
	// measures a separate teardown path rather than the load path under test.
	fmt.println("KINE_MILLION_LOAD_SMOKE_PASSED")
}
