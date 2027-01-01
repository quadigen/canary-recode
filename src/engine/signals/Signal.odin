package signals

import datatypes "../datatypes"
import profiling "../profiling"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:strings"

SIGNAL_TAG :: 49
CONNECTION_TAG :: 50

Native_Listener_Fn :: proc "c" (ctx: rawptr, L: ^vm.State) -> i32

Listener :: struct {
	id:                u64,
	callback_ref:      i32,
	callback_source:   string,
	connected:         bool,
	once:              bool,
	capabilities:      vm.Thread_Security_Capabilities,
	actor_id:          u64,
	parallel:          bool,
	plugin_context_id: string,
	plugin_generation: u32,
	native:            Native_Listener_Fn,
	native_ctx:        rawptr,
	connection:        ^KinemiumConnection,
	session:           u32,
	script_run:        ^vm.Script_Run,
}

Waiter :: struct {
	thread:            ^vm.State,
	thread_ref:        i32,
	capabilities:      vm.Thread_Security_Capabilities,
	actor_id:          u64,
	parallel:          bool,
	plugin_context_id: string,
	plugin_generation: u32,
	session:           u32,
	script_run:        ^vm.Script_Run,
}

Pending_Callback :: struct {
	listener_id:       u64,
	once:              bool,
	callback_ref:      i32,
	callback_source:   string,
	capabilities:      vm.Thread_Security_Capabilities,
	actor_id:          u64,
	parallel:          bool,
	plugin_context_id: string,
	script_run:        ^vm.Script_Run,
}

Signal :: struct {
	registry:       ^Registry,
	listeners:      [dynamic]Listener,
	waiters:        [dynamic]Waiter,
	next_id:        u64,
	removals:       u64,
	destroyed:      bool,
	external_owner: bool,
	script_owned:   bool,
	// Lua handles and connections that point here. A destroyed signal is used again for another
	// object only once there are none, so a script that holds an old event never reaches a new one.
	handles:        int,
}

KinemiumConnection :: struct {
	registry:    ^Registry,
	signal:      ^Signal,
	listener_id: u64,
	signal_ref:  i32,
	// Counted in signal.handles. The signals that Lua owns are kept by signal_ref instead.
	counted:     bool,
}

Registry :: struct {
	L:                  ^vm.State,
	signal_binding:     vm.Userdata_Binding,
	connection_binding: vm.Userdata_Binding,
	free_signals:       [dynamic]^Signal,
	schedule_callback:  proc(
		ctx: rawptr,
		thread: ^vm.State,
		ref: i32,
		arguments: int,
		parallel: bool,
	),
	schedule_ctx:       rawptr,
	resume_later:       proc(ctx: rawptr, thread: ^vm.State, ref: i32, arguments: int, raise: bool),
	report_error:       proc(ctx: rawptr, message: string),
	session:            u32,
	plugin_generations: map[string]u32,
}

report_callback_error :: proc(registry: ^Registry, label, err: string) {
	message := fmt.tprintf("%s callback failed: %s", label, err)
	if registry != nil && registry.report_error != nil {
		registry.report_error(registry.schedule_ctx, message)
	} else {
		fmt.eprintln(message)
	}
}

Thread_Session :: proc(registry: ^Registry, L: ^vm.State) -> u32 {
	if registry == nil ||
	   vm.ThreadHasSecurityCapability(L, datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS) {
		return 0
	}
	return registry.session
}

Session_Expired :: proc(registry: ^Registry, session: u32) -> bool {
	return session != 0 && registry != nil && session != registry.session
}

Begin_Session :: proc(registry: ^Registry) {
	if registry == nil {return}
	registry.session += 1
	if registry.session == 0 {registry.session = 1}
}

Plugin_Generation :: proc(registry: ^Registry, plugin_id: string) -> u32 {
	if registry == nil || plugin_id == "" || len(registry.plugin_generations) == 0 {return 0}
	return registry.plugin_generations[plugin_id]
}

Expire_Plugin :: proc(registry: ^Registry, plugin_id: string) {
	if registry == nil || plugin_id == "" {return}
	if plugin_id in registry.plugin_generations {
		registry.plugin_generations[plugin_id] += 1
	} else {
		registry.plugin_generations[strings.clone(plugin_id)] = 1
	}
}

plugin_expired :: proc(registry: ^Registry, plugin_id: string, generation: u32) -> bool {
	return plugin_id != "" && generation != Plugin_Generation(registry, plugin_id)
}

listener_expired :: proc(registry: ^Registry, listener: Listener) -> bool {
	return(
		Session_Expired(registry, listener.session) ||
		plugin_expired(registry, listener.plugin_context_id, listener.plugin_generation) \
	)
}

signal_has_internal_fire_capability :: proc(L: ^vm.State) -> bool {
	return vm.ThreadHasSecurityCapability(L, datatypes.SECURITY_CAPABILITY_INTERNAL_SIGNAL_FIRE)
}

signal_can_fire :: proc(L: ^vm.State, signal: ^Signal) -> bool {
	return (signal != nil && signal.script_owned) || signal_has_internal_fire_capability(L)
}

find_listener :: proc(signal: ^Signal, id: u64) -> ^Listener {
	if signal == nil {return nil}
	for listener, index in signal.listeners {
		if listener.id == id {return &signal.listeners[index]}
	}
	return nil
}

attach_script_run :: proc(signal: ^Signal, run: ^vm.Script_Run) -> ^vm.Script_Run {
	if run != nil {run.signals[signal] += 1}
	return vm.ScriptRun_Retain(run)
}

detach_script_run :: proc(signal: ^Signal, run: ^vm.Script_Run) {
	if run == nil {return}
	if count := run.signals[signal]; count > 1 {
		run.signals[signal] = count - 1
	} else {
		delete_key(&run.signals, signal)
	}
	vm.ScriptRun_Release(run)
}

release_waiter :: proc(signal: ^Signal, waiter: Waiter) {
	if signal.registry != nil && signal.registry.L != nil {
		vm.ReleaseValue(signal.registry.L, waiter.thread_ref)
	}
	delete(waiter.plugin_context_id)
	detach_script_run(signal, waiter.script_run)
}

purge_closed_waiters :: proc(signal: ^Signal) {
	write := 0
	for waiter in signal.waiters {
		if vm.ThreadStatus(vm.MainThread(waiter.thread), waiter.thread) == .Finished {
			release_waiter(signal, waiter)
			continue
		}
		signal.waiters[write] = waiter
		write += 1
	}
	resize(&signal.waiters, write)
}

// Disconnects every handler of the run and drops its threads that wait for a signal.
End_Script_Run :: proc(run: ^vm.Script_Run) {
	if run == nil || run.ended {return}
	run.ended = true
	_ = vm.ScriptRun_Retain(run)
	defer vm.ScriptRun_Release(run)
	held := make([dynamic]^Signal, 0, len(run.signals))
	defer delete(held)
	for signal in run.signals {append(&held, cast(^Signal)signal)}
	for signal in held {
		write := 0
		for listener in signal.listeners {
			if listener.script_run == run {
				detach_listener(signal, listener)
			} else {
				signal.listeners[write] = listener
				write += 1
			}
		}
		resize(&signal.listeners, write)
		write = 0
		for waiter in signal.waiters {
			if waiter.script_run == run {
				release_waiter(signal, waiter)
			} else {
				signal.waiters[write] = waiter
				write += 1
			}
		}
		resize(&signal.waiters, write)
	}
}

detach_listener :: proc(signal: ^Signal, listener: Listener) {
	signal.removals += 1
	if listener.native == nil && signal.registry != nil && signal.registry.L != nil {
		vm.ReleaseValue(signal.registry.L, listener.callback_ref)
	}
	if listener.connection != nil {
		listener.connection.signal = nil
	}
	delete(listener.plugin_context_id)
	detach_script_run(signal, listener.script_run)
}

disconnect_matching_listeners :: proc(signal: ^Signal, once_only: bool) {
	if signal == nil {return}
	write := 0
	for listener in signal.listeners {
		if listener.connected && (!once_only || listener.once) {
			detach_listener(signal, listener)
		} else {
			signal.listeners[write] = listener
			write += 1
		}
	}
	resize(&signal.listeners, write)
}

expire_session_listeners :: proc(signal: ^Signal) {
	if signal == nil || signal.registry == nil {return}
	registry := signal.registry
	expired := false
	for listener in signal.listeners {
		if listener_expired(registry, listener) {
			expired = true
			break
		}
	}
	if !expired {return}
	write := 0
	for listener in signal.listeners {
		if listener_expired(registry, listener) {
			detach_listener(signal, listener)
		} else {
			signal.listeners[write] = listener
			write += 1
		}
	}
	resize(&signal.listeners, write)
}

disconnect_listener :: proc(signal: ^Signal, id: u64) {
	if signal == nil {return}
	for listener, index in signal.listeners {
		if listener.id == id && listener.connected {
			detach_listener(signal, listener)
			ordered_remove(&signal.listeners, index)
			return
		}
	}
}

// Lets the connection's signal go, so that it can be freed.
connection_release_signal :: proc(connection: ^KinemiumConnection) {
	if connection.counted {
		connection.counted = false
		signal_end_handle(connection.signal)
	}
	if connection.registry != nil && connection.registry.L != nil && connection.signal_ref > 0 {
		vm.ReleaseValue(connection.registry.L, connection.signal_ref)
	}
	connection.signal = nil
	connection.signal_ref = -1
}

connection_disconnect :: proc(connection: ^KinemiumConnection) {
	if connection == nil {return}
	if connection.signal != nil {
		disconnect_listener(connection.signal, connection.listener_id)
	}
	connection_release_signal(connection)
}

connection_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	connection := cast(^KinemiumConnection)value
	switch key {
	case "Connected":
		listener := find_listener(connection.signal, connection.listener_id)
		vm.PushBoolean(L, listener != nil && listener.connected)
	case "Disconnect":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

connection_namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {
	if vm.ThreadIsParallel(
		L,
	) {return vm.RaiseError(L, "Disconnect requires the serial phase"), true}
	if method != "Disconnect" {
		return 0, false
	}

	connection_disconnect(cast(^KinemiumConnection)value)
	return 0, true
}

connection_destroy :: proc(value, ctx: rawptr) {
	connection := cast(^KinemiumConnection)value
	connection_release_signal(connection)
	free(connection)
}

connection_string :: proc(value, ctx: rawptr) -> string {
	return "KinemiumConnection"
}

signal_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	switch key {
	case "Connect", "ConnectParallel", "Once", "Wait":
		vm.PushUserdataMethod(L, key)
	case "Fire", "DisconnectAll":
		if !signal_can_fire(L, cast(^Signal)value) {
			return false
		}
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

Connect_Lua :: proc(
	L: ^vm.State,
	signal: ^Signal,
	once: bool,
	parallel := false,
	callback_index := 2,
) -> i32 {
	if signal == nil {return vm.RaiseError(L, "Signal is destroyed")}
	if vm.ThreadIsParallel(
		L,
	) {return vm.RaiseError(L, "connect must be called in the serial phase")}
	if parallel &&
	   vm.ThreadActor(L) ==
		   0 {return vm.RaiseError(L, "ConnectParallel requires a script under an Actor")}
	if !vm.IsFunction(L, callback_index) {return vm.RaiseError(L, "Connect expects a function")}
	if signal.destroyed {
		// The object is gone, so its event never fires again.
		connection := new(KinemiumConnection)
		connection^ = {registry = signal.registry, signal_ref = -1}
		vm.PushUserdata(&vm.VM{L = L}, connection, &signal.registry.connection_binding)
		return 1
	}
	vm.PushValue(L, callback_index)
	callback_ref := vm.RetainValue(L)
	vm.Pop(L)
	callback_capabilities := vm.GetThreadSecurityCapabilities(L)
	signal.next_id += 1
	append(
		&signal.listeners,
		Listener {
			id = signal.next_id,
			callback_ref = callback_ref,
			callback_source = profiling.callback_source(L, callback_index),
			connected = true,
			once = once,
			capabilities = callback_capabilities,
			actor_id = vm.ThreadActor(L),
			parallel = parallel,
			plugin_context_id = strings.clone(vm.ThreadPluginContext(L)),
			plugin_generation = Plugin_Generation(signal.registry, vm.ThreadPluginContext(L)),
			session = Thread_Session(signal.registry, L),
			script_run = attach_script_run(signal, vm.ThreadScriptRun(L)),
		},
	)

	connection := new(KinemiumConnection)
	connection^ = KinemiumConnection {
		registry    = signal.registry,
		signal      = signal,
		listener_id = signal.next_id,
		signal_ref  = -1,
	}
	if signal.external_owner {
		signal.handles += 1
		connection.counted = true
	} else {
		vm.PushValue(L, 1)
		connection.signal_ref = vm.RetainValue(L)
		vm.Pop(L)
	}
	vm.PushUserdata(&vm.VM{L = L}, connection, &signal.registry.connection_binding)
	// A script that is already destroyed gets a connection that is no longer connected.
	if vm.ScriptRun_Ended(vm.ThreadScriptRun(L)) {disconnect_listener(signal, connection.listener_id)}
	return 1
}

fire_callback :: proc(
	registry: ^Registry,
	L: ^vm.State,
	callback_index: int,
	callback_source: string,
	capabilities: vm.Thread_Security_Capabilities,
	first_argument: int,
	argument_count: int,
	actor_id: u64,
	parallel, deferred: bool,
	plugin_context_id: string,
	script_run: ^vm.Script_Run,
) {
	if vm.CapabilitiesRevoked(capabilities) || vm.ScriptRun_Ended(script_run) {return}
	top := vm.StackTop(L)
	if !vm.CheckStack(L, 8) {return}
	defer vm.SetStackTop(L, top)
	thread := vm.NewThread(L)
	if thread == nil {return}
	profiling.set_callback_source(thread, callback_source)
	vm.SetThreadSecurityCapabilities(thread, capabilities)
	vm.SetThreadActorPhase(thread, actor_id, parallel)
	vm.SetThreadPluginContext(thread, plugin_context_id)
	vm.SetThreadScriptRun(thread, script_run)
	vm.CopyValueToThread(L, thread, callback_index)
	for offset := 0; offset < argument_count; offset += 1 {
		vm.CopyValueToThread(L, thread, first_argument + offset)
	}
	if parallel || deferred {
		if registry.schedule_callback != nil {
			thread_ref := vm.RetainValue(L)
			registry.schedule_callback(
				registry.schedule_ctx,
				thread,
				thread_ref,
				argument_count,
				parallel,
			)
		}
		return
	}
	_, _, err := vm.ResumeThread(thread, L, argument_count)
	if err != "" {
		report_callback_error(registry, "Signal", err)
		delete(err)
	}
}

signal_fire_arguments :: proc(
	L: ^vm.State,
	signal: ^Signal,
	first_argument: int,
	argument_count: int,
	deferred := false,
) {
	if vm.Is_Closing() ||
	   signal == nil ||
	   signal.destroyed ||
	   signal.registry == nil ||
	   signal.registry.L == nil {
		return
	}
	if argument_count < 0 {
		return
	}

	registry := signal.registry
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	argument_start := top + first_argument + 1 if first_argument < 0 else first_argument
	expire_session_listeners(signal)
	listener_count := len(signal.listeners)
	stack_snapshot := listener_count <= 256 && vm.CheckStack(L, listener_count + 8)
	local_callbacks: [32]Pending_Callback
	local_native: [8]Listener
	callbacks := local_callbacks[:]
	native_listeners := local_native[:]
	callback_count, native_count: int
	if listener_count > len(local_native) {
		for listener in signal.listeners {
			if !listener.connected {continue}
			if listener.native != nil {native_count += 1} else {callback_count += 1}
		}
		if callback_count > len(callbacks) {callbacks = make([]Pending_Callback, callback_count)}
		if native_count > len(native_listeners) {native_listeners = make([]Listener, native_count)}
	}
	defer {
		if callback_count > len(local_callbacks) {delete(callbacks)}
		if native_count > len(local_native) {delete(native_listeners)}
	}
	has_once := false
	ci, ni: int
	for listener in signal.listeners {
		if !listener.connected {continue}
		has_once = has_once || listener.once
		if listener.native != nil {
			native_listeners[ni] = listener
			ni += 1
			continue
		}
		vm.PushRegistryReference(L, listener.callback_ref)
		ref: i32
		if stack_snapshot {
			ref = i32(vm.StackTop(L))
		} else {
			ref = vm.RetainValue(L)
			vm.Pop(L)
		}
		callbacks[ci] = {
			listener_id       = listener.id,
			once              = listener.once,
			callback_ref      = ref,
			callback_source   = listener.callback_source,
			capabilities      = listener.capabilities,
			actor_id          = listener.actor_id,
			parallel          = listener.parallel,
			plugin_context_id = strings.clone(listener.plugin_context_id),
			script_run        = vm.ScriptRun_Retain(listener.script_run),
		}
		ci += 1
	}


	if has_once {disconnect_matching_listeners(signal, true)}
	removals := signal.removals

	waiters := signal.waiters
	signal.waiters = nil
	for waiter in waiters {detach_script_run(signal, waiter.script_run)}
	for waiter in waiters {
		for offset := 0; offset < argument_count; offset += 1 {
			vm.CopyValueToThread(L, waiter.thread, argument_start + offset)
		}
		if vm.CapabilitiesRevoked(waiter.capabilities) {
			delete(waiter.plugin_context_id)
			vm.ReleaseValue(registry.L, waiter.thread_ref)
			continue
		}
		if Session_Expired(registry, waiter.session) ||
		   plugin_expired(registry, waiter.plugin_context_id, waiter.plugin_generation) {
			delete(waiter.plugin_context_id)
			vm.ReleaseValue(registry.L, waiter.thread_ref)
			continue
		}
		vm.SetThreadSecurityCapabilities(waiter.thread, waiter.capabilities)
		vm.SetThreadActorPhase(waiter.thread, waiter.actor_id, waiter.parallel)
		vm.SetThreadPluginContext(waiter.thread, waiter.plugin_context_id)
		delete(waiter.plugin_context_id)
		if (waiter.parallel || deferred) && registry.schedule_callback != nil {
			registry.schedule_callback(
				registry.schedule_ctx,
				waiter.thread,
				waiter.thread_ref,
				argument_count,
				waiter.parallel,
			)
			continue
		}
		_, _, err, traceback := vm.ResumeThreadTraceback(waiter.thread, L, argument_count)
		defer delete(traceback)
		vm.ReleaseValue(registry.L, waiter.thread_ref)
		if err != "" {
			report_callback_error(registry, "Signal waiter", err)
			delete(err)
		}
	}
	delete(waiters)

	for callback in callbacks[:ci] {
		if signal.removals != removals &&
		   !callback.once &&
		   find_listener(signal, callback.listener_id) == nil {
			delete(callback.plugin_context_id)
			vm.ScriptRun_Release(callback.script_run)
			if !stack_snapshot {vm.ReleaseValue(registry.L, callback.callback_ref)}
			continue
		}
		callback_index := int(callback.callback_ref)
		if !stack_snapshot {
			vm.PushRegistryReference(L, callback.callback_ref)
			callback_index = vm.StackTop(L)
		}
		fire_callback(
			registry,
			L,
			callback_index,
			callback.callback_source,
			callback.capabilities,
			argument_start,
			argument_count,
			callback.actor_id,
			callback.parallel,
			deferred,
			callback.plugin_context_id,
			callback.script_run,
		)
		delete(callback.plugin_context_id)
		vm.ScriptRun_Release(callback.script_run)
		if !stack_snapshot {
			vm.Pop(L)
			vm.ReleaseValue(registry.L, callback.callback_ref)
		}
	}
	for listener in native_listeners[:ni] {
		if listener.native == nil {continue}
		if signal.removals != removals && !listener.once && find_listener(signal, listener.id) == nil {continue}
		if !vm.CheckStack(L, 8) {continue}
		native_top := vm.StackTop(L)
		thread := vm.NewThread(L)
		if thread != nil {
			for offset := 0; offset < argument_count; offset += 1 {
				vm.CopyValueToThread(L, thread, argument_start + offset)
			}
			listener.native(listener.native_ctx, thread)
		}
		vm.SetStackTop(L, native_top)
	}

}


Signal_Fire_Deferred :: proc(L: ^vm.State, signal: ^Signal, first_argument, argument_count: int) {
	signal_fire_arguments(L, signal, first_argument, argument_count, true)
}

Signal_Fire :: proc(L: ^vm.State, signal: ^Signal) {
	signal_fire_arguments(L, signal, 0, 0)
}

Signal_Fire_Arguments :: proc(
	L: ^vm.State,
	signal: ^Signal,
	first_argument: int,
	argument_count: int,
) {
	signal_fire_arguments(L, signal, first_argument, argument_count)
}


Fire_Handler :: proc(
	registry: ^Registry,
	callback_ref: i32,
	capabilities: vm.Thread_Security_Capabilities,
	first_argument: int,
	argument_count: int,
) {
	if vm.Is_Closing() || registry == nil || registry.L == nil {return}
	if vm.CapabilitiesRevoked(capabilities) {return}
	L := registry.L
	vm.PushRegistryReference(L, callback_ref)
	callback_index := vm.StackTop(L)
	thread := vm.NewThread(L)
	vm.SetThreadSecurityCapabilities(thread, capabilities)
	vm.CopyValueToThread(L, thread, callback_index)
	for offset := 0; offset < argument_count; offset += 1 {
		vm.CopyValueToThread(L, thread, first_argument + offset)
	}
	thread_ref := vm.RetainValue(L)
	vm.Pop(L, 2)
	_, _, err := vm.ResumeThread(thread, registry.L, argument_count)
	vm.ReleaseValue(registry.L, thread_ref)
	if err != "" {
		report_callback_error(registry, "Handler", err)
		delete(err)
	}
}

signal_namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {
	context = tracy.DefaultContext()
	signal := cast(^Signal)value
	switch method {
	case "Connect":
		return Connect_Lua(L, signal, false), true
	case "ConnectParallel":
		return Connect_Lua(L, signal, false, true), true
	case "Once":
		return Connect_Lua(L, signal, true), true
	case "Wait":
		if !vm.IsYieldable(
			L,
		) {return vm.RaiseError(L, "Signal:Wait must be called from a coroutine"), true}
		// Nothing may wake a script that is already destroyed, and a destroyed event never fires.
		if signal.destroyed || vm.ScriptRun_Ended(vm.ThreadScriptRun(L)) {return vm.YieldThread(L), true}
		vm.PushCurrentThread(L)
		thread_ref := vm.RetainValue(L)
		vm.Pop(L)
		if count := len(signal.waiters); count >= 16 && count & (count - 1) == 0 {
			purge_closed_waiters(signal)
		}
		append(
			&signal.waiters,
			Waiter {
				thread = L,
				thread_ref = thread_ref,
				capabilities = vm.GetThreadSecurityCapabilities(L),
				actor_id = vm.ThreadActor(L),
				parallel = vm.ThreadIsParallel(L),
				plugin_context_id = strings.clone(vm.ThreadPluginContext(L)),
				plugin_generation = Plugin_Generation(signal.registry, vm.ThreadPluginContext(L)),
				session = Thread_Session(signal.registry, L),
				script_run = attach_script_run(signal, vm.ThreadScriptRun(L)),
			},
		)
		return vm.YieldThread(L), true
	case "Fire":
		if vm.ThreadIsParallel(L) {return vm.RaiseError(L, "Fire requires the serial phase"), true}
		if !signal_can_fire(L, signal) {
			return vm.RaiseError(L, "Signal:Fire is restricted to internal scripts"), true
		}
		argument_count := max(vm.StackTop(L) - 1, 0)
		signal_fire_arguments(L, signal, 2, argument_count)
		return 0, true
	case "DisconnectAll":
		if vm.ThreadIsParallel(
			L,
		) {return vm.RaiseError(L, "DisconnectAll requires the serial phase"), true}
		if !signal_can_fire(L, signal) {
			return vm.RaiseError(L, "Signal:DisconnectAll is restricted to internal scripts"), true
		}
		disconnect_matching_listeners(signal, false)
		return 0, true
	}
	return 0, false
}

signal_end_handle :: proc(signal: ^Signal) {
	signal.handles -= 1
	if signal.destroyed && signal.handles == 0 {signal_recycle(signal)}
}

signal_recycle :: proc(signal: ^Signal) {
	if vm.Is_Closing() || signal.registry == nil {
		free(signal)
	} else {
		append(&signal.registry.free_signals, signal)
	}
}

signal_destroy :: proc(value, ctx: rawptr) {
	signal := cast(^Signal)value
	if signal.external_owner {
		signal_end_handle(signal)
		return
	}
	signal.destroyed = true
	disconnect_matching_listeners(signal, false)
	for waiter in signal.waiters {release_waiter(signal, waiter)}
	delete(signal.listeners)
	delete(signal.waiters)
	free(signal)
}


Destroy :: proc(signal: ^Signal) {
	if signal == nil || signal.destroyed {
		return
	}
	signal.destroyed = true
	disconnect_matching_listeners(signal, false)
	for waiter in signal.waiters {release_waiter(signal, waiter)}
	delete(signal.listeners)
	delete(signal.waiters)
	signal.listeners, signal.waiters = nil, nil
	if signal.external_owner && signal.handles == 0 {signal_recycle(signal)}
}

signal_string :: proc(value, ctx: rawptr) -> string {
	return "Signal"
}

signal_new :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	signal := new(Signal)
	signal.registry = registry
	signal.script_owned = true
	vm.PushUserdata(&vm.VM{L = L}, signal, &registry.signal_binding)
	return 1
}

Create :: proc(registry: ^Registry, _ignored: ..any) -> ^Signal {
	if registry == nil {return nil}
	signal: ^Signal
	if len(registry.free_signals) > 0 {
		signal = pop(&registry.free_signals)


		next_id, removals := signal.next_id, signal.removals
		signal^ = Signal{}
		signal.next_id = next_id
		signal.removals = removals + 1
	} else {
		signal = new(Signal)
	}
	signal.registry = registry
	signal.external_owner = true
	return signal
}

Push :: proc(L: ^vm.State, signal: ^Signal) {
	if signal == nil || signal.destroyed || signal.registry == nil {
		vm.PushNil(L)
		return
	}
	if signal.external_owner {signal.handles += 1}
	vm.PushUserdata(&vm.VM{L = L}, signal, &signal.registry.signal_binding)
}

Fire :: proc(L: ^vm.State, signal: ^Signal, argument_count: int = 0) {
	if signal == nil || signal.destroyed {return}
	if argument_count <= 0 {
		Signal_Fire(L, signal)
		return
	}
	top := vm.StackTop(L)
	if argument_count > top {return}
	Signal_Fire_Arguments(L, signal, top - argument_count + 1, argument_count)
}


Connect_Native :: proc(
	signal: ^Signal,
	callback: Native_Listener_Fn,
	ctx: rawptr,
	once := false,
) -> ^KinemiumConnection {
	if signal == nil || signal.destroyed || callback == nil {
		return nil
	}
	signal.next_id += 1
	connection := new(KinemiumConnection)
	connection^ = KinemiumConnection {
		registry    = signal.registry,
		signal      = signal,
		listener_id = signal.next_id,
		signal_ref  = -1,
	}
	append(
		&signal.listeners,
		Listener {
			id = signal.next_id,
			connected = true,
			once = once,
			native = callback,
			native_ctx = ctx,
			connection = connection,
		},
	)
	return connection
}

Disconnect_Connection :: proc(connection: ^KinemiumConnection) {
	if connection == nil {
		return
	}
	connection_disconnect(connection)
}

Connection_Connected :: proc(connection: ^KinemiumConnection) -> bool {
	if connection == nil || connection.signal == nil || connection.signal.destroyed {
		return false
	}
	listener := find_listener(connection.signal, connection.listener_id)
	return listener != nil && listener.connected
}


signal_equal :: proc(value, other, ctx: rawptr) -> bool {
	left := cast(^Signal)value
	return left != nil && left == cast(^Signal)other && !left.destroyed
}

From_Stack :: proc(L: ^vm.State, index: int) -> ^Signal {
	if L == nil {
		return nil
	}
	binding := vm.UserdataBindingOf(L, index)
	if binding == nil || binding.tag != SIGNAL_TAG {
		return nil
	}
	signal := cast(^Signal)vm.UserdataValue(L, index)
	if signal == nil || signal.destroyed {
		return nil
	}
	return signal
}


Fire_From_Stack :: proc(L: ^vm.State, signal: ^Signal, argument_count: int) {
	if L == nil || signal == nil || signal.destroyed || argument_count <= 0 {
		return
	}
	top := vm.StackTop(L)
	if argument_count > top {
		return
	}
	signal_fire_arguments(L, signal, top - argument_count + 1, argument_count)
}

Registry_Init :: proc(registry: ^Registry) {
	if registry.session == 0 {registry.session = 1}
	registry.signal_binding = vm.Userdata_Binding {
		name     = "KinemiumScriptSignal",
		tag      = SIGNAL_TAG,
		ctx      = registry,
		get      = signal_get,
		namecall = signal_namecall,
		string   = signal_string,
		destroy  = signal_destroy,
		equal    = signal_equal,
	}
	registry.connection_binding = vm.Userdata_Binding {
		name     = "KinemiumConnection",
		tag      = CONNECTION_TAG,
		ctx      = registry,
		get      = connection_get,
		namecall = connection_namecall,
		string   = connection_string,
		destroy  = connection_destroy,
	}
}

Install :: proc(registry: ^Registry, vm_state: ^vm.VM) {
	registry.L = vm_state.L
	vm.NewTable(vm_state.L, 0, 1)
	vm.PushLightUserdata(vm_state.L, registry)
	vm.PushFunction(vm_state.L, "Signal.new", signal_new, 1)
	vm.SetField(vm_state.L, -2, "new")
	vm.SetReadOnly(vm_state.L, -1)
	vm.PushValue(vm_state.L, -1)
	vm.SetGlobalFromStack(vm_state, "KinemiumScriptSignal")
	vm.PushValue(vm_state.L, -1)
	vm.SetGlobalFromStack(vm_state, "KinemiumSignal")
	vm.SetGlobalFromStack(vm_state, "Signal")
}

Registry_Destroy :: proc(registry: ^Registry) {
	if registry == nil {return}
	for signal in registry.free_signals {free(signal)}
	for plugin_id in registry.plugin_generations {delete(plugin_id)}
	delete(registry.plugin_generations)
	registry.plugin_generations = nil
	delete(registry.free_signals)
	registry.free_signals = nil
	registry.L = nil
}
