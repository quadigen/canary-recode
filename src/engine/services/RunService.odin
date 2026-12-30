package services
// wire:service

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import target "../target"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:strings"

RunService_Class := classes.Class_Info {
	name   = "RunService",
	parent = &Service_Class,
}

Render_Binding :: struct {
	name:         string,
	priority:     i32,
	callback_ref: i32,
	capabilities: vm.Thread_Security_Capabilities,
	session:      u32,
	plugin_id:    string,
	script_run:   ^vm.Script_Run,
}

RunService :: struct {
	using service:       Service,
	callbacks:           [dynamic]Render_Binding,
	render_stepped_ref:  i32,
	stepped_ref:         i32,
	post_simulation_ref: i32,
	pre_simulation_ref:  i32,
	pre_render_ref:      i32,
	heartbeat_ref:       i32,
	elapsed:             f64,
}

run_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(RunService)
	service.service = Service_Init(&RunService_Class, "RunService", data_model)

	service.render_stepped_ref = -1
	service.stepped_ref = -1
	service.post_simulation_ref = -1
	service.pre_simulation_ref = -1
	service.pre_render_ref = -1
	service.heartbeat_ref = -1

	return &service.object
}

sort_render_bindings :: proc(service: ^RunService) {
	for index := 1; index < len(service.callbacks); index += 1 {
		cursor := index
		for cursor > 0 &&
		    service.callbacks[cursor].priority < service.callbacks[cursor - 1].priority {
			service.callbacks[cursor], service.callbacks[cursor - 1] =
				service.callbacks[cursor - 1], service.callbacks[cursor]
			cursor -= 1
		}
	}
}

find_render_binding :: proc(service: ^RunService, name: string) -> int {
	for callback, index in service.callbacks {
		if callback.name == name {return index}
	}
	return -1
}

remove_render_binding :: proc(service: ^RunService, L: ^vm.State, index: int) {
	binding := service.callbacks[index]
	ordered_remove(&service.callbacks, index)
	vm.ReleaseValue(L, binding.callback_ref)
	delete(binding.name)
	delete(binding.plugin_id)
	vm.ScriptRun_Release(binding.script_run)
}

run_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^RunService)object
	switch key {
	case "BindToRenderStep", "UnbindFromRenderStep":
		vm.PushUserdataMethod(L, key)

	case "RenderStepped":
		run_service_push_signal(L, &service.render_stepped_ref)

	case "Stepped":
		run_service_push_signal(L, &service.stepped_ref)
	case "PostSimulation":
		run_service_push_signal(L, &service.post_simulation_ref)
	case "PreSimulation":
		run_service_push_signal(L, &service.pre_simulation_ref)
	case "PreRender":
		run_service_push_signal(L, &service.pre_render_ref)

	case "Heartbeat":
		run_service_push_signal(L, &service.heartbeat_ref)

	case "IsRunning",
	     "IsServer",
	     "IsClient",
	     "IsStudio",
	     "IsEdit",
	     "IsStandalone",
	     "IsSingleplayer",
	     "IsRunningAsync":
		vm.PushUserdataMethod(L, key)

	case:
		return false
	}
	return true
}

run_service_mode :: proc(service: ^RunService) -> target.Mode {
	if service == nil ||
	   service.service.data_model == nil ||
	   service.service.data_model.registry == nil {
		return .Editor
	}
	return service.service.data_model.registry.mode
}

run_service_is_server :: proc(service: ^RunService) -> bool {
	mode := run_service_mode(service)
	return mode == .Server || mode == .Standalone || mode == .Singleplayer
}

run_service_is_client :: proc(service: ^RunService) -> bool {
	mode := run_service_mode(service)
	return mode == .Client || mode == .Standalone || mode == .Singleplayer
}

run_service_is_standalone :: proc(service: ^RunService) -> bool {
	return run_service_mode(service) == .Standalone
}

run_service_is_singleplayer :: proc(service: ^RunService) -> bool {
	return run_service_mode(service) == .Singleplayer
}

run_service_is_studio :: proc(service: ^RunService) -> bool {
	return run_service_mode(service) == .Editor || target.is_playtest()
}

run_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	context = tracy.DefaultContext()
	service := cast(^RunService)object
	switch method {
	case "BindToRenderStep":
		name := vm.ArgString(L, 2)
		priority: i32
		callback_index := 4
		if vm.IsFunction(L, 3) {callback_index = 3} else {priority = i32(vm.ArgNumber(L, 3))}
		if !vm.IsFunction(L, callback_index) {
			_ = vm.RaiseError(L, "BindToRenderStep callback must be a function")
			return 0, true
		}
		vm.PushValue(L, callback_index)
		callback_ref := vm.RetainValue(L)
		vm.Pop(L)
		existing := find_render_binding(service, name)
		if existing >= 0 {
			vm.ReleaseValue(L, service.callbacks[existing].callback_ref)
			service.callbacks[existing].priority = priority
			service.callbacks[existing].callback_ref = callback_ref
			service.callbacks[existing].capabilities = vm.GetThreadSecurityCapabilities(L)
			service.callbacks[existing].session = Scene_Thread_Session(service.data_model, L)
			delete(service.callbacks[existing].plugin_id)
			service.callbacks[existing].plugin_id = strings.clone(vm.ThreadPluginContext(L))
			vm.ScriptRun_Release(service.callbacks[existing].script_run)
			service.callbacks[existing].script_run = vm.ScriptRun_Retain(vm.ThreadScriptRun(L))
		} else {
			append(
				&service.callbacks,
				Render_Binding {
					name = strings.clone(name),
					priority = priority,
					callback_ref = callback_ref,
					capabilities = vm.GetThreadSecurityCapabilities(L),
					session = Scene_Thread_Session(service.data_model, L),
					plugin_id = strings.clone(vm.ThreadPluginContext(L)),
					script_run = vm.ScriptRun_Retain(vm.ThreadScriptRun(L)),
				},
			)
		}
		sort_render_bindings(service)
		return 0, true
	case "UnbindFromRenderStep":
		index := find_render_binding(service, vm.ArgString(L, 2))
		if index >= 0 {
			remove_render_binding(service, L, index)
		}
		return 0, true
	case "IsServer":
		vm.PushBoolean(L, run_service_is_server(service))
		return 1, true
	case "IsRunning":
		mode := run_service_mode(service)

		vm.PushBoolean(L, mode != .Editor)
		return 1, true
	case "IsClient":
		vm.PushBoolean(L, run_service_is_client(service))
		return 1, true
	case "IsStudio":
		vm.PushBoolean(L, run_service_is_studio(service))
		return 1, true
	case "IsEdit":
		vm.PushBoolean(L, run_service_mode(service) == .Editor)
		return 1, true
	case "IsStandalone":
		vm.PushBoolean(L, run_service_is_standalone(service))
		return 1, true
	case "IsSingleplayer":
		vm.PushBoolean(L, run_service_is_singleplayer(service))
		return 1, true
	case "IsRunningAsync":
		vm.PushBoolean(L, false)
		return 1, true
	}
	return 0, false
}

Run_Service_Render_Step :: proc(service: ^RunService, L: ^vm.State, delta_time: f32) {
	if service == nil || service.destroyed || L == nil {
		return
	}


	for index := len(service.callbacks) - 1; index >= 0; index -= 1 {
		if vm.ScriptRun_Ended(service.callbacks[index].script_run) {
			remove_render_binding(service, L, index)
		}
	}
	count := len(service.callbacks)
	if count > 0 {
		script_runs := make([dynamic]^vm.Script_Run, 0, count)
		defer delete(script_runs)
		for callback in service.callbacks {
			append(&script_runs, vm.ScriptRun_Retain(callback.script_run))
		}
		defer {
			vm.SetThreadScriptRun(L, nil)
			for run in script_runs {vm.ScriptRun_Release(run)}
		}
		top := vm.StackTop(L)
		if count <= 256 && vm.CheckStack(L, count + 8) {
			capabilities_snapshot := make([dynamic]vm.Thread_Security_Capabilities, 0, count)
			defer delete(capabilities_snapshot)
			for callback in service.callbacks {
				vm.PushRegistryReference(L, callback.callback_ref)
				append(&capabilities_snapshot, callback.capabilities)
			}
			for i in 0 ..< count {
				if vm.CapabilitiesRevoked(capabilities_snapshot[i]) ||
				   vm.ScriptRun_Ended(script_runs[i]) {continue}
				vm.SetThreadScriptRun(L, script_runs[i])
				vm.PushValue(L, top + i + 1)
				previous_capabilities := vm.GetThreadSecurityCapabilities(L)
				vm.SetThreadSecurityCapabilities(L, capabilities_snapshot[i])
				vm.PushNumber(L, f64(delta_time))
				ok, err := vm.ProtectedCall(L, 1)
				vm.SetThreadSecurityCapabilities(L, previous_capabilities)
				vm.SetStackTop(L, top + count)
				if !ok {
					log_service_report_runtime_error(
						&service.service,
						fmt.tprintf("Render step callback failed: %s", err),
					)
					delete(err)
				}
			}
			vm.SetStackTop(L, top)
		} else {
			callback_refs := make([dynamic]i32, 0, count)
			defer delete(callback_refs)
			capabilities_snapshot := make([dynamic]vm.Thread_Security_Capabilities, 0, count)
			defer delete(capabilities_snapshot)
			for callback in service.callbacks {
				vm.PushRegistryReference(L, callback.callback_ref)
				append(&callback_refs, vm.RetainValue(L))
				append(&capabilities_snapshot, callback.capabilities)
				vm.Pop(L)
			}
			for callback_ref, index in callback_refs {
				if vm.CapabilitiesRevoked(capabilities_snapshot[index]) ||
				   vm.ScriptRun_Ended(script_runs[index]) {continue}
				vm.SetThreadScriptRun(L, script_runs[index])
				vm.PushRegistryReference(L, callback_ref)
				previous_capabilities := vm.GetThreadSecurityCapabilities(L)
				vm.SetThreadSecurityCapabilities(L, capabilities_snapshot[index])
				vm.PushNumber(L, f64(delta_time))
				ok, err := vm.ProtectedCall(L, 1)
				vm.SetThreadSecurityCapabilities(L, previous_capabilities)
				vm.SetStackTop(L, top)
				if !ok {
					log_service_report_runtime_error(
						&service.service,
						fmt.tprintf("Render step callback failed: %s", err),
					)
					delete(err)
				}
			}
			for callback_ref in callback_refs {vm.ReleaseValue(L, callback_ref)}
		}
	}

	if service.pre_render_ref >
	   0 {run_service_fire_signal(L, &service.pre_render_ref, f64(delta_time))}
	run_service_fire_signal(L, &service.render_stepped_ref, f64(delta_time))
}

run_service_ensure_signal :: proc(L: ^vm.State, signal_ref: ^i32) -> bool {
	if signal_ref^ > 0 {
		return true
	}

	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)

	if vm.GetGlobal(L, "Signal") != .Table {
		return false
	}

	if vm.GetField(L, -1, "new") != .Function {
		return false
	}

	ok, err := vm.ProtectedCall(L, 0, 1)
	if !ok {
		if err != "" {
			delete(err)
		}
		return false
	}

	signal_ref^ = vm.RetainValue(L)
	return signal_ref^ > 0
}

run_service_push_signal :: proc(L: ^vm.State, signal_ref: ^i32) {
	if run_service_ensure_signal(L, signal_ref) {
		vm.PushRegistryReference(L, signal_ref^)
	} else {
		vm.PushNil(L)
	}
}

run_service_fire_signal :: proc(L: ^vm.State, signal_ref: ^i32, values: ..f64) {
	if signal_ref^ <= 0 {return}

	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)

	vm.PushRegistryReference(L, signal_ref^)

	signal := cast(^signals.Signal)vm.UserdataValue(L, -1)
	if signal == nil ||
	   signal.destroyed ||
	   (len(signal.listeners) == 0 && len(signal.waiters) == 0) {return}

	for value in values {vm.PushNumber(L, value)}
	signals.Fire(L, signal, len(values))
}

run_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^RunService)object

	L: ^vm.State = nil

	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.vm_state != nil {
		L = service.data_model.registry.vm_state.L
	}

	for callback in service.callbacks {
		if L != nil {
			vm.ReleaseValue(L, callback.callback_ref)
		}

		delete(callback.name)
		delete(callback.plugin_id)
		vm.ScriptRun_Release(callback.script_run)
	}

	if L != nil {
		if service.render_stepped_ref > 0 {
			vm.ReleaseValue(L, service.render_stepped_ref)
		}

		if service.heartbeat_ref > 0 {
			vm.ReleaseValue(L, service.heartbeat_ref)
		}
		if service.stepped_ref > 0 {
			vm.ReleaseValue(L, service.stepped_ref)
		}
		if service.post_simulation_ref > 0 {
			vm.ReleaseValue(L, service.post_simulation_ref)
		}
		if service.pre_simulation_ref > 0 {vm.ReleaseValue(L, service.pre_simulation_ref)}
		if service.pre_render_ref > 0 {vm.ReleaseValue(L, service.pre_render_ref)}
	}

	service.render_stepped_ref = -1
	service.stepped_ref = -1
	service.post_simulation_ref = -1
	service.pre_simulation_ref = -1
	service.pre_render_ref = -1
	service.heartbeat_ref = -1

	delete(service.callbacks)

	classes.Object_Destroy(object)
	free(service)
}

Run_Service_Heartbeat :: proc(service: ^RunService, L: ^vm.State, delta_time: f32) {
	if service == nil || service.destroyed || L == nil {
		return
	}

	run_service_fire_signal(L, &service.heartbeat_ref, f64(delta_time))
}

Run_Service_Stepped :: proc(service: ^RunService, L: ^vm.State, delta_time: f32) {
	if service == nil || service.destroyed || L == nil {return}
	service.elapsed += f64(delta_time)
	if service.stepped_ref > 0 {
		run_service_fire_signal(L, &service.stepped_ref, service.elapsed, f64(delta_time))
	}
	if service.pre_simulation_ref >
	   0 {run_service_fire_signal(L, &service.pre_simulation_ref, f64(delta_time))}
}

Run_Service_Post_Simulation :: proc(service: ^RunService, L: ^vm.State, delta_time: f32) {
	if service == nil || service.destroyed || L == nil || service.post_simulation_ref <= 0 {return}
	run_service_fire_signal(L, &service.post_simulation_ref, f64(delta_time))
}

run_service_parallel_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "IsRunning",
	     "IsServer",
	     "IsClient",
	     "IsStudio",
	     "IsEdit",
	     "IsStandalone",
	     "IsSingleplayer",
	     "IsRunningAsync":
		return run_service_get(L, object, d, e, key)
	}
	return false
}

run_service_parallel_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	switch method {
	case "IsRunning",
	     "IsServer",
	     "IsClient",
	     "IsStudio",
	     "IsEdit",
	     "IsStandalone",
	     "IsSingleplayer",
	     "IsRunningAsync":
		return run_service_namecall(L, object, d, e, method)
	}
	return 0, false
}

Register_RunService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&RunService_Class,
		run_service_construct,
		run_service_destroy,
		creatable = false,
		get = run_service_get,
		namecall = run_service_namecall,
		parallel_get = run_service_parallel_get,
		parallel_namecall = run_service_parallel_namecall,
		events = []string {
			"RenderStepped",
			"Stepped",
			"Heartbeat",
			"PreRender",
			"PreSimulation",
			"PostSimulation",
		},
		methods = []string {
			"BindToRenderStep",
			"UnbindFromRenderStep",
			"IsRunning",
			"IsServer",
			"IsClient",
			"IsStudio",
			"IsEdit",
			"IsStandalone",
			"IsSingleplayer",
			"IsRunningAsync",
		},
	)
}
