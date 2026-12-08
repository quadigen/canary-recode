package main

import classes "../src/engine/classes"
import native_api "../src/engine/native_api"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import odin_runtime "base:runtime"
import "core:fmt"

export_info: classes.Class_Info

NativeTypedData :: struct {
	direction:   native_api.SDK_Vector2,
	padding:     native_api.SDK_UDim,
	position:    native_api.SDK_UDim2,
	lifetime:    native_api.SDK_NumberRange,
	size_curve:  native_api.SDK_NumberSequence,
	color_curve: native_api.SDK_ColorSequence,
}

native_gui_render :: proc "c" (
	ctx: ^native_api.Context,
	instance: u64,
	data: rawptr,
	canvas: rawptr,
) -> u32 {
	_ = ctx
	_ = instance
	_ = data
	_ = canvas
	return 0
}

create_probe :: proc(renderer: ^classes.Renderer_Object, data_model: rawptr) -> ^classes.Object {
	_ = renderer
	_ = data_model
	object := new(classes.Object)
	object^ = classes.Object_Init(&export_info, "NativeExportProbe")
	return object
}

destroy_probe :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	_ = renderer
	classes.Object_Destroy(object)
	free(object)
}

multiply_export :: proc "contextless" (call: ^classes.Class_Export_Context) -> i32 {
	context = odin_runtime.default_context()
	value := vm.ArgNumber(call.L, 2)
	vm.PushNumber(call.L, value * 3)
	return 1
}

main :: proc() {
	state := vm.New()
	environment: runtime.Environment
	runtime.Environment_Init(&environment, &state)
	export_info = classes.Class_Info {
		name   = "NativeExportProbe",
		parent = classes.Find_Class(&environment.classes, "Instance").info,
	}
	classes.Register_Class(
		&environment.classes,
		&export_info,
		create_probe,
		destroy_probe,
		exports = []classes.Class_Export{{name = "Multiply", handler = multiply_export}},
	)
	ctx := &environment.native_context
	handle := native_api.Kinemium_HandleCreateInstance(ctx, "NativeExportProbe")
	assert(handle != 0)
	assert(native_api.Kinemium_HandleGetExportCount(ctx, handle) == 1)
	assert(native_api.Kinemium_HandleHasExport(ctx, handle, "Multiply"))

	input := native_api.SDK_Value {
		kind   = .Number,
		number = 7,
	}
	output: native_api.SDK_Value
	assert(native_api.Kinemium_InvokeExport(ctx, handle, "Multiply", &input, 1, &output, nil, 0))
	assert(output.kind == .Number && output.number == 21)
	assert(native_api.Kinemium_Invoke(ctx, handle, "Multiply", &input, 1, &output, nil, 0))
	assert(output.kind == .Number && output.number == 21)
	assert(!native_api.Kinemium_InvokeExport(ctx, handle, "NotThere", nil, 0, &output, nil, 0))

	gui_desc := native_api.Class_Description {
		size      = u32(size_of(native_api.Class_Description)),
		flags     = u32(native_api.Class_Flags.Creatable),
		name      = cstring("NativeGuiProbe"),
		base      = cstring("GuiObject"),
		on_render = native_gui_render,
	}
	assert(native_api.Kinemium_RegisterClass(ctx, &gui_desc))
	gui_info := classes.Find_Class(&environment.classes, "NativeGuiProbe")
	assert(gui_info != nil && gui_info.info.gui_render != nil)
	gui_handle := native_api.Kinemium_HandleCreateInstance(ctx, "NativeGuiProbe")
	assert(gui_handle != 0 && native_api.Kinemium_HandleIsA(ctx, gui_handle, "GuiObject"))

	integer_desc := native_api.Class_Description {
		size           = u32(size_of(native_api.Class_Description)),
		flags          = u32(native_api.Class_Flags.Creatable),
		name           = cstring("NativeIntegerValue"),
		base           = cstring("Instance"),
		data_size      = u64(size_of(i64)),
		property_count = 1,
	}
	integer_desc.properties[0] = native_api.Class_Property {
		name   = cstring("Value"),
		kind   = .Integer,
		offset = 0,
	}
	assert(native_api.Kinemium_RegisterClass(ctx, &integer_desc))
	integer_handle := native_api.Kinemium_HandleCreateInstance(ctx, "NativeIntegerValue")
	integer_input := native_api.SDK_Value {
		kind    = .Integer,
		integer = 0x7fffffffffffffff,
	}
	assert(
		native_api.Kinemium_HandleSetValue(ctx, integer_handle, cstring("Value"), &integer_input),
	)
	integer_output: native_api.SDK_Value
	assert(
		native_api.Kinemium_HandleGetValue(
			ctx,
			integer_handle,
			cstring("Value"),
			&integer_output,
			nil,
			0,
		),
	)
	assert(integer_output.kind == .Integer && integer_output.integer == integer_input.integer)

	part_handle := native_api.Kinemium_HandleCreateInstance(ctx, "Part")
	color_input := native_api.SDK_Value {
		kind   = .Color3,
		vector = native_api.SDK_Vector3{0.125, 0.25, 0.5},
	}
	assert(native_api.Kinemium_HandleSetValue(ctx, part_handle, cstring("Color"), &color_input))
	color_output: native_api.SDK_Value
	assert(
		native_api.Kinemium_HandleGetValue(
			ctx,
			part_handle,
			cstring("Color"),
			&color_output,
			nil,
			0,
		),
	)
	assert(color_output.kind == .Color3)
	assert(abs(color_output.vector.x - color_input.vector.x) < 0.001)
	assert(abs(color_output.vector.y - color_input.vector.y) < 0.001)
	assert(abs(color_output.vector.z - color_input.vector.z) < 0.001)


	frame_handle := native_api.Kinemium_HandleCreateInstance(ctx, "Frame")
	assert(frame_handle != 0)
	position := native_api.SDK_UDim2{0.25, 12, 0.75, -8}
	assert(native_api.Kinemium_HandleSetUDim2(ctx, frame_handle, cstring("Position"), position))
	assert(
		native_api.Kinemium_HandleGetPropertyType(ctx, frame_handle, cstring("Position")) ==
		i32(native_api.SDK_Property_Type.UDim2),
	)
	position_out: native_api.SDK_UDim2
	assert(
		native_api.Kinemium_HandleGetUDim2(ctx, frame_handle, cstring("Position"), &position_out),
	)
	assert(abs(position_out.x_scale - position.x_scale) < 0.001)
	assert(abs(position_out.x_offset - position.x_offset) < 0.001)
	assert(abs(position_out.y_scale - position.y_scale) < 0.001)
	assert(abs(position_out.y_offset - position.y_offset) < 0.001)

	anchor := native_api.SDK_Vector2{0.25, 0.75}
	assert(native_api.Kinemium_HandleSetVector2(ctx, frame_handle, cstring("AnchorPoint"), anchor))
	assert(
		native_api.Kinemium_HandleGetPropertyType(ctx, frame_handle, cstring("AnchorPoint")) ==
		i32(native_api.SDK_Property_Type.Vector2),
	)
	anchor_out: native_api.SDK_Vector2
	assert(
		native_api.Kinemium_HandleGetVector2(
			ctx,
			frame_handle,
			cstring("AnchorPoint"),
			&anchor_out,
		),
	)
	assert(abs(anchor_out.x - anchor.x) < 0.001 && abs(anchor_out.y - anchor.y) < 0.001)

	padding_handle := native_api.Kinemium_HandleCreateInstance(ctx, "UIPadding")
	assert(padding_handle != 0)
	padding := native_api.SDK_UDim{0.5, 7}
	assert(native_api.Kinemium_HandleSetUDim(ctx, padding_handle, cstring("PaddingLeft"), padding))
	assert(
		native_api.Kinemium_HandleGetPropertyType(ctx, padding_handle, cstring("PaddingLeft")) ==
		i32(native_api.SDK_Property_Type.UDim),
	)
	padding_out: native_api.SDK_UDim
	assert(
		native_api.Kinemium_HandleGetUDim(
			ctx,
			padding_handle,
			cstring("PaddingLeft"),
			&padding_out,
		),
	)
	assert(abs(padding_out.scale - padding.scale) < 0.001)
	assert(abs(padding_out.offset - padding.offset) < 0.001)

	particle_handle := native_api.Kinemium_HandleCreateInstance(ctx, "ParticleEmitter")
	assert(particle_handle != 0)
	lifetime := native_api.SDK_NumberRange{1.5, 3.25}
	assert(
		native_api.Kinemium_HandleSetNumberRange(
			ctx,
			particle_handle,
			cstring("Lifetime"),
			lifetime,
		),
	)
	assert(
		native_api.Kinemium_HandleGetPropertyType(ctx, particle_handle, cstring("Lifetime")) ==
		i32(native_api.SDK_Property_Type.NumberRange),
	)
	lifetime_out: native_api.SDK_NumberRange
	assert(
		native_api.Kinemium_HandleGetNumberRange(
			ctx,
			particle_handle,
			cstring("Lifetime"),
			&lifetime_out,
		),
	)
	assert(abs(lifetime_out.minimum - lifetime.minimum) < 0.001)
	assert(abs(lifetime_out.maximum - lifetime.maximum) < 0.001)
	assert(
		!native_api.Kinemium_HandleSetNumberRange(
			ctx,
			particle_handle,
			cstring("Lifetime"),
			native_api.SDK_NumberRange{4, 2},
		),
	)

	number_points := [3]native_api.SDK_NumberSequenceKeypoint {
		{time = 0, value = 0.2, envelope = 0},
		{time = 0.5, value = 0.8, envelope = 0.1},
		{time = 1, value = 1, envelope = 0},
	}
	assert(
		native_api.Kinemium_HandleSetNumberSequence(
			ctx,
			particle_handle,
			cstring("Size"),
			&number_points[0],
			3,
		),
	)
	assert(
		native_api.Kinemium_HandleGetPropertyType(ctx, particle_handle, cstring("Size")) ==
		i32(native_api.SDK_Property_Type.NumberSequence),
	)
	number_points_out: [3]native_api.SDK_NumberSequenceKeypoint
	assert(
		native_api.Kinemium_HandleCopyNumberSequence(
			ctx,
			particle_handle,
			cstring("Size"),
			nil,
			0,
		) ==
		3,
	)
	assert(
		native_api.Kinemium_HandleCopyNumberSequence(
			ctx,
			particle_handle,
			cstring("Size"),
			&number_points_out[0],
			3,
		) ==
		3,
	)
	assert(abs(number_points_out[1].time - 0.5) < 0.001)
	assert(abs(number_points_out[1].value - 0.8) < 0.001)
	assert(abs(number_points_out[1].envelope - 0.1) < 0.001)
	assert(
		!native_api.Kinemium_HandleSetNumberSequence(
			ctx,
			particle_handle,
			cstring("Size"),
			&number_points[1],
			2,
		),
	)

	color_points := [3]native_api.SDK_ColorSequenceKeypoint {
		{time = 0, value = {1, 0, 0}},
		{time = 0.5, value = {0, 1, 0}},
		{time = 1, value = {0, 0, 1}},
	}
	assert(
		native_api.Kinemium_HandleSetColorSequence(
			ctx,
			particle_handle,
			cstring("Color"),
			&color_points[0],
			3,
		),
	)
	assert(
		native_api.Kinemium_HandleGetPropertyType(ctx, particle_handle, cstring("Color")) ==
		i32(native_api.SDK_Property_Type.ColorSequence),
	)
	color_points_out: [3]native_api.SDK_ColorSequenceKeypoint
	assert(
		native_api.Kinemium_HandleCopyColorSequence(
			ctx,
			particle_handle,
			cstring("Color"),
			nil,
			0,
		) ==
		3,
	)
	assert(
		native_api.Kinemium_HandleCopyColorSequence(
			ctx,
			particle_handle,
			cstring("Color"),
			&color_points_out[0],
			3,
		) ==
		3,
	)
	assert(abs(color_points_out[1].time - 0.5) < 0.001)
	assert(abs(color_points_out[1].value.g - 1) < 0.001)


	assert(native_api.Kinemium_SetGlobalVector2(ctx, cstring("sdkGlobalVector2"), anchor))
	global_vector2: native_api.SDK_Vector2
	assert(native_api.Kinemium_GetGlobalVector2(ctx, cstring("sdkGlobalVector2"), &global_vector2))
	assert(abs(global_vector2.x - anchor.x) < 0.001 && abs(global_vector2.y - anchor.y) < 0.001)
	assert(native_api.Kinemium_SetGlobalUDim(ctx, cstring("sdkGlobalUDim"), padding))
	global_udim: native_api.SDK_UDim
	assert(native_api.Kinemium_GetGlobalUDim(ctx, cstring("sdkGlobalUDim"), &global_udim))
	assert(
		abs(global_udim.scale - padding.scale) < 0.001 &&
		abs(global_udim.offset - padding.offset) < 0.001,
	)
	assert(native_api.Kinemium_SetGlobalUDim2(ctx, cstring("sdkGlobalUDim2"), position))
	global_udim2: native_api.SDK_UDim2
	assert(native_api.Kinemium_GetGlobalUDim2(ctx, cstring("sdkGlobalUDim2"), &global_udim2))
	assert(abs(global_udim2.x_scale - position.x_scale) < 0.001)
	assert(abs(global_udim2.y_offset - position.y_offset) < 0.001)
	assert(
		native_api.Kinemium_SetGlobalNumberRange(ctx, cstring("sdkGlobalNumberRange"), lifetime),
	)
	global_range: native_api.SDK_NumberRange
	assert(
		native_api.Kinemium_GetGlobalNumberRange(
			ctx,
			cstring("sdkGlobalNumberRange"),
			&global_range,
		),
	)
	assert(abs(global_range.minimum - lifetime.minimum) < 0.001)
	assert(abs(global_range.maximum - lifetime.maximum) < 0.001)
	assert(
		native_api.Kinemium_SetGlobalNumberSequence(
			ctx,
			cstring("sdkGlobalNumberSequence"),
			&number_points[0],
			3,
		),
	)
	global_number_points: [3]native_api.SDK_NumberSequenceKeypoint
	assert(
		native_api.Kinemium_CopyGlobalNumberSequence(
			ctx,
			cstring("sdkGlobalNumberSequence"),
			nil,
			0,
		) ==
		3,
	)
	assert(
		native_api.Kinemium_CopyGlobalNumberSequence(
			ctx,
			cstring("sdkGlobalNumberSequence"),
			&global_number_points[0],
			3,
		) ==
		3,
	)
	assert(abs(global_number_points[1].value - number_points[1].value) < 0.001)
	assert(
		native_api.Kinemium_SetGlobalColorSequence(
			ctx,
			cstring("sdkGlobalColorSequence"),
			&color_points[0],
			3,
		),
	)
	global_color_points: [3]native_api.SDK_ColorSequenceKeypoint
	assert(
		native_api.Kinemium_CopyGlobalColorSequence(
			ctx,
			cstring("sdkGlobalColorSequence"),
			nil,
			0,
		) ==
		3,
	)
	assert(
		native_api.Kinemium_CopyGlobalColorSequence(
			ctx,
			cstring("sdkGlobalColorSequence"),
			&global_color_points[0],
			3,
		) ==
		3,
	)
	assert(abs(global_color_points[1].value.g - color_points[1].value.g) < 0.001)


	typed_desc := native_api.Class_Description {
		size           = u32(size_of(native_api.Class_Description)),
		flags          = u32(native_api.Class_Flags.Creatable),
		name           = cstring("NativeTypedValueProbe"),
		base           = cstring("Instance"),
		data_size      = u64(size_of(NativeTypedData)),
		property_count = 6,
	}
	typed_desc.properties[0] = native_api.Class_Property {
		name   = cstring("Direction"),
		kind   = .Vector2,
		offset = u64(offset_of(NativeTypedData, direction)),
	}
	typed_desc.properties[1] = native_api.Class_Property {
		name   = cstring("Padding"),
		kind   = .UDim,
		offset = u64(offset_of(NativeTypedData, padding)),
	}
	typed_desc.properties[2] = native_api.Class_Property {
		name   = cstring("Position"),
		kind   = .UDim2,
		offset = u64(offset_of(NativeTypedData, position)),
	}
	typed_desc.properties[3] = native_api.Class_Property {
		name   = cstring("Lifetime"),
		kind   = .NumberRange,
		offset = u64(offset_of(NativeTypedData, lifetime)),
	}
	typed_desc.properties[4] = native_api.Class_Property {
		name   = cstring("SizeCurve"),
		kind   = .NumberSequence,
		offset = u64(offset_of(NativeTypedData, size_curve)),
	}
	typed_desc.properties[5] = native_api.Class_Property {
		name   = cstring("ColorCurve"),
		kind   = .ColorSequence,
		offset = u64(offset_of(NativeTypedData, color_curve)),
	}
	assert(native_api.Kinemium_RegisterClass(ctx, &typed_desc))
	typed_handle := native_api.Kinemium_HandleCreateInstance(ctx, "NativeTypedValueProbe")
	assert(typed_handle != 0)

	assert(
		native_api.Kinemium_HandleCopyNumberSequence(
			ctx,
			typed_handle,
			cstring("SizeCurve"),
			nil,
			0,
		) ==
		2,
	)
	assert(
		native_api.Kinemium_HandleCopyColorSequence(
			ctx,
			typed_handle,
			cstring("ColorCurve"),
			nil,
			0,
		) ==
		2,
	)
	assert(native_api.Kinemium_HandleSetVector2(ctx, typed_handle, cstring("Direction"), anchor))
	assert(
		native_api.Kinemium_HandleGetVector2(ctx, typed_handle, cstring("Direction"), &anchor_out),
	)
	assert(abs(anchor_out.x - anchor.x) < 0.001 && abs(anchor_out.y - anchor.y) < 0.001)
	assert(native_api.Kinemium_HandleSetUDim(ctx, typed_handle, cstring("Padding"), padding))
	assert(native_api.Kinemium_HandleGetUDim(ctx, typed_handle, cstring("Padding"), &padding_out))
	assert(abs(padding_out.scale - padding.scale) < 0.001)
	assert(native_api.Kinemium_HandleSetUDim2(ctx, typed_handle, cstring("Position"), position))
	assert(
		native_api.Kinemium_HandleGetUDim2(ctx, typed_handle, cstring("Position"), &position_out),
	)
	assert(abs(position_out.y_offset - position.y_offset) < 0.001)
	assert(
		native_api.Kinemium_HandleSetNumberRange(ctx, typed_handle, cstring("Lifetime"), lifetime),
	)
	assert(
		native_api.Kinemium_HandleGetNumberRange(
			ctx,
			typed_handle,
			cstring("Lifetime"),
			&lifetime_out,
		),
	)
	assert(abs(lifetime_out.maximum - lifetime.maximum) < 0.001)
	assert(
		native_api.Kinemium_HandleSetNumberSequence(
			ctx,
			typed_handle,
			cstring("SizeCurve"),
			&number_points[0],
			3,
		),
	)
	typed_number_points: [3]native_api.SDK_NumberSequenceKeypoint
	assert(
		native_api.Kinemium_HandleCopyNumberSequence(
			ctx,
			typed_handle,
			cstring("SizeCurve"),
			&typed_number_points[0],
			3,
		) ==
		3,
	)
	assert(abs(typed_number_points[2].value - number_points[2].value) < 0.001)
	assert(
		native_api.Kinemium_HandleSetColorSequence(
			ctx,
			typed_handle,
			cstring("ColorCurve"),
			&color_points[0],
			3,
		),
	)
	typed_color_points: [3]native_api.SDK_ColorSequenceKeypoint
	assert(
		native_api.Kinemium_HandleCopyColorSequence(
			ctx,
			typed_handle,
			cstring("ColorCurve"),
			&typed_color_points[0],
			3,
		) ==
		3,
	)
	assert(abs(typed_color_points[2].value.b - color_points[2].value.b) < 0.001)

	vm.Close(&state)
	runtime.Environment_Destroy(&environment)
	delete(export_info.ancestors)
	fmt.println("PASS native SDK direct export handlers and generic invocation")
}
