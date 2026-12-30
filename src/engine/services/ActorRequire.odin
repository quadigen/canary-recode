package services

import classes "../classes"
import datatypes "../datatypes"
import tracy "../util/odin-tracy"
import vm "../vm"
import luauh "../vm/luauh"
import "core:fmt"
import "core:strings"

// A module runs once in every Actor that requires it, and each Actor keeps its own result.
Actor_Module :: struct {
	state:    classes.Script_Module_State,
	revision: u64,
	ref:      i32,
	loader:   ^vm.State,
	run:      ^vm.Script_Run,
	waiting:  [dynamic]Actor_Module_Waiter,
}

Actor_Module_Waiter :: struct {
	thread:     ^vm.State,
	thread_ref: i32,
}

actor_calling_script :: proc(L: ^vm.State) -> ^classes.Object {
	info: luauh.lua_Debug
	if luauh.lua_getinfo(L, 1, "f", &info) == 0 {return nil}
	defer vm.Pop(L, 3)
	luauh.lua_getfenv(L, -1)
	if !vm.IsTable(L, -1) {
		vm.PushNil(L)
		return nil
	}
	_ = luauh.lua_rawgetfield(L, -1, "script")
	return classes.object_from_argument(L, vm.StackTop(L))
}

actor_resolve_module_path :: proc(
	L: ^vm.State,
	registry: ^classes.Registry,
	path: string,
) -> (
	module: ^classes.Object,
	is_instance_path: bool,
) {
	switch {
	case strings.has_prefix(path, "./"), strings.has_prefix(path, "../"):
		if caller := actor_calling_script(L); caller != nil {
			return classes.require_walk_children(caller.parent, path, relative = true), true
		}
	case strings.has_prefix(path, "@self/"):
		if caller := actor_calling_script(L); caller != nil {
			module = classes.require_walk_children(caller, path[len("@self/"):])
			return module, module != nil
		}
	case strings.has_prefix(path, "@game/"):
		if registry.data_model != nil {
			root := cast(^classes.Object)registry.data_model
			module = classes.require_walk_children(root, path[len("@game/"):])
			return module, module != nil
		}
	}
	return nil, false
}

actor_require :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	if vm.ThreadIsParallel(L) {
		return vm.RaiseError(L, "require must be called in the serial phase")
	}
	actor := actor_of(L)
	registry := actor.runtime.services.classes
	if path, is_string := vm.ToString(L, 1); is_string {
		module, is_instance_path := actor_resolve_module_path(L, registry, path)
		if !is_instance_path {return actor_require_package(L, actor, path)}
		if module == nil {
			return vm.RaiseError(
				L,
				fmt.tprintf(
					"cannot resolve module %q relative to %s",
					path,
					classes.Get_Full_Name(actor_calling_script(L)),
				),
			)
		}
		luauh.lua_settop(L, 0)
		classes.Push_Object(L, module)
	}
	return actor_require_instance(L, actor, registry)
}

// Packages of the engine live in the main VM. The Actor gets a copy whose functions call there.
actor_require_package :: proc(L: ^vm.State, actor: ^Actor_VM, path: string) -> i32 {
	if ref, ok := actor.packages[path]; ok {
		vm.PushRegistryReference(L, ref)
		return 1
	}
	path := strings.clone(path)
	call := acquire_call(actor, L, true)
	_ = vm.GetGlobal(call.thread, "require")
	vm.PushString(call.thread, path)
	_ = run_call(call, L, false)
	if call.failed {
		delete(path)
		return raise_from(L, call)
	}
	err := copy_values(actor, call.thread, L, 1, 1, false)
	release_call(call)
	if err != "" {
		delete(path)
		return vm.RaiseError(L, err)
	}
	actor.packages[path] = vm.RetainValue(L)
	return 1
}

actor_module_is_cyclic :: proc(actor: ^Actor_VM, module: ^Actor_Module, L: ^vm.State) -> bool {
	current := module
	for _ in 0 ..< 1024 {
		if current == nil {return false}
		if current.loader == L {return true}
		current = actor.module_waits[current.loader]
	}
	return true
}

actor_require_instance :: proc(
	L: ^vm.State,
	actor: ^Actor_VM,
	registry: ^classes.Registry,
) -> i32 {
	object := classes.object_from_argument(L, 1)
	if object == nil {
		return vm.RaiseError(L, "require expects a ModuleScript, got a non-Instance value")
	}
	if !classes.Script_Is_Script(object) {
		return vm.RaiseError(
			L,
			fmt.tprintf(
				"require expects a ModuleScript, got %s (%s)",
				classes.Get_Class_Name(object),
				classes.Get_Full_Name(object),
			),
		)
	}
	common := classes.Script_Common_Of(object)
	if object.destroyed || common == nil {
		return vm.RaiseError(L, "require: the script has been destroyed")
	}
	if common.language != "" {
		return vm.RaiseError(
			L,
			fmt.tprintf("require: %s modules can't be used inside an Actor", common.language),
		)
	}
	if !classes.Script_Require_Context_Of(object, registry.mode) {
		return vm.RaiseError(
			L,
			fmt.tprintf(
				"require: %s cannot be required from %s",
				classes.Get_Full_Name(object),
				registry.mode == .Server ? "a server runtime" : "a client runtime",
			),
		)
	}

	module := actor.modules[object.unique_id]
	if module == nil {
		module = new(Actor_Module)
		actor.modules[object.unique_id] = module
	}
	if module.state == .Loaded && module.revision != common.source_revision {
		vm.ReleaseValue(L, module.ref)
		module.state = .Unloaded
	}
	switch module.state {
	case .Loaded:
		vm.PushRegistryReference(L, module.ref)
		return 1
	case .Loading:
		if actor_module_is_cyclic(actor, module, L) {
			return vm.RaiseError(
				L,
				fmt.tprintf(
					"cyclic require detected while loading %s",
					classes.Get_Full_Name(object),
				),
			)
		}
		if !vm.IsYieldable(L) {
			return vm.RaiseError(L, "require cannot wait for a loading module on this thread")
		}
		vm.PushCurrentThread(L)
		append(&module.waiting, Actor_Module_Waiter{L, vm.RetainValue(L)})
		vm.Pop(L)
		actor.module_waits[L] = module
		return vm.YieldThread(L)
	case .Unloaded:
	}

	luauh.lua_settop(L, 1)
	vm.PushLightUserdata(L, module)
	module.state = .Loading
	module.loader = L
	module.revision = common.source_revision
	actor.state.compile_options = actor.runtime.main.compile_options
	ok, err := classes.Script_Common_Load(
		&actor.state,
		L,
		common,
		classes.Get_Full_Name(object),
	)
	if !ok {
		module.state = .Unloaded
		return vm.RaiseOwnedError(L, &err)
	}
	if !classes.Script_Apply_Environment(L, object, registry.data_model) {
		module.state = .Unloaded
		return vm.RaiseError(L, "require: failed to create the ModuleScript environment")
	}
	classes.Script_Run_Leave(L, &module.run, actor.module_run)
	return vm.CallYieldableProtected(L, 0, vm.MULTIPLE_RESULTS)
}

actor_require_finished :: proc "c" (L: ^vm.State, status: i32) -> i32 {
	context = tracy.DefaultContext()
	actor := actor_of(L)
	if module, waited := actor.module_waits[L]; waited {
		delete_key(&actor.module_waits, L)
		if status != 0 {return vm.Reraise(L)}
		if module.state != .Loaded {
			return vm.RaiseError(L, "required module failed or was removed while loading")
		}
		vm.PushRegistryReference(L, module.ref)
		return 1
	}
	module := cast(^Actor_Module)luauh.lua_tolightuserdata(L, 2)
	if module == nil {
		if status != 0 {return vm.Reraise(L)}
		return i32(vm.StackTop(L) - 1)
	}
	loaded := status == 0 && vm.StackTop(L) == 3
	classes.Script_Run_Return(L, &module.run)
	module.loader = nil
	module.state = loaded ? .Loaded : .Unloaded
	if loaded {module.ref = vm.RetainValue(L)}
	// Raising an error leaves this proc at once, so the waiting threads come first.
	actor_wake_module_waiters(actor, module)
	if loaded {return classes.Script_Run_Ended_Return(L)}
	if status != 0 {return vm.Reraise(L)}
	object := classes.object_from_argument(L, 1)
	return vm.RaiseError(
		L,
		fmt.tprintf(
			"%s: %s",
			classes.REQUIRE_RESULT_COUNT_ERROR,
			object != nil ? classes.Get_Full_Name(object) : "",
		),
	)
}

actor_wake_module_waiters :: proc(actor: ^Actor_VM, module: ^Actor_Module) {
	scheduler := actor.runtime.scheduler
	for waiter in module.waiting {
		queue_task(
			scheduler,
			Scheduled_Task {
				thread = waiter.thread,
				thread_ref = waiter.thread_ref,
				capabilities = vm.GetThreadSecurityCapabilities(waiter.thread),
				wake_frame = scheduler.frame,
			},
		)
	}
	clear(&module.waiting)
}

// A cancelled thread must not be woken, and a module that it was loading has to load again.
actor_forget_module_thread :: proc(actor: ^Actor_VM, thread: ^vm.State) -> bool {
	forgotten := false
	if module, waited := actor.module_waits[thread]; waited {
		delete_key(&actor.module_waits, thread)
		for waiter, index in module.waiting {
			if waiter.thread != thread {continue}
			vm.ReleaseThread(thread, waiter.thread_ref)
			ordered_remove(&module.waiting, index)
			forgotten = true
			break
		}
	}
	for _, module in actor.modules {
		if module.state != .Loading || module.loader != thread {continue}
		module.loader = nil
		module.state = .Unloaded
		actor_wake_module_waiters(actor, module)
	}
	return forgotten
}
