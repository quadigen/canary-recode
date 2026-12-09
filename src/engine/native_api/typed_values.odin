package native_api

import datatypes "../datatypes"
import vm "../vm"
import odin_runtime "base:runtime"

// Typed property accessors for Luau userdata that do not fit Kinemium_Value.
// Kinemium_Value remains unchanged to preserve ABI compatibility with existing plugins.

@(export)
Kinemium_HandleGetVector2 :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	output: ^SDK_Vector2,
) -> bool {
	context = odin_runtime.default_context()
	object := resolve_handle(ctx, handle)
	if ctx == nil ||
	   !ctx.active ||
	   object == nil ||
	   property == nil ||
	   output == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	if !sdk_property_get(ctx, object, string(property)) {return false}
	if !vm.IsUserdataType(L, -1, &ctx.datatypes.vector2) {
		sdk_error(ctx, "property is not a Vector2")
		return false
	}
	value := datatypes.Arg_Vector2(L, -1, ctx.datatypes)
	output^ = SDK_Vector2{f64(value.X), f64(value.Y)}
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_HandleSetVector2 :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	value: SDK_Vector2,
) -> bool {
	context = odin_runtime.default_context()
	if property == nil {return false}
	return sdk_property_set(
		ctx,
		resolve_handle(ctx, handle),
		string(property),
		.Vector2,
		vector2 = value,
	)
}

@(export)
Kinemium_HandleGetUDim :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	output: ^SDK_UDim,
) -> bool {
	context = odin_runtime.default_context()
	object := resolve_handle(ctx, handle)
	if ctx == nil ||
	   !ctx.active ||
	   object == nil ||
	   property == nil ||
	   output == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	if !sdk_property_get(ctx, object, string(property)) {return false}
	if !vm.IsUserdataType(L, -1, &ctx.datatypes.u_dim) {
		sdk_error(ctx, "property is not a UDim")
		return false
	}
	value := datatypes.Arg_UDim(L, -1, ctx.datatypes)
	output^ = SDK_UDim{f64(value.Scale), f64(value.Offset)}
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_HandleSetUDim :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	value: SDK_UDim,
) -> bool {
	context = odin_runtime.default_context()
	if property == nil {return false}
	return sdk_property_set(
		ctx,
		resolve_handle(ctx, handle),
		string(property),
		.UDim,
		udim = value,
	)
}

@(export)
Kinemium_HandleGetUDim2 :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	output: ^SDK_UDim2,
) -> bool {
	context = odin_runtime.default_context()
	object := resolve_handle(ctx, handle)
	if ctx == nil ||
	   !ctx.active ||
	   object == nil ||
	   property == nil ||
	   output == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	if !sdk_property_get(ctx, object, string(property)) {return false}
	if !vm.IsUserdataType(L, -1, &ctx.datatypes.u_dim2) {
		sdk_error(ctx, "property is not a UDim2")
		return false
	}
	value := datatypes.Arg_UDim2(L, -1, ctx.datatypes)
	output^ = SDK_UDim2 {
		f64(value.X_Scale),
		f64(value.X_Offset),
		f64(value.Y_Scale),
		f64(value.Y_Offset),
	}
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_HandleSetUDim2 :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	value: SDK_UDim2,
) -> bool {
	context = odin_runtime.default_context()
	if property == nil {return false}
	return sdk_property_set(
		ctx,
		resolve_handle(ctx, handle),
		string(property),
		.UDim2,
		udim2 = value,
	)
}

@(export)
Kinemium_HandleGetNumberRange :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	output: ^SDK_NumberRange,
) -> bool {
	context = odin_runtime.default_context()
	object := resolve_handle(ctx, handle)
	if ctx == nil ||
	   !ctx.active ||
	   object == nil ||
	   property == nil ||
	   output == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	if !sdk_property_get(ctx, object, string(property)) {return false}
	if !vm.IsUserdataType(L, -1, &ctx.datatypes.number_range) {
		sdk_error(ctx, "property is not a NumberRange")
		return false
	}
	value := datatypes.Arg_NumberRange(L, -1, ctx.datatypes)
	output^ = SDK_NumberRange{f64(value.Min), f64(value.Max)}
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_HandleSetNumberRange :: proc "c" (
	ctx: ^Context,
	handle: u64,
	property: cstring,
	value: SDK_NumberRange,
) -> bool {
	context = odin_runtime.default_context()
	if property == nil {return false}
	_, valid := datatypes.NumberRange_New2(f32(value.minimum), f32(value.maximum))
	if !valid {
		sdk_error(ctx, "NumberRange minimum must be less than or equal to maximum")
		return false
	}
	return sdk_property_set(
		ctx,
		resolve_handle(ctx, handle),
		string(property),
		.NumberRange,
		number_range = value,
	)
}


@(export)
Kinemium_SetGlobalVector2 :: proc "c" (ctx: ^Context, name: cstring, value: SDK_Vector2) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	datatypes.Push_Vector2(
		ctx.script_vm.L,
		ctx.datatypes,
		datatypes.Vector2{f32(value.x), f32(value.y)},
	)
	vm.SetGlobal(ctx.script_vm.L, string(name))
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_GetGlobalVector2 :: proc "c" (
	ctx: ^Context,
	name: cstring,
	output: ^SDK_Vector2,
) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   output == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	_ = vm.GetGlobal(L, string(name))
	if !vm.IsUserdataType(
		L,
		-1,
		&ctx.datatypes.vector2,
	) {sdk_error(ctx, "global is not a Vector2"); return false}
	value := datatypes.Arg_Vector2(L, -1, ctx.datatypes)
	output^ = SDK_Vector2{f64(value.X), f64(value.Y)}
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_SetGlobalUDim :: proc "c" (ctx: ^Context, name: cstring, value: SDK_UDim) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	datatypes.Push_UDim(
		ctx.script_vm.L,
		ctx.datatypes,
		datatypes.UDim{Scale = f32(value.scale), Offset = f32(value.offset)},
	)
	vm.SetGlobal(ctx.script_vm.L, string(name))
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_GetGlobalUDim :: proc "c" (ctx: ^Context, name: cstring, output: ^SDK_UDim) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   output == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	_ = vm.GetGlobal(L, string(name))
	if !vm.IsUserdataType(
		L,
		-1,
		&ctx.datatypes.u_dim,
	) {sdk_error(ctx, "global is not a UDim"); return false}
	value := datatypes.Arg_UDim(L, -1, ctx.datatypes)
	output^ = SDK_UDim{f64(value.Scale), f64(value.Offset)}
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_SetGlobalUDim2 :: proc "c" (ctx: ^Context, name: cstring, value: SDK_UDim2) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	datatypes.Push_UDim2(
		ctx.script_vm.L,
		ctx.datatypes,
		datatypes.UDim2 {
			X_Scale = f32(value.x_scale),
			X_Offset = f32(value.x_offset),
			Y_Scale = f32(value.y_scale),
			Y_Offset = f32(value.y_offset),
		},
	)
	vm.SetGlobal(ctx.script_vm.L, string(name))
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_GetGlobalUDim2 :: proc "c" (ctx: ^Context, name: cstring, output: ^SDK_UDim2) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   output == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	_ = vm.GetGlobal(L, string(name))
	if !vm.IsUserdataType(
		L,
		-1,
		&ctx.datatypes.u_dim2,
	) {sdk_error(ctx, "global is not a UDim2"); return false}
	value := datatypes.Arg_UDim2(L, -1, ctx.datatypes)
	output^ = SDK_UDim2 {
		f64(value.X_Scale),
		f64(value.X_Offset),
		f64(value.Y_Scale),
		f64(value.Y_Offset),
	}
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_SetGlobalNumberRange :: proc "c" (
	ctx: ^Context,
	name: cstring,
	value: SDK_NumberRange,
) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	_, valid := datatypes.NumberRange_New2(f32(value.minimum), f32(value.maximum))
	if !valid {sdk_error(ctx, "NumberRange minimum must be less than or equal to maximum"); return false}
	datatypes.Push_NumberRange(
		ctx.script_vm.L,
		ctx.datatypes,
		datatypes.NumberRange{Min = f32(value.minimum), Max = f32(value.maximum)},
	)
	vm.SetGlobal(ctx.script_vm.L, string(name))
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_GetGlobalNumberRange :: proc "c" (
	ctx: ^Context,
	name: cstring,
	output: ^SDK_NumberRange,
) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   name == nil ||
	   output == nil ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   ctx.datatypes == nil {return false}
	L := ctx.script_vm.L
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	_ = vm.GetGlobal(L, string(name))
	if !vm.IsUserdataType(
		L,
		-1,
		&ctx.datatypes.number_range,
	) {sdk_error(ctx, "global is not a NumberRange"); return false}
	value := datatypes.Arg_NumberRange(L, -1, ctx.datatypes)
	output^ = SDK_NumberRange{f64(value.Min), f64(value.Max)}
	sdk_clear_error(ctx)
	return true
}
