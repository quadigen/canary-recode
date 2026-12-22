package main

import assetstore "../src/engine/assetstore"
import classes "../src/engine/classes"
import platform "../src/engine/platform"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

main :: proc() {
	uri, kind, message := services.AssetService_Import_Native(
		"/home/devcell/Documents/canary-recode/src/engine/assets/images/KinemiumWhite.png",
	)
	assert(message == "", message)
	assert(kind == .Texture)
	defer delete(uri)
	bytes, found := assetstore.Resolve_Bytes(uri)
	assert(found && len(bytes) > 0, "the imported asset must be resolvable")

	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	image, ok := classes.Push_New(&environment.classes, &script_vm, "ImageLabel")
	assert(ok && image != nil)
	classes.Push_Object(script_vm.L, image)
	vm.SetGlobalFromStack(&script_vm, "selectedImage")
	vm.Pop(script_vm.L)

	selection_object := services.Ensure_Service(&environment.services, "Selection")
	assert(selection_object != nil)
	selection := cast(^services.Selection)selection_object
	assert(services.Selection_Set(selection, script_vm.L, []^classes.Object{image}))

	import_script := fmt.tprintf(
		`local imported = game:GetService("AssetService"):ImportFile(%q)
assert(type(imported) == "string" and string.match(imported, "^kineasset://") ~= nil)
selectedImage.Image = imported
assert(selectedImage.Image == imported)`,
		"/home/devcell/Documents/canary-recode/src/engine/assets/images/KinemiumWhite.png",
	)
	import_ok, import_err := vm.RunInternal(
		&script_vm,
		import_script,
		"asset_service_import_file_smoke",
	)
	if !import_ok {
		fmt.eprintln(import_err)
		delete(import_err)
		panic("AssetService:ImportFile smoke failed")
	}

	assigned := services.AssetService_Assign_Imported_File(
		&environment.services,
		script_vm.L,
		uri,
		kind,
	)
	assert(assigned == 1, "the selected ImageLabel must receive the imported image")

	drop_event: platform.Event
	drop_event.type = .DROP_FILE
	drop_event.drop.data = cstring(
		"/home/devcell/Documents/canary-recode/src/engine/assets/images/KinemiumWhite.png",
	)
	engine_runtime.Environment_SetEvent(&environment, &script_vm, drop_event)

	source := fmt.tprintf("assert(selectedImage.Image == %q)", uri)
	run_ok, run_err := vm.RunInternal(&script_vm, source, "asset_import_smoke")
	if !run_ok {
		fmt.eprintln(run_err)
		delete(run_err)
		panic("Asset import assignment smoke failed")
	}

	wav_path := "build/asset-import-smoke.wav"
	wav := []u8 {
		82,
		73,
		70,
		70,
		38,
		0,
		0,
		0,
		87,
		65,
		86,
		69,
		102,
		109,
		116,
		32,
		16,
		0,
		0,
		0,
		1,
		0,
		1,
		0,
		64,
		31,
		0,
		0,
		128,
		62,
		0,
		0,
		2,
		0,
		16,
		0,
		100,
		97,
		116,
		97,
		2,
		0,
		0,
		0,
		0,
		0,
	}
	assert(os.write_entire_file(wav_path, wav) == nil)
	audio_uri, audio_kind, audio_message := services.AssetService_Import_Native(wav_path)
	assert(audio_message == "" && audio_kind == .Audio, audio_message)
	defer delete(audio_uri)
	audio_bytes, audio_found := assetstore.Resolve_Bytes(audio_uri)
	assert(audio_found && len(audio_bytes) == len(wav), "the imported WAV must be resolvable")

	sound, sound_ok := classes.Push_New(&environment.classes, &script_vm, "Sound")
	assert(sound_ok && sound != nil)
	classes.Push_Object(script_vm.L, sound)
	vm.SetGlobalFromStack(&script_vm, "selectedSound")
	vm.Pop(script_vm.L)
	assert(services.Selection_Set(selection, script_vm.L, []^classes.Object{sound}))
	assigned_audio := services.AssetService_Assign_Imported_File(
		&environment.services,
		script_vm.L,
		audio_uri,
		audio_kind,
	)
	assert(assigned_audio == 1, "the selected Sound must receive the imported audio")
	audio_check := fmt.tprintf("assert(selectedSound.SoundId == %q)", audio_uri)
	audio_ok, audio_err := vm.RunInternal(&script_vm, audio_check, "asset_import_audio_smoke")
	if !audio_ok {
		fmt.eprintln(audio_err)
		delete(audio_err)
		panic("Audio import assignment smoke failed")
	}
	_ = os.remove(wav_path)

	_, unsupported_kind, unsupported_message := services.AssetService_Import_Native(
		"not-an-asset.txt",
	)
	assert(unsupported_kind == .Unknown && unsupported_message != "")
	delete(unsupported_message)
	fmt.println("ASSET_IMPORT_SMOKE_PASSED")
}
