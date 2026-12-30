package luau

import tracy "../util/odin-tracy"
import luauh "luauh"
import "core:sync"

// One run of a Script or LocalScript, from its start until it is destroyed, disabled or
// restarted. Every thread, event handler and binding that the script starts carries its run, so
// all of them stop with the script. Code that finished or failed doesn't end the run.
Script_Run :: struct {
	references: i32,
	ended:      bool,
	// The signals that hold a handler or a waiting thread of this run, with how many.
	signals:    map[rawptr]int,
}

ScriptRun_New :: proc() -> ^Script_Run {
	run := new(Script_Run, tracy.DefaultContext().allocator)
	run.references = 1
	return run
}

ScriptRun_Retain :: proc(run: ^Script_Run) -> ^Script_Run {
	if run != nil {sync.atomic_add(&run.references, 1)}
	return run
}

ScriptRun_Release :: proc(run: ^Script_Run) {
	if run == nil || sync.atomic_sub(&run.references, 1) != 1 {return}
	delete(run.signals)
	free(run, tracy.DefaultContext().allocator)
}

ScriptRun_Ended :: proc(run: ^Script_Run) -> bool {
	return run != nil && run.ended
}

ThreadScriptRun :: proc(L: ^State) -> ^Script_Run {
	if ctx := thread_security_context(L); ctx != nil {return ctx.script_run}
	return nil
}

SetThreadScriptRun :: proc(L: ^State, run: ^Script_Run) {
	if L == nil {return}
	ctx := thread_security_context(L)
	if ctx == nil {
		if run == nil {return}
		ctx = new(Thread_Execution_Context, tracy.DefaultContext().allocator)
		luauh.lua_setthreaddata(L, ctx)
	}
	if ctx.script_run == run {return}
	previous := ctx.script_run
	ctx.script_run = ScriptRun_Retain(run)
	ScriptRun_Release(previous)
}
