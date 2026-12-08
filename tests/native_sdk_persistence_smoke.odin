package main

import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import native_api "../src/engine/native_api"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

Native_Damage :: struct {
	amount:   f64,
	critical: bool,
}

damage_construct :: proc "c" (
	ctx: ^native_api.Context,
	data: rawptr,
	count: u32,
	arguments: [^]native_api.SDK_Value,
) -> bool {
	_ = ctx
	if data == nil ||
	   count < 2 ||
	   arguments == nil ||
	   arguments[0].kind != .Number ||
	   arguments[1].kind != .Boolean {
		return false
	}
	damage := cast(^Native_Damage)data
	damage.amount = arguments[0].number
	damage.critical = arguments[1].boolean
	return true
}

damage_encode :: proc "c" (
	ctx: ^native_api.Context,
	data: rawptr,
	buffer: rawptr,
	capacity: u64,
	required_size: ^u64,
) -> i32 {
	_ = ctx
	if data == nil || required_size == nil {return -1}
	required_size^ = 9
	if buffer == nil || capacity < 9 {return 0}
	damage := cast(^Native_Damage)data
	bits := transmute(u64)damage.amount
	bytes := cast([^]u8)buffer
	for i in 0 ..< 8 {bytes[i] = u8(bits >> u64(i * 8))}
	bytes[8] = 1 if damage.critical else 0
	return 1
}

damage_decode :: proc "c" (
	ctx: ^native_api.Context,
	data: rawptr,
	buffer: rawptr,
	size: u64,
) -> bool {
	_ = ctx
	if data == nil || buffer == nil || size != 9 {return false}
	bytes := cast([^]u8)buffer
	bits: u64
	for i in 0 ..< 8 {bits |= u64(bytes[i]) << u64(i * 8)}
	damage := cast(^Native_Damage)data
	damage.amount = transmute(f64)bits
	damage.critical = bytes[8] != 0
	return true
}

run_luau :: proc(state: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(state, source, name)
	if !ok {
		fmt.eprintln(err)
		panic(name)
	}
}

main :: proc() {
	state := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &state)
	defer {
		vm.Close(&state)
		engine_runtime.Environment_Destroy(&environment)
	}

	ctx := &environment.native_context
	desc := native_api.Datatype_Description {
		size           = u32(size_of(native_api.Datatype_Description)),
		flags          = datatypes.NATIVE_PERSISTABLE | datatypes.NATIVE_REPLICATED,
		name           = cstring("NativeDamageInfo"),
		data_size      = u64(size_of(Native_Damage)),
		wire_version   = 1,
		property_count = 2,
		on_construct   = damage_construct,
		on_encode      = damage_encode,
		on_decode      = damage_decode,
	}
	desc.properties[0] = native_api.Class_Property {
		name   = cstring("Amount"),
		kind   = .Number,
		offset = u64(offset_of(Native_Damage, amount)),
	}
	desc.properties[1] = native_api.Class_Property {
		name   = cstring("Critical"),
		kind   = .Boolean,
		offset = u64(offset_of(Native_Damage, critical)),
	}
	assert(native_api.Kinemium_RegisterDatatype(ctx, &desc))
	assert(len(environment.datatypes.native_codecs) == 1)

	run_luau(
		&state,
		"local saved = Instance.new('Folder'); " +
		"saved.Name = 'NativeSDKPersistence'; " +
		"saved:SetAttribute('CustomDamage', NativeDamageInfo.new(17.5, true)); " +
		"saved.Parent = workspace; " +
		"nativeDamage = NativeDamageInfo.new(23.5, false)",
		"native_datatype_seed",
	)

	workspace := services.Ensure_Service(&environment.services, "Workspace")
	saved := classes.Find_First_Child(workspace, "NativeSDKPersistence")
	assert(saved != nil)
	bytes, save_error := serializer.Serialize(&environment.classes, state.L, saved)
	defer delete(bytes)
	serializer.Error_Print(save_error, "Native SDK save: ")
	assert(serializer.Error_Is_None(save_error))
	defer serializer.Error_Delete(&save_error)

	loaded, load_error := serializer.Deserialize(&environment.classes, state.L, nil, bytes)
	serializer.Error_Print(load_error, "Native SDK load: ")
	assert(serializer.Error_Is_None(load_error))
	defer serializer.Error_Delete(&load_error)
	classes.Push_Object(state.L, loaded)
	vm.SetGlobalFromStack(&state, "nativeLoaded")
	run_luau(
		&state,
		"local d = nativeLoaded:GetAttribute('CustomDamage'); " +
		"assert(typeof(d) == 'NativeDamageInfo'); " +
		"assert(d.Amount == 17.5 and d.Critical == true)",
		"native_datatype_persistence",
	)

	vm.GetGlobal(state.L, "nativeDamage")
	wire: [dynamic]u8
	assert(services.replication_encode_value(state.L, -1, &wire, 0))
	vm.Pop(state.L)
	reader := services.Replication_Reader {
		data  = wire[:],
		valid = true,
	}
	services.replication_decode_value(state.L, &reader, &environment.datatypes, 0)
	assert(reader.valid && reader.offset == len(wire))
	vm.SetGlobalFromStack(&state, "nativeReplicated")
	run_luau(
		&state,
		"assert(typeof(nativeReplicated) == 'NativeDamageInfo'); " +
		"assert(nativeReplicated.Amount == 23.5 and not nativeReplicated.Critical)",
		"native_datatype_replication",
	)

	codec_version := environment.datatypes.native_codecs[0].wire_version
	environment.datatypes.native_codecs[0].wire_version += 1
	missing, missing_error := serializer.Deserialize(&environment.classes, state.L, nil, bytes)
	assert(serializer.Error_Is_None(missing_error) && missing != nil)
	classes.Push_Object(state.L, missing)
	vm.SetGlobalFromStack(&state, "nativeMissing")
	run_luau(
		&state,
		"assert(nativeMissing:GetAttribute('CustomDamage') == nil)",
		"native_datatype_missing_codec",
	)
	environment.datatypes.native_codecs[0].wire_version = codec_version
	serializer.Error_Delete(&missing_error)

	delete(wire)
	assert(native_api.Kinemium_UnregisterDatatype(ctx, cstring("NativeDamageInfo")))
	run_luau(&state, "assert(NativeDamageInfo == nil)", "native_datatype_unregister")
	fmt.println("PASS Kinemium native datatype persistence and replication")
}
