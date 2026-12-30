package main

import native_api "../src/engine/native_api"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

main :: proc() {
	if len(os.args) != 2 {
		fmt.eprintln("usage: dump_engine_api OUTPUT.json")
		os.exit(1)
	}
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, nil, .Standalone)
	ctx := &environment.native_context
	size := native_api.Kinemium_CopyAPIJSON(ctx, nil, 0)
	json := make([]u8, size + 1)
	native_api.Kinemium_CopyAPIJSON(ctx, raw_data(json), size + 1)
	if size == 0 || os.write_entire_file(os.args[1], json[:size]) != nil {
		fmt.eprintln("could not write the API list")
		os.exit(1)
	}
}
