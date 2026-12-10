package classes

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"

RemoteEvent_Class := Class_Info {
	name   = "RemoteEvent",
	parent = &Instance_Class,
}

RemoteEvent :: struct {
	using object:    Object,
	on_server_event: ^signals.Signal,
	on_client_event: ^signals.Signal,
	rate_limit:      f64,
}

REMOTE_RATE_LIMIT_MAX :: 10000

Remote_Rate_Limit_Set :: proc(
	L: ^vm.State,
	object: ^Object,
	target: ^f64,
	value_index: int,
) -> bool {
	if !vm.IsNumber(L, value_index) {
		_ = vm.RaiseError(L, "RateLimit expects a number")
		return true
	}
	value := vm.ArgNumber(L, value_index)
	if !(value >= 0 && value <= REMOTE_RATE_LIMIT_MAX) {
		_ = vm.RaiseError(L, "RateLimit must be between 0 and 10000 calls per second")
		return true
	}
	if target^ == value {return true}
	target^ = value
	Object_Fire_Property_Changed(object, "RateLimit", L)
	return true
}

RemoteEvent_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	remote_event := new(RemoteEvent)

	remote_event.object = Object_Init(&RemoteEvent_Class, "RemoteEvent")

	return &remote_event.object
}

RemoteEvent_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	remote_event := cast(^RemoteEvent)object

	if remote_event != nil {
		if remote_event.on_server_event != nil {
			signals.Destroy(remote_event.on_server_event)
		}
		if remote_event.on_client_event != nil {
			signals.Destroy(remote_event.on_client_event)
		}
	}

	Object_Destroy(object)
	free(remote_event)
}

RemoteEvent_ensure_signals :: proc(remote_event: ^RemoteEvent) {
	if remote_event == nil ||
	   remote_event.signal_registry == nil ||
	   remote_event.signal_registry.signal_registry == nil {
		return
	}

	registry := remote_event.signal_registry.signal_registry

	if remote_event.on_server_event == nil {
		remote_event.on_server_event = signals.Create(registry)
	}
	if remote_event.on_client_event == nil {
		remote_event.on_client_event = signals.Create(registry)
	}
}

RemoteEvent_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	remote_event := cast(^RemoteEvent)object

	switch key {
	case "OnServerEvent":
		RemoteEvent_ensure_signals(remote_event)
		signals.Push(L, remote_event.on_server_event)
	case "OnClientEvent":
		RemoteEvent_ensure_signals(remote_event)
		signals.Push(L, remote_event.on_client_event)
	case "RateLimit":
		vm.PushNumber(L, remote_event.rate_limit)
	case:
		return false
	}
	return true
}

RemoteEvent_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	if key != "RateLimit" {return false}
	return Remote_Rate_Limit_Set(L, object, &(cast(^RemoteEvent)object).rate_limit, value_index)
}

RemoteEvent_clone :: proc(source: ^Object, destination: ^Object) {
	(cast(^RemoteEvent)destination).rate_limit = (cast(^RemoteEvent)source).rate_limit
}

RemoteEvent_Server_Signal :: proc(remote_event: ^RemoteEvent) -> ^signals.Signal {
	RemoteEvent_ensure_signals(remote_event)
	return remote_event.on_server_event
}

RemoteEvent_Client_Signal :: proc(remote_event: ^RemoteEvent) -> ^signals.Signal {
	RemoteEvent_ensure_signals(remote_event)
	return remote_event.on_client_event
}

Register_RemoteEvent :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&RemoteEvent_Class,
		RemoteEvent_construct,
		RemoteEvent_destroy,
		get = RemoteEvent_get,
		set = RemoteEvent_set,
		clone = RemoteEvent_clone,
		properties = []string{"RateLimit"},
		events = []string{"OnServerEvent", "OnClientEvent"},
		methods = []string{"FireServer", "FireClient", "FireAllClients"},
	)
}
