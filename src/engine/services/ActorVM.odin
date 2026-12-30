package services

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import tracy "../util/odin-tracy"
import vm "../vm"
import luauh "../vm/luauh"
import "core:strings"
import "core:sync"

// Every Actor runs its scripts in a Luau VM of its own. Its math, its tables and its reads of the
// game during the parallel phase stay in that VM, so Actors can run on several threads at once.
// Everything that changes the game still belongs to the main VM: such a call is copied over,
// runs there during the serial phase, and its results are copied back.

ACTOR_FUNCTION_TAG :: 40
MAIN_FUNCTION_TAG :: 41
CROSS_CALL_LIMIT :: 120
VALUE_DEPTH_LIMIT :: 100

Actor_VM :: struct {
	using host:            vm.Actor_Host,
	runtime:               ^Actor_Runtime,
	actor_id:              u64,
	state:                 vm.VM,
	closed:                bool,
	// Main VM functions and waiting calls that still point here.
	uses:                  int,
	// The runtime is gone, so the last use frees this Actor.
	orphaned:              bool,
	entry_ref:             i32,
	// Object or main VM userdata -> handle in this VM, held weakly.
	handles_ref:           i32,
	// Handle in this VM -> reference that keeps the main VM's handle alive.
	pins:                  map[rawptr]i32,
	unpins:                [dynamic]i32,
	pending_pins:          [dynamic]Pending_Pin,
	main_functions_ref:    i32,
	wrapped_functions_ref: i32,
	natives:               map[rawptr]i32,
	handle_tags:           map[i32]bool,
	free_calls:            [dynamic]^Cross_Call,
	// Threads of this VM that wait for the main VM.
	waiting:               map[^vm.State]^Cross_Call,
	modules:               map[datatypes.UniqueId]^Actor_Module,
	module_waits:          map[^vm.State]^Actor_Module,
	packages:              map[string]i32,
	// What this Actor's modules start while they load. It stops with the Actor.
	module_run:            ^vm.Script_Run,
	// The work of one parallel phase. Only the thread that runs this Actor touches it.
	ready:                 [dynamic]Scheduled_Task,
	queued:                [dynamic]Scheduled_Task,
	cancelled:             [dynamic]^vm.State,
	deferred:              [dynamic]Deferred_Call,
	messages:              [dynamic]Parallel_Message,
}

Actor_Runtime :: struct {
	scheduler:   ^TaskScheduler,
	services:    ^Registry,
	main:        ^vm.VM,
	entry_ref:   i32,
	methods:     map[string]i32,
	free_calls:  [dynamic]^Cross_Call,
	actors:      [dynamic]^Actor_VM,
	by_actor:    map[u64]^Actor_VM,
	retired:     [dynamic]^Actor_VM,
	pool:        Parallel_Pool,
	groups:      [dynamic]^Actor_VM,
	engine_lock: sync.Mutex,
}

Pending_Pin :: struct {
	object: ^classes.Object,
	handle: rawptr,
}

Function_Box :: struct {
	actor: ^Actor_VM,
	ref:   i32,
}

// One call that crosses between two VMs. `thread` serves it in the VM that was called.
Cross_Call :: struct {
	actor:      ^Actor_VM,
	to_main:    bool,
	thread:     ^vm.State,
	thread_ref: i32,
	caller:     ^vm.State,
	caller_ref: i32,
	waiting:    bool,
	failed:     bool,
	parallel:   bool,
}

// A call that a parallel task made and that has to wait for the serial phase.
Deferred_Call :: struct {
	holder:     ^vm.State,
	holder_ref: i32,
	method:     string,
	caller:     ^vm.State,
	caller_ref: i32,
}

Actor_Operation :: enum i32 {
	Index,
	New_Index,
	Length,
	Iterate,
	Add,
	Subtract,
	Multiply,
	Divide,
	Negate,
}

Actor_Operation_Names := [Actor_Operation]cstring {
	.Index     = "__index",
	.New_Index = "__newindex",
	.Length    = "__len",
	.Iterate   = "__iter",
	.Add       = "__add",
	.Subtract  = "__sub",
	.Multiply  = "__mul",
	.Divide    = "__div",
	.Negate    = "__unm",
}

// The Actor whose parallel tasks run on this thread right now.
@(thread_local)
parallel_actor: ^Actor_VM

@(thread_local)
cross_call_depth: int

actor_of :: proc(L: ^vm.State) -> ^Actor_VM {
	return cast(^Actor_VM)vm.ActorHost(L)
}

//
// Life of an Actor's VM
//

Actor_Runtime_Init :: proc(runtime: ^Actor_Runtime, scheduler: ^TaskScheduler, main: ^vm.VM) {
	runtime.scheduler = scheduler
	runtime.main = main
	runtime.services = scheduler.service.data_model.registry
	luauh.lua_pushcclosurek(main.L, cross_entry, "cross_entry", 0, cross_finished)
	runtime.entry_ref = vm.RetainValue(main.L)
	vm.Pop(main.L)
	luauh.lua_setuserdatadtor(main.L, ACTOR_FUNCTION_TAG, actor_function_collected)
	vm.Cross_Call_Abandoned = cross_call_abandoned
	registry := scheduler.signal_registry
	registry.actor_handles_ctx = runtime
	registry.actor_handles_detach = actor_handles_detach
	registry.actor_handles_rebind = actor_handles_rebind
}

Actor_Runtime_Destroy :: proc(runtime: ^Actor_Runtime) {
	if runtime.scheduler == nil {return}
	parallel_pool_stop(&runtime.pool)
	for len(runtime.actors) > 0 {actor_vm_close(runtime.actors[len(runtime.actors) - 1])}
	registry := runtime.scheduler.signal_registry
	if registry != nil && registry.actor_handles_ctx == runtime {
		registry.actor_handles_ctx = nil
		registry.actor_handles_detach = nil
		registry.actor_handles_rebind = nil
	}
	main_open := runtime.main.L != nil && !vm.Is_Closing()
	for call in runtime.free_calls {
		if main_open {vm.ReleaseValue(runtime.main.L, call.thread_ref)}
		free(call)
	}
	delete(runtime.free_calls)
	for name, ref in runtime.methods {
		if main_open {vm.ReleaseValue(runtime.main.L, ref)}
		delete(name)
	}
	delete(runtime.methods)
	// The main VM may still be closing, and frees functions and calls that point here.
	for actor in runtime.retired {
		if actor.uses == 0 {free(actor)} else {actor.orphaned = true}
	}
	delete(runtime.retired)
	delete(runtime.actors)
	delete(runtime.by_actor)
	delete(runtime.groups)
	runtime.scheduler = nil
}

Actor_VM_For :: proc(runtime: ^Actor_Runtime, actor_id: u64) -> ^Actor_VM {
	if runtime == nil || runtime.scheduler == nil || actor_id == 0 {return nil}
	if existing, ok := runtime.by_actor[actor_id]; ok {return existing}
	if !classes.Actor_Is_Alive(actor_id) {return nil}
	return actor_vm_create(runtime, actor_id)
}

actor_vm_create :: proc(runtime: ^Actor_Runtime, actor_id: u64) -> ^Actor_VM {
	tracy.ZoneNC("Actor VM Create", 0x56B6C2)
	actor := new(Actor_VM)
	actor.runtime = runtime
	actor.actor_id = actor_id
	actor.module_run = vm.ScriptRun_New()
	actor.push_object = actor_push_object
	actor.push_reference = actor_push_reference
	actor.method = actor_method
	actor.state = vm.New()
	actor.state.compile_options = runtime.main.compile_options
	L := actor.state.L
	vm.SetActorHost(L, &actor.host)
	vm.SetThreadActorPhase(L, actor_id, false)

	luauh.lua_pushcclosurek(L, cross_entry, "cross_entry", 0, cross_finished)
	actor.entry_ref = vm.RetainValue(L)
	vm.Pop(L)
	luauh.lua_setuserdatadtor(L, MAIN_FUNCTION_TAG, main_function_collected)
	actor.handles_ref = weak_table(L)
	actor.main_functions_ref = weak_table(L)
	actor.wrapped_functions_ref = weak_table(runtime.main.L)

	registry := runtime.services
	actor_handle_support(actor, vm.NATIVE_USERDATA_TAG, "Instance", false)
	actor_handle_support(actor, signals.SIGNAL_TAG, "KinemiumScriptSignal", true)
	datatypes.Install(registry.classes.datatypes, &actor.state)
	enums.Install(registry.classes.enums, &actor.state, on_demand = true)
	if registry.install_script_globals != nil {registry.install_script_globals(&actor.state)}
	Install_Log_Globals(registry, &actor.state)
	install_task_functions(runtime.scheduler, &actor.state)
	vm.PushFunctionWithContinuation(L, "require", actor_require, actor_require_finished, 0)
	vm.SetGlobalFromStack(&actor.state, "require")
	actor_copy_globals(actor)
	vm.Debugger_Link(runtime.main.L, L)

	append(&runtime.actors, actor)
	runtime.by_actor[actor_id] = actor
	return actor
}

actor_vm_close :: proc(actor: ^Actor_VM) {
	if actor.closed {return}
	runtime := actor.runtime
	scheduler := runtime.scheduler
	if script_context := cast(^ScriptContext)Service_Get_Service(
		&scheduler.service,
		"ScriptContext",
	); script_context != nil {
		ScriptContext_Forget_VM(script_context, actor.state.L)
	}
	signals.End_Script_Run(actor.module_run)
	vm.ScriptRun_Release(actor.module_run)
	actor.module_run = nil
	task_scheduler_forget_vm(scheduler, actor.state.L)
	actor.closed = true
	for other, index in runtime.actors {
		if other == actor {ordered_remove(&runtime.actors, index); break}
	}
	delete_key(&runtime.by_actor, actor.actor_id)
	vm.Debugger_Unlink(runtime.main.L, actor.state.L)
	vm.Close(&actor.state)

	if runtime.main.L != nil && !vm.Is_Closing() {
		for _, ref in actor.pins {vm.ReleaseValue(runtime.main.L, ref)}
		for ref in actor.unpins {vm.ReleaseValue(runtime.main.L, ref)}
		vm.ReleaseValue(runtime.main.L, actor.wrapped_functions_ref)
	}
	delete(actor.pins)
	delete(actor.unpins)
	delete(actor.pending_pins)
	delete(actor.natives)
	delete(actor.handle_tags)
	for call in actor.free_calls {free(call)}
	delete(actor.free_calls)
	delete(actor.waiting)
	for _, module in actor.modules {
		delete(module.waiting)
		vm.ScriptRun_Release(module.run)
		free(module)
	}
	delete(actor.modules)
	delete(actor.module_waits)
	for path, _ in actor.packages {delete(path)}
	delete(actor.packages)
	delete(actor.ready)
	delete(actor.queued)
	delete(actor.cancelled)
	delete(actor.deferred)
	delete(actor.messages)
	if actor.uses == 0 {free(actor)} else {append(&runtime.retired, actor)}
}

// Closes the VMs of destroyed Actors and lets go of what their garbage collectors freed.
actor_runtime_step :: proc(runtime: ^Actor_Runtime) {
	for index := len(runtime.actors) - 1; index >= 0; index -= 1 {
		actor := runtime.actors[index]
		if !classes.Actor_Is_Alive(actor.actor_id) {
			actor_vm_close(actor)
			continue
		}
		actor_flush_unpins(actor)
	}
	for index := len(runtime.retired) - 1; index >= 0; index -= 1 {
		if runtime.retired[index].uses > 0 {continue}
		free(runtime.retired[index])
		unordered_remove(&runtime.retired, index)
	}
}

actor_flush_unpins :: proc(actor: ^Actor_VM) {
	for ref in actor.unpins {vm.ReleaseValue(actor.runtime.main.L, ref)}
	clear(&actor.unpins)
}

weak_table :: proc(L: ^vm.State) -> i32 {
	vm.NewTable(L)
	vm.NewTable(L, 0, 1)
	vm.PushString(L, "v")
	vm.SetField(L, -2, "__mode")
	_ = vm.SetMetatable(L, -2)
	ref := vm.RetainValue(L)
	vm.Pop(L)
	return ref
}

actor_copy_globals :: proc(actor: ^Actor_VM) {
	main := actor.runtime.main.L
	L := actor.state.L
	top := vm.StackTop(main)
	defer vm.SetStackTop(main, top)
	vm.PushGlobals(main)
	globals := vm.StackTop(main)
	vm.PushNil(main)
	for vm.Next(main, globals) {
		if key, is_string := vm.ToString(main, -2); is_string && key != "_G" {
			c_key := luauh.lua_tolstring(main, -2, nil)
			existing := vm.Value_Type(luauh.lua_rawgetfield(L, luauh.LUA_GLOBALSINDEX, c_key))
			if existing == .Nil {
				vm.Pop(L)
				if copy_value(actor, main, L, -1, false) == "" {
					luauh.lua_setfield(L, luauh.LUA_GLOBALSINDEX, c_key)
				}
			} else {
				if existing == .Function && vm.IsFunction(main, -1) {
					actor.natives[luauh.lua_topointer(main, -1)] = vm.RetainValue(L)
				}
				vm.Pop(L)
			}
		}
		vm.Pop(main)
	}
}

//
// Handles: what an Actor holds of things that live in the main VM
//

actor_handle_support :: proc(
	actor: ^Actor_VM,
	tag: i32,
	name: string,
	comparable: bool,
) {
	if tag in actor.handle_tags {return}
	actor.handle_tags[tag] = true
	L := actor.state.L
	vm.NewTable(L, 0, 14)
	vm.PushString(L, name)
	vm.SetField(L, -2, "__type")
	for operation in Actor_Operation {
		luauh.lua_pushinteger(L, i32(operation))
		luauh.lua_pushcclosurek(
			L,
			actor_operation,
			Actor_Operation_Names[operation],
			1,
			nil,
		)
		luauh.lua_setfield(L, -2, Actor_Operation_Names[operation])
	}
	vm.PushFunction(L, "__namecall", actor_namecall)
	vm.SetField(L, -2, "__namecall")
	vm.PushFunction(L, "__tostring", vm.userdata_tostring)
	vm.SetField(L, -2, "__tostring")
	if comparable {
		vm.PushFunction(L, "__eq", vm.userdata_equal)
		vm.SetField(L, -2, "__eq")
	}
	luauh.lua_setuserdatametatable(L, tag)
	luauh.lua_setuserdatadtor(L, tag, actor_handle_collected)
}

actor_handle_collected :: proc "c" (L: ^vm.State, userdata: rawptr) {
	context = tracy.DefaultContext()
	actor := actor_of(luauh.lua_mainthread(L))
	if actor == nil || actor.closed {return}
	if ref, ok := actor.pins[userdata]; ok {
		delete_key(&actor.pins, userdata)
		append(&actor.unpins, ref)
	}
}

new_handle :: proc(
	actor: ^Actor_VM,
	L: ^vm.State,
	key, value: rawptr,
	binding: ^vm.Userdata_Binding,
) -> rawptr {
	tag := binding.tag != 0 ? binding.tag : vm.NATIVE_USERDATA_TAG
	header := cast(^vm.Userdata_Header)luauh.lua_newuserdatataggedwithmetatable(
		L,
		size_of(vm.Userdata_Header),
		tag,
	)
	header^ = {
		value   = value,
		binding = binding,
	}
	vm.PushRegistryReference(L, actor.handles_ref)
	luauh.lua_pushvalue(L, -2)
	luauh.lua_rawsetptagged(L, -2, key, 0)
	vm.Pop(L)
	return header
}

push_known_handle :: proc(actor: ^Actor_VM, L: ^vm.State, key: rawptr) -> bool {
	vm.PushRegistryReference(L, actor.handles_ref)
	if vm.Value_Type(luauh.lua_rawgetptagged(L, -1, key, 0)) == .Userdata {
		luauh.lua_remove(L, -2)
		return true
	}
	vm.Pop(L, 2)
	return false
}

actor_push_object :: proc(host: ^vm.Actor_Host, L: ^vm.State, raw: rawptr) {
	actor := cast(^Actor_VM)host
	object := cast(^classes.Object)raw
	if push_known_handle(actor, L, object) {return}
	if object.handle_binding == nil || (object.lua_ref <= 0 && object.collectable == 0) {
		vm.PushNil(L)
		return
	}
	if parallel_actor != nil {
		handle := new_handle(actor, L, object, object, object.handle_binding)
		append(&actor.pending_pins, Pending_Pin{object, handle})
		sync.atomic_store(&object.actor_handles, true)
		return
	}
	main := actor.runtime.main.L
	if !classes.Push_Main_Handle(main, object) {
		vm.PushNil(L)
		return
	}
	handle := new_handle(actor, L, object, object, object.handle_binding)
	actor.pins[handle] = vm.RetainValue(main)
	object.actor_handles = true
	vm.Pop(main)
}

actor_push_reference :: proc(host: ^vm.Actor_Host, L: ^vm.State, reference: i32) {
	actor := cast(^Actor_VM)host
	main := actor.runtime.main.L
	engine_lock_take(actor.runtime)
	defer engine_lock_leave(actor.runtime)
	vm.PushRegistryReference(main, reference)
	if copy_value(actor, main, L, -1, false) != "" {vm.PushNil(L)}
	vm.Pop(main)
}

// Handles made during the parallel phase could not reach into the main VM yet.
actor_flush_pins :: proc(actor: ^Actor_VM) {
	if len(actor.pending_pins) == 0 {return}
	main := actor.runtime.main.L
	L := actor.state.L
	for pin in actor.pending_pins {
		if !push_known_handle(actor, L, pin.object) {continue}
		current := luauh.lua_touserdata(L, -1)
		vm.Pop(L)
		if current != pin.handle || pin.handle in actor.pins {continue}
		if !classes.Push_Main_Handle(main, pin.object) {continue}
		actor.pins[pin.handle] = vm.RetainValue(main)
		vm.Pop(main)
	}
	clear(&actor.pending_pins)
}

actor_handles_detach :: proc(ctx: rawptr, object: ^classes.Object) {
	runtime := cast(^Actor_Runtime)ctx
	for actor in runtime.actors {
		L := actor.state.L
		if !push_known_handle(actor, L, object) {continue}
		(cast(^vm.Userdata_Header)luauh.lua_touserdata(L, -1)).value = nil
		vm.Pop(L)
		vm.PushRegistryReference(L, actor.handles_ref)
		vm.PushNil(L)
		luauh.lua_rawsetptagged(L, -2, object, 0)
		vm.Pop(L)
	}
}

actor_handles_rebind :: proc(ctx: rawptr, object: ^classes.Object) {
	runtime := cast(^Actor_Runtime)ctx
	for actor in runtime.actors {
		L := actor.state.L
		if !push_known_handle(actor, L, object) {continue}
		(cast(^vm.Userdata_Header)luauh.lua_touserdata(L, -1)).binding = object.handle_binding
		vm.Pop(L)
	}
}

//
// Copying values between the VMs
//

copy_values :: proc(
	actor: ^Actor_VM,
	from, to: ^vm.State,
	first, last: int,
	to_main: bool,
) -> string {
	if !vm.CheckStack(to, last - first + 8) || !vm.CheckStack(from, 8) {return "stack overflow"}
	seen := 0
	for index in first ..= last {
		if err := copy_value(actor, from, to, index, to_main, 0, &seen); err != "" {return err}
	}
	if seen != 0 {luauh.lua_remove(to, i32(seen))}
	return ""
}

// Pushes a copy of from[index] onto `to`. Returns why when the value can't cross.
copy_value :: proc(
	actor: ^Actor_VM,
	from, to: ^vm.State,
	index: int,
	to_main: bool,
	depth := 0,
	seen_slot: ^int = nil,
) -> string {
	index := i32(index)
	switch kind := vm.Value_Type(luauh.lua_type(from, index)); kind {
	case .None, .Nil:
		luauh.lua_pushnil(to)
	case .Boolean:
		luauh.lua_pushboolean(to, luauh.lua_toboolean(from, index))
	case .Number:
		luauh.lua_pushnumber(to, luauh.lua_tonumberx(from, index, nil))
	case .Integer:
		luauh.lua_pushinteger64(to, luauh.lua_tointeger64(from, index, nil))
	case .Vector:
		vector := cast([^]f64)luauh.lua_tovector(from, index)
		luauh.lua_pushvector(to, vector[0], vector[1], vector[2])
	case .String:
		length: uintptr
		text := luauh.lua_tolstring(from, index, &length)
		luauh.lua_pushlstring(to, text, length)
	case .LightUserdata:
		luauh.lua_pushlightuserdatatagged(
			to,
			luauh.lua_tolightuserdata(from, index),
			luauh.lua_lightuserdatatag(from, index),
		)
	case .Buffer:
		data, _ := vm.ToBuffer(from, int(index))
		vm.PushBuffer(to, data)
	case .Table:
		return copy_table(actor, from, to, int(index), to_main, depth, seen_slot)
	case .Function:
		if to_main {
			copy_function_to_main(actor, from, to, index)
		} else {
			copy_function_to_actor(actor, from, to, index)
		}
	case .Userdata:
		if to_main {return copy_userdata_to_main(actor, from, to, index)}
		return copy_userdata_to_actor(actor, from, to, index)
	case .Thread, .Class, .Object:
		return strings.concatenate(
			{"a ", vm.TypeName(from, int(index)), " can't pass between an Actor and the game"},
			context.temp_allocator,
		)
	}
	return ""
}

copy_table :: proc(
	actor: ^Actor_VM,
	from, to: ^vm.State,
	index: int,
	to_main: bool,
	depth: int,
	seen_slot: ^int,
) -> string {
	if depth >= VALUE_DEPTH_LIMIT ||
	   !vm.CheckStack(from, 8) ||
	   !vm.CheckStack(to, 12) {return "table is nested too deeply"}
	source := int(luauh.lua_absindex(from, i32(index)))
	local_seen := 0
	seen := seen_slot != nil ? seen_slot : &local_seen
	pointer := luauh.lua_topointer(from, i32(source))
	if seen^ != 0 {
		if vm.Value_Type(luauh.lua_rawgetptagged(to, i32(seen^), pointer, 0)) == .Table {return ""}
		vm.Pop(to)
	} else {
		// Sits below the copied value until the whole value is done.
		vm.NewTable(to)
		seen^ = vm.StackTop(to)
	}
	base := vm.StackTop(to)
	vm.NewTable(to, vm.RawLen(from, source), 0)
	luauh.lua_pushvalue(to, -1)
	luauh.lua_rawsetptagged(to, i32(seen^), pointer, 0)
	vm.PushNil(from)
	for vm.Next(from, source) {
		err := copy_value(actor, from, to, -2, to_main, depth + 1, seen)
		if err == "" {err = copy_value(actor, from, to, -1, to_main, depth + 1, seen)}
		if err != "" {
			vm.Pop(from, 2)
			vm.SetStackTop(to, base)
			return err
		}
		if vm.IsNil(to, -2) {
			vm.Pop(to, 2)
		} else {
			vm.RawSet(to, -3)
		}
		vm.Pop(from)
	}
	if luauh.lua_getreadonly(from, i32(source)) != 0 {vm.SetReadOnly(to, -1)}
	if seen_slot == nil {luauh.lua_remove(to, i32(local_seen))}
	return ""
}

// A function of an Actor becomes a function of the main VM that calls back into the Actor.
copy_function_to_main :: proc(actor: ^Actor_VM, from, to: ^vm.State, index: i32) {
	if luauh.lua_iscfunction(from, index) != 0 {
		function := luauh.lua_tocfunction(from, index)
		if function == main_function_call {
			luauh.lua_getupvalue(from, index, 1)
			box := cast(^Function_Box)luauh.lua_touserdatatagged(from, -1, MAIN_FUNCTION_TAG)
			vm.Pop(from)
			vm.PushRegistryReference(to, box.ref)
			return
		}
		if function == actor_method {
			luauh.lua_getupvalue(from, index, 1)
			name, _ := vm.ToString(from, -1)
			vm.PushUserdataMethod(to, name)
			vm.Pop(from)
			return
		}
	}
	pointer := luauh.lua_topointer(from, index)
	vm.PushRegistryReference(to, actor.wrapped_functions_ref)
	if vm.Value_Type(luauh.lua_rawgetptagged(to, -1, pointer, 0)) == .Function {
		luauh.lua_remove(to, -2)
		return
	}
	vm.Pop(to)
	box := cast(^Function_Box)luauh.lua_newuserdatatagged(
		to,
		size_of(Function_Box),
		ACTOR_FUNCTION_TAG,
	)
	box^ = {
		actor = actor,
		ref   = vm.RetainValue(from, int(index)),
	}
	actor.uses += 1
	luauh.lua_pushcclosurek(to, actor_function_call, "actor_function", 1, nil)
	luauh.lua_pushvalue(to, -1)
	luauh.lua_rawsetptagged(to, -3, pointer, 0)
	luauh.lua_remove(to, -2)
}

copy_function_to_actor :: proc(actor: ^Actor_VM, from, to: ^vm.State, index: i32) {
	pointer := luauh.lua_topointer(from, index)
	if luauh.lua_iscfunction(from, index) != 0 {
		function := luauh.lua_tocfunction(from, index)
		if function == actor_function_call {
			luauh.lua_getupvalue(from, index, 1)
			box := cast(^Function_Box)luauh.lua_touserdatatagged(from, -1, ACTOR_FUNCTION_TAG)
			vm.Pop(from)
			if box.actor == actor {
				vm.PushRegistryReference(to, box.ref)
				return
			}
		}
		if function == vm.userdata_method {
			luauh.lua_getupvalue(from, index, 1)
			name, _ := vm.ToString(from, -1)
			vm.PushUserdataMethod(to, name)
			vm.Pop(from)
			return
		}
		if native, ok := actor.natives[pointer]; ok {
			vm.PushRegistryReference(to, native)
			return
		}
	}
	vm.PushRegistryReference(to, actor.main_functions_ref)
	if vm.Value_Type(luauh.lua_rawgetptagged(to, -1, pointer, 0)) == .Function {
		luauh.lua_remove(to, -2)
		return
	}
	vm.Pop(to)
	box := cast(^Function_Box)luauh.lua_newuserdatatagged(
		to,
		size_of(Function_Box),
		MAIN_FUNCTION_TAG,
	)
	box^ = {
		actor = actor,
		ref   = vm.RetainValue(from, int(index)),
	}
	luauh.lua_pushcclosurek(to, main_function_call, "main_function", 1, nil)
	luauh.lua_pushvalue(to, -1)
	luauh.lua_rawsetptagged(to, -3, pointer, 0)
	luauh.lua_remove(to, -2)
}

copy_userdata_to_main :: proc(actor: ^Actor_VM, from, to: ^vm.State, index: i32) -> string {
	header := vm.userdata_header(from, int(index))
	if header == nil {return "this userdata can't leave its Actor"}
	registry := actor.runtime.services.classes
	switch {
	case header.binding == &registry.enums.enum_binding,
	     header.binding == &registry.enums.item_binding:
		enums.push_cached(to, header.value, header.binding)
		return ""
	case datatypes.Copy_To_VM(
		     registry.datatypes,
		     from,
		     to,
		     header.binding,
		     header.value,
		     copy_instance_to_main,
		     actor,
	     ):
		return ""
	}
	if ref, ok := actor.pins[header]; ok {
		vm.PushRegistryReference(to, ref)
		return ""
	}
	if header.value != nil && header.binding.tag == signals.SIGNAL_TAG {
		signals.Push(to, cast(^signals.Signal)header.value)
		return ""
	}
	if header.value != nil && header.binding.name == "Instance" {
		if classes.Push_Main_Handle(to, cast(^classes.Object)header.value) {return ""}
	}
	return "attempt to access a destroyed Instance"
}

copy_userdata_to_actor :: proc(actor: ^Actor_VM, from, to: ^vm.State, index: i32) -> string {
	header := vm.userdata_header(from, int(index))
	if header == nil {return "this userdata can't enter an Actor"}
	registry := actor.runtime.services.classes
	switch {
	case header.binding == &registry.enums.enum_binding,
	     header.binding == &registry.enums.item_binding:
		enums.push_cached(to, header.value, header.binding)
		return ""
	case datatypes.Copy_To_VM(
		     registry.datatypes,
		     from,
		     to,
		     header.binding,
		     header.value,
		     copy_instance_to_actor,
		     actor,
	     ):
		return ""
	}
	key: rawptr = header
	is_instance := header.binding.name == "Instance"
	if is_instance && header.value != nil {key = header.value}
	if push_known_handle(actor, to, key) {return ""}
	if !is_instance {
		binding := header.binding
		actor_handle_support(actor, binding.tag, binding.name, binding.equal != nil)
	}
	handle := new_handle(actor, to, key, header.value, header.binding)
	actor.pins[handle] = vm.RetainValue(from, int(index))
	if is_instance && header.value != nil {
		(cast(^classes.Object)header.value).actor_handles = true
	}
	return ""
}

copy_instance_to_main :: proc(ctx: rawptr, from, to: ^vm.State) {
	if copy_value(cast(^Actor_VM)ctx, from, to, -1, true) != "" {vm.PushNil(to)}
	vm.Pop(from)
}

copy_instance_to_actor :: proc(ctx: rawptr, from, to: ^vm.State) {
	if copy_value(cast(^Actor_VM)ctx, from, to, -1, false) != "" {vm.PushNil(to)}
	vm.Pop(from)
}

actor_end_use :: proc(actor: ^Actor_VM) {
	actor.uses -= 1
	if actor.orphaned && actor.uses == 0 {free(actor)}
}

actor_function_collected :: proc "c" (L: ^vm.State, userdata: rawptr) {
	context = tracy.DefaultContext()
	box := cast(^Function_Box)userdata
	if box.actor == nil {return}
	if !box.actor.closed {vm.ReleaseValue(box.actor.state.L, box.ref)}
	actor_end_use(box.actor)
}

main_function_collected :: proc "c" (L: ^vm.State, userdata: rawptr) {
	context = tracy.DefaultContext()
	box := cast(^Function_Box)userdata
	if box.actor != nil && !box.actor.closed {append(&box.actor.unpins, box.ref)}
}

//
// Calls between the VMs
//

acquire_call :: proc(actor: ^Actor_VM, caller: ^vm.State, to_main: bool) -> ^Cross_Call {
	pool := to_main ? &actor.runtime.free_calls : &actor.free_calls
	call: ^Cross_Call
	if len(pool) > 0 {
		call = pop(pool)
	} else {
		L := to_main ? actor.runtime.main.L : actor.state.L
		call = new(Cross_Call)
		call.thread = luauh.lua_newthread(L)
		call.thread_ref = vm.RetainValue(L)
		vm.Pop(L)
	}
	call.actor = actor
	call.to_main = to_main
	call.failed = false
	call.waiting = false
	call.parallel = false
	call.caller = nil
	call.caller_ref = 0
	thread_adopt_context(call.thread, caller, actor.actor_id, false)
	vm.SetThreadCrossCall(call.thread, call)
	return call
}

release_call :: proc(call: ^Cross_Call) {
	vm.SetThreadCrossCall(call.thread, nil)
	luauh.lua_settop(call.thread, 0)
	append(call.to_main ? &call.actor.runtime.free_calls : &call.actor.free_calls, call)
}

thread_adopt_context :: proc(thread, source: ^vm.State, actor_id: u64, parallel: bool) {
	vm.SetThreadSecurityCapabilities(thread, vm.GetThreadSecurityCapabilities(source))
	vm.SetThreadActorPhase(thread, actor_id, parallel)
	vm.SetThreadScriptRun(thread, vm.ThreadScriptRun(source))
	if plugin := vm.ThreadPluginContext(source); plugin != vm.ThreadPluginContext(thread) {
		vm.SetThreadPluginContext(thread, plugin)
	}
}

// Runs the function and arguments on call.thread. Returns false when it yielded.
run_call :: proc(call: ^Cross_Call, from: ^vm.State, yieldable: bool) -> bool {
	thread := call.thread
	if cross_call_depth >= CROSS_CALL_LIMIT {
		luauh.lua_settop(thread, 0)
		vm.PushString(thread, "too many nested calls between an Actor and the game")
		call.failed = true
		return true
	}
	cross_call_depth += 1
	defer cross_call_depth -= 1
	count := luauh.lua_gettop(thread)
	if !yieldable {
		call.failed = luauh.lua_pcall(thread, count - 1, vm.MULTIPLE_RESULTS, 0) != 0
		return true
	}
	vm.PushRegistryReference(
		thread,
		call.to_main ? call.actor.runtime.entry_ref : call.actor.entry_ref,
	)
	luauh.lua_insert(thread, 1)
	#partial switch luauh.lua_Status(luauh.lua_resume(thread, from, count)) {
	case .OK:
		return true
	case .YIELD, .BREAK:
		return false
	}
	call.failed = true
	return true
}

cross_entry :: proc "c" (L: ^vm.State) -> i32 {
	return luauh.lua_pcallyieldable(L, luauh.lua_gettop(L) - 1, vm.MULTIPLE_RESULTS, 0)
}

cross_finished :: proc "c" (L: ^vm.State, status: i32) -> i32 {
	context = tracy.DefaultContext()
	call := cast(^Cross_Call)vm.ThreadCrossCall(L)
	if call == nil {return 0}
	call.failed = status != 0
	count := call.failed ? 1 : vm.StackTop(L)
	if !call.waiting {return i32(count)}
	cross_deliver(call, count)
	return 0
}

// Finishes a call for the thread that made it: returns the results, raises the error or yields.
finish_call :: proc(L: ^vm.State, call: ^Cross_Call) -> i32 {
	actor := call.actor
	if run_call(call, L, vm.IsYieldable(L)) {
		thread := call.thread
		if call.failed {return raise_from(L, call)}
		count := vm.StackTop(thread)
		err := copy_values(actor, thread, L, 1, count, !call.to_main)
		release_call(call)
		if err != "" {return vm.RaiseError(L, err)}
		return i32(count)
	}
	call.waiting = true
	call.caller = L
	if call.to_main {actor.waiting[L] = call}
	vm.PushCurrentThread(L)
	call.caller_ref = vm.RetainValue(L)
	vm.Pop(L)
	actor.uses += 1
	// Whoever resumes the thread keeps it alive from here on.
	vm.ReleaseValue(call.thread, call.thread_ref)
	return vm.YieldThread(L)
}

raise_from :: proc(L: ^vm.State, call: ^Cross_Call) -> i32 {
	thread := call.thread
	to_main := call.to_main
	if message, is_string := vm.ToString(thread, -1); is_string && to_main {
		// Adds the line of the Actor's script, like an error raised in its own VM.
		copied := strings.clone(message, context.temp_allocator)
		release_call(call)
		return vm.RaiseError(L, copied)
	}
	if copy_value(call.actor, thread, L, -1, !to_main) != "" {
		vm.PushString(L, "unknown error")
	}
	release_call(call)
	return vm.Reraise(L)
}

// The called thread finished after its caller had yielded.
cross_deliver :: proc(call: ^Cross_Call, count: int) {
	actor := call.actor
	thread := call.thread
	vm.SetThreadCrossCall(thread, nil)
	defer {
		actor_end_use(actor)
		free(call)
	}
	if actor.closed || call.caller == nil {return}
	if call.to_main {delete_key(&actor.waiting, call.caller)}
	failed := call.failed
	count := count
	first := failed ? vm.StackTop(thread) : 1
	last := failed ? first : count
	base := vm.StackTop(call.caller)
	if err := copy_values(actor, thread, call.caller, first, last, !call.to_main); err != "" {
		vm.SetStackTop(call.caller, base)
		vm.PushString(call.caller, err)
		failed = true
		count = 1
	}
	task := Scheduled_Task {
		thread         = call.caller,
		thread_ref     = call.caller_ref,
		capabilities   = vm.GetThreadSecurityCapabilities(call.caller),
		argument_count = i32(count),
		parallel       = call.parallel,
		raise          = failed,
	}
	scheduler := actor.runtime.scheduler
	if call.parallel {
		task.wake_frame = scheduler.frame
		queue_task(scheduler, task)
	} else {
		task_resume(scheduler, task, nil)
	}
}

// Nothing can finish the call any more, so its caller will never continue either.
cross_call_abandoned :: proc(raw: rawptr) {
	call := cast(^Cross_Call)raw
	if !call.waiting {return}
	actor := call.actor
	defer actor_end_use(actor)
	if call.caller != nil && !actor.closed {
		if call.to_main {
			delete_key(&actor.waiting, call.caller)
			vm.ReleaseValue(actor.state.L, call.caller_ref)
		} else {
			append(&actor.unpins, call.caller_ref)
		}
	}
	free(call)
}

// The thread is cancelled, so whatever it waits for must not resume it.
actor_cancel_waiting :: proc(actor: ^Actor_VM, thread: ^vm.State) -> bool {
	call := actor.waiting[thread]
	if call == nil {return false}
	delete_key(&actor.waiting, thread)
	call.caller = nil
	if !vm.Is_Closing() {vm.ReleaseThread(thread, call.caller_ref)}
	return true
}

call_main :: proc(L: ^vm.State, call: ^Cross_Call, first: int) -> i32 {
	if err := copy_values(call.actor, L, call.thread, first, vm.StackTop(L), true); err != "" {
		release_call(call)
		return vm.RaiseError(L, err)
	}
	return finish_call(L, call)
}

// Main VM: calls a function that belongs to an Actor.
actor_function_call :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	box := cast(^Function_Box)luauh.lua_touserdatatagged(L, vm.UpvalueIndex(1), ACTOR_FUNCTION_TAG)
	if box == nil || box.actor.closed {return 0}
	actor := box.actor
	call := acquire_call(actor, L, false)
	vm.PushRegistryReference(call.thread, box.ref)
	if err := copy_values(actor, L, call.thread, 1, vm.StackTop(L), false); err != "" {
		release_call(call)
		return vm.RaiseError(L, err)
	}
	return finish_call(L, call)
}

// Actor VM: calls a function that belongs to the main VM.
main_function_call :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	if vm.ThreadIsParallel(L) {
		return vm.RaiseError(L, "this function requires task.synchronize()")
	}
	box := cast(^Function_Box)luauh.lua_touserdatatagged(L, vm.UpvalueIndex(1), MAIN_FUNCTION_TAG)
	call := acquire_call(box.actor, L, true)
	vm.PushRegistryReference(call.thread, box.ref)
	return call_main(L, call, 1)
}

actor_operation :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	operation := Actor_Operation(luauh.lua_tointegerx(L, vm.UpvalueIndex(1), nil))
	header := vm.userdata_header(L, 1)
	if header == nil {header = vm.userdata_header(L, 2)}
	if header == nil || header.binding == nil {return vm.RaiseError(L, "invalid native instance")}
	if vm.ThreadIsParallel(L) {return parallel_operation(L, header, operation)}
	call := acquire_call(actor_of(L), L, true)
	tag := header.binding.tag != 0 ? header.binding.tag : vm.NATIVE_USERDATA_TAG
	luauh.lua_getuserdatametatable(call.thread, tag)
	if !vm.IsTable(call.thread, -1) ||
	   vm.Value_Type(luauh.lua_rawgetfield(call.thread, -1, Actor_Operation_Names[operation])) !=
		   .Function {
		release_call(call)
		return vm.RaiseError(L, "unsupported operation on this value")
	}
	luauh.lua_remove(call.thread, 1)
	return call_main(L, call, 1)
}

actor_namecall :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	atom: i32
	method := luauh.lua_namecallatom(L, &atom)
	if method == nil {return vm.RaiseError(L, "missing method name")}
	return actor_call_method(L, string(method), vm.userdata_namecall)
}

// The function that `instance.Method` gives inside an Actor.
actor_method :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	header := vm.userdata_header(L, 1)
	if header == nil || header.binding == nil {
		return vm.RaiseError(L, "invalid native method receiver")
	}
	if (header.binding.tag != 0 ? header.binding.tag : vm.NATIVE_USERDATA_TAG) not_in
	   actor_of(L).handle_tags {
		return vm.userdata_method(L)
	}
	return actor_call_method(L, vm.ArgString(L, int(vm.UpvalueIndex(1))), vm.userdata_method)
}

actor_call_method :: proc(L: ^vm.State, method: string, native: vm.CFunction) -> i32 {
	header := vm.userdata_header(L, 1)
	if header == nil || header.binding == nil {return vm.RaiseError(L, "invalid native instance")}
	if vm.ThreadIsParallel(L) {return parallel_method(L, header, method, native)}
	call := acquire_call(actor_of(L), L, true)
	push_main_method(call.actor.runtime, call.thread, method, header.binding)
	return call_main(L, call, 1)
}

push_main_method :: proc(
	runtime: ^Actor_Runtime,
	thread: ^vm.State,
	method: string,
	binding: ^vm.Userdata_Binding,
) {
	if binding.continuation != nil {
		vm.PushUserdataMethod(thread, method, binding.continuation)
		return
	}
	if ref, ok := runtime.methods[method]; ok {
		vm.PushRegistryReference(thread, ref)
		return
	}
	vm.PushUserdataMethod(thread, method)
	if len(runtime.methods) < 4096 {
		runtime.methods[strings.clone(method)] = vm.RetainValue(thread)
	}
}
