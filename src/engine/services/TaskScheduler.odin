package services
// wire:service

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import profiling "../profiling"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"
import "core:sync"
import "core:thread"

TaskScheduler_Class := classes.Class_Info {
	name   = "TaskScheduler",
	parent = &Service_Class,
}

Scheduled_Task :: struct {
	thread:              ^vm.State,
	thread_ref:          i32,
	capabilities:        vm.Thread_Security_Capabilities,
	argument_count:      i32,
	wake_time:           f64,
	wake_frame:          u64,
	wait_started_at:     f64,
	resume_with_elapsed: bool,
	parallel:            bool,
}

Instance_Handle_Waiter :: struct {
	thread:       ^vm.State,
	thread_ref:   i32,
	capabilities: vm.Thread_Security_Capabilities,
	handle:       datatypes.InstanceHandle,
	has_timeout:  bool,
	deadline:     f64,
	parallel:     bool,
}

Child_Waiter :: struct {
	thread:        ^vm.State,
	thread_ref:    i32,
	capabilities:  vm.Thread_Security_Capabilities,
	parent_handle: datatypes.InstanceHandle,
	target:        string,
	by_class:      bool,
	has_timeout:   bool,
	deadline:      f64,
	parallel:      bool,
}

TaskScheduler :: struct {
	using service:             Service,
	L:                         ^vm.State,
	tasks:                     [dynamic]Scheduled_Task,
	ready_scratch:             [dynamic]Scheduled_Task,
	instance_waiters:          [dynamic]Instance_Handle_Waiter,
	child_waiters:             [dynamic]Child_Waiter,
	next_wake_time:            f64,
	elapsed:                   f64,
	frame:                     u64,
	parallel_worker_thread_id: int,
	parallel_worker_runs:      u64,
}

Task_Library_Entry :: struct {
	name:     string,
	callback: vm.CFunction,
}

Parallel_Task_Job :: struct {
	scheduler: ^TaskScheduler,
	tasks:     []Scheduled_Task,
}

parallel_task_worker :: proc(data: rawptr) {
	job := cast(^Parallel_Task_Job)data
	if job == nil || job.scheduler == nil {return}
	job.scheduler.parallel_worker_thread_id = sync.current_thread_id()
	job.scheduler.parallel_worker_runs += 1
	for task in job.tasks {
		task_resume(job.scheduler, task, job.scheduler.L)
	}
}

task_scheduler_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	scheduler := new(TaskScheduler)
	scheduler.service = Service_Init(&TaskScheduler_Class, "TaskScheduler", data_model)
	return &scheduler.object
}

task_scheduler_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	scheduler := cast(^TaskScheduler)object
	switch key {
	case "PendingTaskCount":
		vm.PushNumber(L, f64(len(scheduler.tasks)))
	case "CancelAll":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

queue_task :: proc(scheduler: ^TaskScheduler, task: Scheduled_Task) {
	if len(scheduler.tasks) == 0 || task.wake_time < scheduler.next_wake_time {
		scheduler.next_wake_time = task.wake_time
	}
	append(&scheduler.tasks, task)
}

cancel_all_tasks :: proc(scheduler: ^TaskScheduler) {
	if scheduler == nil {return}
	tasks := make([]Scheduled_Task, len(scheduler.tasks))
	copy(tasks, scheduler.tasks[:])
	defer delete(tasks)
	clear(&scheduler.tasks)
	scheduler.next_wake_time = 0
	if scheduler.L != nil {
		for task in tasks {
			vm.Debugger_ForgetThread(task.thread)
			classes.Require_Forget_Thread(scheduler.signal_registry, task.thread)
			vm.ReleaseValue(scheduler.L, task.thread_ref)
		}
	}
}

TaskScheduler_Owns_Thread :: proc(scheduler: ^TaskScheduler, thread: ^vm.State) -> bool {
	if scheduler == nil || thread == nil {
		return false
	}
	for task in scheduler.tasks {
		if task.thread == thread {
			return true
		}
	}
	return false
}


TaskScheduler_Cancel_Thread :: proc(scheduler: ^TaskScheduler, thread: ^vm.State) -> bool {
	if scheduler == nil || thread == nil {
		return false
	}
	cancelled := false
	for index := len(scheduler.tasks) - 1; index >= 0; index -= 1 {
		if scheduler.tasks[index].thread == thread {
			thread_ref := scheduler.tasks[index].thread_ref
			ordered_remove(&scheduler.tasks, index)
			if !vm.Is_Closing() {
				vm.Debugger_ForgetThread(thread)
				vm.ReleaseValue(scheduler.L, thread_ref)
			}
			cancelled = true
		}
	}
	if cancelled {classes.Require_Forget_Thread(scheduler.signal_registry, thread)}
	return cancelled
}


task_scheduler_describe_thread :: proc(scheduler: ^TaskScheduler, thread: ^vm.State) -> string {
	script_context := cast(^ScriptContext)Service_Get_Service(&scheduler.service, "ScriptContext")
	if script_context == nil {
		return ""
	}
	return ScriptContext_Describe_Thread(script_context, thread)
}

task_scheduler_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if method != "CancelAll" {return 0, false}
	cancel_all_tasks(cast(^TaskScheduler)object)
	return 0, true
}

task_scheduler_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	scheduler := cast(^TaskScheduler)object
	cancel_all_tasks(scheduler)
	if registry := object.signal_registry;
	   registry != nil && registry.require_retry_ctx == scheduler {
		registry.require_schedule_retry = nil
		registry.require_retry_ctx = nil
		if registry.signal_registry != nil {
			registry.signal_registry.schedule_callback = nil
			registry.signal_registry.schedule_ctx = nil
			registry.signal_registry.report_error = nil
		}
		if registry.datatypes != nil && registry.datatypes.instance_handle_wait_ctx == scheduler {
			registry.datatypes.instance_handle_wait = nil
			registry.datatypes.instance_handle_wait_ctx = nil
		}
		if registry.wait_for_child_ctx == scheduler {
			registry.wait_for_child = nil
			registry.wait_for_child_ctx = nil
		}
	}
	for waiter in scheduler.instance_waiters {
		if scheduler.L != nil && !vm.Is_Closing() {
			vm.ReleaseValue(scheduler.L, waiter.thread_ref)
		}
	}
	delete(scheduler.instance_waiters)
	for waiter in scheduler.child_waiters {
		delete(waiter.target)
		if scheduler.L != nil && !vm.Is_Closing() {
			vm.ReleaseValue(scheduler.L, waiter.thread_ref)
		}
	}
	delete(scheduler.child_waiters)
	delete(scheduler.tasks)
	delete(scheduler.ready_scratch)
	classes.Object_Destroy(object)
	free(scheduler)
}

queue_function :: proc(
	scheduler: ^TaskScheduler,
	L: ^vm.State,
	function_index, first_argument: int,
	delay: f64,
	defer_frame: bool,
	label: string = "task.spawn",
	immediate := false,
) -> i32 {
	if scheduler == nil || scheduler.destroyed {
		return vm.RaiseError(L, "TaskScheduler is unavailable")
	}
	if math.is_nan(delay) || math.is_inf(delay) {
		return vm.RaiseError(L, "task delay must be a finite number")
	}

	is_function := vm.IsFunction(L, function_index)
	is_thread := vm.IsThread(L, function_index)

	if !is_function && !is_thread {
		return vm.RaiseError(L, "task callback must be a function or thread")
	}

	source_top := vm.StackTop(L)

	thread: ^vm.State
	thread_ref: i32

	if is_function {
		thread = vm.NewThread(L)
		thread_capabilities := vm.GetThreadSecurityCapabilities(L)
		vm.SetThreadSecurityCapabilities(thread, thread_capabilities)
		vm.SetThreadActorPhase(thread, vm.ThreadActor(L), vm.ThreadIsParallel(L))

		thread_name := label
		describe := task_scheduler_describe_thread(scheduler, L)

		if describe != "" {
			thread_name = fmt.tprintf("%s @ %s", label, describe)
		}

		source := profiling.callback_source(L, function_index)
		profiling.set_thread_name(thread, thread_name, source if source != "" else describe)

		vm.CopyValueToThread(L, thread, function_index)

		thread_ref = vm.RetainValue(L)
	} else {
		thread = vm.ThreadFromArgument(L, function_index)

		if thread == nil || vm.ThreadStatus(L, thread) != .Suspended {
			return vm.RaiseError(L, "task expects a suspended thread")
		}


		vm.PushValue(L, function_index)
		thread_ref = vm.RetainValue(L)
	}

	argument_count := 0

	for index := first_argument; index <= source_top; index += 1 {
		vm.CopyValueToThread(L, thread, index)
		argument_count += 1
	}

	wake_frame := scheduler.frame
	if defer_frame {
		wake_frame += 1
	}

	task := Scheduled_Task {
		thread         = thread,
		thread_ref     = thread_ref,
		capabilities   = vm.GetThreadSecurityCapabilities(thread),
		argument_count = i32(argument_count),
		wake_time      = scheduler.elapsed + max(delay, 0),
		wake_frame     = wake_frame,
		parallel       = vm.ThreadIsParallel(L),
	}
	if immediate {
		task_resume(scheduler, task, L)
	} else {
		queue_task(scheduler, task)
	}

	return 1
}

task_spawn :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	return queue_function(
		cast(^TaskScheduler)vm.UpvaluePointer(L),
		L,
		1,
		2,
		0,
		false,
		immediate = true,
	)
}

task_defer :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	return queue_function(cast(^TaskScheduler)vm.UpvaluePointer(L), L, 1, 2, 0, true, "task.defer")
}

task_delay :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	delay := vm.ArgNumber(L, 1)
	return queue_function(
		cast(^TaskScheduler)vm.UpvaluePointer(L),
		L,
		2,
		3,
		delay,
		false,
		"task.delay",
	)
}

task_wait :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	scheduler := cast(^TaskScheduler)vm.UpvaluePointer(L)
	if scheduler == nil ||
	   scheduler.destroyed {return vm.RaiseError(L, "TaskScheduler is unavailable")}


	delay := vm.ArgOptionalNumber(L, 1, 0)
	if math.is_nan(delay) || math.is_inf(delay) {
		return vm.RaiseError(L, "task.wait duration must be a finite number")
	}
	delay = max(delay, 0)
	vm.PushCurrentThread(L)
	thread_ref := vm.RetainValue(L)
	vm.Pop(L)
	queue_task(
		scheduler,
		Scheduled_Task {
			thread = L,
			thread_ref = thread_ref,
			capabilities = vm.GetThreadSecurityCapabilities(L),
			wake_time = scheduler.elapsed + delay,
			wake_frame = scheduler.frame,
			wait_started_at = scheduler.elapsed,
			resume_with_elapsed = true,
			parallel = vm.ThreadIsParallel(L),
		},
	)
	return vm.YieldThread(L)
}

task_cancel :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	scheduler := cast(^TaskScheduler)vm.UpvaluePointer(L)
	thread := vm.ThreadFromArgument(L, 1)
	if thread == nil {return vm.RaiseError(L, "task.cancel expects a thread")}
	_ = TaskScheduler_Cancel_Thread(scheduler, thread)
	return 0
}

schedule_require_retry :: proc(ctx: rawptr, L: ^vm.State) {
	scheduler := cast(^TaskScheduler)ctx
	vm.PushCurrentThread(L)
	thread_ref := vm.RetainValue(L)
	vm.Pop(L)
	queue_task(
		scheduler,
		Scheduled_Task {
			thread = L,
			thread_ref = thread_ref,
			capabilities = vm.GetThreadSecurityCapabilities(L),
			wake_frame = scheduler.frame,
			parallel = vm.ThreadIsParallel(L),
		},
	)
}

task_change_phase :: proc(L: ^vm.State, parallel: bool) -> i32 {
	scheduler := cast(^TaskScheduler)vm.UpvaluePointer(L)
	if scheduler == nil ||
	   scheduler.destroyed {return vm.RaiseError(L, "TaskScheduler is unavailable")}
	if vm.ThreadActor(L) == 0 || !classes.Actor_Is_Alive(vm.ThreadActor(L)) {
		return vm.RaiseError(L, "parallel Luau requires a script under a live Actor")
	}
	if vm.ThreadIsParallel(L) == parallel {return 0}
	if !vm.IsYieldable(
		L,
	) {return vm.RaiseError(L, "task phase transition requires a yieldable coroutine")}
	vm.PushCurrentThread(L)
	ref := vm.RetainValue(L)
	vm.Pop(L)
	queue_task(
		scheduler,
		Scheduled_Task {
			thread = L,
			thread_ref = ref,
			capabilities = vm.GetThreadSecurityCapabilities(L),
			wake_frame = scheduler.frame,
			parallel = parallel,
		},
	)
	return vm.YieldThread(L)
}
task_desynchronize :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	return task_change_phase(L, true)
}
task_synchronize :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	return task_change_phase(L, false)
}
schedule_signal_callback :: proc(
	ctx: rawptr,
	thread: ^vm.State,
	ref: i32,
	arguments: int,
	parallel: bool,
) {
	scheduler := cast(^TaskScheduler)ctx
	queue_task(
		scheduler,
		Scheduled_Task {
			thread = thread,
			thread_ref = ref,
			capabilities = vm.GetThreadSecurityCapabilities(thread),
			argument_count = i32(arguments),
			wake_frame = scheduler.frame,
			parallel = parallel,
		},
	)
}
schedule_instance_handle_wait :: proc(
	ctx: rawptr,
	L: ^vm.State,
	registry: ^datatypes.Registry,
	handle: datatypes.InstanceHandle,
	has_timeout: bool,
	timeout: f64,
) -> i32 {
	scheduler := cast(^TaskScheduler)ctx
	if scheduler == nil || scheduler.destroyed || L == nil {
		vm.PushNil(L)
		return 1
	}
	if !vm.IsYieldable(L) {
		return vm.RaiseError(L, "InstanceHandle:Wait requires a yieldable coroutine")
	}
	vm.PushCurrentThread(L)
	thread_ref := vm.RetainValue(L)
	vm.Pop(L)
	append(
		&scheduler.instance_waiters,
		Instance_Handle_Waiter {
			thread = L,
			thread_ref = thread_ref,
			capabilities = vm.GetThreadSecurityCapabilities(L),
			handle = handle,
			has_timeout = has_timeout,
			deadline = scheduler.elapsed + timeout,
			parallel = vm.ThreadIsParallel(L),
		},
	)
	return vm.YieldThread(L)
}

schedule_wait_for_child :: proc(
	ctx: rawptr,
	L: ^vm.State,
	parent: ^classes.Object,
	target: string,
	by_class: bool,
	has_timeout: bool,
	timeout: f64,
) -> i32 {
	scheduler := cast(^TaskScheduler)ctx
	if scheduler == nil || scheduler.destroyed || L == nil || parent == nil || parent.destroyed {
		vm.PushNil(L)
		return 1
	}
	if !vm.IsYieldable(L) {
		return vm.RaiseError(L, "WaitForChild must be called from a yieldable coroutine")
	}
	dt_reg := scheduler.signal_registry != nil ? scheduler.signal_registry.datatypes : nil
	parent_handle := datatypes.InstanceHandle_From_Object_Ptr(dt_reg, parent)
	if datatypes.InstanceHandle_IsEmpty(parent_handle) {
		vm.PushNil(L)
		return 1
	}
	vm.PushCurrentThread(L)
	thread_ref := vm.RetainValue(L)
	vm.Pop(L)
	append(
		&scheduler.child_waiters,
		Child_Waiter {
			thread = L,
			thread_ref = thread_ref,
			capabilities = vm.GetThreadSecurityCapabilities(L),
			parent_handle = parent_handle,
			target = strings.clone(target),
			by_class = by_class,
			has_timeout = has_timeout,
			deadline = scheduler.elapsed + timeout,
			parallel = vm.ThreadIsParallel(L),
		},
	)
	return vm.YieldThread(L)
}

reporting_signal_error: bool

report_signal_error :: proc(ctx: rawptr, message: string) {
	if reporting_signal_error {
		fmt.eprintln(message)
		return
	}
	reporting_signal_error = true
	defer reporting_signal_error = false
	scheduler := cast(^TaskScheduler)ctx
	log_service_report_runtime_error(&scheduler.service, message)
}

Install_Task_Library :: proc(scheduler: ^TaskScheduler, vm_state: ^vm.VM) {
	scheduler.L = vm_state.L
	scheduler.signal_registry.require_schedule_retry = schedule_require_retry
	scheduler.signal_registry.require_retry_ctx = scheduler
	scheduler.signal_registry.signal_registry.schedule_callback = schedule_signal_callback
	scheduler.signal_registry.signal_registry.schedule_ctx = scheduler
	scheduler.signal_registry.signal_registry.report_error = report_signal_error
	if scheduler.signal_registry.datatypes != nil {
		scheduler.signal_registry.datatypes.instance_handle_wait = schedule_instance_handle_wait
		scheduler.signal_registry.datatypes.instance_handle_wait_ctx = scheduler
	}
	scheduler.signal_registry.wait_for_child = schedule_wait_for_child
	scheduler.signal_registry.wait_for_child_ctx = scheduler
	vm.NewTable(vm_state.L, 0, 7)
	entries := [?]Task_Library_Entry {
		Task_Library_Entry{name = "spawn", callback = task_spawn},
		Task_Library_Entry{name = "defer", callback = task_defer},
		Task_Library_Entry{name = "delay", callback = task_delay},
		Task_Library_Entry{name = "wait", callback = task_wait},
		Task_Library_Entry{name = "cancel", callback = task_cancel},
		Task_Library_Entry{name = "synchronize", callback = task_synchronize},
		Task_Library_Entry{name = "desynchronize", callback = task_desynchronize},
	}
	for entry in entries {
		vm.PushLightUserdata(vm_state.L, scheduler)
		vm.PushFunction(vm_state.L, entry.name, entry.callback, 1)
		vm.SetField(vm_state.L, -2, entry.name)
	}
	vm.SetReadOnly(vm_state.L, -1)
	vm.SetGlobalFromStack(vm_state, "task")

	legacy := [?]Task_Library_Entry {
		{name = "wait", callback = task_wait},
		{name = "spawn", callback = task_spawn},
		{name = "delay", callback = task_delay},
	}
	for entry in legacy {
		vm.PushLightUserdata(vm_state.L, scheduler)
		vm.PushFunction(vm_state.L, entry.name, entry.callback, 1)
		vm.SetGlobal(vm_state.L, entry.name)
	}
}

Task_Scheduler_Step :: proc(scheduler: ^TaskScheduler, delta_time: f32) {
	if scheduler == nil || scheduler.destroyed || scheduler.L == nil {return}
	scheduler.elapsed += f64(max(delta_time, 0))

	if len(scheduler.instance_waiters) > 0 &&
	   scheduler.signal_registry != nil &&
	   scheduler.signal_registry.datatypes != nil {
		dt_reg := scheduler.signal_registry.datatypes
		ready_waiters: [dynamic]Scheduled_Task
		defer delete(ready_waiters)
		for i := len(scheduler.instance_waiters) - 1; i >= 0; i -= 1 {
			waiter := scheduler.instance_waiters[i]
			if vm.Debugger_IsPaused(waiter.thread) {
				continue
			}
			resolved := datatypes.InstanceHandle_Resolve(dt_reg, waiter.thread, waiter.handle)
			if resolved != nil && dt_reg.instance_handle_push_object != nil {
				dt_reg.instance_handle_push_object(waiter.thread, resolved)
				ordered_remove(&scheduler.instance_waiters, i)
				append(
					&ready_waiters,
					Scheduled_Task {
						thread = waiter.thread,
						thread_ref = waiter.thread_ref,
						capabilities = waiter.capabilities,
						argument_count = 1,
						parallel = waiter.parallel,
					},
				)
			} else if waiter.has_timeout && scheduler.elapsed >= waiter.deadline {
				vm.PushNil(waiter.thread)
				ordered_remove(&scheduler.instance_waiters, i)
				append(
					&ready_waiters,
					Scheduled_Task {
						thread = waiter.thread,
						thread_ref = waiter.thread_ref,
						capabilities = waiter.capabilities,
						argument_count = 1,
						parallel = waiter.parallel,
					},
				)
			}
		}
		for i := len(ready_waiters) - 1; i >= 0; i -= 1 {
			task_resume(scheduler, ready_waiters[i], scheduler.L)
		}
	}

	if len(scheduler.child_waiters) > 0 &&
	   scheduler.signal_registry != nil &&
	   scheduler.signal_registry.datatypes != nil {
		dt_reg := scheduler.signal_registry.datatypes
		ready_waiters: [dynamic]Scheduled_Task
		defer delete(ready_waiters)
		for i := len(scheduler.child_waiters) - 1; i >= 0; i -= 1 {
			waiter := scheduler.child_waiters[i]
			if vm.Debugger_IsPaused(waiter.thread) {
				continue
			}
			parent_raw := datatypes.InstanceHandle_Resolve(dt_reg, waiter.thread, waiter.parent_handle)
			if parent_raw == nil {
				vm.PushNil(waiter.thread)
				delete(waiter.target)
				ordered_remove(&scheduler.child_waiters, i)
				append(
					&ready_waiters,
					Scheduled_Task {
						thread = waiter.thread,
						thread_ref = waiter.thread_ref,
						capabilities = waiter.capabilities,
						argument_count = 1,
						parallel = waiter.parallel,
					},
				)
				continue
			}
			parent_obj := cast(^classes.Object)parent_raw
			child: ^classes.Object
			if waiter.by_class {
				child = classes.Find_First_Child_Of_Class(parent_obj, waiter.target)
			} else {
				child = classes.Find_First_Child(parent_obj, waiter.target)
			}
			if child != nil && classes.Object_Is_Accessible(waiter.thread, child) {
				classes.Push_Object(waiter.thread, child)
				delete(waiter.target)
				ordered_remove(&scheduler.child_waiters, i)
				append(
					&ready_waiters,
					Scheduled_Task {
						thread = waiter.thread,
						thread_ref = waiter.thread_ref,
						capabilities = waiter.capabilities,
						argument_count = 1,
						parallel = waiter.parallel,
					},
				)
			} else if waiter.has_timeout && scheduler.elapsed >= waiter.deadline {
				vm.PushNil(waiter.thread)
				delete(waiter.target)
				ordered_remove(&scheduler.child_waiters, i)
				append(
					&ready_waiters,
					Scheduled_Task {
						thread = waiter.thread,
						thread_ref = waiter.thread_ref,
						capabilities = waiter.capabilities,
						argument_count = 1,
						parallel = waiter.parallel,
					},
				)
			}
		}
		for i := len(ready_waiters) - 1; i >= 0; i -= 1 {
			task_resume(scheduler, ready_waiters[i], scheduler.L)
		}
	}

	current_frame := scheduler.frame
	scheduler.frame += 1
	if len(scheduler.tasks) == 0 || scheduler.elapsed < scheduler.next_wake_time {
		return
	}

	ready := scheduler.ready_scratch
	scheduler.ready_scratch = nil
	clear(&ready)
	pending_count := 0
	next_wake_time: f64
	for task, index in scheduler.tasks {
		if task.wake_time <= scheduler.elapsed &&
		   task.wake_frame <= current_frame &&
		   !vm.Debugger_IsPaused(task.thread) {
			append(&ready, task)
		} else {
			if pending_count == 0 || task.wake_time < next_wake_time {
				next_wake_time = task.wake_time
			}
			if pending_count != index {
				scheduler.tasks[pending_count] = task
			}
			pending_count += 1
		}
	}
	resize(&scheduler.tasks, pending_count)
	scheduler.next_wake_time = next_wake_time


	for task in ready {
		if !task.parallel {task_resume(scheduler, task, scheduler.L)}
	}

	parallel_count := 0
	for task in ready {if task.parallel {parallel_count += 1}}
	if parallel_count > 0 {
		phase := tracy.ZoneNC("Parallel Luau Phase", 0x56B6C2)
		tracy.ZoneValue(phase, u64(parallel_count))
		if model := scheduler.service.data_model; model != nil && model.registry != nil {
			physics := Find_Service(model.registry, "Physics")
			workspace := Find_Service(model.registry, "Workspace")
			if physics != nil &&
			   physics.object != nil &&
			   workspace != nil &&
			   workspace.object != nil {
				Physics_Synchronize(cast(^Physics)physics.object, workspace.object)
			}
		}
		parallel_tasks: [dynamic]Scheduled_Task
		for task in ready {
			if task.parallel {append(&parallel_tasks, task)}
		}
		defer delete(parallel_tasks)
		if len(parallel_tasks) > 0 && thread.IS_SUPPORTED {
			job := Parallel_Task_Job {
				scheduler = scheduler,
				tasks     = parallel_tasks[:],
			}
			worker := thread.create_and_start_with_data(&job, parallel_task_worker)
			if worker != nil {


				thread.destroy(worker)
			} else {
				for task in parallel_tasks {task_resume(scheduler, task, scheduler.L)}
			}
		} else {
			for task in parallel_tasks {task_resume(scheduler, task, scheduler.L)}
		}
	}

	clear(&ready)
	if cap(ready) > cap(scheduler.ready_scratch) {
		delete(scheduler.ready_scratch)
		scheduler.ready_scratch = ready
	} else {
		delete(ready)
	}
}

task_resume :: proc(scheduler: ^TaskScheduler, task: Scheduled_Task, from: ^vm.State) {
	tracy.ZoneNC("Scheduled Task Resume", 0xD19A66)
	actor := vm.ThreadActor(task.thread)
	if vm.CapabilitiesRevoked(task.capabilities) ||
	   (actor != 0 && !classes.Actor_Is_Alive(actor)) {
		classes.Require_Forget_Thread(scheduler.signal_registry, task.thread)
		vm.ReleaseValue(scheduler.L, task.thread_ref)
		return
	}
	vm.SetThreadSecurityCapabilities(task.thread, task.capabilities)
	vm.SetThreadActorPhase(task.thread, actor, task.parallel)
	argument_count := int(task.argument_count)
	if task.resume_with_elapsed {
		vm.PushNumber(task.thread, scheduler.elapsed - task.wait_started_at)
		argument_count = 1
	}
	finished, err, traceback := task_resume_profiled(task, from, argument_count, actor)
	if vm.Debugger_IsPaused(task.thread) {


		waiting := task
		waiting.argument_count = 0
		waiting.resume_with_elapsed = false
		waiting.wake_time = scheduler.elapsed
		waiting.wake_frame = scheduler.frame
		queue_task(scheduler, waiting)
		return
	}
	defer vm.ReleaseValue(scheduler.L, task.thread_ref)
	if finished || err != "" {
		classes.Require_Forget_Thread(scheduler.signal_registry, task.thread)
	}
	if err != "" {
		describe := task_scheduler_describe_thread(scheduler, task.thread)
		detail := err
		if len(traceback) > 0 {
			detail = traceback
		}
		if len(describe) > 0 {
			log_service_report_runtime_error(
				&scheduler.service,
				fmt.tprintf("Script error in %s:\n%s", describe, detail),
			)
		} else {
			log_service_report_runtime_error(
				&scheduler.service,
				fmt.tprintf("Scheduled task failed: %s", detail),
			)
		}
		delete(err)
		delete(traceback)
	}
}


task_resume_profiled :: proc(
	task: Scheduled_Task,
	from: ^vm.State,
	argument_count: int,
	actor_id: u64,
) -> (
	bool,
	string,
	string,
) {
	if task.parallel {
		zone := tracy.ZoneNC("Parallel Luau Actor", 0x56B6C2)
		when tracy.TRACY_ENABLE {
			name := classes.Actor_Profile_Name(actor_id)
			tracy.ZoneName(zone, fmt.tprintf("Parallel Actor #%d: %s", actor_id, name))
			tracy.ZoneValue(zone, actor_id)
		}
		finished, _, err, traceback := vm.ResumeThreadTraceback(task.thread, from, argument_count)
		return finished, err, traceback
	}
	finished, _, err, traceback := vm.ResumeThreadTraceback(task.thread, from, argument_count)
	return finished, err, traceback
}

Register_TaskScheduler_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&TaskScheduler_Class,
		task_scheduler_construct,
		task_scheduler_destroy,
		creatable = false,
		get = task_scheduler_get,
		namecall = task_scheduler_namecall,
	)
}
