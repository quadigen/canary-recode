package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:strings"

LocalScript_Class := Class_Info {
	name   = "LocalScript",
	parent = &BaseScript_Class,
}

LocalScript :: struct {
	using object: Object,
	using common: Script_Common,
}

LocalScript_Init :: proc(class: ^Class_Info = nil, name: string = "LocalScript") -> LocalScript {
	resolved_class := class
	if resolved_class == nil {resolved_class = &LocalScript_Class}
	return LocalScript {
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

LocalScript_Set_Source :: proc(script: ^LocalScript, source: string) {
	if script == nil {
		return
	}
	L := script_vm_state(script.signal_registry)
	Script_Common_Set_Source(L, &script.common, source)
}

LocalScript_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	script := new(LocalScript)
	script^ = LocalScript_Init()
	return &script.object
}

LocalScript_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	script := cast(^LocalScript)object
	switch key {
	case "Source":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_READ,
		) {
			_ = vm.RaiseError(L, "LocalScript.Source requires trusted read permission")
			return true
		}
		vm.PushString(L, script.source)
	case "Language":
		vm.PushString(L, Script_Language_Name(&script.common))
	case "Enabled":
		vm.PushBoolean(L, script.enabled)
	case "Disabled":
		vm.PushBoolean(L, !script.enabled)
	case:
		return false
	}
	return true
}

LocalScript_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	script := cast(^LocalScript)object
	switch key {
	case "Source":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_WRITE,
		) {
			_ = vm.RaiseError(L, "LocalScript.Source requires trusted write permission")
			return true
		}
		LocalScript_Set_Source(script, vm.ArgString(L, value_index))
	case "Language":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_WRITE,
		) {
			_ = vm.RaiseError(L, "LocalScript.Language requires trusted write permission")
			return true
		}
		if !Script_Common_Set_Language(L, &script.common, vm.ArgString(L, value_index)) {
			_ = vm.RaiseError(L, "LocalScript.Language is not a valid language name")
		}
	case "Enabled":
		Script_Common_Set_Enabled(&script.common, vm.ArgBoolean(L, value_index))
	case "Disabled":
		Script_Common_Set_Enabled(&script.common, !vm.ArgBoolean(L, value_index))
	case:
		return false
	}
	return true
}

LocalScript_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	script := cast(^LocalScript)object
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

LocalScript_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^LocalScript)source
	dst := cast(^LocalScript)destination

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
	dst.module_state = .Unloaded
	dst.module_ref = -1
	dst.thread = nil
	dst.thread_ref = -1
	dst.execution_state = .NotStarted
	dst.restart_requested = false
}

Register_LocalScript :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&LocalScript_Class,
		LocalScript_construct,
		LocalScript_destroy,
		get = LocalScript_get,
		set = LocalScript_set,
		clone = LocalScript_clone,
		properties = []string{"Language", "Source", "Enabled"},
	)
}
