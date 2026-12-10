package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

RemoteFunction_Class := Class_Info {
	name   = "RemoteFunction",
	parent = &Instance_Class,
}

RemoteFunction :: struct {
	using object:           Object,
	on_server_invoke:       i32,
	on_client_invoke:       i32,
	on_server_capabilities: vm.Thread_Security_Capabilities,
	on_client_capabilities: vm.Thread_Security_Capabilities,
	rate_limit:             f64,
}

REMOTE_FUNCTION_NO_HANDLER :: -1

RemoteFunction_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	remote_function := new(RemoteFunction)

	remote_function.object = Object_Init(&RemoteFunction_Class, "RemoteFunction")
	remote_function.on_server_invoke = REMOTE_FUNCTION_NO_HANDLER
	remote_function.on_client_invoke = REMOTE_FUNCTION_NO_HANDLER

	return &remote_function.object
}

RemoteFunction_release_handler :: proc(remote_function: ^RemoteFunction, which: ^i32) {
	if remote_function == nil || which == nil {
		return
	}
	if which^ != REMOTE_FUNCTION_NO_HANDLER &&
	   remote_function.signal_registry != nil &&
	   remote_function.signal_registry.vm_state != nil &&
	   remote_function.signal_registry.vm_state.L != nil {
		vm.ReleaseValue(remote_function.signal_registry.vm_state.L, which^)
		which^ = REMOTE_FUNCTION_NO_HANDLER
	}
}

RemoteFunction_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	remote_function := cast(^RemoteFunction)object

	if remote_function != nil {
		RemoteFunction_release_handler(remote_function, &remote_function.on_server_invoke)
		RemoteFunction_release_handler(remote_function, &remote_function.on_client_invoke)
	}

	Object_Destroy(object)
	free(remote_function)
}

RemoteFunction_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	remote_function := cast(^RemoteFunction)object

	switch key {
	case "OnServerInvoke":
		if remote_function.on_server_invoke == REMOTE_FUNCTION_NO_HANDLER {
			vm.PushNil(L)
		} else {
			vm.PushRegistryReference(L, remote_function.on_server_invoke)
		}
	case "OnClientInvoke":
		if remote_function.on_client_invoke == REMOTE_FUNCTION_NO_HANDLER {
			vm.PushNil(L)
		} else {
			vm.PushRegistryReference(L, remote_function.on_client_invoke)
		}
	case "RateLimit":
		vm.PushNumber(L, remote_function.rate_limit)
	case:
		return false
	}
	return true
}

RemoteFunction_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	remote_function := cast(^RemoteFunction)object

	if key == "RateLimit" {
		return Remote_Rate_Limit_Set(L, object, &remote_function.rate_limit, value_index)
	}
	handler: ^i32
	handler_capabilities: ^vm.Thread_Security_Capabilities
	switch key {
	case "OnServerInvoke":
		handler = &remote_function.on_server_invoke
		handler_capabilities = &remote_function.on_server_capabilities
	case "OnClientInvoke":
		handler = &remote_function.on_client_invoke
		handler_capabilities = &remote_function.on_client_capabilities
	case:
		return false
	}

	if vm.TypeOf(L, value_index) == .Nil {
		RemoteFunction_release_handler(remote_function, handler)
		handler_capabilities^ = vm.THREAD_SECURITY_NONE
		return true
	}
	if !vm.IsFunction(L, value_index) {
		return false
	}

	RemoteFunction_release_handler(remote_function, handler)
	vm.PushValue(L, value_index)
	handler^ = vm.RetainValue(L)
	handler_capabilities^ = vm.GetThreadSecurityCapabilities(L)
	vm.Pop(L)
	return true
}

RemoteFunction_clone :: proc(source: ^Object, destination: ^Object) {
	(cast(^RemoteFunction)destination).rate_limit = (cast(^RemoteFunction)source).rate_limit
}

Remote_Rate_Limit :: proc(object: ^Object) -> f64 {
	if object == nil {return 0}
	if Is_A_Class(object, &RemoteFunction_Class) {return (cast(^RemoteFunction)object).rate_limit}
	if Is_A_Class(object, &RemoteEvent_Class) || Is_A_Class(object, &UnreliableRemoteEvent_Class) {
		return (cast(^RemoteEvent)object).rate_limit
	}
	return 0
}

RemoteFunction_Server_Handler :: proc(remote_function: ^RemoteFunction) -> i32 {
	if remote_function == nil {
		return REMOTE_FUNCTION_NO_HANDLER
	}
	return remote_function.on_server_invoke
}

RemoteFunction_Client_Handler :: proc(remote_function: ^RemoteFunction) -> i32 {
	if remote_function == nil {
		return REMOTE_FUNCTION_NO_HANDLER
	}
	return remote_function.on_client_invoke
}

RemoteFunction_Server_Capabilities :: proc(
	remote_function: ^RemoteFunction,
) -> vm.Thread_Security_Capabilities {
	if remote_function == nil {return vm.THREAD_SECURITY_NONE}
	return remote_function.on_server_capabilities
}

RemoteFunction_Client_Capabilities :: proc(
	remote_function: ^RemoteFunction,
) -> vm.Thread_Security_Capabilities {
	if remote_function == nil {return vm.THREAD_SECURITY_NONE}
	return remote_function.on_client_capabilities
}

Register_RemoteFunction :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&RemoteFunction_Class,
		RemoteFunction_construct,
		RemoteFunction_destroy,
		get = RemoteFunction_get,
		set = RemoteFunction_set,
		clone = RemoteFunction_clone,
		properties = []string{"RateLimit"},
		events = []string{"OnServerInvoke", "OnClientInvoke"},
		methods = []string{"InvokeServer", "InvokeClient", "InvokeClients"},
	)
}
