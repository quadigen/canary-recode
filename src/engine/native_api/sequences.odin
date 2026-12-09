package native_api

import classes "../classes"
import datatypes "../datatypes"
import vm "../vm"
import odin_runtime "base:runtime"

SDK_NumberSequenceKeypoint :: struct {
	time, value, envelope: f64,
}

SDK_ColorSequenceKeypoint :: struct {
	time:  f64,
	value: SDK_Color3,
}

// These slice-backed storage structs intentionally mirror the public C
// pointer/count/capacity layout used by native class descriptor fields.
SDK_NumberSequence :: struct {
	keypoints: [^]SDK_NumberSequenceKeypoint,
	count:     u64,
	capacity:  u64,
}

SDK_ColorSequence :: struct {
	keypoints: [^]SDK_ColorSequenceKeypoint,
	count:     u64,
	capacity:  u64,
}

SDK_SEQUENCE_KEYPOINT_MAX :: 256

sdk_number_sequence_from_c :: proc(
	input: [^]SDK_NumberSequenceKeypoint,
	count: u64,
) -> (
	datatypes.NumberSequence,
	bool,
) {
	if input == nil || count < 2 || count > SDK_SEQUENCE_KEYPOINT_MAX {return {}, false}
	keypoints := make([]datatypes.NumberSequenceKeypoint, int(count))
	defer delete(keypoints)
	for i in 0 ..< int(count) {
		point := input[i]
		keypoints[i] = datatypes.NumberSequenceKeypoint {
			Time     = f32(point.time),
			Value    = f32(point.value),
			Envelope = f32(point.envelope),
		}
	}
	return datatypes.NumberSequence_FromKeypoints(keypoints)
}

sdk_color_sequence_from_c :: proc(
	input: [^]SDK_ColorSequenceKeypoint,
	count: u64,
) -> (
	datatypes.ColorSequence,
	bool,
) {
	if input == nil || count < 2 || count > SDK_SEQUENCE_KEYPOINT_MAX {return {}, false}
	keypoints := make([]datatypes.ColorSequenceKeypoint, int(count))
	defer delete(keypoints)
	for i in 0 ..< int(count) {
		point := input[i]
		keypoints[i] = datatypes.ColorSequenceKeypoint {
			Time = f32(point.time),
			Value = datatypes.Color3 {
				R = f32(point.value.r),
				G = f32(point.value.g),
				B = f32(point.value.b),
			},
		}
	}
	return datatypes.ColorSequence_FromKeypoints(keypoints)
}

sdk_copy_number_sequence :: proc(
	value: datatypes.NumberSequence,
	output: [^]SDK_NumberSequenceKeypoint,
	capacity: u64,
) -> i64 {
	if output != nil {
		for i in 0 ..< int(min(u64(len(value.Keypoints)), capacity)) {
			point := value.Keypoints[i]
			output[i] = SDK_NumberSequenceKeypoint {
				f64(point.Time),
				f64(point.Value),
				f64(point.Envelope),
			}
		}
	}
	return i64(len(value.Keypoints))
}

sdk_copy_color_sequence :: proc(
	value: datatypes.ColorSequence,
	output: [^]SDK_ColorSequenceKeypoint,
	capacity: u64,
) -> i64 {
	if output != nil {
		for i in 0 ..< int(min(u64(len(value.Keypoints)), capacity)) {
			point := value.Keypoints[i]
			output[i] = SDK_ColorSequenceKeypoint {
				time  = f64(point.Time),
				value = SDK_Color3{f64(point.Value.R), f64(point.Value.G), f64(point.Value.B)},
			}
		}
	}
	return i64(len(value.Keypoints))
}

@(export)
Kinemium_HandleCopyNumberSequence :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	output: [^]SDK_NumberSequenceKeypoint,
	capacity: u64,
) -> i64 {
	context = odin_runtime.default_context()
	object := resolve_handle(ctx, handle)
	if ctx == nil ||
	   !ctx.active ||
	   object == nil ||
	   property == nil ||
	   (output == nil && capacity != 0) ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return -1}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	if !sdk_property_get(ctx, object, string(property)) {return -1}
	if !vm.IsUserdataType(L, -1, &ctx.datatypes.number_sequence) {
		sdk_error(ctx, "property is not a NumberSequence")
		return -1
	}
	value := datatypes.Arg_NumberSequence(L, -1, ctx.datatypes)
	result := sdk_copy_number_sequence(value, output, capacity)
	sdk_clear_error(ctx)
	return result
}

@(export)
Kinemium_HandleSetNumberSequence :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	keypoints: [^]SDK_NumberSequenceKeypoint,
	count: u64,
) -> bool {
	context = odin_runtime.default_context()
	object := resolve_handle(ctx, handle)
	if ctx == nil || !ctx.active || object == nil || property == nil {return false}
	value, valid := sdk_number_sequence_from_c(keypoints, count)
	if !valid {
		sdk_error(ctx, "NumberSequence requires 2 to 256 ordered keypoints spanning time 0 to 1")
		return false
	}
	defer datatypes.NumberSequence_Destroy(value)
	return sdk_property_set(
		ctx,
		object,
		string(property),
		.NumberSequence,
		number_sequence = value,
	)
}

@(export)
Kinemium_HandleCopyColorSequence :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	output: [^]SDK_ColorSequenceKeypoint,
	capacity: u64,
) -> i64 {
	context = odin_runtime.default_context()
	object := resolve_handle(ctx, handle)
	if ctx == nil ||
	   !ctx.active ||
	   object == nil ||
	   property == nil ||
	   (output == nil && capacity != 0) ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return -1}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	if !sdk_property_get(ctx, object, string(property)) {return -1}
	if !vm.IsUserdataType(L, -1, &ctx.datatypes.color_sequence) {
		sdk_error(ctx, "property is not a ColorSequence")
		return -1
	}
	value := datatypes.Arg_ColorSequence(L, -1, ctx.datatypes)
	result := sdk_copy_color_sequence(value, output, capacity)
	sdk_clear_error(ctx)
	return result
}

@(export)
Kinemium_HandleSetColorSequence :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	keypoints: [^]SDK_ColorSequenceKeypoint,
	count: u64,
) -> bool {
	context = odin_runtime.default_context()
	object := resolve_handle(ctx, handle)
	if ctx == nil || !ctx.active || object == nil || property == nil {return false}
	value, valid := sdk_color_sequence_from_c(keypoints, count)
	if !valid {
		sdk_error(ctx, "ColorSequence requires 2 to 256 ordered keypoints spanning time 0 to 1")
		return false
	}
	defer datatypes.ColorSequence_Destroy(value)
	return sdk_property_set(ctx, object, string(property), .ColorSequence, color_sequence = value)
}

@(export)
Kinemium_SetGlobalNumberSequence :: proc "c" (
	ctx: ^Context,
	name: cstring,
	keypoints: [^]SDK_NumberSequenceKeypoint,
	count: u64,
) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	value, valid := sdk_number_sequence_from_c(keypoints, count)
	if !valid {
		sdk_error(ctx, "NumberSequence requires 2 to 256 ordered keypoints spanning time 0 to 1")
		return false
	}
	defer datatypes.NumberSequence_Destroy(value)
	datatypes.Push_NumberSequence(ctx.script_vm.L, ctx.datatypes, value)
	vm.SetGlobal(ctx.script_vm.L, string(name))
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_CopyGlobalNumberSequence :: proc "c" (
	ctx: ^Context,
	name: cstring,
	output: [^]SDK_NumberSequenceKeypoint,
	capacity: u64,
) -> i64 {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   (output == nil && capacity != 0) ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return -1}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	_ = vm.GetGlobal(L, string(name))
	if !vm.IsUserdataType(L, -1, &ctx.datatypes.number_sequence) {
		sdk_error(ctx, "global is not a NumberSequence")
		return -1
	}
	result := sdk_copy_number_sequence(
		datatypes.Arg_NumberSequence(L, -1, ctx.datatypes),
		output,
		capacity,
	)
	sdk_clear_error(ctx)
	return result
}

@(export)
Kinemium_SetGlobalColorSequence :: proc "c" (
	ctx: ^Context,
	name: cstring,
	keypoints: [^]SDK_ColorSequenceKeypoint,
	count: u64,
) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	value, valid := sdk_color_sequence_from_c(keypoints, count)
	if !valid {
		sdk_error(ctx, "ColorSequence requires 2 to 256 ordered keypoints spanning time 0 to 1")
		return false
	}
	defer datatypes.ColorSequence_Destroy(value)
	datatypes.Push_ColorSequence(ctx.script_vm.L, ctx.datatypes, value)
	vm.SetGlobal(ctx.script_vm.L, string(name))
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_CopyGlobalColorSequence :: proc "c" (
	ctx: ^Context,
	name: cstring,
	output: [^]SDK_ColorSequenceKeypoint,
	capacity: u64,
) -> i64 {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   (output == nil && capacity != 0) ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return -1}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	_ = vm.GetGlobal(L, string(name))
	if !vm.IsUserdataType(L, -1, &ctx.datatypes.color_sequence) {
		sdk_error(ctx, "global is not a ColorSequence")
		return -1
	}
	result := sdk_copy_color_sequence(
		datatypes.Arg_ColorSequence(L, -1, ctx.datatypes),
		output,
		capacity,
	)
	sdk_clear_error(ctx)
	return result
}
