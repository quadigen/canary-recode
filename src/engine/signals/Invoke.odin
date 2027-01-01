package signals

import tracy "../util/odin-tracy"
import vm "../vm"

Invoke_Done :: proc(ctx: rawptr, L: ^vm.State, first, count: int, err: string)

Invoke_Record :: struct {
	done: Invoke_Done,
	ctx:  rawptr,
}

invoke_entry :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	return vm.CallYieldableProtected(L, vm.StackTop(L) - 1, vm.MULTIPLE_RESULTS)
}

invoke_finished :: proc "c" (L: ^vm.State, status: i32) -> i32 {
	context = tracy.DefaultContext()
	record := cast(^Invoke_Record)vm.UpvaluePointer(L)
	if status == 0 {
		record.done(record.ctx, L, 1, vm.StackTop(L), "")
	} else {
		err := vm.StackError(L)
		record.done(record.ctx, L, 1, 0, err if err != "" else "handler failed")
		delete(err)
	}
	free(record)
	return 0
}

Invoke_Handler :: proc(
	L: ^vm.State,
	handler_ref: i32,
	capabilities: vm.Thread_Security_Capabilities,
	first_argument, argument_count: int,
	done: Invoke_Done,
	ctx: rawptr,
) -> bool {
	if !vm.CheckStack(L, 4) {return false}
	thread := vm.NewThread(L)
	if thread == nil || !vm.CheckStack(thread, argument_count + 4) {return false}
	vm.SetThreadSecurityCapabilities(thread, capabilities)
	record := new(Invoke_Record)
	record^ = {done, ctx}
	vm.PushLightUserdata(thread, record)
	vm.PushFunctionWithContinuation(thread, "invoke", invoke_entry, invoke_finished, 1)
	vm.PushRegistryReference(thread, handler_ref)
	for offset in 0 ..< argument_count {
		vm.CopyValueToThread(L, thread, first_argument + offset)
	}
	_, _, err := vm.ResumeThread(thread, L, argument_count + 1)
	delete(err)
	return true
}

Invoke_Wait :: struct {
	registry:   ^Registry,
	caller:     ^vm.State,
	caller_ref: i32,
	waiting:    bool,
	abandoned:  bool,
	completed:  bool,
	raise:      bool,
	failed:     bool,
	count:      int,
}

invoke_wait_done :: proc(ctx: rawptr, L: ^vm.State, first, count: int, err: string) {
	wait := cast(^Invoke_Wait)ctx
	if wait.abandoned {
		free(wait)
		return
	}
	wait.completed = true
	wait.failed = err != ""
	wait.count = 0
	if !wait.waiting ||
	   vm.ThreadStatus(vm.MainThread(wait.caller), wait.caller) == .Suspended {
		if !vm.CheckStack(wait.caller, count + 2) {
			wait.failed = true
			vm.PushNil(wait.caller)
			vm.PushString(wait.caller, "handler returned too many values")
			wait.count = 2
		} else if wait.failed {
			if !wait.raise {vm.PushNil(wait.caller)}
			vm.PushString(wait.caller, err)
			wait.count = 1 if wait.raise else 2
		} else {
			for offset in 0 ..< count {vm.CopyValueToThread(L, wait.caller, first + offset)}
			wait.count = count
		}
	}
	if !wait.waiting {return}
	if wait.registry != nil && wait.registry.resume_later != nil {
		wait.registry.resume_later(
			wait.registry.schedule_ctx,
			wait.caller,
			wait.caller_ref,
			wait.count,
			wait.failed && wait.raise,
		)
	} else {
		vm.ReleaseThread(wait.caller, wait.caller_ref)
	}
	free(wait)
}

Invoke_And_Wait :: proc(
	registry: ^Registry,
	L: ^vm.State,
	handler_ref: i32,
	capabilities: vm.Thread_Security_Capabilities,
	first_argument, argument_count: int,
	raise: bool,
) -> i32 {
	wait := new(Invoke_Wait)
	wait^ = {registry = registry, caller = L, raise = raise}
	top := vm.StackTop(L)
	if !Invoke_Handler(
		L,
		handler_ref,
		capabilities,
		first_argument,
		argument_count,
		invoke_wait_done,
		wait,
	) {
		free(wait)
		return vm.RaiseError(L, "the handler could not be started")
	}
	if wait.completed {
		count, failed := wait.count, wait.failed && raise
		free(wait)
		if failed {return vm.Reraise(L)}
		return i32(count)
	}
	vm.SetStackTop(L, top)
	if !vm.IsYieldable(L) {
		wait.abandoned = true
		return vm.RaiseError(L, "the handler waits, but it was called by code that cannot wait")
	}
	vm.PushCurrentThread(L)
	wait.caller_ref = vm.RetainValue(L)
	vm.Pop(L)
	wait.waiting = true
	return vm.YieldThread(L)
}
