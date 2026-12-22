package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"

assert_shared_storage_luau :: proc(state: ^vm.VM) {
	run_ok, run_err := vm.RunInternal(
		state,
		`
local shared = game:GetService("SharedStorage")
assert(shared and shared.Name == "SharedStorage")
assert(shared.PersistentAcrossScenes and shared.PersistentAcrossScenes:IsA("Folder"))
`,
		"shared_scene_storage_smoke",
	)
	if !run_ok {
		fmt.eprintln(run_err)
		delete(run_err)
		panic("SharedStorage GetService API failed")
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	engine_runtime.Environment_Set_Mode(&environment, target.Mode.Editor)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	shared := services.Ensure_Service(&environment.services, "SharedStorage")
	assert(shared != nil && shared.name == "SharedStorage")
	marker, ok := classes.Push_New(&environment.classes, &script_vm, "Folder")
	assert(ok && marker != nil)
	classes.Set_Name(marker, "PersistentAcrossScenes")
	classes.Set_Parent(marker, shared)
	vm.Pop(script_vm.L)

	scene_service := services.Scene_Service_Of(&environment.services)
	assert(scene_service != nil)
	assert(services.Scene_Create(scene_service, "secondary") == "")
	assert(services.Scene_Open(scene_service, script_vm.L, "secondary") == "")
	assert(scene_service.active == "secondary")
	assert(classes.Find_First_Child(shared, "PersistentAcrossScenes") == marker)
	assert_shared_storage_luau(&script_vm)

	assert(services.Scene_Open(scene_service, script_vm.L, "main") == "")
	assert(scene_service.active == "")
	assert(classes.Find_First_Child(shared, "PersistentAcrossScenes") == marker)
	assert_shared_storage_luau(&script_vm)

	fmt.println("SHARED_SCENE_STORAGE_SMOKE_PASSED")
}
