package classes

import "core:fmt"
import "core:strings"

import vm "../vm"

Script_Execution_State :: enum {
	NotStarted,
	Started,
	Stopped,
	Errored,
}

Script_Module_State :: enum {
	Unloaded,
	Loading,
	Loaded,
}

Script_Common :: struct {
	source:                string,
	bytecode:              []u8,
	source_revision:       u64,
	module_state:          Script_Module_State,
	module_ref:            i32,
	require_frame_stack:   ^Require_Frame_Stack,
	execution_state:       Script_Execution_State,
	enabled:               bool,
	run_as_plugin:         bool,
	plugin_security:       bool,
	plugin_id:             string,
	plugin_name:           string,
	security_capabilities: vm.Thread_Security_Capabilities,
	restart_requested:     bool,
	thread:                ^vm.State,
	thread_ref:            i32,
	script_run:            ^vm.Script_Run,
	// The run that requires this module, put aside while the module loads.
	loader_run:            ^vm.Script_Run,
	language:              string,
	language_active:       ^Script_Language,
	language_script:       u64,
	language_object:       ^Object,
	remote_source:         bool,
}

Script_Kind :: enum {
	Script,
	LocalScript,
	ModuleScript,
}

Script_Kind_Of :: proc(object: ^Object) -> (Script_Kind, bool) {
	if object == nil {
		return {}, false
	}
	switch {
	case Is_A(object, "Script"):
		return .Script, true
	case Is_A(object, "LocalScript"):
		return .LocalScript, true
	case Is_A(object, "ModuleScript"):
		return .ModuleScript, true
	}
	return {}, false
}

Script_Runs_On_Client :: proc(object: ^Object, kind: Script_Kind) -> bool {
	return(
		kind == .LocalScript ||
		(kind == .Script && (cast(^Script)object).run_context == .Client) \
	)
}

Script_Is_Script :: proc(object: ^Object) -> bool {
	_, ok := Script_Kind_Of(object)
	return ok
}

Script_Common_Of :: proc(object: ^Object) -> ^Script_Common {
	if object == nil {
		return nil
	}
	switch {
	case Is_A(object, "Script"):
		return &(cast(^Script)object).common
	case Is_A(object, "LocalScript"):
		return &(cast(^LocalScript)object).common
	case Is_A(object, "ModuleScript"):
		return &(cast(^ModuleScript)object).common
	}
	return nil
}

Script_Describe :: proc(object: ^Object) -> string {
	if object == nil {
		return "Script"
	}
	return fmt.aprintf("%s (%s)", Get_Class_Name(object), Get_Full_Name(object))
}

script_vm_state :: proc(registry: ^Registry) -> ^vm.State {
	if registry == nil || registry.vm_state == nil {
		return nil
	}
	return registry.vm_state.L
}

Script_Release_Module :: proc(L: ^vm.State, common: ^Script_Common) {
	if common == nil {
		return
	}
	module_ref := common.module_ref
	common.module_ref = -1
	common.module_state = .Unloaded
	Script_Language_Stop(common)
	if L != nil {
		vm.ReleaseValue(L, module_ref)
	}
}

Script_Release_Thread :: proc(L: ^vm.State, common: ^Script_Common) {
	if common == nil {
		return
	}
	Script_Language_Stop(common)
	thread := common.thread
	common.thread = nil
	thread_ref := common.thread_ref
	common.thread_ref = -1
	if L != nil {
		vm.ReleaseThread(thread, thread_ref)
	}
}

// Handlers and threads that a module starts while it loads belong to the module and not to the
// script that required it first, so the thread leaves its run until the module is loaded.
Script_Run_Leave :: proc(
	L: ^vm.State,
	held: ^^vm.Script_Run,
	module_run: ^vm.Script_Run = nil,
) {
	vm.ScriptRun_Release(held^)
	held^ = vm.ScriptRun_Retain(vm.ThreadScriptRun(L))
	vm.SetThreadScriptRun(L, module_run)
}

Script_Run_Return :: proc(L: ^vm.State, held: ^^vm.Script_Run) {
	vm.SetThreadScriptRun(L, held^)
	vm.ScriptRun_Release(held^)
	held^ = nil
}

// Hands the loaded module to the code that required it. If that script stopped in the meantime,
// its thread goes to sleep for good instead of running on.
Script_Run_Ended_Return :: proc(L: ^vm.State) -> i32 {
	if vm.ScriptRun_Ended(vm.ThreadScriptRun(L)) {return vm.YieldThread(L)}
	return 1
}

Script_Release_Runs :: proc(common: ^Script_Common) {
	vm.ScriptRun_Release(common.script_run)
	vm.ScriptRun_Release(common.loader_run)
	common.script_run, common.loader_run = nil, nil
}

Script_Reset :: proc(L: ^vm.State, common: ^Script_Common) {
	if common == nil {
		return
	}
	Script_Release_Module(L, common)
	Script_Release_Thread(L, common)
	common.execution_state = .NotStarted
}

Script_Common_Set_Source :: proc(L: ^vm.State, common: ^Script_Common, source: string) {
	if common == nil {
		return
	}
	if common.source == source && len(common.bytecode) == 0 {
		common.remote_source = false
		return
	}
	common.remote_source = false
	if language := common.language_active; language != nil {
		if object := common.language_object; object != nil {
			delete(common.source)
			common.source = strings.clone(source)
			common.source_revision += 1
			if language->reload(common.language_script, object) {return}
			Script_Reset(L, common)
			return
		}
	}
	Script_Reset(L, common)
	delete(common.source)
	delete(common.bytecode)
	common.bytecode = nil
	common.source = strings.clone(source)
	common.source_revision += 1
}

Script_Common_Set_Bytecode :: proc(
	L: ^vm.State,
	common: ^Script_Common,
	bytecode: []u8,
	bump_revision := true,
) {
	if common == nil {
		return
	}
	Script_Reset(L, common)
	delete(common.source)
	delete(common.bytecode)
	common.source = ""
	common.bytecode = make([]u8, len(bytecode))
	copy(common.bytecode, bytecode)
	if bump_revision {
		common.source_revision += 1
	}
}

Script_Common_Has_Code :: proc(common: ^Script_Common) -> bool {
	return common != nil && (len(common.source) > 0 || len(common.bytecode) > 0)
}

Script_Common_Clear_Code :: proc(L: ^vm.State, common: ^Script_Common) {
	if common == nil {
		return
	}
	Script_Reset(L, common)
	delete(common.source)
	delete(common.bytecode)
	common.source = ""
	common.bytecode = nil
	common.source_revision += 1
}

Script_Common_Load :: proc(
	vm_state: ^vm.VM,
	L: ^vm.State,
	common: ^Script_Common,
	chunk_name: string,
) -> (
	ok: bool,
	err: string,
) {
	if vm_state == nil || L == nil || common == nil {
		return false, strings.clone("the script runtime is unavailable")
	}
	if len(common.bytecode) > 0 {
		return vm.LoadBytecode(vm_state, L, common.bytecode, chunk_name)
	}
	return vm.LoadSource(vm_state, L, common.source, chunk_name)
}

Script_Common_Set_Plugin_Context :: proc(common: ^Script_Common, plugin_id, plugin_name: string) {
	if common == nil {return}
	delete(common.plugin_id)
	delete(common.plugin_name)
	common.plugin_id = strings.clone(plugin_id)
	common.plugin_name = strings.clone(plugin_name)
	common.run_as_plugin = plugin_id != ""
	common.plugin_security = plugin_id != ""
}

Script_Common_Copy_Plugin_Context :: proc(destination, source: ^Script_Common) {
	if destination == nil || source == nil {return}
	Script_Common_Set_Plugin_Context(destination, source.plugin_id, source.plugin_name)
	destination.run_as_plugin = source.run_as_plugin
	destination.plugin_security = source.plugin_security
	destination.security_capabilities = source.security_capabilities
}

Script_Common_Clear_Plugin_Context :: proc(common: ^Script_Common) {
	if common == nil {return}
	delete(common.plugin_id)
	delete(common.plugin_name)
	common.plugin_id = ""
	common.plugin_name = ""
}

Script_Common_Set_Enabled :: proc(common: ^Script_Common, enabled: bool) -> bool {
	if common == nil {
		return false
	}
	restart := enabled && !common.enabled
	common.enabled = enabled
	if restart {
		common.restart_requested = true
	}
	return restart
}

Script_Plugin_Provider: proc(data_model: rawptr) -> ^Object

Script_Apply_Environment :: proc(
	L: ^vm.State,
	object: ^Object,
	data_model: rawptr = nil,
) -> bool {
	if L == nil || object == nil {
		return false
	}

	vm.NewTable(L, 0, 2)

	Push_Object(L, object)
	vm.SetField(L, -2, "script")

	if common := Script_Common_Of(object);
	   common != nil &&
	   common.plugin_security &&
	   data_model != nil &&
	   Script_Plugin_Provider != nil {
		if plugin := Script_Plugin_Provider(data_model); plugin != nil {
			Push_Object(L, plugin)
			vm.SetField(L, -2, "plugin")
		}
	}

	vm.NewTable(L, 0, 2)
	vm.PushGlobals(L)
	vm.SetField(L, -2, "__index")
	vm.PushBoolean(L, false)
	vm.SetField(L, -2, "__metatable")
	vm.SetReadonly(L, -1, true)

	if !vm.SetMetatable(L, -2) {
		vm.Pop(L)
		return false
	}
	// Lets the script use builtin fastcalls. Imports were resolved against the
	// thread environment this one falls back to; `script` is compiled as a
	// mutable global, so script.Parent and friends are always looked up live.
	vm.SetSafeEnvironment(L, -1, true)

	// The script environment inherits the explicit shared user _G from
	// its protected parent thread environment. It must not expose the thread
	// environment itself through the _G key.
	return vm.SetFunctionEnvironment(L, -2)
}
