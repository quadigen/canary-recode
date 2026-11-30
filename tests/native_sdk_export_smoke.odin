package main

import classes "../src/engine/classes"
import native_api "../src/engine/native_api"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import odin_runtime "base:runtime"
import "core:fmt"

export_info: classes.Class_Info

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
		size = u32(size_of(native_api.Class_Description)),
		flags = u32(native_api.Class_Flags.Creatable),
		name = cstring("NativeGuiProbe"),
		base = cstring("GuiObject"),
		on_render = native_gui_render,
	}
	assert(native_api.Kinemium_RegisterClass(ctx, &gui_desc))
	gui_info := classes.Find_Class(&environment.classes, "NativeGuiProbe")
	assert(gui_info != nil && gui_info.info.gui_render != nil)
	gui_handle := native_api.Kinemium_HandleCreateInstance(ctx, "NativeGuiProbe")
	assert(gui_handle != 0 && native_api.Kinemium_HandleIsA(ctx, gui_handle, "GuiObject"))

	integer_desc := native_api.Class_Description {
		size = u32(size_of(native_api.Class_Description)),
		flags = u32(native_api.Class_Flags.Creatable),
		name = cstring("NativeIntegerValue"),
		base = cstring("Instance"),
		data_size = u64(size_of(i64)),
		property_count = 1,
	}
	integer_desc.properties[0] = native_api.Class_Property {
		name = cstring("Value"),
		kind = .Integer,
		offset = 0,
	}
	assert(native_api.Kinemium_RegisterClass(ctx, &integer_desc))
	integer_handle := native_api.Kinemium_HandleCreateInstance(ctx, "NativeIntegerValue")
	integer_input := native_api.SDK_Value{kind = .Integer, integer = 0x7fffffffffffffff}
	assert(native_api.Kinemium_HandleSetValue(ctx, integer_handle, cstring("Value"), &integer_input))
	integer_output: native_api.SDK_Value
	assert(native_api.Kinemium_HandleGetValue(ctx, integer_handle, cstring("Value"), &integer_output, nil, 0))
	assert(integer_output.kind == .Integer && integer_output.integer == integer_input.integer)

	part_handle := native_api.Kinemium_HandleCreateInstance(ctx, "Part")
	color_input := native_api.SDK_Value {
		kind = .Color3,
		vector = native_api.SDK_Vector3{0.125, 0.25, 0.5},
	}
	assert(native_api.Kinemium_HandleSetValue(ctx, part_handle, cstring("Color"), &color_input))
	color_output: native_api.SDK_Value
	assert(native_api.Kinemium_HandleGetValue(ctx, part_handle, cstring("Color"), &color_output, nil, 0))
	assert(color_output.kind == .Color3)
	assert(abs(color_output.vector.x - color_input.vector.x) < 0.001)
	assert(abs(color_output.vector.y - color_input.vector.y) < 0.001)
	assert(abs(color_output.vector.z - color_input.vector.z) < 0.001)

	runtime.Environment_Destroy(&environment)
	vm.Close(&state)
	delete(export_info.ancestors)
	fmt.println("PASS native SDK direct export handlers and generic invocation")
}
