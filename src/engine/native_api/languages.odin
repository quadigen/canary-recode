package native_api

import classes "../classes"
import services "../services"
import vm "../vm"
import odin_runtime "base:runtime"
import "core:fmt"
import "core:strings"
import "core:sync"

LANGUAGE_ABI_MAJOR :: 1
LANGUAGE_ABI_MINOR :: 0

SDK_Script_Info :: struct {
	size:          u32,
	kind:          i32,
	runs_on:       u32,
	script:        u64,
	instance:      u64,
	revision:      u64,
	name:          cstring,
	source:        cstring,
	source_length: u64,
}

Language_Description :: struct {
	size:        u32,
	abi_major:   u32,
	abi_minor:   u32,
	name:        cstring,
	user_data:   rawptr,
	start:       proc "c" (ctx: ^Context, user_data: rawptr, script: ^SDK_Script_Info) -> bool,
	stop:        proc "c" (ctx: ^Context, user_data: rawptr, script: u64),
	load_module: proc "c" (ctx: ^Context, user_data: rawptr, script: ^SDK_Script_Info, call: u64),
	compile:     proc "c" (ctx: ^Context, user_data: rawptr, script: ^SDK_Script_Info) -> bool,
	reload:      proc "c" (ctx: ^Context, user_data: rawptr, script: ^SDK_Script_Info) -> bool,
	step:        proc "c" (
		ctx: ^Context,
		user_data: rawptr,
		stage: services.Script_Language_Stage,
		delta_seconds: f64,
	),
	export:      proc "c" (ctx: ^Context, user_data: rawptr, script: ^SDK_Script_Info) -> bool,
}

Native_Language :: struct {
	using language: classes.Script_Language,
	ctx:            ^Context,
	owner:          cstring,
	description:    Language_Description,
	removed:        bool,
}

Language_Script :: struct {
	id:         u64,
	language:   ^Native_Language,
	object:     ^classes.Object,
	thread:     ^vm.State,
	thread_ref: i32,
	stopped:    bool,
}

Language_State :: struct {
	registered:       [dynamic]^Native_Language,
	retired:          [dynamic]^Native_Language,
	scripts:          map[u64]^Language_Script,
	references:       map[u64]Variant_Reference,
	functions:        map[^Variant_Function]bool,
	calls:            map[u64]^Variant_Call,
	asyncs:           map[u64]Variant_Async,
	releases:         [dynamic]Variant_Pending_Release,
	finished_threads: [dynamic]i32,
	names:            map[string]cstring,
	next_id:          u64,
	current:          u64,
	current_owner:    cstring,
	depth:            int,
	entered:          int,
	engine_thread:    int,
	api_json:         string,
	exported:         string,
	exporting:        bool,
	watch:            Language_Watch,
}

Language_Frame :: struct {
	script:  u64,
	owner:   cstring,
	began:   bool,
	watched: bool,
}

languages_on_engine_thread :: proc(ctx: ^Context) -> bool {
	return(
		ctx.languages.engine_thread == 0 ||
		ctx.languages.engine_thread == sync.current_thread_id() \
	)
}

languages_owner :: proc(ctx: ^Context) -> cstring {
	if ctx.languages.current_owner != nil {return ctx.languages.current_owner}
	when ODIN_OS != .JS {
		return variant_intern(ctx, services.NativePluginLoader_Active_ID(ctx.services))
	} else {
		return nil
	}
}

languages_enter :: proc(ctx: ^Context, script: u64, owner: cstring) -> Language_Frame {
	state := &ctx.languages
	frame := Language_Frame {
		script = state.current,
		owner  = state.current_owner,
	}
	state.current, state.current_owner = script, owner
	when ODIN_OS != .JS {
		if owner != nil {
			frame.began = services.NativePluginLoader_Begin_Callback(ctx.services, string(owner))
		}
	}
	if state.entered == 0 && len(state.registered) > 0 {
		frame.watched = true
		language_watch_begin(ctx, script)
	}
	state.entered += 1
	return frame
}

languages_leave :: proc(ctx: ^Context, frame: Language_Frame) {
	state := &ctx.languages
	state.entered -= 1
	if frame.watched {language_watch_end(ctx)}
	when ODIN_OS != .JS {
		if frame.began {services.NativePluginLoader_End_Callback(ctx.services)}
	}
	state.current, state.current_owner = frame.script, frame.owner
}

resume_later :: proc(
	ctx: ^Context,
	thread: ^vm.State,
	thread_ref: i32,
	argument_count: int,
	raise: bool,
) -> bool {
	return services.TaskScheduler_Resume_Later(
		ctx.services,
		thread,
		thread_ref,
		argument_count,
		raise,
	)
}

@(private)
language_info :: proc(ctx: ^Context, object: ^classes.Object, script: u64) -> SDK_Script_Info {
	common := classes.Script_Common_Of(object)
	kind, _ := classes.Script_Kind_Of(object)
	runs_on := u32(0)
	if kind != .ModuleScript {runs_on = classes.Script_Runs_On_Client(object, kind) ? 2 : 1}
	return SDK_Script_Info {
		size = u32(size_of(SDK_Script_Info)),
		kind = i32(kind),
		runs_on = runs_on,
		script = script,
		instance = register_handle(ctx, object),
		revision = common.source_revision,
		name = strings.clone_to_cstring(classes.Get_Full_Name(object)),
		source = strings.clone_to_cstring(common.source),
		source_length = u64(len(common.source)),
	}
}

@(private)
language_info_destroy :: proc(info: ^SDK_Script_Info) {
	delete(info.name)
	delete(info.source)
}

@(private)
language_compile :: proc(base: ^classes.Script_Language, object: ^classes.Object) -> bool {
	language := cast(^Native_Language)base
	if language.description.compile == nil {return true}
	ctx := language.ctx
	info := language_info(ctx, object, 0)
	defer language_info_destroy(&info)
	frame := languages_enter(ctx, 0, language.owner)
	defer languages_leave(ctx, frame)
	return language.description.compile(ctx, language.description.user_data, &info)
}

@(private)
language_export :: proc(
	base: ^classes.Script_Language,
	object: ^classes.Object,
) -> (
	string,
	bool,
) {
	language := cast(^Native_Language)base
	ctx := language.ctx
	state := &ctx.languages
	info := language_info(ctx, object, 0)
	defer language_info_destroy(&info)
	delete(state.exported)
	state.exported = ""
	state.exporting = true
	frame := languages_enter(ctx, 0, language.owner)
	ok := language.description.export(ctx, language.description.user_data, &info)
	languages_leave(ctx, frame)
	state.exporting = false
	if !ok || state.exported == "" {return "", false}
	exported := state.exported
	state.exported = ""
	return exported, true
}

@(private)
language_script_new :: proc(
	language: ^Native_Language,
	object: ^classes.Object,
	thread: ^vm.State,
	thread_ref: i32,
) -> ^Language_Script {
	ctx := language.ctx
	ctx.languages.next_id += 1
	script := new(Language_Script)
	script.id = ctx.languages.next_id
	script.language = language
	script.object = object
	script.thread = thread
	script.thread_ref = thread_ref
	ctx.languages.scripts[script.id] = script
	common := classes.Script_Common_Of(object)
	common.language_active = &language.language
	common.language_script = script.id
	common.language_object = object
	return script
}

@(private)
language_start :: proc(base: ^classes.Script_Language, object: ^classes.Object) -> bool {
	language := cast(^Native_Language)base
	ctx := language.ctx
	common := classes.Script_Common_Of(object)
	vm.PushCurrentThread(common.thread)
	thread_ref := vm.RetainValue(common.thread)
	vm.Pop(common.thread)
	script := language_script_new(language, object, common.thread, thread_ref)
	info := language_info(ctx, object, script.id)
	defer language_info_destroy(&info)
	frame := languages_enter(ctx, script.id, language.owner)
	defer languages_leave(ctx, frame)
	return language.description.start(ctx, language.description.user_data, &info)
}

@(private)
language_push_module :: proc(
	base: ^classes.Script_Language,
	L: ^vm.State,
	object: ^classes.Object,
) -> bool {
	language := cast(^Native_Language)base
	ctx := language.ctx
	if language.description.load_module == nil {
		services.ScriptContext_Report_Language_Error(
			ctx.services,
			object,
			fmt.tprintf("%s has no modules", language.name),
			0,
			0,
		)
		return false
	}
	common := classes.Script_Common_Of(object)
	main := ctx.script_vm.L
	thread := vm.NewThread(main)
	thread_ref := vm.RetainValue(main)
	vm.Pop(main)
	capabilities := vm.GetThreadSecurityCapabilities(L)
	vm.SetThreadSecurityCapabilities(thread, capabilities)
	vm.SetThreadPluginContext(thread, common.plugin_id)
	script := language_script_new(language, object, thread, thread_ref)
	previous := ctx.languages.current_owner
	ctx.languages.current_owner = language.owner
	variant_function_push(ctx, L, {module = script.id})
	ctx.languages.current_owner = previous
	return true
}

language_load_module :: proc(ctx: ^Context, script: ^Language_Script, call: u64) {
	info := language_info(ctx, script.object, script.id)
	defer language_info_destroy(&info)
	description := &script.language.description
	description.load_module(ctx, description.user_data, &info, call)
}

@(private)
language_reload :: proc(
	base: ^classes.Script_Language,
	script: u64,
	object: ^classes.Object,
) -> bool {
	language := cast(^Native_Language)base
	if language.description.reload == nil {return false}
	kind, _ := classes.Script_Kind_Of(object)
	if kind == .ModuleScript || !language_compile(base, object) {return false}
	ctx := language.ctx
	info := language_info(ctx, object, script)
	defer language_info_destroy(&info)
	frame := languages_enter(ctx, script, language.owner)
	defer languages_leave(ctx, frame)
	return language.description.reload(ctx, language.description.user_data, &info)
}

@(private)
language_stop :: proc(base: ^classes.Script_Language, id: u64) {
	language := cast(^Native_Language)base
	ctx := language.ctx
	script := ctx.languages.scripts[id]
	if script == nil || script.stopped {return}
	script.stopped = true
	frame := languages_enter(ctx, id, language.owner)
	language.description.stop(ctx, language.description.user_data, id)
	languages_leave(ctx, frame)
	variant_cancel_async(ctx, id, nil)
	delete_key(&ctx.languages.scripts, id)
	append(&ctx.languages.finished_threads, script.thread_ref)
	free(script)
}

languages_flush :: proc(ctx: ^Context) {
	state := &ctx.languages
	for len(state.releases) > 0 {
		release := pop(&state.releases)
		frame := languages_enter(ctx, 0, release.owner)
		release.release(release.user_data)
		languages_leave(ctx, frame)
	}
	if state.entered > 0 || state.depth > 0 {return}
	if ctx.script_vm != nil && ctx.script_vm.L != nil {
		for reference in state.finished_threads {vm.ReleaseValue(ctx.script_vm.L, reference)}
	}
	clear(&state.finished_threads)
	for language in state.retired {
		delete(language.name)
		free(language)
	}
	clear(&state.retired)
}

Languages_Step :: proc(opaque: rawptr, stage: services.Script_Language_Stage, delta_seconds: f64) {
	ctx := cast(^Context)opaque
	if ctx == nil || !ctx.active {return}
	for index := 0; index < len(ctx.languages.registered); index += 1 {
		language := ctx.languages.registered[index]
		if language.description.step == nil {continue}
		frame := languages_enter(ctx, 0, language.owner)
		language.description.step(ctx, language.description.user_data, stage, delta_seconds)
		languages_leave(ctx, frame)
	}
	languages_flush(ctx)
}

@(private)
language_unregister :: proc(ctx: ^Context, language: ^Native_Language) {
	if language.removed {return}
	language.removed = true
	for candidate, index in ctx.languages.registered {
		if candidate == language {ordered_remove(&ctx.languages.registered, index); break}
	}
	if ctx.classes != nil {
		for candidate, index in ctx.classes.script_languages {
			if candidate == &language.language {
				ordered_remove(&ctx.classes.script_languages, index)
				break
			}
		}
	}
	script_context := services.ScriptContext_Service(ctx.services)
	for {
		found: ^Language_Script
		for _, script in ctx.languages.scripts {
			if script.language == language && !script.stopped {found = script; break}
		}
		if found == nil {break}
		object := found.object
		common := classes.Script_Common_Of(object)
		if kind, _ := classes.Script_Kind_Of(object);
		   kind != .ModuleScript && script_context != nil {
			services.ScriptContext_Forget_Script(script_context, object)
			common.execution_state = .NotStarted
		} else {
			classes.Script_Release_Module(ctx.script_vm != nil ? ctx.script_vm.L : nil, common)
		}
	}
	if language.assistant > 0 && ctx.script_vm != nil && ctx.script_vm.L != nil {
		vm.ReleaseValue(ctx.script_vm.L, language.assistant)
	}
	language.assistant = 0
	classes.code_syntax_set_tokenizer(language.name, nil, nil)
	append(&ctx.languages.retired, language)
}

Languages_Release_Owner :: proc(opaque: rawptr, owner_id: string) {
	ctx := cast(^Context)opaque
	if ctx == nil {return}
	owner, known := ctx.languages.names[owner_id]
	if !known {return}
	for index := len(ctx.languages.registered) - 1; index >= 0; index -= 1 {
		if index < len(ctx.languages.registered) &&
		   ctx.languages.registered[index].owner == owner {
			language_unregister(ctx, ctx.languages.registered[index])
		}
	}
	languages_release_values(ctx, owner, false)
}

@(private)
languages_release_values :: proc(ctx: ^Context, owner: cstring, everything: bool) {
	state := &ctx.languages
	variant_cancel_async(ctx, 0, everything ? nil : owner)
	pending: [dynamic]u64
	defer delete(pending)
	for id, call in state.calls {
		if call.waiting && (everything || call.owner == owner) {append(&pending, id)}
	}
	for id in pending {
		_ = Kinemium_VariantCallFail(ctx, id, "the extension that runs this function was unloaded")
	}
	for function in state.functions {
		if !everything && function.owner != owner {continue}
		variant_function_queue_release(function)
		function.callback = nil
		function.ctx = nil
	}
	orphans: [dynamic]^Variant_Function
	defer delete(orphans)
	for function in state.functions {if function.ctx == nil {append(&orphans, function)}}
	for function in orphans {delete_key(&state.functions, function)}
	languages_flush(ctx)
	clear(&pending)
	for id, reference in state.references {
		if !everything && reference.owner != owner {continue}
		append(&pending, id)
		if ctx.script_vm != nil && ctx.script_vm.L != nil {
			vm.ReleaseValue(ctx.script_vm.L, reference.reference)
		}
	}
	for id in pending {delete_key(&state.references, id)}
}

Release_Owner :: proc(opaque: rawptr, owner: string) {
	Languages_Release_Owner(opaque, owner)
	Scene_Release_Owner(opaque, owner)
}

languages_destroy :: proc(ctx: ^Context) {
	state := &ctx.languages
	for len(state.registered) > 0 {
		language_unregister(ctx, state.registered[len(state.registered) - 1])
	}
	languages_release_values(ctx, nil, true)
	language_watch_stop(ctx)
	for _, call in state.calls {free(call)}
	for _, name in state.names {delete(name)}
	delete(state.registered)
	delete(state.retired)
	delete(state.scripts)
	delete(state.references)
	delete(state.functions)
	delete(state.calls)
	delete(state.asyncs)
	delete(state.releases)
	delete(state.finished_threads)
	delete(state.names)
	delete(state.api_json)
	delete(state.exported)
	state^ = {}
}

@(export)
Kinemium_RegisterScriptLanguage :: proc "c" (
	ctx: ^Context,
	description: ^Language_Description,
) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !ctx.active ||
	   description == nil ||
	   description.size < u32(offset_of(Language_Description, load_module)) ||
	   description.size > 4096 {
		sdk_error(ctx, "invalid script language description")
		return false
	}
	copied: Language_Description
	copied_size := min(int(description.size), size_of(Language_Description))
	odin_runtime.mem_copy(&copied, description, copied_size)
	if copied.abi_major != LANGUAGE_ABI_MAJOR ||
	   copied.name == nil ||
	   copied.start == nil ||
	   copied.stop == nil {
		sdk_error(ctx, "the script language needs a name, start and stop, and a supported ABI")
		return false
	}
	name := string(copied.name)
	if !classes.Script_Language_Name_Valid(name) ||
	   strings.equal_fold(name, classes.SCRIPT_LANGUAGE_LUAU) {
		sdk_error(ctx, "the script language name is not valid")
		return false
	}
	if classes.Script_Language_Find(ctx.classes, name) != nil {
		sdk_error(ctx, "a script language with this name is already registered")
		return false
	}
	owner := languages_owner(ctx)
	when ODIN_OS != .JS {
		if owner != nil &&
		   !services.NativePluginLoader_Declares_Language(ctx.services, string(owner), name) {
			sdk_error(ctx, "extension.json does not list this language under languages")
			return false
		}
	}
	language := new(Native_Language)
	language.name = strings.clone(name)
	language.compile = language_compile
	language.start = language_start
	language.push_module = language_push_module
	if copied.export != nil {language.export = language_export}
	language.reload = language_reload
	language.stop = language_stop
	language.ctx = ctx
	language.owner = owner
	language.description = copied
	language.description.name = nil
	ctx.languages.engine_thread = sync.current_thread_id()
	append(&ctx.languages.registered, language)
	append(&ctx.classes.script_languages, &language.language)
	language_watch_start(ctx)
	services.ScriptContext_Language_Changed(ctx.services, language.name)
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_UnregisterScriptLanguage :: proc "c" (ctx: ^Context, name: cstring) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil || name == nil || !languages_on_engine_thread(ctx) {return false}
	owner := languages_owner(ctx)
	for language in ctx.languages.registered {
		if language.name == string(name) && language.owner == owner {
			language_unregister(ctx, language)
			return true
		}
	}
	sdk_error(ctx, "this extension has no script language with this name")
	return false
}

@(private = "file")
language_owned :: proc(ctx: ^Context, name: cstring) -> ^Native_Language {
	if ctx == nil || name == nil || !languages_on_engine_thread(ctx) {return nil}
	owner := languages_owner(ctx)
	for language in ctx.languages.registered {
		if language.name == string(name) && language.owner == owner {return language}
	}
	sdk_error(ctx, "this extension has no script language with this name")
	return nil
}

@(export)
Kinemium_SetScriptTokenizer :: proc "c" (
	ctx: ^Context,
	name: cstring,
	tokenizer: classes.Code_Syntax_Tokenizer,
	user_data: rawptr,
) -> bool {
	context = odin_runtime.default_context()
	language := language_owned(ctx, name)
	if language == nil {return false}
	classes.code_syntax_set_tokenizer(language.name, tokenizer, user_data)
	return true
}

@(export)
Kinemium_SetScriptAssistant :: proc "c" (
	ctx: ^Context,
	name: cstring,
	function: ^SDK_Variant,
) -> bool {
	context = odin_runtime.default_context()
	language := language_owned(ctx, name)
	if language == nil || ctx.script_vm == nil || ctx.script_vm.L == nil {return false}
	L := ctx.script_vm.L
	reference := i32(0)
	if function != nil && function.kind != .Nil {
		if function.kind != .Function || !variant_push(ctx, L, function) {
			sdk_error(ctx, "the assistant must be a function")
			return false
		}
		reference = vm.RetainValue(L)
		vm.Pop(L)
	}
	if language.assistant > 0 {vm.ReleaseValue(L, language.assistant)}
	language.assistant = reference
	classes.code_syntax_revision += 1
	return true
}

@(export)
Kinemium_SetCurrentScript :: proc "c" (ctx: ^Context, script: u64) -> u64 {
	context = odin_runtime.default_context()
	if ctx == nil || !languages_on_engine_thread(ctx) {return 0}
	previous := ctx.languages.current
	ctx.languages.current = script
	return previous
}

@(export)
Kinemium_ScriptIsRunning :: proc "c" (ctx: ^Context, script: u64) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil || !languages_on_engine_thread(ctx) {return false}
	found := ctx.languages.scripts[script]
	return found != nil && !found.stopped
}

@(export)
Kinemium_ReportScriptError :: proc "c" (
	ctx: ^Context,
	instance: u64,
	message: cstring,
	line, column: u32,
) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil || !languages_on_engine_thread(ctx) {return false}
	object := resolve_handle(ctx, instance)
	if object == nil || message == nil {return false}
	services.ScriptContext_Report_Language_Error(
		ctx.services,
		object,
		string(message),
		int(line),
		int(column),
	)
	return true
}

@(export)
Kinemium_SetExportedScript :: proc "c" (ctx: ^Context, data: [^]u8, length: u64) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil ||
	   !languages_on_engine_thread(ctx) ||
	   !ctx.languages.exporting ||
	   data == nil ||
	   length == 0 ||
	   length > 1 << 30 {return false}
	delete(ctx.languages.exported)
	ctx.languages.exported = strings.clone(string(data[:int(length)]))
	return true
}

@(export)
Kinemium_CopyExtensionFilesPath :: proc "c" (
	ctx: ^Context,
	buffer: [^]u8,
	capacity: u64,
) -> i64 {
	context = odin_runtime.default_context()
	if ctx == nil || !ctx.active || !languages_on_engine_thread(ctx) {return -1}
	when ODIN_OS != .JS {
		path := services.NativePluginLoader_Files_Path(ctx.services, string(languages_owner(ctx)))
		if path == "" {return -1}
		return sdk_copy_string(path, buffer, capacity)
	} else {
		return -1
	}
}

@(export)
Kinemium_ResolveModule :: proc "c" (ctx: ^Context, instance: u64, path: cstring) -> u64 {
	context = odin_runtime.default_context()
	if ctx == nil || path == nil || !languages_on_engine_thread(ctx) {return 0}
	object := classes.Require_Resolve_Path(
		ctx.classes,
		resolve_handle(ctx, instance),
		string(path),
	)
	if object == nil || !classes.Script_Is_Script(object) {return 0}
	return register_handle(ctx, object)
}

@(export)
Kinemium_CopyScriptLanguage :: proc "c" (
	ctx: ^Context,
	instance: u64,
	buffer: [^]u8,
	capacity: u64,
) -> i64 {
	context = odin_runtime.default_context()
	common := classes.Script_Common_Of(resolve_handle(ctx, instance))
	if common == nil {return -1}
	return sdk_copy_string(classes.Script_Language_Name(common), buffer, capacity)
}

@(export)
Kinemium_CopyScriptSource :: proc "c" (
	ctx: ^Context,
	instance: u64,
	buffer: [^]u8,
	capacity: u64,
) -> i64 {
	context = odin_runtime.default_context()
	common := classes.Script_Common_Of(resolve_handle(ctx, instance))
	if common == nil || common.remote_source {return -1}
	return sdk_copy_string(common.source, buffer, capacity)
}

@(private)
api_write_names :: proc(builder: ^strings.Builder, key: string, names: []string) {
	fmt.sbprintf(builder, ",%q:[", key)
	for name, index in names {
		if index > 0 {strings.write_byte(builder, ',')}
		strings.write_quoted_string(builder, name)
	}
	strings.write_byte(builder, ']')
}

@(export)
Kinemium_CopyAPIJSON :: proc "c" (ctx: ^Context, buffer: [^]u8, capacity: u64) -> u64 {
	context = odin_runtime.default_context()
	if ctx == nil || !ctx.active || !languages_on_engine_thread(ctx) {return 0}
	if buffer == nil || ctx.languages.api_json == "" {
		builder := strings.builder_make()
		strings.write_string(&builder, `{"schemaVersion":1,"classes":[`)
		for descriptor, index in ctx.classes.classes {
			if index > 0 {strings.write_byte(&builder, ',')}
			info := descriptor.info
			fmt.sbprintf(&builder, `{{"name":%q`, info.name)
			if info.parent != nil {fmt.sbprintf(&builder, `,"base":%q`, info.parent.name)}
			fmt.sbprintf(
				&builder,
				`,"creatable":%v,"service":%v`,
				descriptor.creatable,
				services.Find_Service(ctx.services, info.name) != nil,
			)
			api_write_names(&builder, "properties", descriptor.properties[:])
			api_write_names(&builder, "methods", descriptor.methods[:])
			api_write_names(&builder, "events", descriptor.events[:])
			strings.write_byte(&builder, '}')
		}
		strings.write_string(&builder, `],"enums":[`)
		for enum_type, index in ctx.datatypes.enums.types {
			if index > 0 {strings.write_byte(&builder, ',')}
			fmt.sbprintf(&builder, `{{"name":%q,"items":[`, enum_type.name)
			for item, item_index in enum_type.items {
				if item_index > 0 {strings.write_byte(&builder, ',')}
				fmt.sbprintf(&builder, `{{"name":%q,"value":%d}}`, item.name, item.value)
			}
			strings.write_string(&builder, "]}")
		}
		strings.write_string(&builder, "]}")
		delete(ctx.languages.api_json)
		ctx.languages.api_json = strings.to_string(builder)
	}
	return u64(sdk_copy_string(ctx.languages.api_json, buffer, capacity))
}
