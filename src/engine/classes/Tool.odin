package classes

import "core:strings"

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"

Tool_Class := Class_Info {
	name   = "Tool",
	parent = &Instance_Class,
}

Tool :: struct {
	using object:           Object,
	enabled:                bool,
	requires_handle:        bool,
	can_be_dropped:         bool,
	grip:                   datatypes.CFrame,
	tool_tip:               string,
	texture_id:             string,
	manual_activation_only: bool,
	active:                 bool,
	equipped:               ^signals.Signal,
	unequipped:             ^signals.Signal,
	activated:              ^signals.Signal,
	deactivated:            ^signals.Signal,
}

Tool_Init :: proc() -> Tool {
	return Tool {
		object = Object_Init(&Tool_Class),
		enabled = true,
		requires_handle = true,
		can_be_dropped = true,
		grip = datatypes.CFrame_Identity,
	}
}

tool_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	tool := new(Tool)
	tool^ = Tool_Init()
	tool.name = "Tool"
	return &tool.object
}

tool_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	tool := cast(^Tool)object
	if tool.equipped != nil {signals.Destroy(tool.equipped)}
	if tool.unequipped != nil {signals.Destroy(tool.unequipped)}
	if tool.activated != nil {signals.Destroy(tool.activated)}
	if tool.deactivated != nil {signals.Destroy(tool.deactivated)}
	delete(tool.tool_tip)
	delete(tool.texture_id)
	Object_Destroy(object)
	free(tool)
}

tool_signal :: proc(tool: ^Tool, slot: ^^signals.Signal) -> ^signals.Signal {
	if slot^ == nil && tool.signal_registry != nil && tool.signal_registry.signal_registry != nil {
		slot^ = signals.Create(tool.signal_registry.signal_registry)
	}
	return slot^
}

Tool_Deactivate :: proc(tool: ^Tool, L: ^vm.State) {
	if tool == nil || !tool.active {return}
	tool.active = false
	if L != nil && tool.deactivated != nil {signals.Fire(L, tool.deactivated)}
}

Tool_Has_Required_Handle :: proc(tool: ^Tool) -> bool {
	if tool == nil {return false}
	if !tool.requires_handle {return true}
	handle := Find_First_Child(&tool.object, "Handle")
	return handle != nil && !handle.destroyed && Is_A_Class(handle, &BasePart_Class)
}

Tool_Notify_Parent_Changed :: proc(object, old_parent, new_parent: ^Object) {
	if object == nil || object.destroyed || !Is_A_Class(object, &Tool_Class) {return}
	was_equipped := old_parent != nil && Is_A_Class(old_parent, &CharacterModel_Class)
	is_equipped := new_parent != nil && Is_A_Class(new_parent, &CharacterModel_Class)
	if was_equipped == is_equipped {return}
	tool := cast(^Tool)object
	L: ^vm.State
	if object.signal_registry != nil && object.signal_registry.vm_state != nil {
		L = object.signal_registry.vm_state.L
	}
	if L == nil {return}
	if was_equipped {
		Tool_Deactivate(tool, L)
		if Tool_Has_Required_Handle(tool) && tool.unequipped != nil {
			signals.Fire(L, tool.unequipped)
		}
	} else if is_equipped && Tool_Has_Required_Handle(tool) && tool.equipped != nil {
		vm.PushNil(L)
		signals.Fire(L, tool.equipped, 1)
		vm.Pop(L)
	}
}

tool_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	tool := cast(^Tool)object
	switch method {
	case "Activate":
		if tool.enabled &&
		   !tool.active &&
		   Tool_Has_Required_Handle(tool) &&
		   tool.parent != nil &&
		   Is_A_Class(tool.parent, &CharacterModel_Class) {
			tool.active = true
			if tool.activated != nil {signals.Fire(L, tool.activated)}
		}
		return 0, true
	case "Deactivate":
		Tool_Deactivate(tool, L)
		return 0, true
	}
	return 0, false
}

tool_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	tool := cast(^Tool)object
	switch key {
	case "Activated":
		if tool_signal(tool, &tool.activated) == nil {return false}
		signals.Push(L, tool.activated)
	case "Deactivated":
		if tool_signal(tool, &tool.deactivated) == nil {return false}
		signals.Push(L, tool.deactivated)
	case "Equipped":
		if tool_signal(tool, &tool.equipped) == nil {return false}
		signals.Push(L, tool.equipped)
	case "Unequipped":
		if tool_signal(tool, &tool.unequipped) == nil {return false}
		signals.Push(L, tool.unequipped)
	case "ManualActivationOnly":
		vm.PushBoolean(L, tool.manual_activation_only)
	case "Enabled":
		vm.PushBoolean(L, tool.enabled)
	case "RequiresHandle":
		vm.PushBoolean(L, tool.requires_handle)
	case "CanBeDropped":
		vm.PushBoolean(L, tool.can_be_dropped)
	case "ToolTip":
		vm.PushString(L, tool.tool_tip)
	case "TextureId":
		vm.PushString(L, tool.texture_id)
	case "Grip":
		datatypes.Push_CFrame(L, datatype_registry, tool.grip)
	case:
		return false
	}
	return true
}

tool_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	tool := cast(^Tool)object
	switch key {
	case "ManualActivationOnly":
		tool.manual_activation_only = vm.ArgBoolean(L, value_index)
	case "Enabled":
		tool.enabled = vm.ArgBoolean(L, value_index)
		if !tool.enabled {tool.active = false}
	case "RequiresHandle":
		tool.requires_handle = vm.ArgBoolean(L, value_index)
		if !Tool_Has_Required_Handle(tool) {Tool_Deactivate(tool, L)}
	case "CanBeDropped":
		tool.can_be_dropped = vm.ArgBoolean(L, value_index)
	case "ToolTip":
		replacement := strings.clone(vm.ArgString(L, value_index))
		delete(tool.tool_tip)
		tool.tool_tip = replacement
	case "TextureId":
		replacement := strings.clone(vm.ArgString(L, value_index))
		delete(tool.texture_id)
		tool.texture_id = replacement
	case "Grip":
		tool.grip = datatypes.Arg_CFrame(L, value_index, datatype_registry)
	case:
		return false
	}
	Object_Fire_Property_Changed(object, key)
	return true
}

tool_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^Tool)source
	dst := cast(^Tool)destination
	dst.enabled = src.enabled
	dst.requires_handle = src.requires_handle
	dst.can_be_dropped = src.can_be_dropped
	dst.grip = src.grip
	dst.tool_tip = strings.clone(src.tool_tip)
	dst.texture_id = strings.clone(src.texture_id)
	dst.manual_activation_only = src.manual_activation_only
	dst.active = false
	dst.equipped = nil
	dst.unequipped = nil
	dst.activated = nil
	dst.deactivated = nil
}

Register_Tool :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Tool_Class,
		tool_construct,
		tool_destroy,
		get = tool_get,
		set = tool_set,
		clone = tool_clone,
		namecall = tool_namecall,
		methods = []string{"Activate", "Deactivate"},
		events = []string{"Activated", "Deactivated", "Equipped", "Unequipped"},
		properties = []string {
			"Enabled",
			"ManualActivationOnly",
			"RequiresHandle",
			"CanBeDropped",
			"ToolTip",
			"TextureId",
			"Grip",
		},
	)
}
