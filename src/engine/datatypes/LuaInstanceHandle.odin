package datatypes

import tracy "../util/odin-tracy"
import vm "../vm"

push_instance_handle :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding, value: InstanceHandle) {
	push_value(L, binding, value)
}

Push_InstanceHandle :: proc(L: ^vm.State, registry: ^Registry, value: InstanceHandle) {
	push_instance_handle(L, &registry.instance_handle, value)
}

Arg_InstanceHandle :: proc(L: ^vm.State, index: int, registry: ^Registry) -> InstanceHandle {
	if !vm.IsUserdataType(L, index, &registry.instance_handle) {
		_ = vm.RaiseError(L, "expected InstanceHandle")
		return InstanceHandle{}
	}
	return (cast(^InstanceHandle)vm.UserdataValue(L, index))^
}

InstanceHandle_From_Object_Ptr :: proc(registry: ^Registry, object: rawptr) -> InstanceHandle {
	if registry == nil || registry.instance_handle_from_object == nil || object == nil {
		return InstanceHandle{}
	}
	target_id, network_id := registry.instance_handle_from_object(object)
	return InstanceHandle{target_id = target_id, network_id = network_id}
}

InstanceHandle_Resolve :: proc(
	registry: ^Registry,
	L: ^vm.State,
	handle: InstanceHandle,
) -> rawptr {
	if registry == nil ||
	   registry.instance_handle_resolve == nil ||
	   InstanceHandle_IsEmpty(handle) {
		return nil
	}
	return registry.instance_handle_resolve(registry.instance_handle_ctx, L, handle)
}

instance_handle_new :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	binding := binding_from_upvalue(L)
	if vm.IsNoneOrNil(L, 1) {
		push_instance_handle(L, binding, InstanceHandle{})
		return 1
	}
	arg_binding := vm.UserdataBindingOf(L, 1)
	if arg_binding == nil || arg_binding.name != "Instance" {
		return vm.RaiseError(L, "InstanceHandle.new expects an Instance or nil")
	}
	registry := cast(^Registry)binding.owner
	handle := InstanceHandle_From_Object_Ptr(registry, vm.UserdataValue(L, 1))
	push_instance_handle(L, binding, handle)
	return 1
}

instance_handle_get_method :: proc(
	L: ^vm.State,
	handle: ^InstanceHandle,
	registry: ^Registry,
) -> i32 {
	if handle == nil || InstanceHandle_IsEmpty(handle^) {
		vm.PushNil(L)
		return 1
	}
	obj := InstanceHandle_Resolve(registry, L, handle^)
	if obj != nil && registry.instance_handle_push_object != nil {
		registry.instance_handle_push_object(L, obj)
		return 1
	}
	vm.PushNil(L)
	return 1
}

instance_handle_wait_method :: proc(
	L: ^vm.State,
	handle: ^InstanceHandle,
	registry: ^Registry,
) -> i32 {
	has_timeout := !vm.IsNoneOrNil(L, 2)
	timeout := f64(0)
	if has_timeout {
		if vm.TypeOf(L, 2) != .Number {
			return vm.RaiseError(L, "InstanceHandle:Wait timeout must be a number greater than 0")
		}
		val, ok := vm.ToNumber(L, 2)
		if !ok || !(val > 0) {
			return vm.RaiseError(L, "InstanceHandle:Wait timeout must be a number greater than 0")
		}
		timeout = val
	}

	if handle == nil || InstanceHandle_IsEmpty(handle^) {
		vm.PushNil(L)
		return 1
	}

	obj := InstanceHandle_Resolve(registry, L, handle^)
	if obj != nil && registry != nil && registry.instance_handle_push_object != nil {
		registry.instance_handle_push_object(L, obj)
		return 1
	}

	if registry == nil || registry.instance_handle_wait == nil {
		vm.PushNil(L)
		return 1
	}

	return registry.instance_handle_wait(
		registry.instance_handle_wait_ctx,
		L,
		registry,
		handle^,
		has_timeout,
		timeout,
	)
}

instance_handle_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	switch key {
	case "Get", "Wait":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

instance_handle_namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {
	handle := cast(^InstanceHandle)value
	binding := cast(^vm.Userdata_Binding)ctx
	registry := cast(^Registry)(binding.owner if binding != nil else nil)

	switch method {
	case "Get":
		return instance_handle_get_method(L, handle, registry), true
	case "Wait":
		return instance_handle_wait_method(L, handle, registry), true
	}
	return 0, false
}

instance_handle_equal :: proc(value, other, ctx: rawptr) -> bool {
	a := (cast(^InstanceHandle)value)^
	b := (cast(^InstanceHandle)other)^
	return InstanceHandle_Equal(a, b)
}

instance_handle_string :: proc(value, ctx: rawptr) -> string {
	return InstanceHandle_ToString((cast(^InstanceHandle)value)^)
}

instance_handle_destroy :: proc(value, ctx: rawptr) {
	free(cast(^InstanceHandle)value)
}

InstanceHandle_Luau_Binding :: proc() -> vm.Userdata_Binding {
	return vm.Userdata_Binding {
		name = "InstanceHandle",
		get = instance_handle_get,
		namecall = instance_handle_namecall,
		string = instance_handle_string,
		destroy = instance_handle_destroy,
		equal = instance_handle_equal,
	}
}

InstanceHandle_Install_Fields :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding) {
	add_library_function(L, binding, "new", instance_handle_new)
}
