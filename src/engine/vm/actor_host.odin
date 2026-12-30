package luau

import tracy "../util/odin-tracy"
import luauh "luauh"

// Every Actor runs its scripts in a Luau VM of its own, so several of them can run at the same
// time. The main VM owns the handles of the instances, so code that pushes one asks the host of
// the VM that it pushes into first.
Actor_Host :: struct {
	push_object:         proc(host: ^Actor_Host, L: ^State, object: rawptr),
	// Pushes a copy of a value that the main VM keeps under a reference.
	push_reference:      proc(host: ^Actor_Host, L: ^State, reference: i32),
	method:              CFunction,
	method_continuation: luauh.lua_Continuation,
}

MainThread :: proc(L: ^State) -> ^State {
	if L == nil {return nil}
	return luauh.lua_mainthread(L)
}

ActorHost :: proc(L: ^State) -> ^Actor_Host {
	if ctx := thread_security_context(L); ctx != nil {return ctx.host}
	return nil
}

SetActorHost :: proc(L: ^State, host: ^Actor_Host) {
	if L == nil {return}
	ctx := thread_security_context(L)
	if ctx == nil {
		if host == nil {return}
		ctx = new(Thread_Execution_Context, tracy.DefaultContext().allocator)
		luauh.lua_setthreaddata(L, ctx)
	}
	ctx.host = host
}

// A call that crosses from one VM into another is remembered on the coroutine that serves it.
ThreadCrossCall :: proc(L: ^State) -> rawptr {
	if ctx := thread_security_context(L); ctx != nil {return ctx.cross_call}
	return nil
}

SetThreadCrossCall :: proc(L: ^State, call: rawptr) {
	ctx := thread_security_context(L)
	if ctx == nil {
		if call == nil {return}
		ctx = new(Thread_Execution_Context, tracy.DefaultContext().allocator)
		luauh.lua_setthreaddata(L, ctx)
	}
	ctx.cross_call = call
}

// Runs when a coroutine that still serves a call is collected, which means nothing will finish it.
Cross_Call_Abandoned: proc(call: rawptr)
