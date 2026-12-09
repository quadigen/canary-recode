package luau

import tracy "../util/odin-tracy"
import "core:strings"
import luauh "luauh"

Thread_Security_Capabilities :: struct {
	bits_low:  u64,
	bits_high: u64,
}

Security_Requirement :: struct {
	capabilities: Thread_Security_Capabilities,
}

THREAD_SECURITY_NONE :: Thread_Security_Capabilities{}
THREAD_SECURITY_ALL :: Thread_Security_Capabilities{~u64(0), ~u64(0)}
SECURITY_REQUIREMENT_NONE :: Security_Requirement{}

SecurityRequirementFromCapabilities :: proc(
	capabilities: Thread_Security_Capabilities,
) -> Security_Requirement {
	return Security_Requirement{capabilities = capabilities}
}

SecurityRequirementFromValue :: proc(capability: i64) -> Security_Requirement {
	result := SECURITY_REQUIREMENT_NONE
	if capability < 0 || capability > 127 {

		return Security_Requirement{capabilities = THREAD_SECURITY_ALL}
	}
	if capability < 64 {
		result.capabilities.bits_low = u64(1) << u64(capability)
	} else {
		result.capabilities.bits_high = u64(1) << u64(capability - 64)
	}
	return result
}

SecurityRequirementIsNone :: proc(requirement: Security_Requirement) -> bool {
	return requirement.capabilities.bits_low == 0 && requirement.capabilities.bits_high == 0
}

ThreadSecurityAddCapability :: proc(
	capabilities: Thread_Security_Capabilities,
	capability: i64,
) -> Thread_Security_Capabilities {
	result := capabilities
	if capability < 0 || capability > 127 {
		return result
	}
	if capability < 64 {
		result.bits_low |= u64(1) << u64(capability)
	} else {
		result.bits_high |= u64(1) << u64(capability - 64)
	}
	return result
}

ThreadHasSecurityCapabilities :: proc(L: ^State, required: Thread_Security_Capabilities) -> bool {
	current := GetThreadSecurityCapabilities(L)
	return(
		current.bits_low & required.bits_low == required.bits_low &&
		current.bits_high & required.bits_high == required.bits_high \
	)
}

ThreadMeetsSecurityRequirement :: proc(L: ^State, requirement: Security_Requirement) -> bool {
	return ThreadHasSecurityCapabilities(L, requirement.capabilities)
}


Thread_Execution_Context :: struct {
	capabilities: Thread_Security_Capabilities,
	actor_id:     u64,
	parallel:     bool,
	plugin_id:    string,
}

thread_security_context :: proc(L: ^State) -> ^Thread_Execution_Context {
	if L == nil {
		return nil
	}
	return cast(^Thread_Execution_Context)luauh.lua_getthreaddata(L)
}

GetThreadSecurityCapabilities :: proc(L: ^State) -> Thread_Security_Capabilities {
	security := thread_security_context(L)
	if security == nil {
		return THREAD_SECURITY_NONE
	}
	return security.capabilities
}

SetThreadSecurityCapabilities :: proc(L: ^State, capabilities: Thread_Security_Capabilities) {
	if L == nil {
		return
	}

	security := thread_security_context(L)
	if security == nil {


		if capabilities.bits_low == 0 && capabilities.bits_high == 0 {
			return
		}


		ctx := tracy.DefaultContext()
		security = new(Thread_Execution_Context, ctx.allocator)
		luauh.lua_setthreaddata(L, security)
	}
	security.capabilities = capabilities
}

ThreadHasSecurityCapability :: proc(L: ^State, capability: i64) -> bool {
	if capability < 0 || capability > 127 {
		return false
	}

	capabilities := GetThreadSecurityCapabilities(L)
	if capability < 64 {
		return capabilities.bits_low & (u64(1) << u64(capability)) != 0
	}
	return capabilities.bits_high & (u64(1) << u64(capability - 64)) != 0
}

ThreadPluginContext :: proc(L: ^State) -> string {
	if ctx := thread_security_context(L); ctx != nil {return ctx.plugin_id}
	return ""
}

SetThreadPluginContext :: proc(L: ^State, plugin_id: string) {
	if L == nil {return}
	ctx := thread_security_context(L)
	if ctx == nil {
		if plugin_id == "" {return}
		ctx = new(Thread_Execution_Context, tracy.DefaultContext().allocator)
		luauh.lua_setthreaddata(L, ctx)
	}
	delete(ctx.plugin_id)
	ctx.plugin_id = strings.clone(plugin_id)
}

ThreadActor :: proc(L: ^State) -> u64 {
	if ctx := thread_security_context(L); ctx != nil {return ctx.actor_id}
	return 0
}

ThreadIsParallel :: proc(L: ^State) -> bool {
	if ctx := thread_security_context(L); ctx != nil {return ctx.parallel}
	return false
}

SetThreadActorPhase :: proc(L: ^State, actor_id: u64, parallel: bool) {
	if L == nil {return}
	ctx := thread_security_context(L)
	if ctx == nil {
		if actor_id == 0 && !parallel {return}
		ctx = new(Thread_Execution_Context, tracy.DefaultContext().allocator)
		luauh.lua_setthreaddata(L, ctx)
	}
	ctx.actor_id = actor_id
	ctx.parallel = parallel && actor_id != 0
}

thread_security_userthread :: proc "c" (parent, thread: ^State) {
	context = tracy.DefaultContext()
	if thread == nil {
		return
	}

	if parent == nil {
		security := thread_security_context(thread)
		if security != nil {
			luauh.lua_setthreaddata(thread, nil)
			delete(security.plugin_id)
			free(security, tracy.DefaultContext().allocator)
		}
		return
	}

	SetThreadSecurityCapabilities(thread, GetThreadSecurityCapabilities(parent))
	SetThreadActorPhase(thread, ThreadActor(parent), ThreadIsParallel(parent))
	SetThreadPluginContext(thread, ThreadPluginContext(parent))
}

InitializeThreadSecurity :: proc(L: ^State) {
	if L == nil {
		return
	}
	luauh.lua_setuserthreadcallback(L, thread_security_userthread)
	SetThreadSecurityCapabilities(L, THREAD_SECURITY_NONE)
}

ShutdownThreadSecurity :: proc(L: ^State) {
	if L == nil {
		return
	}
	security := thread_security_context(L)
	if security != nil {
		luauh.lua_setthreaddata(L, nil)
		delete(security.plugin_id)
		free(security, tracy.DefaultContext().allocator)
	}
}

RunWithSecurityCapabilities :: proc(
	vm: ^VM,
	source: string,
	capabilities: Thread_Security_Capabilities,
	chunk_name: string = "Kinemium",
) -> (
	ok: bool,
	err: string,
) {
	assert_open(vm)
	previous := GetThreadSecurityCapabilities(vm.L)
	SetThreadSecurityCapabilities(vm.L, capabilities)
	defer SetThreadSecurityCapabilities(vm.L, previous)
	return Run(vm, source, chunk_name)
}

RunInternal :: proc(
	vm: ^VM,
	source: string,
	chunk_name: string = "KinemiumInternal",
) -> (
	ok: bool,
	err: string,
) {
	return RunWithSecurityCapabilities(vm, source, THREAD_SECURITY_ALL, chunk_name)
}
