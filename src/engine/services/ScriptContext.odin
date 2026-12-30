package services
// wire:service

import "core:fmt"
import "core:time"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import profiling "../profiling"
import signals "../signals"
import target "../target"
import tracy "../util/odin-tracy"
import vm "../vm"

ScriptContext_Class := classes.Class_Info {
	name   = "ScriptContext",
	parent = &Service_Class,
}

Debug_Remote_Pending :: struct {
	sequence: u32,
	deadline: time.Tick,
}

Script_Debug_Source_Thread :: struct {
	thread:    ^vm.State,
	reference: i32,
}

Script_Thread :: struct {
	object:      ^classes.Object,
	thread:      ^vm.State,
	description: string,
}

ScriptContext :: struct {
	using service:            Service,
	vm_state:                 ^vm.VM,
	object_registry:          ^classes.Registry,
	threads:                  [dynamic]Script_Thread,
	thread_descriptions:      map[^vm.State]string,
	thread_objects:           map[^classes.Object]bool,
	debug_source_threads:     [dynamic]Script_Debug_Source_Thread,
	singleplayer_script_mode: enums.SingleplayerScriptMode,
	debugger_options_saved:   bool,
	debugger_saved_options:   vm.Compile_Options,
	debug_bootstrap_dir:      string,
	debug_remote_sequence:    u32,
	debug_remote_pending:     [2]Debug_Remote_Pending,
}


ScriptContext_Runs_Server_Scripts :: proc(script_context: ^ScriptContext) -> bool {
	if script_context == nil {
		return true
	}
	mode := script_context.singleplayer_script_mode
	return mode != .RunClientScripts
}


ScriptContext_Runs_Client_Scripts :: proc(script_context: ^ScriptContext) -> bool {
	if script_context == nil {
		return true
	}
	mode := script_context.singleplayer_script_mode
	return mode != .RunServerScripts
}

ScriptContext_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	script_context := new(ScriptContext)

	script_context.service = Service_Init(&ScriptContext_Class, "ScriptContext", data_model)

	model := cast(^DataModel)data_model

	if model != nil && model.registry != nil {
		script_context.vm_state = model.registry.vm_state
		script_context.object_registry = model.registry.classes
	}

	return &script_context.object
}


ScriptContext_From_Registry :: proc(registry: ^Registry) -> ^ScriptContext {
	if registry == nil {
		return nil
	}
	object := Ensure_Service(registry, "ScriptContext")
	if object == nil || object.destroyed {
		return nil
	}
	return cast(^ScriptContext)object
}

ScriptContext_Get_VM :: proc(script_context: ^ScriptContext) -> ^vm.VM {
	if script_context == nil {
		return nil
	}

	return script_context.vm_state
}

ScriptContext_Mode :: proc(script_context: ^ScriptContext) -> target.Mode {
	if script_context == nil ||
	   script_context.service.data_model == nil ||
	   script_context.service.data_model.registry == nil {
		return target.current_mode
	}
	return script_context.service.data_model.registry.mode
}

script_context_forget_thread :: proc(script_context: ^ScriptContext, object: ^classes.Object) {
	if script_context == nil || object not_in script_context.thread_objects {
		return
	}
	for index := len(script_context.threads) - 1; index >= 0; index -= 1 {
		if script_context.threads[index].object == object {
			entry := script_context.threads[index]
			delete_key(&script_context.thread_descriptions, entry.thread)
			delete_key(&script_context.thread_objects, object)
			delete(entry.description)
			ordered_remove(&script_context.threads, index)
			return
		}
	}
}

script_context_remember_thread :: proc(
	script_context: ^ScriptContext,
	object: ^classes.Object,
	thread: ^vm.State,
) {
	if script_context == nil {
		return
	}
	script_context_forget_thread(script_context, object)
	description := classes.Script_Describe(object)
	append(
		&script_context.threads,
		Script_Thread{object = object, thread = thread, description = description},
	)
	script_context.thread_descriptions[thread] = description
	script_context.thread_objects[object] = true
	profiling.set_thread_name(thread, description)
}

ScriptContext_Describe_Thread :: proc(
	script_context: ^ScriptContext,
	thread: ^vm.State,
) -> string {
	if script_context == nil || thread == nil {
		return ""
	}
	return script_context.thread_descriptions[thread]
}

script_context_task_scheduler :: proc(script_context: ^ScriptContext) -> ^TaskScheduler {
	if script_context == nil {
		return nil
	}
	object := Service_Get_Service(&script_context.service, "TaskScheduler")
	if object == nil || object.destroyed {
		return nil
	}
	return cast(^TaskScheduler)object
}

script_context_thread_is_scheduled :: proc(
	script_context: ^ScriptContext,
	thread: ^vm.State,
) -> bool {
	scheduler := script_context_task_scheduler(script_context)
	if scheduler == nil {
		return false
	}
	return TaskScheduler_Owns_Thread(scheduler, thread)
}

script_context_report_error :: proc(
	script_context: ^ScriptContext,
	object: ^classes.Object,
	message: string,
	traceback: string,
) {
	name := classes.Get_Full_Name(object)
	class_name := classes.Get_Class_Name(object)
	detail := message
	if len(traceback) > 0 {
		detail = traceback
	}
	log_service_report_runtime_error(
		&script_context.service,
		fmt.tprintf("Script error in %s %s:\n%s", class_name, name, detail),
	)
}

script_context_is_active :: proc(object: ^classes.Object) -> bool {
	if object == nil || object.destroyed {
		return false
	}
	if common := classes.Script_Common_Of(object); common != nil && common.run_as_plugin {
		return true
	}
	ancestor := object.parent
	for ancestor != nil {
		if classes.Is_A(ancestor, "DataModel") {
			return true
		}
		if ancestor.destroyed || character_service_is_template(ancestor) {
			return false
		}
		ancestor = ancestor.parent
	}
	return false
}

script_has_ancestor :: proc(object: ^classes.Object, class_name: string) -> bool {
	for ancestor := object.parent; ancestor != nil; ancestor = ancestor.parent {
		if classes.Is_A(ancestor, class_name) {return true}
	}
	return false
}

script_context_should_run :: proc(
	script_context: ^ScriptContext,
	mode: target.Mode,
	object: ^classes.Object,
) -> bool {
	kind, ok := classes.Script_Kind_Of(object)
	if !ok || kind == .ModuleScript {
		return false
	}
	if common := classes.Script_Common_Of(object); common != nil && common.run_as_plugin {
		return true
	}
	if mode == .Editor {return false}
	if ClientScripts_In_Template(object) ||
	   !PlayerGui_Can_Run_Script(object, script_context.service.data_model) {
		return false
	}
	if kind == .Script {
		switch (cast(^classes.Script)object).run_context {
		case .Legacy:
			if !script_has_ancestor(object, "Workspace") &&
			   !script_has_ancestor(object, "ServerScriptService") {
				return false
			}
		case .Plugin:
			return false
		case .Client, .Server:
			if script_has_ancestor(object, "ServerStorage") {return false}
		}
	}
	runs_on_client := classes.Script_Runs_On_Client(object, kind)
	if runs_on_client &&
	   (script_has_ancestor(object, "ServerScriptService") ||
			   script_has_ancestor(object, "ServerStorage")) {
		return false
	}
	switch mode {
	case .Server:
		return !runs_on_client
	case .Client:
		if !runs_on_client {return false}
		if script_has_ancestor(object, "ReplicatedFirst") {return true}
		replicator := cast(^ReplicatorService)Service_Get_Service(
			&script_context.service,
			"ReplicatorService",
		)
		return !replication_uses_server_player_gui(replicator) || replicator.replication_finished
	case .Standalone:
		return true
	case .Singleplayer:
		return(
			runs_on_client ? ScriptContext_Runs_Client_Scripts(script_context) : ScriptContext_Runs_Server_Scripts(script_context) \
		)
	case .Editor:
		return false
	}
	return false
}

script_context_restart_script :: proc(
	script_context: ^ScriptContext,
	object: ^classes.Object,
	common: ^classes.Script_Common,
) {
	if common.execution_state == .Started {
		script_context_stop_script(script_context, object, common)
	}
	common.execution_state = .NotStarted
}

// Stops everything that the script started: its event handlers, its waiting threads and its
// scheduled tasks.
script_context_end_run :: proc(script_context: ^ScriptContext, common: ^classes.Script_Common) {
	run := common.script_run
	if run == nil {return}
	common.script_run = nil
	signals.End_Script_Run(run)
	if scheduler := script_context_task_scheduler(script_context);
	   scheduler != nil && !vm.Is_Closing() {
		task_scheduler_cancel_run(scheduler, run)
	}
	vm.ScriptRun_Release(run)
}

ScriptContext_Forget_Script :: proc(script_context: ^ScriptContext, object: ^classes.Object) {
	if script_context == nil || object == nil {
		return
	}

	common := classes.Script_Common_Of(object)
	if common == nil {
		script_context_forget_thread(script_context, object)
		return
	}
	script_context_end_run(script_context, common)
	classes.Script_Language_Stop(common)

	thread := common.thread
	thread_ref := common.thread_ref
	common.thread = nil
	common.thread_ref = -1
	common.execution_state = .Stopped

	if scheduler := script_context_task_scheduler(script_context); scheduler != nil {
		TaskScheduler_Cancel_Thread(scheduler, thread)
	}

	if vm.Is_Closing() {
		classes.Require_Forget_Thread(script_context.object_registry, thread)
	} else if script_context.vm_state != nil && script_context.vm_state.L != nil {
		vm.Debugger_ForgetThread(thread)
		classes.Require_Forget_Thread(script_context.object_registry, thread)
		vm.ReleaseThread(thread, thread_ref)
	}
	script_context_forget_thread(script_context, object)
}

// Lets go of the scripts that run in a VM that is about to close.
ScriptContext_Forget_VM :: proc(script_context: ^ScriptContext, L: ^vm.State) {
	for index := len(script_context.threads) - 1; index >= 0; index -= 1 {
		if index >= len(script_context.threads) {continue}
		entry := script_context.threads[index]
		if vm.MainThread(entry.thread) == L {
			ScriptContext_Forget_Script(script_context, entry.object)
		}
	}
}

ScriptContext_Stop_All :: proc(script_context: ^ScriptContext) {
	if script_context == nil {
		return
	}

	L: ^vm.State = nil
	if script_context.vm_state != nil {
		L = script_context.vm_state.L
	}
	scheduler := script_context_task_scheduler(script_context)

	entries := make([]Script_Thread, len(script_context.threads))
	copy(entries, script_context.threads[:])
	defer delete(entries)
	clear(&script_context.threads)
	clear(&script_context.thread_descriptions)
	clear(&script_context.thread_objects)

	// Scripts whose code already finished can still have handlers.
	if script_context.object_registry != nil {
		for descriptor in script_context.object_registry.classes {
			if descriptor == nil ||
			   (!classes.Is_Class_A(descriptor.info, &classes.Script_Class) &&
					   !classes.Is_Class_A(descriptor.info, &classes.LocalScript_Class)) {continue}
			for instance in descriptor.instances {
				if common := classes.Script_Common_Of(instance);
				   common != nil && !instance.destroyed {
					script_context_end_run(script_context, common)
				}
			}
		}
	}

	for entry in entries {
		if scheduler != nil {
			TaskScheduler_Cancel_Thread(scheduler, entry.thread)
		}
		vm.Debugger_ForgetThread(entry.thread)
		classes.Require_Forget_Thread(script_context.object_registry, entry.thread)
		if entry.object == nil || entry.object.destroyed {
			continue
		}
		common := classes.Script_Common_Of(entry.object)
		if common == nil {
			continue
		}
		if L != nil {
			classes.Script_Release_Thread(L, common)
		}
		common.execution_state = .Stopped
	}
	for entry in entries {
		delete(entry.description)
	}
	held_threads := make([]Script_Debug_Source_Thread, len(script_context.debug_source_threads))
	copy(held_threads, script_context.debug_source_threads[:])
	defer delete(held_threads)
	clear(&script_context.debug_source_threads)
	for held in held_threads {
		vm.Debugger_ForgetThread(held.thread)
		if L != nil {vm.ReleaseValue(L, held.reference)}
	}
}

script_context_fail_script :: proc(
	script_context: ^ScriptContext,
	object: ^classes.Object,
	common: ^classes.Script_Common,
) {
	L := script_context.vm_state.L
	common.execution_state = .Errored
	vm.Debugger_ForgetThread(common.thread)
	classes.Require_Forget_Thread(script_context.object_registry, common.thread)
	classes.Script_Release_Thread(L, common)
	script_context_forget_thread(script_context, object)
}

script_context_finish_script :: proc(
	script_context: ^ScriptContext,
	object: ^classes.Object,
	common: ^classes.Script_Common,
) {
	L := script_context.vm_state.L
	common.execution_state = .Stopped
	vm.Debugger_ForgetThread(common.thread)
	classes.Require_Forget_Thread(script_context.object_registry, common.thread)
	classes.Script_Release_Thread(L, common)
	script_context_forget_thread(script_context, object)
}

script_context_stop_script :: proc(
	script_context: ^ScriptContext,
	object: ^classes.Object,
	common: ^classes.Script_Common,
) {
	scheduler := script_context_task_scheduler(script_context)
	if scheduler != nil {
		TaskScheduler_Cancel_Thread(scheduler, common.thread)
	}
	script_context_end_run(script_context, common)
	script_context_finish_script(script_context, object, common)
}

script_context_start :: proc(
	script_context: ^ScriptContext,
	object: ^classes.Object,
	common: ^classes.Script_Common,
) -> bool {
	tracy.ZoneNC("Script Run", 0x98C379)
	z := profiling.Begin("Script Run", 0x98C379)

	vm_state := script_context.vm_state
	actor_id := classes.Actor_Ancestor_ID(object)
	if common.language != "" && actor_id != 0 {
		script_context_report_error(
			script_context,
			object,
			fmt.tprintf("%s scripts can't run inside an Actor", common.language),
			"",
		)
		common.execution_state = .Errored
		return false
	}
	if scheduler := script_context_task_scheduler(script_context); scheduler != nil {
		if actor := Actor_VM_For(&scheduler.actors, actor_id); actor != nil {
			actor.state.compile_options = vm_state.compile_options
			vm_state = &actor.state
		}
	}
	main_thread := vm_state.L

	common.execution_state = .Started

	thread := vm.NewThread(main_thread)
	thread_ref := vm.RetainValue(main_thread)
	vm.Pop(main_thread)

	common.thread = thread
	common.thread_ref = thread_ref
	capabilities := vm.GetThreadSecurityCapabilities(thread)
	if common.plugin_security {
		capabilities = vm.ThreadSecurityAddCapability(
			capabilities,
			i64(enums.SecurityCapability.Plugin),
		)
	}
	capabilities.bits_low |= common.security_capabilities.bits_low
	capabilities.bits_high |= common.security_capabilities.bits_high
	vm.SetThreadSecurityCapabilities(thread, capabilities)
	vm.SetThreadActorPhase(thread, actor_id, false)
	vm.SetThreadPluginContext(thread, common.plugin_id)
	script_context_end_run(script_context, common)
	common.script_run = vm.ScriptRun_New()
	vm.SetThreadScriptRun(thread, common.script_run)
	script_context_remember_thread(script_context, object, thread)

	if common.language != "" {
		started, start_error := classes.Script_Language_Start(
			script_context.object_registry,
			object,
			common,
		)
		if started {return true}
		if start_error != "" {
			script_context_report_error(script_context, object, start_error, "")
			delete(start_error)
		}
		script_context_end_run(script_context, common)
		script_context_fail_script(script_context, object, common)
		return false
	}

	chunk_name := classes.Get_Full_Name(object)

	ok, load_error := classes.Script_Common_Load(
		vm_state,
		thread,
		common,
		chunk_name,
	)
	if !ok {
		if len(load_error) > 0 {
			script_context_report_error(script_context, object, load_error, "")
			delete(load_error)
		}
		script_context_fail_script(script_context, object, common)
		return false
	}

	if !classes.Script_Apply_Environment(thread, object, script_context.data_model) {
		script_context_report_error(
			script_context,
			object,
			"failed to create the script environment",
			"",
		)
		script_context_fail_script(script_context, object, common)
		return false
	}

	if vm.ActorHost(thread) == nil {
		classes.Require_Frame_Push(script_context.object_registry, thread, common, object)
	}
	finished, yielded, resume_error, traceback := vm.ResumeThreadTraceback(thread, main_thread, 0)
	if resume_error != "" {
		classes.Require_Frame_Pop(script_context.object_registry, thread)
		script_context_report_error(script_context, object, resume_error, traceback)
		delete(resume_error)
		delete(traceback)
		script_context_fail_script(script_context, object, common)
		return false
	}

	_ = yielded

	if finished {
		classes.Require_Frame_Pop(script_context.object_registry, thread)
		script_context_finish_script(script_context, object, common)
	}

	return true
}

ScriptContext_Run_Source :: proc(
	script_context: ^ScriptContext,
	source: string,
	chunk_name: string = "RunSource",
	capabilities: vm.Thread_Security_Capabilities = vm.THREAD_SECURITY_NONE,
) -> bool {
	if script_context == nil ||
	   script_context.vm_state == nil ||
	   script_context.vm_state.L == nil ||
	   len(source) == 0 {
		return false
	}

	main_thread := script_context.vm_state.L
	thread := vm.NewThread(main_thread)
	if capabilities.bits_low != 0 || capabilities.bits_high != 0 {
		vm.SetThreadSecurityCapabilities(thread, capabilities)
	}

	thread_ref := vm.RetainValue(main_thread)
	vm.Pop(main_thread)

	retain_for_debugger := false
	defer if !retain_for_debugger {vm.ReleaseValue(main_thread, thread_ref)}

	ok, load_error := vm.LoadSource(script_context.vm_state, thread, source, chunk_name)

	if !ok {
		if len(load_error) > 0 {
			log_service_report_runtime_error(
				&script_context.service,
				fmt.tprintf("RunSource error:\n%s", load_error),
			)
			delete(load_error)
		}
		return false
	}

	finished, yielded, resume_error, traceback := vm.ResumeThreadTraceback(thread, main_thread, 0)

	if yielded && vm.Debugger_IsPaused(thread) {
		append(
			&script_context.debug_source_threads,
			Script_Debug_Source_Thread{thread = thread, reference = thread_ref},
		)
		retain_for_debugger = true
		return false
	}

	if resume_error != "" {
		detail := traceback if len(traceback) > 0 else resume_error
		log_service_report_runtime_error(
			&script_context.service,
			fmt.tprintf("RunSource error:\n%s", detail),
		)

		delete(resume_error)
		delete(traceback)

		return false
	}

	return finished
}

ScriptContext_Service :: proc(registry: ^Registry) -> ^ScriptContext {
	descriptor := Find_Service(registry, "ScriptContext")
	if descriptor == nil {return nil}
	return cast(^ScriptContext)descriptor.object
}

ScriptContext_Report_Language_Error :: proc(
	registry: ^Registry,
	object: ^classes.Object,
	message: string,
	line, column: int,
) {
	script_context := ScriptContext_Service(registry)
	if script_context == nil {return}
	detail := message
	if line > 0 {
		name := classes.Get_Full_Name(object)
		if column > 0 {
			detail = fmt.tprintf("%s:%d:%d: %s", name, line, column, message)
		} else {
			detail = fmt.tprintf("%s:%d: %s", name, line, message)
		}
	}
	script_context_report_error(script_context, object, detail, "")
}

ScriptContext_Language_Changed :: proc(registry: ^Registry, name: string) {
	if registry == nil || registry.classes == nil {return}
	for descriptor in registry.classes.classes {
		if descriptor == nil ||
		   (!classes.Is_Class_A(descriptor.info, &classes.Script_Class) &&
				   !classes.Is_Class_A(descriptor.info, &classes.LocalScript_Class)) {continue}
		for instance in descriptor.instances {
			common := classes.Script_Common_Of(instance)
			if common != nil && common.language == name && common.execution_state == .Errored {
				common.execution_state = .NotStarted
			}
		}
	}
}

SINGLEPLAYER_SCRIPT_MODE_ENUM :: "SingleplayerScriptMode"

ScriptContext_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	script_context := cast(^ScriptContext)object
	if script_context == nil {
		return false
	}
	switch key {
	case "SingleplayerScriptMode":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			SINGLEPLAYER_SCRIPT_MODE_ENUM,
			i64(script_context.singleplayer_script_mode),
		)
	case "IsSingleplayer":
		vm.PushBoolean(L, ScriptContext_Mode(script_context) == .Singleplayer)
	case "DebuggerEnabled":
		vm.PushBoolean(
			L,
			script_context.vm_state != nil && vm.Debugger_Enabled(script_context.vm_state.L),
		)
	case "DebugEnable",
	     "DebugSetBreakpoint",
	     "DebugGetBreakpoints",
	     "DebugGetPausedThreads",
	     "DebugRemoteSend",
	     "DebugRemotePoll",
	     "DebugGetFrames",
	     "DebugGetLocals",
	     "DebugResume",
	     "DebugPause":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

ScriptContext_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	script_context := cast(^ScriptContext)object
	if script_context == nil {
		return false
	}
	switch key {
	case "SingleplayerScriptMode":
		item := enums.Arg_Item(L, value_index, enum_registry, SINGLEPLAYER_SCRIPT_MODE_ENUM)
		if item == nil {
			return false
		}
		script_context.singleplayer_script_mode = enums.SingleplayerScriptMode(item.value)
		return true
	case:
		return false
	}
}

ScriptContext_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	when ODIN_OS != .JS {
		if count, handled := Playtest_Debugger_Namecall(L, cast(^ScriptContext)object, method);
		   handled {
			return count, true
		}
	}
	if count, handled := script_debugger_namecall(L, cast(^ScriptContext)object, method); handled {
		return count, true
	}
	switch method {
	case "Run":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_CONTEXT,
		) {
			return vm.RaiseError(L, "ScriptContext:Run requires internal privileges"), true
		}
		success := ScriptContext_Run_Source(
			cast(^ScriptContext)object,
			vm.ArgString(L, 2),
			vm.ArgString(L, 3),
			vm.GetThreadSecurityCapabilities(L),
		)
		vm.PushBoolean(L, success)
		return 1, true
	}
	return 0, false
}

ScriptContext_Run_Script :: proc(script_context: ^ScriptContext, object: ^classes.Object) -> bool {
	if script_context == nil ||
	   script_context.vm_state == nil ||
	   script_context.vm_state.L == nil ||
	   object == nil ||
	   object.destroyed {
		return false
	}

	common := classes.Script_Common_Of(object)
	if common == nil || classes.Is_A(object, "ModuleScript") {
		return false
	}
	if !common.enabled || common.execution_state != .NotStarted {
		return false
	}
	if !classes.Script_Common_Has_Code(common) {
		return false
	}
	if !script_context_should_run(script_context, ScriptContext_Mode(script_context), object) {
		return false
	}

	return script_context_start(script_context, object, common)
}


script_context_resume_script :: proc(
	script_context: ^ScriptContext,
	object: ^classes.Object,
	common: ^classes.Script_Common,
) {
	L := script_context.vm_state.L
	if common.thread == nil || common.language != "" {
		return
	}

	switch vm.ThreadStatus(L, common.thread) {
	case .Finished:
		script_context_finish_script(script_context, object, common)
	case .Error:
		script_context_fail_script(script_context, object, common)
	case .Suspended:
		return
	case .Running, .Normal:

	}
}

ScriptContext_step :: proc(object: ^classes.Object, ctx: ^classes.Class_Step_Context) {
	tracy.ZoneNC("Scripts Start", 0x98C379)
	z := profiling.Begin("Scripts Start", 0x98C379)
	script_context := cast(^ScriptContext)object

	if script_context == nil ||
	   script_context.vm_state == nil ||
	   script_context.object_registry == nil {
		return
	}

	mode := ScriptContext_Mode(script_context)


	if (mode == .Client || mode == .Standalone) ||
	   (mode == .Singleplayer && ScriptContext_Runs_Client_Scripts(script_context)) {
		if data_model := script_context.service.data_model; data_model != nil {
			if players_object := Ensure_Service(data_model.registry, "Players");
			   players_object != nil {
				players := cast(^Players)players_object
				if players != nil && players.local_player != nil {
					ClientScripts_Prepare_Local_Player(data_model, players.local_player)
				}
			}
		}
	}

	for descriptor in script_context.object_registry.classes {


		if descriptor == nil ||
		   (!classes.Is_Class_A(descriptor.info, &classes.Script_Class) &&
				   !classes.Is_Class_A(descriptor.info, &classes.LocalScript_Class)) {
			continue
		}

		for instance in descriptor.instances {
			if instance == nil || instance.destroyed {
				continue
			}

			common := classes.Script_Common_Of(instance)
			if common == nil {
				continue
			}

			if !script_context_should_run(script_context, mode, instance) {
				if common.execution_state == .Started {
					script_context_restart_script(script_context, instance, common)
				} else if !common.enabled {
					script_context_end_run(script_context, common)
				}
				continue
			}

			if !common.enabled {
				common.restart_requested = false
				if common.execution_state == .Started {
					script_context_stop_script(script_context, instance, common)
				} else {
					script_context_end_run(script_context, common)
				}
				continue
			}

			if common.restart_requested {
				common.restart_requested = false
				script_context_restart_script(script_context, instance, common)
				script_context_end_run(script_context, common)
				if classes.Script_Common_Has_Code(common) && script_context_is_active(instance) {
					script_context_start(script_context, instance, common)
				}
				continue
			}

			switch common.execution_state {
			case .NotStarted:
				if !classes.Script_Common_Has_Code(common) || !script_context_is_active(instance) {
					script_context_end_run(script_context, common)
					continue
				}
				script_context_start(script_context, instance, common)
			case .Started:
				script_context_resume_script(script_context, instance, common)
			case .Stopped, .Errored:

			}
		}
	}
}

ScriptContext_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	script_context := cast(^ScriptContext)object

	if script_context != nil {


		ScriptContext_Stop_All(script_context)
		when ODIN_OS != .JS {Playtest_Debugger_Clear_Boot(script_context)}
		if script_context.vm_state != nil && script_context.vm_state.L != nil {
			_ = vm.Debugger_Enable(script_context.vm_state.L, false)
			if script_context.debugger_options_saved {
				vm.SetCompileOptions(
					script_context.vm_state,
					script_context.debugger_saved_options,
				)
				script_context.debugger_options_saved = false
			}
		}

		for entry in script_context.threads {
			delete(entry.description)
		}


		delete(script_context.threads)
		delete(script_context.thread_descriptions)
		delete(script_context.thread_objects)
		script_context.threads = nil
		delete(script_context.debug_source_threads)
	}

	script_context.vm_state = nil
	script_context.object_registry = nil

	classes.Object_Destroy(object)
	free(script_context)
}

Register_ScriptContext_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&ScriptContext_Class,
		ScriptContext_construct,
		ScriptContext_destroy,
		get = ScriptContext_get,
		set = ScriptContext_set,
		namecall = ScriptContext_namecall,
		creatable = false,
		properties = []string{"SingleplayerScriptMode", "IsSingleplayer", "DebuggerEnabled"},
		methods = []string {
			"Run",
			"DebugEnable",
			"DebugSetBreakpoint",
			"DebugGetBreakpoints",
			"DebugGetPausedThreads",
			"DebugGetFrames",
			"DebugGetLocals",
			"DebugResume",
			"DebugPause",
			"DebugRemoteSend",
			"DebugRemotePoll",
		},
		_step = ScriptContext_step,
		_step_phase = .Update,
	)
}
