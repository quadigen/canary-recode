package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:strings"


ModuleScript_Class := Class_Info {
	name   = "ModuleScript",
	parent = &Instance_Class,
}


ModuleScript_Module_State :: Script_Module_State

ModuleScript :: struct {
	using object: Object,
	using common: Script_Common,
}

ModuleScript_Init :: proc(
	class: ^Class_Info = nil,
	name: string = "ModuleScript",
) -> ModuleScript {
	resolved_class := class
	if resolved_class == nil {resolved_class = &ModuleScript_Class}
	return ModuleScript {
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

ModuleScript_Set_Source :: proc(module: ^ModuleScript, source: string) {
	if module == nil {
		return
	}
	L := script_vm_state(module.signal_registry)
	Script_Common_Set_Source(L, &module.common, source)
}

ModuleScript_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	module := new(ModuleScript)
	module^ = ModuleScript_Init()
	return &module.object
}

ModuleScript_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	module := cast(^ModuleScript)object
	switch key {
	case "Source":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_READ,
		) {
			_ = vm.RaiseError(L, "ModuleScript.Source requires trusted read permission")
			return true
		}
		vm.PushString(L, module.source)
	case "Language":
		vm.PushString(L, Script_Language_Name(&module.common))
	case:
		return false
	}
	return true
}

ModuleScript_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	module := cast(^ModuleScript)object
	switch key {
	case "Source":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_WRITE,
		) {
			_ = vm.RaiseError(L, "ModuleScript.Source requires trusted write permission")
			return true
		}
		ModuleScript_Set_Source(module, vm.ArgString(L, value_index))
	case "Language":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_SOURCE_WRITE,
		) {
			_ = vm.RaiseError(L, "ModuleScript.Language requires trusted write permission")
			return true
		}
		if !Script_Common_Set_Language(L, &module.common, vm.ArgString(L, value_index)) {
			_ = vm.RaiseError(L, "ModuleScript.Language is not a valid language name")
		}
	case:
		return false
	}
	return true
}

ModuleScript_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	module := cast(^ModuleScript)object
	L := script_vm_state(object.signal_registry)
	require_invalidate_object(&module.common, object)
	Script_Release_Module(L, &module.common)
	Script_Release_Thread(L, &module.common)
	Script_Common_Clear_Plugin_Context(&module.common)
	Script_Release_Runs(&module.common)
	delete(module.source)
	delete(module.bytecode)
	delete(module.language)
	module.language = ""
	module.source = ""
	module.bytecode = nil
	Object_Destroy(object)
	free(module)
}

ModuleScript_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^ModuleScript)source
	dst := cast(^ModuleScript)destination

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
	dst.module_state = .Unloaded
	dst.module_ref = -1
	dst.thread = nil
	dst.thread_ref = -1
	dst.execution_state = .NotStarted
}

Register_ModuleScript :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ModuleScript_Class,
		ModuleScript_construct,
		ModuleScript_destroy,
		get = ModuleScript_get,
		set = ModuleScript_set,
		clone = ModuleScript_clone,
		properties = []string{"Language", "Source"},
	)
}
