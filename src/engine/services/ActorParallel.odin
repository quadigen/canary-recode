package services

import classes "../classes"
import signals "../signals"
import tracy "../util/odin-tracy"
import vm "../vm"
import luauh "../vm/luauh"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:sync"
import "core:thread"

Parallel_Message_Kind :: enum {
	Log,
	Warn,
	Error,
}

Parallel_Message :: struct {
	kind: Parallel_Message_Kind,
	text: string,
}

PARALLEL_WORKER_LIMIT :: 16

Parallel_Pool :: struct {
	workers: [dynamic]^thread.Thread,
	start:   sync.Sema,
	done:    sync.Sema,
	stop:    bool,
	runtime: ^Actor_Runtime,
	next:    int,
}

//
// What parallel tasks may do with handles
//

// These only read plain fields, so any number of Actors may use them at once. Everything else
// that a class allows in the parallel phase takes turns.
parallel_reads_freely :: proc(object: ^classes.Object, member: string) -> bool {
	if object == nil {return true}
	if classes.parallel_base_method(member) {return true}
	info := object.class
	switch {
	case info == &Workspace_Class:
		switch member {
		case "Raycast", "GetPartBoundsInBox", "GetPartBoundsInRadius", "GetPartsInPart":
			return true
		}
	case classes.Is_Class_A(info, &classes.Part_Class),
	     classes.Is_Class_A(info, &classes.Model_Class),
	     classes.Is_Class_A(info, &classes.Attachment_Class),
	     classes.Is_Class_A(info, &classes.ValueBase_Class):
		return true
	}
	return false
}

parallel_operation :: proc(
	L: ^vm.State,
	header: ^vm.Userdata_Header,
	operation: Actor_Operation,
) -> i32 {
	is_instance := header.binding.name == "Instance"
	if !is_instance && header.binding.tag != signals.SIGNAL_TAG {
		return vm.RaiseError(L, "this value requires task.synchronize()")
	}
	native: vm.CFunction
	#partial switch operation {
	case .Index:
		native = vm.userdata_index
	case .New_Index:
		native = vm.userdata_newindex
	case:
		return vm.RaiseError(L, "unsupported operation on this value")
	}
	if !is_instance {return native(L)}
	object := cast(^classes.Object)header.value
	key, _ := vm.ToString(L, 2)
	if operation == .Index && parallel_reads_freely(object, key) {return native(L)}
	return parallel_take_turn(L, native, "")
}

parallel_method :: proc(
	L: ^vm.State,
	header: ^vm.Userdata_Header,
	method: string,
	native: vm.CFunction,
) -> i32 {
	if header.binding.name != "Instance" {
		if header.binding.tag != signals.SIGNAL_TAG {
			return vm.RaiseError(L, "this value requires task.synchronize()")
		}
		if method == "Wait" {return parallel_defer(L, "Wait", true)}
		return native(L)
	}
	object := cast(^classes.Object)header.value
	if method == "SendMessage" &&
	   object != nil &&
	   classes.Is_Class_A(object.class, &classes.Actor_Class) {
		_ = vm.ArgString(L, 2)
		return parallel_defer(L, "SendMessage", false)
	}
	if parallel_reads_freely(object, method) {return native(L)}
	return parallel_take_turn(L, native, method)
}

@(thread_local)
engine_lock_depth: int

// Guards the main VM and the engine code that isn't ready for several threads.
engine_lock_take :: proc(runtime: ^Actor_Runtime) {
	if engine_lock_depth == 0 {sync.mutex_lock(&runtime.engine_lock)}
	engine_lock_depth += 1
}

engine_lock_leave :: proc(runtime: ^Actor_Runtime) {
	engine_lock_depth -= 1
	if engine_lock_depth == 0 {sync.mutex_unlock(&runtime.engine_lock)}
}

// An error must not leave the lock taken, so the call runs protected.
parallel_take_turn :: proc(L: ^vm.State, native: vm.CFunction, method: string) -> i32 {
	runtime := actor_of(L).runtime
	count := luauh.lua_gettop(L)
	if method != "" {
		vm.PushString(L, method)
		luauh.lua_pushcclosurek(L, native, "parallel", 1, nil)
	} else {
		luauh.lua_pushcclosurek(L, native, "parallel", 0, nil)
	}
	luauh.lua_insert(L, 1)
	engine_lock_take(runtime)
	status := luauh.lua_pcall(L, count, vm.MULTIPLE_RESULTS, 0)
	engine_lock_leave(runtime)
	if status == 0 {return luauh.lua_gettop(L)}
	if message, is_string := vm.ToString(L, -1); is_string {
		return vm.RaiseError(L, strings.clone(message, context.temp_allocator))
	}
	return vm.Reraise(L)
}

parallel_defer :: proc(L: ^vm.State, method: string, waits: bool) -> i32 {
	actor := actor_of(L)
	if waits && !vm.IsYieldable(L) {
		return vm.RaiseError(L, "Signal:Wait must be called from a coroutine")
	}
	count := vm.StackTop(L)
	holder := luauh.lua_newthread(L)
	call := Deferred_Call {
		holder     = holder,
		holder_ref = vm.RetainValue(L),
		method     = method,
	}
	vm.Pop(L)
	luauh.lua_rawcheckstack(holder, i32(count))
	for index in 1 ..= count {vm.CopyValueToThread(L, holder, index)}
	if waits {
		vm.PushCurrentThread(L)
		call.caller = L
		call.caller_ref = vm.RetainValue(L)
		vm.Pop(L)
	}
	append(&actor.deferred, call)
	return waits ? vm.YieldThread(L) : 0
}

parallel_log :: proc(kind: Parallel_Message_Kind, text: string) -> bool {
	if parallel_actor == nil {return false}
	append(&parallel_actor.messages, Parallel_Message{kind, strings.clone(text)})
	return true
}

//
// Running the phase
//

parallel_run_actor :: proc(actor: ^Actor_VM) {
	previous := parallel_actor
	parallel_actor = actor
	defer parallel_actor = previous
	for task in actor.ready {task_resume(actor.runtime.scheduler, task, nil)}
	clear(&actor.ready)
}

parallel_take_actors :: proc(pool: ^Parallel_Pool) {
	groups := pool.runtime.groups[:]
	for {
		index := sync.atomic_add(&pool.next, 1)
		if index >= len(groups) {return}
		parallel_run_actor(groups[index])
	}
}

parallel_worker :: proc(data: rawptr) {
	pool := cast(^Parallel_Pool)data
	for {
		sync.sema_wait(&pool.start)
		if sync.atomic_load(&pool.stop) {return}
		scheduler := pool.runtime.scheduler
		sync.atomic_store(&scheduler.parallel_worker_thread_id, sync.current_thread_id())
		sync.atomic_add(&scheduler.parallel_worker_runs, 1)
		parallel_take_actors(pool)
		free_all(context.temp_allocator)
		sync.sema_post(&pool.done)
	}
}

parallel_pool_ensure :: proc(pool: ^Parallel_Pool, wanted: int) -> int {
	if !thread.IS_SUPPORTED {return 0}
	limit := clamp(os.get_processor_core_count() - 1, 1, PARALLEL_WORKER_LIMIT)
	wanted := min(wanted, limit)
	for len(pool.workers) < wanted {
		worker := thread.create_and_start_with_data(pool, parallel_worker)
		if worker == nil {break}
		append(&pool.workers, worker)
	}
	return min(wanted, len(pool.workers))
}

parallel_pool_stop :: proc(pool: ^Parallel_Pool) {
	if len(pool.workers) > 0 {
		sync.atomic_store(&pool.stop, true)
		sync.sema_post(&pool.start, len(pool.workers))
		for worker in pool.workers {
			thread.join(worker)
			thread.destroy(worker)
		}
	}
	delete(pool.workers)
	pool^ = {}
}

// Runs what the Actors have ready side by side, then applies what they left for the serial phase
// in a fixed order, so a frame gives the same result however the threads were scheduled.
Actors_Run_Parallel :: proc(runtime: ^Actor_Runtime) {
	groups := runtime.groups[:]
	if len(groups) == 0 {return}
	pool := &runtime.pool
	pool.runtime = runtime
	sync.atomic_store(&pool.next, 0)
	// This thread takes part too, except for a single Actor, which a worker runs as before.
	workers := parallel_pool_ensure(pool, max(len(groups) - 1, 1))
	if workers > 0 {sync.sema_post(&pool.start, workers)}
	if len(groups) > 1 || workers == 0 {parallel_take_actors(pool)}
	for _ in 0 ..< workers {sync.sema_wait(&pool.done)}

	tracy.ZoneNC("Parallel Luau Merge", 0x56B6C2)
	for actor in groups {actor_finish_phase(actor)}
	clear(&runtime.groups)
}

actor_finish_phase :: proc(actor: ^Actor_VM) {
	scheduler := actor.runtime.scheduler
	actor_flush_pins(actor)
	actor_flush_unpins(actor)
	for thread_state in actor.cancelled {
		for index := len(actor.queued) - 1; index >= 0; index -= 1 {
			if actor.queued[index].thread == thread_state {
				vm.ReleaseThread(thread_state, actor.queued[index].thread_ref)
				ordered_remove(&actor.queued, index)
			}
		}
		_ = TaskScheduler_Cancel_Thread(scheduler, thread_state)
	}
	clear(&actor.cancelled)
	for task in actor.queued {queue_task(scheduler, task)}
	clear(&actor.queued)

	messages := actor.messages
	actor.messages = nil
	for message in messages {
		switch message.kind {
		case .Log, .Warn:
			service := cast(^LogService)Ensure_Service(actor.runtime.services, "LogService")
			log_service_write(service, message.text, message.kind == .Warn ? "Warn" : "Log")
		case .Error:
			log_service_report_runtime_error(&scheduler.service, message.text)
		}
		delete(message.text)
	}
	delete(messages)

	deferred := actor.deferred
	actor.deferred = nil
	defer delete(deferred)
	for call in deferred {
		if actor.closed {return}
		actor_run_deferred(actor, call)
	}
}

actor_run_deferred :: proc(actor: ^Actor_VM, deferred: Deferred_Call) {
	holder := deferred.holder
	defer if !actor.closed {vm.ReleaseValue(actor.state.L, deferred.holder_ref)}
	call := acquire_call(actor, holder, true)
	thread_state, thread_ref := call.thread, call.thread_ref
	header := vm.userdata_header(holder, 1)
	push_main_method(actor.runtime, thread_state, deferred.method, header.binding)
	err := copy_values(actor, holder, thread_state, 1, vm.StackTop(holder), true)
	if err != "" {
		luauh.lua_settop(thread_state, 0)
		vm.PushFunction(thread_state, "error", deferred_failure)
		vm.PushString(thread_state, err)
	}
	if deferred.caller != nil {
		// The caller already yielded, so the call delivers its results itself.
		call.waiting = true
		call.parallel = true
		call.caller = deferred.caller
		call.caller_ref = deferred.caller_ref
		actor.waiting[call.caller] = call
		actor.uses += 1
		_ = run_call(call, nil, true)
		vm.ReleaseValue(actor.runtime.main.L, thread_ref)
		return
	}
	_ = run_call(call, nil, false)
	if call.failed {
		message, _ := vm.ToString(thread_state, -1)
		log_service_report_runtime_error(
			&actor.runtime.scheduler.service,
			fmt.tprintf("%s failed: %s", deferred.method, message),
		)
	}
	release_call(call)
}

deferred_failure :: proc "c" (L: ^vm.State) -> i32 {
	return luauh.lua_error(L)
}

// A callback of an Actor that has to wait for its phase runs in the Actor's VM directly.
actor_take_callback :: proc(
	scheduler: ^TaskScheduler,
	main_thread: ^vm.State,
	ref: i32,
	arguments: int,
	parallel: bool,
) -> bool {
	if vm.ActorHost(main_thread) != nil ||
	   luauh.lua_iscfunction(main_thread, 1) == 0 ||
	   luauh.lua_tocfunction(main_thread, 1) != actor_function_call {return false}
	luauh.lua_getupvalue(main_thread, 1, 1)
	box := cast(^Function_Box)luauh.lua_touserdatatagged(main_thread, -1, ACTOR_FUNCTION_TAG)
	vm.Pop(main_thread)
	defer vm.ReleaseValue(scheduler.L, ref)
	actor := box.actor
	if actor.closed {return true}
	L := actor.state.L
	callback := luauh.lua_newthread(L)
	callback_ref := vm.RetainValue(L)
	vm.Pop(L)
	thread_adopt_context(callback, main_thread, actor.actor_id, parallel)
	vm.PushRegistryReference(callback, box.ref)
	if err := copy_values(actor, main_thread, callback, 2, arguments + 1, false); err != "" {
		vm.ReleaseValue(L, callback_ref)
		log_service_report_runtime_error(&scheduler.service, err)
		return true
	}
	queue_task(
		scheduler,
		Scheduled_Task {
			thread = callback,
			thread_ref = callback_ref,
			capabilities = vm.GetThreadSecurityCapabilities(callback),
			argument_count = i32(arguments),
			wake_frame = scheduler.frame,
			parallel = parallel,
		},
	)
	return true
}
