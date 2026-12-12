package services

import "core:fmt"
import "core:strings"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"

DataModel_Class := classes.Class_Info {
	name   = "DataModel",
	parent = &classes.Instance_Class,
}

Bind_To_Close_Callback :: struct {
	reference:    i32,
	capabilities: vm.Thread_Security_Capabilities,
	session:      u32,
}

DataModel :: struct {
	using object:            classes.Object,
	registry:                ^Registry,
	bind_to_close_callbacks: [dynamic]Bind_To_Close_Callback,
	loaded_signal:           ^signals.Signal,
	is_loaded:               bool,
}

data_model_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	model := new(DataModel)
	model.object = classes.Object_Init(&DataModel_Class, "game")
	return &model.object
}

data_model_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	model := cast(^DataModel)object
	if model.loaded_signal != nil {
		signals.Destroy(model.loaded_signal)
		model.loaded_signal = nil
	}
	if model.registry != nil &&
	   model.registry.vm_state != nil &&
	   model.registry.vm_state.L != nil {
		for callback in model.bind_to_close_callbacks {
			vm.ReleaseValue(model.registry.vm_state.L, callback.reference)
		}
	}
	delete(model.bind_to_close_callbacks)
	model.registry = nil
	classes.Object_Destroy(object)
	free(model)
}

data_model_ensure_loaded_signal :: proc(model: ^DataModel) -> ^signals.Signal {
	if model == nil || model.destroyed || model.registry == nil {
		return nil
	}
	if model.loaded_signal == nil && model.registry.signal_registry != nil {
		model.loaded_signal = signals.Create(model.registry.signal_registry)
	}
	return model.loaded_signal
}

DataModel_Mark_Loaded :: proc(model: ^DataModel) {
	if model == nil || model.destroyed || model.is_loaded {return}
	model.is_loaded = true
	if signal := data_model_ensure_loaded_signal(model);
	   signal != nil &&
	   model.registry != nil &&
	   model.registry.vm_state != nil &&
	   model.registry.vm_state.L != nil {
		signals.Fire(model.registry.vm_state.L, signal)
	}
}

DataModel_Get_Service :: proc(model: ^DataModel, name: string) -> ^classes.Object {
	if model == nil || model.destroyed || model.registry == nil {return nil}
	return Ensure_Service(model.registry, name)
}

data_model_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	model := cast(^DataModel)object
	descriptor := Find_Service(model.registry, key)
	if descriptor != nil {
		if !Service_Access_Allowed(L, descriptor) {
			_ = vm.RaiseError(L, "insufficient security capabilities to access this service")
			return true
		}
		service := Ensure_Service(model.registry, key)
		if service != nil {
			classes.Push_Object(L, service)
			return true
		}
	}
	switch key {
	case "GetService", "FindService", "BindToClose", "IsLoaded":
		vm.PushUserdataMethod(L, key)
	case "Loaded":
		signals.Push(L, data_model_ensure_loaded_signal(model))
	case "PlaceId":
		vm.PushNumber(L, 0)
	case "CurrentScene":
		vm.PushString(L, Scene_Active_Name(Scene_Service_Find(model.registry)))
	case "PlaceVersion":
		vm.PushNumber(L, 1)
	case "GameId":
		vm.PushNumber(L, 0)
	case "JobId", "PrivateServerId":
		vm.PushString(L, "")
	case "PrivateServerOwnerId":
		vm.PushNumber(L, 0)
	case "Name":
		vm.PushString(L, "game")
	case:
		return false
	}
	return true
}

service_names :: proc(registry: ^Registry) -> string {
	if registry == nil {
		return ""
	}
	names: [dynamic]string
	for service in registry.services {
		append(&names, service.name)
	}
	joined := strings.concatenate(names[:])
	delete(names)
	return joined
}

data_model_runclose :: proc(L: ^vm.State, object: ^classes.Object) {
	model := cast(^DataModel)object
	for callback in model.bind_to_close_callbacks {
		previous_capabilities := vm.GetThreadSecurityCapabilities(L)
		vm.SetThreadSecurityCapabilities(L, callback.capabilities)
		vm.PushRegistryReference(L, callback.reference)
		ok, err := vm.ProtectedCall(L, 0, 0)
		vm.SetThreadSecurityCapabilities(L, previous_capabilities)

		if !ok {
			fmt.println("BindToClose callback failed:", err)
		}

		vm.ReleaseValue(L, callback.reference)
	}

	clear(&model.bind_to_close_callbacks)
}

DataModel_RunClose :: proc(L: ^vm.State, object: ^classes.Object) {
	data_model_runclose(L, object)
}

DataModel_Begin_Close :: proc(L: ^vm.State, object: ^classes.Object) -> [dynamic]i32 {
	model := cast(^DataModel)object
	threads: [dynamic]i32
	if model == nil || L == nil {return threads}
	scheduler: ^TaskScheduler
	if model.registry != nil {
		if descriptor := Find_Service(model.registry, "TaskScheduler");
		   descriptor != nil && descriptor.object != nil {
			scheduler = cast(^TaskScheduler)descriptor.object
		}
	}
	for callback in model.bind_to_close_callbacks {
		top := vm.StackTop(L)
		previous_capabilities := vm.GetThreadSecurityCapabilities(L)
		vm.SetThreadSecurityCapabilities(L, callback.capabilities)
		vm.PushRegistryReference(L, callback.reference)
		if scheduler != nil {
			callback_index := vm.StackTop(L)
			if queue_function(scheduler, L, callback_index, callback_index + 1, 0, false, "BindToClose", immediate = true) == 1 &&
			   vm.IsThread(L, -1) {
				vm.PushValue(L, -1)
				append(&threads, vm.RetainValue(L))
			}
		} else {
			ok, err := vm.ProtectedCall(L, 0, 0)
			if !ok {fmt.println("BindToClose callback failed:", err)}
		}
		vm.SetThreadSecurityCapabilities(L, previous_capabilities)
		vm.SetStackTop(L, top)
		vm.ReleaseValue(L, callback.reference)
	}
	clear(&model.bind_to_close_callbacks)
	return threads
}

DataModel_Close_Pending :: proc(L: ^vm.State, threads: ^[dynamic]i32) -> bool {
	for index := len(threads^) - 1; index >= 0; index -= 1 {
		top := vm.StackTop(L)
		vm.PushRegistryReference(L, threads^[index])
		thread := vm.ThreadFromArgument(L, -1)
		status := vm.ThreadStatus(L, thread)
		vm.SetStackTop(L, top)
		if thread != nil && status == .Suspended {continue}
		vm.ReleaseValue(L, threads^[index])
		ordered_remove(threads, index)
	}
	return len(threads^) > 0
}

DataModel_Close_Release :: proc(L: ^vm.State, threads: ^[dynamic]i32) {
	for reference in threads^ {vm.ReleaseValue(L, reference)}
	delete(threads^)
	threads^ = nil
}

data_model_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	model := cast(^DataModel)object
	switch method {
	case "IsLoaded":
		vm.PushBoolean(L, model.is_loaded)
		return 1, true
	case "GetService":
		name := vm.ArgString(L, 2)
		descriptor := Find_Service(model.registry, name)
		if descriptor == nil {
			fmt.eprintfln(
				"[DataModel] unknown service %q (known: %s)",
				name,
				service_names(model.registry),
			)
			return vm.RaiseError(L, "unknown service"), true
		}
		if !Service_Access_Allowed(L, descriptor) {
			return vm.RaiseError(L, "insufficient security capabilities to access this service"),
				true
		}
		service := Ensure_Service(model.registry, name)
		if service == nil {
			return vm.RaiseError(L, "service is unavailable"), true
		}
		classes.Push_Object(L, service)
		return 1, true
	case "BindToClose":
		if !vm.IsFunction(L, 2) {
			return vm.RaiseError(L, "BindToClose expects a function"), true
		}

		vm.PushValue(L, 2)
		callback_ref := vm.RetainValue(L)

		append(
			&model.bind_to_close_callbacks,
			Bind_To_Close_Callback {
				reference = callback_ref,
				capabilities = vm.GetThreadSecurityCapabilities(L),
				session = Scene_Thread_Session(model, L),
			},
		)

		return 0, true
	case "FindService":
		name := vm.ArgString(L, 2)
		descriptor := Find_Service(model.registry, name)
		if descriptor == nil || !Service_Access_Allowed(L, descriptor) {
			vm.PushNil(L)
			return 1, true
		}
		classes.Push_Object(L, Ensure_Service(model.registry, name))
		return 1, true
	}
	return 0, false
}

data_model_parallel_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	model := cast(^DataModel)object
	if descriptor := Find_Service(model.registry, key); descriptor != nil {
		if !Service_Access_Allowed(L, descriptor) {
			_ = vm.RaiseError(L, "insufficient security capabilities to access this service")
			return true
		}
		if descriptor.object == nil || descriptor.object.destroyed {
			_ = vm.RaiseError(L, "service is unavailable in parallel")
			return true
		}
		classes.Push_Object(L, descriptor.object)
		return true
	}
	switch key {
	case "GetService", "FindService", "IsLoaded":
		vm.PushUserdataMethod(L, key)
	case "Loaded":
		signals.Push(L, data_model_ensure_loaded_signal(cast(^DataModel)object))
		return true
	case "PlaceId", "CurrentScene", "PlaceVersion", "GameId", "JobId", "PrivateServerId", "PrivateServerOwnerId":
		return data_model_get(L, object, d, e, key)
	}
	return false
}

data_model_parallel_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	model := cast(^DataModel)object
	if method == "IsLoaded" {
		vm.PushBoolean(L, model.is_loaded)
		return 1, true
	}
	if method != "GetService" && method != "FindService" {return 0, false}
	descriptor := Find_Service(model.registry, vm.ArgString(L, 2))
	if descriptor == nil ||
	   !Service_Access_Allowed(L, descriptor) ||
	   descriptor.object == nil ||
	   descriptor.object.destroyed {
		if method == "FindService" {vm.PushNil(L); return 1, true}
		return vm.RaiseError(L, "service is unavailable or inaccessible in parallel"), true
	}
	classes.Push_Object(L, descriptor.object)
	return 1, true
}

Register_DataModel_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&DataModel_Class,
		data_model_construct,
		data_model_destroy,
		creatable = false,
		get = data_model_get,
		parallel_get = data_model_parallel_get,
		namecall = data_model_namecall,
		parallel_namecall = data_model_parallel_namecall,
		methods = []string{"GetService", "FindService", "BindToClose", "IsLoaded"},
		properties = []string {
			"Loaded",
			"PlaceId",
			"CurrentScene",
			"PlaceVersion",
			"GameId",
			"JobId",
			"PrivateServerId",
			"PrivateServerOwnerId",
		},
	)
}
