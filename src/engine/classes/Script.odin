package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:strings"

Script_Class := Class_Info {
	name   = "Script",
	parent = &BaseScript_Class,
}

Script :: struct {
	using object: Object,
	using common: Script_Common,
	run_context:  enums.RunContext,
}

Script_Init :: proc(class: ^Class_Info = nil, name: string = "Script") -> Script {
	resolved_class := class
	if resolved_class == nil {resolved_class = &Script_Class}
	return Script {
		object = Object_Init(resolved_class, name),
		common = Script_Common {
			enabled = true,
			module_state = .Unloaded,
			module_ref = -1,
			execution_state = .NotStarted,
			thread_ref = -1,
		},
	}
}


Script_Set_Source :: proc(script: ^Script, source: string) {
	if script == nil {
		return
	}
	L := script_vm_state(script.signal_registry)
	Script_Common_Set_Source(L, &script.common, source)
}

Script_Set_Enabled :: proc(script: ^Script, enabled: bool) {
	if script == nil {
		return
	}
	Script_Common_Set_Enabled(&script.common, enabled)
}

Script_Get_Enabled :: proc(script: ^Script) -> bool {
	if script == nil {
		return false
	}
	return script.enabled
}

script_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	script := new(Script)
	script^ = Script_Init()
	return &script.object
}

script_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	script := cast(^Script)object
	switch key {
	case "Source":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_READ,
		) {
			_ = vm.RaiseError(L, "Script.Source requires trusted read permission")
			return true
		}
		vm.PushString(L, script.source)
	case "Language":
		vm.PushString(L, Script_Language_Name(&script.common))
	case "Enabled":
		vm.PushBoolean(L, script.enabled)
	case "Disabled":
		vm.PushBoolean(L, !script.enabled)
	case "RunContext":
		return enums.Push_Item_By_Value(L, enum_registry, "RunContext", i64(script.run_context))
	case:
		return false
	}
	return true
}

script_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	script := cast(^Script)object
	switch key {
	case "Source":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_WRITE,
		) {
			_ = vm.RaiseError(L, "Script.Source requires trusted write permission")
			return true
		}
		Script_Set_Source(script, vm.ArgString(L, value_index))
	case "Language":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_WRITE,
		) {
			_ = vm.RaiseError(L, "Script.Language requires trusted write permission")
			return true
		}
		if !Script_Common_Set_Language(L, &script.common, vm.ArgString(L, value_index)) {
			_ = vm.RaiseError(L, "Script.Language is not a valid language name")
		}
	case "Enabled":
		Script_Set_Enabled(script, vm.ArgBoolean(L, value_index))
	case "Disabled":
		Script_Set_Enabled(script, !vm.ArgBoolean(L, value_index))
	case "RunContext":
		run_context := enums.RunContext(
			enums.Arg_Item(L, value_index, enum_registry, "RunContext").value,
		)
		if script.run_context != run_context {
			script.run_context = run_context
			script.restart_requested = true
		}
	case:
		return false
	}
	return true
}

script_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	script := cast(^Script)object
	L := script_vm_state(object.signal_registry)
	require_invalidate_object(&script.common, object)
	Script_Release_Module(L, &script.common)
	Script_Release_Thread(L, &script.common)
	Script_Common_Clear_Plugin_Context(&script.common)
	Script_Release_Runs(&script.common)
	delete(script.source)
	delete(script.bytecode)
	delete(script.language)
	script.language = ""
	script.source = ""
	script.bytecode = nil
	Object_Destroy(object)
	free(script)
}

script_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^Script)source
	dst := cast(^Script)destination

	L := script_vm_state(dst.signal_registry)
	Script_Release_Module(L, &dst.common)
	Script_Release_Thread(L, &dst.common)

	delete(dst.source)
	delete(dst.bytecode)
	dst.source = strings.clone(src.source)
	delete(dst.language)
	dst.language = strings.clone(src.language)
	dst.remote_source = src.remote_source
	dst.bytecode = make([]u8, len(src.bytecode))
	copy(dst.bytecode, src.bytecode)
	Script_Common_Copy_Plugin_Context(&dst.common, &src.common)
	dst.enabled = src.enabled
	dst.run_context = src.run_context
	dst.module_state = .Unloaded
	dst.module_ref = -1
	dst.thread = nil
	dst.thread_ref = -1
	dst.execution_state = .NotStarted
	dst.restart_requested = false
}

Register_Script :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Script_Class,
		script_construct,
		script_destroy,
		get = script_get,
		set = script_set,
		clone = script_clone,
		properties = []string{"Language", "Source", "Enabled", "RunContext"},
	)
}
