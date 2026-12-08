package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("game loaded smoke test failed")
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	run_script(
		&script_vm,
		`
	assert(not game:IsLoaded())
	assert(game.Loaded == game.Loaded)
	loaded_events = 0
	game.Loaded:Connect(function()
		loaded_events += 1
	end)
	`,
		"game_loaded_setup",
	)

	services.DataModel_Mark_Loaded(environment.services.data_model)
	run_script(
		&script_vm,
		`
	assert(game:IsLoaded())
	assert(loaded_events == 1)
	`,
		"game_loaded_first_transition",
	)

	services.DataModel_Mark_Loaded(environment.services.data_model)
	run_script(
		&script_vm,
		`
	assert(game:IsLoaded())
	assert(loaded_events == 1)
	`,
		"game_loaded_idempotent",
	)

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("GAME_LOADED_SMOKE_PASSED")
}
