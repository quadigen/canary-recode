package native_api

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import luauh "../vm/luauh"
import odin_runtime "base:runtime"
import "core:fmt"
import "core:strings"

VARIANT_ARGUMENT_MAX :: 200
VARIANT_CALL_DEPTH_MAX :: 100

Variant_Kind :: enum i32 {
	Nil         = 0,
	Boolean     = 1,
	Number      = 2,
	String      = 3,
	Vector3     = 4,
	Instance    = 5,
	Other       = 6,
	Color3      = 7,
	Integer     = 8,
	Vector2     = 9,
	UDim        = 10,
	UDim2       = 11,
	NumberRange = 12,
	CFrame      = 15,
	Rect        = 16,
	EnumItem    = 17,
	Buffer      = 18,
	Datatype    = 19,
	Table       = 20,
	Function    = 21,
	Signal      = 22,
}

SDK_Variant :: struct {
	kind:        Variant_Kind,
	owned:       u32,
	boolean:     bool,
	number:      f64,
	integer:     i64,
	components:  [12]f64,
	instance:    u64,
	reference:   u64,
	text:        [^]u8,
	text_length: u64,
	type_name:   cstring,
}

Variant_Reference :: struct {
	reference: i32,
	owner:     cstring,
}

Variant_Callback :: proc "c" (
	ctx: ^Context,
	user_data: rawptr,
	call: u64,
	arguments: [^]SDK_Variant,
	argument_count: u32,
)
Variant_Release_Callback :: proc "c" (user_data: rawptr)

Variant_Completion_Status :: enum i32 {
	Finished  = 0,
	Failed    = 1,
	Cancelled = 2,
}

Variant_Completion :: proc "c" (
	ctx: ^Context,
	user_data: rawptr,
	status: Variant_Completion_Status,
	results: [^]SDK_Variant,
	result_count: u32,
)

Variant_Function :: struct {
	ctx:       ^Context,
	owner:     cstring,
	script:    u64,
	callback:  Variant_Callback,
	release:   Variant_Release_Callback,
	user_data: rawptr,
	module:    u64,
}

Variant_Pending_Release :: struct {
	release:   Variant_Release_Callback,
	user_data: rawptr,
	owner:     cstring,
}

Variant_Call :: struct {
	thread:     ^vm.State,
	thread_ref: i32,
	owner:      cstring,
	waiting:    bool,
	finished:   bool,
	failed:     bool,
	results:    int,
}

Variant_Async :: struct {
	thread:     ^vm.State,
	thread_ref: i32,
	owner:      cstring,
	script:     u64,
	completion: Variant_Completion,
	user_data:  rawptr,
}

@(private)
variant_function_binding := vm.Userdata_Binding {
	name    = "NativeFunction",
	destroy = variant_function_destroy,
}

variant_intern :: proc(ctx: ^Context, value: string) -> cstring {
	if value == "" {return nil}
	if found, ok := ctx.languages.names[value]; ok {return found}
	owned := strings.clone_to_cstring(value)
	ctx.languages.names[string(owned)] = owned
	return owned
}

variant_state :: proc(ctx: ^Context, extra := 0) -> ^vm.State {
	if ctx == nil ||
	   !ctx.active ||
	   ctx.script_vm == nil ||
	   ctx.script_vm.L == nil ||
	   !languages_on_engine_thread(ctx) {return nil}
	L := ctx.script_vm.L
	if ctx.languages.current != 0 {
		script := ctx.languages.scripts[ctx.languages.current]
		if script == nil {
			sdk_error(ctx, "the script that makes this call has stopped")
			return nil
		}
		L = script.thread
	}
	if extra > VARIANT_ARGUMENT_MAX || !vm.CheckStack(L, extra + 16) {
		sdk_error(ctx, "too many values in one call")
		return nil
	}
	return L
}

variant_push :: proc(ctx: ^Context, L: ^vm.State, value: ^SDK_Variant) -> bool {
	if value == nil {
		vm.PushNil(L)
		return true
	}
	c := &value.components
	switch value.kind {
	case .Nil:
		vm.PushNil(L)
	case .Boolean:
		vm.PushBoolean(L, value.boolean)
	case .Number:
		vm.PushNumber(L, value.number)
	case .Integer:
		vm.PushInteger(L, value.integer)
	case .String, .Buffer:
		if (value.text == nil && value.text_length > 0) || value.text_length > 1 << 30 {
			sdk_error(ctx, "a string or buffer value has no data")
			return false
		}
		bytes := value.text[:int(value.text_length)]
		if value.kind == .Buffer {vm.PushBuffer(L, bytes)} else {vm.PushBytes(L, bytes)}
	case .Vector3:
		vm.PushVector3(L, c[0], c[1], c[2])
	case .Color3:
		datatypes.Push_Color3(L, ctx.datatypes, {R = f32(c[0]), G = f32(c[1]), B = f32(c[2])})
	case .Vector2:
		datatypes.Push_Vector2(L, ctx.datatypes, {f32(c[0]), f32(c[1])})
	case .UDim:
		datatypes.Push_UDim(L, ctx.datatypes, {f32(c[0]), f32(c[1])})
	case .UDim2:
		datatypes.Push_UDim2(L, ctx.datatypes, {f32(c[0]), f32(c[1]), f32(c[2]), f32(c[3])})
	case .NumberRange:
		if !(c[0] <= c[1]) {
			sdk_error(ctx, "a NumberRange has its minimum above its maximum")
			return false
		}
		datatypes.Push_NumberRange(L, ctx.datatypes, {f32(c[0]), f32(c[1])})
	case .Rect:
		datatypes.Push_Rect(
			L,
			ctx.datatypes,
			{{f32(c[0]), f32(c[1])}, {f32(c[2]), f32(c[3])}},
		)
	case .CFrame:
		datatypes.Push_CFrame(L, ctx.datatypes, transmute(datatypes.CFrame)c^)
	case .Instance:
		object: ^classes.Object
		if value.instance != 0 {
			object = resolve_handle(ctx, value.instance)
			if object == nil {
				sdk_error(ctx, "an Instance value was destroyed")
				return false
			}
		}
		classes.Push_Object(L, object)
	case .EnumItem:
		item: ^enums.Enum_Item
		if value.type_name != nil {
			if value.text != nil {
				item = enums.Enum_Item_By_Name(
					ctx.datatypes.enums,
					string(value.type_name),
					string(value.text[:int(value.text_length)]),
				)
			} else {
				item = enums.Enum_Item_By_Value(
					ctx.datatypes.enums,
					string(value.type_name),
					value.integer,
				)
			}
		}
		if item == nil {
			sdk_error(ctx, "unknown enum item")
			return false
		}
		enums.push_enum_item(L, ctx.datatypes.enums, item)
	case .Other, .Datatype, .Table, .Function, .Signal:
		reference, found := ctx.languages.references[value.reference]
		if !found {
			sdk_error(ctx, "a value refers to something that was already released")
			return false
		}
		vm.PushRegistryReference(L, reference.reference)
	case:
		sdk_error(ctx, "unknown value kind")
		return false
	}
	return true
}

variant_pull :: proc(ctx: ^Context, L: ^vm.State, index: int, output: ^SDK_Variant, owned := true) {
	output^ = {}
	output.owned = owned ? 1 : 0
	c := &output.components
	needs_reference := false
	#partial switch vm.TypeOf(L, index) {
	case .Nil:
	case .Boolean:
		output.kind = .Boolean
		output.boolean = vm.ArgBoolean(L, index)
	case .Number:
		output.kind = .Number
		output.number, _ = vm.ToNumber(L, index)
	case .Integer:
		output.kind = .Integer
		output.integer = vm.ArgInteger(L, index)
		output.number = f64(output.integer)
	case .String:
		output.kind = .String
		text, _ := vm.ToString(L, index)
		variant_set_text(output, transmute([]u8)text, owned)
	case .Vector:
		output.kind = .Vector3
		c[0], c[1], c[2] = vm.ArgVector3(L, index)
	case .Table:
		output.kind = .Table
		needs_reference = true
	case .Function:
		output.kind = .Function
		needs_reference = true
	case .Userdata:
		binding := vm.UserdataBindingOf(L, index)
		value := vm.UserdataValue(L, index)
		if binding == nil || value == nil {
			output.kind = .Other
			needs_reference = true
			break
		}
		output.type_name = variant_intern(ctx, binding.name)
		registry := ctx.datatypes
		switch binding {
		case &registry.color3:
			output.kind = .Color3
			color := (cast(^datatypes.Color3)value)^
			c[0], c[1], c[2] = f64(color.R), f64(color.G), f64(color.B)
		case &registry.vector2:
			output.kind = .Vector2
			vector := (cast(^datatypes.Vector2)value)^
			c[0], c[1] = f64(vector.X), f64(vector.Y)
		case &registry.u_dim:
			output.kind = .UDim
			udim := (cast(^datatypes.UDim)value)^
			c[0], c[1] = f64(udim.Scale), f64(udim.Offset)
		case &registry.u_dim2:
			output.kind = .UDim2
			udim := (cast(^datatypes.UDim2)value)^
			c[0], c[1] = f64(udim.X_Scale), f64(udim.X_Offset)
			c[2], c[3] = f64(udim.Y_Scale), f64(udim.Y_Offset)
		case &registry.number_range:
			output.kind = .NumberRange
			span := (cast(^datatypes.NumberRange)value)^
			c[0], c[1] = f64(span.Min), f64(span.Max)
		case &registry.rect:
			output.kind = .Rect
			rect := (cast(^datatypes.Rect)value)^
			c[0], c[1] = f64(rect.Min.X), f64(rect.Min.Y)
			c[2], c[3] = f64(rect.Max.X), f64(rect.Max.Y)
		case &registry.c_frame:
			output.kind = .CFrame
			c^ = transmute([12]f64)(cast(^datatypes.CFrame)value)^
		case &registry.enums.item_binding:
			output.kind = .EnumItem
			item := cast(^enums.Enum_Item)value
			output.type_name = variant_intern(ctx, item.enum_type.name)
			output.integer = item.value
			variant_set_text(output, transmute([]u8)item.name, owned)
		case:
			switch binding.name {
			case "Instance":
				output.kind = .Instance
				output.instance = register_handle(ctx, cast(^classes.Object)value)
			case "KinemiumScriptSignal":
				output.kind = .Signal
				needs_reference = true
			case:
				output.kind = .Datatype
				needs_reference = true
			}
		}
	case:
		if vm.IsBuffer(L, index) {
			output.kind = .Buffer
			bytes, _ := vm.ToBuffer(L, index)
			variant_set_text(output, bytes, owned)
		} else {
			output.kind = .Other
			needs_reference = true
		}
	}
	if needs_reference {
		state := &ctx.languages
		state.next_id += 1
		output.reference = state.next_id
		state.references[state.next_id] = {vm.RetainValue(L, index), languages_owner(ctx)}
	}
}

@(private)
variant_set_text :: proc(output: ^SDK_Variant, bytes: []u8, owned: bool) {
	output.text_length = u64(len(bytes))
	if !owned && len(bytes) > 0 {
		output.text = raw_data(bytes)
		return
	}
	copied := make([]u8, len(bytes) + 1)
	copy(copied, bytes)
	output.text = raw_data(copied)
	output.owned |= 2
}

variant_release :: proc(ctx: ^Context, value: ^SDK_Variant) {
	if value.owned & 2 != 0 && value.text != nil {
		delete(value.text[:int(value.text_length) + 1])
	}
	if value.reference != 0 {
		if reference, found := ctx.languages.references[value.reference]; found {
			delete_key(&ctx.languages.references, value.reference)
			if ctx.script_vm != nil && ctx.script_vm.L != nil {
				vm.ReleaseValue(ctx.script_vm.L, reference.reference)
			}
		}
	}
	value^ = {}
}

@(private)
variant_index :: proc "c" (L: ^vm.State) -> i32 {
	luauh.lua_settop(L, 2)
	_ = luauh.lua_gettable(L, 1)
	return 1
}

@(private)
variant_new_index :: proc "c" (L: ^vm.State) -> i32 {
	luauh.lua_settop(L, 3)
	luauh.lua_settable(L, 1)
	return 0
}

@(private)
variant_global :: proc "c" (L: ^vm.State) -> i32 {
	context = odin_runtime.default_context()
	_ = vm.GetGlobal(L, vm.ArgString(L, 1))
	return 1
}

@(private)
variant_length :: proc "c" (L: ^vm.State) -> i32 {
	context = odin_runtime.default_context()
	if !vm.IsTable(L, 1) {return vm.RaiseError(L, "expected a table")}
	vm.PushNumber(L, f64(vm.RawLen(L, 1)))
	return 1
}

@(private)
variant_next :: proc "c" (L: ^vm.State) -> i32 {
	context = odin_runtime.default_context()
	if !vm.IsTable(L, 1) {return vm.RaiseError(L, "expected a table")}
	luauh.lua_settop(L, 2)
	if !vm.Next(L, 1) {
		vm.PushNil(L)
		vm.PushNil(L)
	}
	return 2
}

@(private)
variant_protected :: proc(ctx: ^Context, L: ^vm.State, arguments, results: int) -> bool {
	if ctx.languages.depth >= VARIANT_CALL_DEPTH_MAX {
		sdk_error(ctx, "too many nested calls between languages")
		return false
	}
	ctx.languages.depth += 1
	ok, err := vm.ProtectedCall(L, arguments, results)
	ctx.languages.depth -= 1
	if !ok {
		sdk_error(ctx, err)
		delete(err)
	}
	return ok
}

@(export)
Kinemium_VariantRelease :: proc "c" (ctx: ^Context, value: ^SDK_Variant) {
	context = odin_runtime.default_context()
	if ctx == nil || value == nil || !languages_on_engine_thread(ctx) {return}
	variant_release(ctx, value)
}

@(export)
Kinemium_VariantCopy :: proc "c" (ctx: ^Context, value, output: ^SDK_Variant) -> bool {
	context = odin_runtime.default_context()
	L := variant_state(ctx)
	if L == nil || value == nil || output == nil {return false}
	if !variant_push(ctx, L, value) {return false}
	variant_pull(ctx, L, -1, output)
	vm.Pop(L)
	return true
}

@(export)
Kinemium_VariantGetGlobal :: proc "c" (ctx: ^Context, name: cstring, output: ^SDK_Variant) -> bool {
	context = odin_runtime.default_context()
	L := variant_state(ctx)
	if L == nil || name == nil || output == nil {return false}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	vm.PushFunction(L, "Kinemium_VariantGetGlobal", variant_global)
	vm.PushString(L, string(name))
	if !variant_protected(ctx, L, 1, 1) {return false}
	variant_pull(ctx, L, -1, output)
	return true
}

@(export)
Kinemium_VariantGet :: proc "c" (ctx: ^Context, target, key, output: ^SDK_Variant) -> bool {
	context = odin_runtime.default_context()
	L := variant_state(ctx)
	if L == nil || target == nil || key == nil || output == nil {return false}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	vm.PushFunction(L, "Kinemium_VariantGet", variant_index)
	if !variant_push(ctx, L, target) || !variant_push(ctx, L, key) {return false}
	if !variant_protected(ctx, L, 2, 1) {return false}
	variant_pull(ctx, L, -1, output)
	return true
}

@(export)
Kinemium_VariantSet :: proc "c" (ctx: ^Context, target, key, value: ^SDK_Variant) -> bool {
	context = odin_runtime.default_context()
	L := variant_state(ctx)
	if L == nil || target == nil || key == nil || value == nil {return false}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	vm.PushFunction(L, "Kinemium_VariantSet", variant_new_index)
	if !variant_push(ctx, L, target) ||
	   !variant_push(ctx, L, key) ||
	   !variant_push(ctx, L, value) {return false}
	return variant_protected(ctx, L, 3, 0)
}

@(export)
Kinemium_VariantNewTable :: proc "c" (ctx: ^Context, output: ^SDK_Variant) -> bool {
	context = odin_runtime.default_context()
	L := variant_state(ctx)
	if L == nil || output == nil {return false}
	vm.NewTable(L)
	variant_pull(ctx, L, -1, output)
	vm.Pop(L)
	return true
}

@(export)
Kinemium_VariantLength :: proc "c" (ctx: ^Context, table: ^SDK_Variant, output: ^u64) -> bool {
	context = odin_runtime.default_context()
	L := variant_state(ctx)
	if L == nil || table == nil || output == nil {return false}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	vm.PushFunction(L, "Kinemium_VariantLength", variant_length)
	if !variant_push(ctx, L, table) || !variant_protected(ctx, L, 1, 1) {return false}
	count, _ := vm.ToNumber(L, -1)
	output^ = u64(count)
	return true
}

@(export)
Kinemium_VariantNext :: proc "c" (
	ctx: ^Context,
	table, key, next_key, value: ^SDK_Variant,
) -> bool {
	context = odin_runtime.default_context()
	L := variant_state(ctx)
	if L == nil || table == nil || next_key == nil || value == nil {return false}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	vm.PushFunction(L, "Kinemium_VariantNext", variant_next)
	if !variant_push(ctx, L, table) || !variant_push(ctx, L, key) {return false}
	if !variant_protected(ctx, L, 2, 2) {return false}
	variant_pull(ctx, L, -2, next_key)
	variant_pull(ctx, L, -1, value)
	return true
}

@(private)
variant_call :: proc(
	ctx: ^Context,
	target, method: ^SDK_Variant,
	arguments: [^]SDK_Variant,
	argument_count: u32,
	results: [^]SDK_Variant,
	result_capacity: u32,
	result_count: ^u32,
) -> bool {
	if result_count != nil {result_count^ = 0}
	L := variant_state(ctx, int(argument_count))
	if L == nil ||
	   target == nil ||
	   (argument_count > 0 && arguments == nil) ||
	   (result_capacity > 0 && results == nil) {return false}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	count := int(argument_count)
	if method != nil {
		vm.PushFunction(L, "Kinemium_VariantCallMethod", variant_index)
		if !variant_push(ctx, L, target) || !variant_push(ctx, L, method) {return false}
		if !variant_protected(ctx, L, 2, 1) {return false}
		if vm.IsNil(L, -1) {
			sdk_error(
				ctx,
				fmt.tprintf("unknown method %s", string(method.text[:int(method.text_length)])),
			)
			return false
		}
		count += 1
	}
	if !variant_push(ctx, L, target) {return false}
	for index in 0 ..< int(argument_count) {
		if !variant_push(ctx, L, &arguments[index]) {return false}
	}
	if !variant_protected(ctx, L, count, vm.MULTIPLE_RESULTS) {return false}
	returned := vm.StackTop(L) - top
	for index in 0 ..< min(returned, int(result_capacity)) {
		variant_pull(ctx, L, top + index + 1, &results[index])
	}
	if result_count != nil {result_count^ = u32(returned)}
	return true
}

@(export)
Kinemium_VariantCall :: proc "c" (
	ctx: ^Context,
	function: ^SDK_Variant,
	arguments: [^]SDK_Variant,
	argument_count: u32,
	results: [^]SDK_Variant,
	result_capacity: u32,
	result_count: ^u32,
) -> bool {
	context = odin_runtime.default_context()
	return variant_call(
		ctx,
		function,
		nil,
		arguments,
		argument_count,
		results,
		result_capacity,
		result_count,
	)
}

@(export)
Kinemium_VariantCallMethod :: proc "c" (
	ctx: ^Context,
	target: ^SDK_Variant,
	method: cstring,
	arguments: [^]SDK_Variant,
	argument_count: u32,
	results: [^]SDK_Variant,
	result_capacity: u32,
	result_count: ^u32,
) -> bool {
	context = odin_runtime.default_context()
	if method == nil {return false}
	name := SDK_Variant {
		kind        = .String,
		text        = cast([^]u8)method,
		text_length = u64(len(method)),
	}
	return variant_call(
		ctx,
		target,
		&name,
		arguments,
		argument_count,
		results,
		result_capacity,
		result_count,
	)
}

variant_function_push :: proc(ctx: ^Context, L: ^vm.State, function: Variant_Function) {
	value := new(Variant_Function)
	value^ = function
	value.ctx = ctx
	value.owner = languages_owner(ctx)
	ctx.languages.functions[value] = true
	main := ctx.script_vm.L
	vm.PushUserdata(ctx.script_vm, value, &variant_function_binding)
	if L != main {
		vm.CopyValueToThread(main, L, -1)
		vm.Pop(main)
	}
	vm.PushFunction(L, "NativeFunction", variant_function_dispatch, 1)
}

@(private)
variant_function_destroy :: proc(value, _: rawptr) {
	function := cast(^Variant_Function)value
	if function.ctx != nil {
		delete_key(&function.ctx.languages.functions, function)
		variant_function_queue_release(function)
	}
	free(function)
}

@(private)
variant_function_queue_release :: proc(function: ^Variant_Function) {
	if function.release == nil {return}
	append(
		&function.ctx.languages.releases,
		Variant_Pending_Release{function.release, function.user_data, function.owner},
	)
	function.release = nil
}

@(private)
variant_function_dispatch :: proc "c" (L: ^vm.State) -> i32 {
	context = odin_runtime.default_context()
	function := cast(^Variant_Function)vm.UserdataValue(L, int(vm.UpvalueIndex(1)))
	if function == nil || function.ctx == nil || !function.ctx.active {
		return vm.RaiseError(L, "the extension that made this function was unloaded")
	}
	ctx := function.ctx
	owner_script := function.module != 0 ? function.module : function.script
	script := ctx.languages.scripts[owner_script]
	if owner_script != 0 && script == nil {
		return vm.RaiseError(L, "the script that made this function has stopped")
	}
	count := vm.StackTop(L)
	if count > VARIANT_ARGUMENT_MAX || !vm.CheckStack(L, 16) {
		return vm.RaiseError(L, "too many arguments")
	}
	if ctx.languages.depth >= VARIANT_CALL_DEPTH_MAX {
		return vm.RaiseError(L, "too many nested calls between languages")
	}

	state := &ctx.languages
	state.next_id += 1
	call_id := state.next_id
	call := new(Variant_Call)
	call.thread = L
	call.owner = function.owner
	state.calls[call_id] = call

	callback, user_data, module := function.callback, function.user_data, function.module
	arguments := make([]SDK_Variant, count)
	for index in 0 ..< count {variant_pull(ctx, L, index + 1, &arguments[index], false)}
	state.depth += 1
	frame := languages_enter(ctx, owner_script, function.owner)
	if module != 0 {
		language_load_module(ctx, script, call_id)
	} else {
		callback(ctx, user_data, call_id, raw_data(arguments), u32(count))
	}
	languages_leave(ctx, frame)
	state.depth -= 1
	for &argument in arguments {variant_release(ctx, &argument)}
	delete(arguments)

	if call.finished {
		results, failed := call.results, call.failed
		delete_key(&state.calls, call_id)
		free(call)
		if failed {return vm.Reraise(L)}
		return i32(results)
	}
	if !vm.IsYieldable(L) {
		delete_key(&state.calls, call_id)
		free(call)
		return vm.RaiseError(L, "this function waits, so it can't be called from here")
	}
	vm.SetStackTop(L, 0)
	vm.PushCurrentThread(L)
	call.thread_ref = vm.RetainValue(L)
	vm.Pop(L)
	call.waiting = true
	return vm.YieldThread(L)
}

@(private)
variant_finish_call :: proc(
	ctx: ^Context,
	id: u64,
	values: [^]SDK_Variant,
	count: u32,
	failed: bool,
) -> bool {
	if ctx == nil || !ctx.active || !languages_on_engine_thread(ctx) {return false}
	call := ctx.languages.calls[id]
	if call == nil || call.finished {
		sdk_error(ctx, "this call was already answered")
		return false
	}
	if count > VARIANT_ARGUMENT_MAX ||
	   (count > 0 && values == nil) ||
	   !vm.CheckStack(call.thread, int(count) + 16) {
		sdk_error(ctx, "too many return values")
		return false
	}
	top := vm.StackTop(call.thread)
	for index in 0 ..< int(count) {
		if !variant_push(ctx, call.thread, &values[index]) {
			vm.SetStackTop(call.thread, top)
			return false
		}
	}
	if !call.waiting {
		call.finished, call.failed, call.results = true, failed, int(count)
		return true
	}
	delete_key(&ctx.languages.calls, id)
	if !resume_later(ctx, call.thread, call.thread_ref, int(count), failed) {
		vm.ReleaseThread(call.thread, call.thread_ref)
	}
	free(call)
	return true
}

@(export)
Kinemium_VariantCallReturn :: proc "c" (
	ctx: ^Context,
	call: u64,
	values: [^]SDK_Variant,
	count: u32,
) -> bool {
	context = odin_runtime.default_context()
	return variant_finish_call(ctx, call, values, count, false)
}

@(export)
Kinemium_VariantCallFail :: proc "c" (ctx: ^Context, call: u64, message: cstring) -> bool {
	context = odin_runtime.default_context()
	text := message
	if text == nil {text = "the function failed"}
	value := SDK_Variant {
		kind        = .String,
		text        = cast([^]u8)text,
		text_length = u64(len(text)),
	}
	return variant_finish_call(ctx, call, &value, 1, true)
}

@(export)
Kinemium_VariantNewFunction :: proc "c" (
	ctx: ^Context,
	callback: Variant_Callback,
	user_data: rawptr,
	release: Variant_Release_Callback,
	output: ^SDK_Variant,
) -> bool {
	context = odin_runtime.default_context()
	L := variant_state(ctx)
	if L == nil || callback == nil || output == nil {return false}
	variant_function_push(
		ctx,
		L,
		{
			script = ctx.languages.current,
			callback = callback,
			release = release,
			user_data = user_data,
		},
	)
	variant_pull(ctx, L, -1, output)
	vm.Pop(L)
	return true
}

@(private)
variant_async_body :: proc "c" (L: ^vm.State) -> i32 {
	context = odin_runtime.default_context()
	return vm.CallYieldableProtected(L, vm.StackTop(L) - 1, vm.MULTIPLE_RESULTS)
}

@(private)
variant_async_continue :: proc "c" (L: ^vm.State, status: i32) -> i32 {
	context = odin_runtime.default_context()
	ctx := cast(^Context)vm.UpvaluePointer(L, 1)
	id := u64(uintptr(vm.UpvaluePointer(L, 2)))
	async, found := ctx.languages.asyncs[id]
	if !found {return 0}
	delete_key(&ctx.languages.asyncs, id)
	if async.thread_ref > 0 {
		append(&ctx.languages.finished_threads, async.thread_ref)
	}
	count := min(vm.StackTop(L), VARIANT_ARGUMENT_MAX)
	first := status == 0 ? 1 : vm.StackTop(L)
	if status != 0 {count = 1}
	results := make([]SDK_Variant, count)
	defer delete(results)
	for index in 0 ..< count {variant_pull(ctx, L, first + index, &results[index], false)}
	variant_complete(ctx, async, status == 0 ? .Finished : .Failed, results)
	for &result in results {variant_release(ctx, &result)}
	return 0
}

@(private)
variant_complete :: proc(
	ctx: ^Context,
	async: Variant_Async,
	status: Variant_Completion_Status,
	results: []SDK_Variant,
) {
	frame := languages_enter(ctx, async.script, async.owner)
	async.completion(ctx, async.user_data, status, raw_data(results), u32(len(results)))
	languages_leave(ctx, frame)
}

variant_cancel_async :: proc(ctx: ^Context, script: u64, owner: cstring) {
	for {
		found: u64
		for id, async in ctx.languages.asyncs {
			if (script != 0 && async.script == script) ||
			   (script == 0 && (owner == nil || async.owner == owner)) {
				found = id
				break
			}
		}
		if found == 0 {return}
		async := ctx.languages.asyncs[found]
		delete_key(&ctx.languages.asyncs, found)
		if async.thread_ref > 0 {append(&ctx.languages.finished_threads, async.thread_ref)}
		variant_complete(ctx, async, .Cancelled, nil)
	}
}

@(export)
Kinemium_VariantCallAsync :: proc "c" (
	ctx: ^Context,
	function: ^SDK_Variant,
	arguments: [^]SDK_Variant,
	argument_count: u32,
	completion: Variant_Completion,
	user_data: rawptr,
) -> bool {
	context = odin_runtime.default_context()
	L := variant_state(ctx, int(argument_count))
	if L == nil ||
	   function == nil ||
	   completion == nil ||
	   (argument_count > 0 && arguments == nil) {return false}
	if ctx.languages.depth >= VARIANT_CALL_DEPTH_MAX {
		sdk_error(ctx, "too many nested calls between languages")
		return false
	}
	thread := vm.NewThread(L)
	thread_ref := vm.RetainValue(L)
	vm.Pop(L)
	state := &ctx.languages
	state.next_id += 1
	id := state.next_id
	if !vm.CheckStack(thread, int(argument_count) + 16) {
		vm.ReleaseThread(thread, thread_ref)
		return false
	}
	vm.PushLightUserdata(thread, ctx)
	vm.PushLightUserdata(thread, rawptr(uintptr(id)))
	vm.PushFunctionWithContinuation(
		thread,
		"Kinemium_VariantCallAsync",
		variant_async_body,
		variant_async_continue,
		2,
	)
	pushed := variant_push(ctx, thread, function)
	for index in 0 ..< int(argument_count) {
		pushed = pushed && variant_push(ctx, thread, &arguments[index])
	}
	if !pushed {
		vm.ReleaseThread(thread, thread_ref)
		return false
	}
	state.asyncs[id] = {
		thread     = thread,
		owner      = languages_owner(ctx),
		script     = state.current,
		completion = completion,
		user_data  = user_data,
	}
	state.depth += 1
	_, yielded, err, traceback := vm.ResumeThreadTraceback(thread, L, int(argument_count) + 1)
	state.depth -= 1
	if err != "" {
		if async, found := state.asyncs[id]; found {
			delete_key(&state.asyncs, id)
			message := SDK_Variant {
				kind        = .String,
				text        = raw_data(err),
				text_length = u64(len(err)),
			}
			variant_complete(ctx, async, .Failed, {message})
		}
		delete(err)
		delete(traceback)
	}
	if async, found := &state.asyncs[id]; found && yielded {
		async.thread_ref = thread_ref
	} else {
		vm.ReleaseThread(thread, thread_ref)
	}
	return true
}
