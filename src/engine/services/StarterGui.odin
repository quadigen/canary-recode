package services
// wire:service

import "core:fmt"


import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import guilib "../gui"
import vm "../vm"

StarterGui_Class := classes.Class_Info {
	name   = "StarterGui",
	parent = &Service_Class,
}

StarterGui :: struct {
	using service:                       Service,
	call_count:                          i64,
	show_dev_gui:                        bool,
	process_user_input:                  bool,
	reset_player_gui_on_spawn:           bool,
	screen_orientation:                  enums.ScreenOrientation,
	rtl_text_support:                    enums.RtlTextSupport,
	virtual_cursor_mode:                 enums.VirtualCursorMode,
	clips_descendants_supports_rotation: enums.RolloutState,
}

StarterGui_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(StarterGui)
	service.service = Service_Init(&StarterGui_Class, "StarterGui", data_model)
	service.show_dev_gui = true
	service.reset_player_gui_on_spawn = true
	service.screen_orientation = .Sensor
	return &service.object
}

StarterGui_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^StarterGui)object
	switch key {
	case "ShowDevelopmentGui":
		vm.PushBoolean(L, service.show_dev_gui)
	case "ProcessUserInput":
		vm.PushBoolean(L, service.process_user_input)
	case "ResetPlayerGuiOnSpawn":
		vm.PushBoolean(L, service.reset_player_gui_on_spawn)
	case "ScreenOrientation":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ScreenOrientation",
			i64(service.screen_orientation),
		)
	case "RtlTextSupport":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"RtlTextSupport",
			i64(service.rtl_text_support),
		)
	case "VirtualCursorMode":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"VirtualCursorMode",
			i64(service.virtual_cursor_mode),
		)
	case "ClipsDescendantsSupportsRotation":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"RolloutState",
			i64(service.clips_descendants_supports_rotation),
		)
	case:
		return false
	}
	return true
}

StarterGui_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	service := cast(^StarterGui)object
	switch key {
	case "ShowDevelopmentGui":
		service.show_dev_gui = vm.ArgBoolean(L, value_index)
	case "ProcessUserInput":
		service.process_user_input = vm.ArgBoolean(L, value_index)
	case "ResetPlayerGuiOnSpawn":
		service.reset_player_gui_on_spawn = vm.ArgBoolean(L, value_index)
	case "ScreenOrientation":
		if item := enums.Arg_Item(L, value_index, enum_registry, "ScreenOrientation");
		   item != nil {
			service.screen_orientation = enums.ScreenOrientation(item.value)
		}
	case "RtlTextSupport":
		if item := enums.Arg_Item(L, value_index, enum_registry, "RtlTextSupport"); item != nil {
			service.rtl_text_support = enums.RtlTextSupport(item.value)
		}
	case "VirtualCursorMode":
		if item := enums.Arg_Item(L, value_index, enum_registry, "VirtualCursorMode");
		   item != nil {
			service.virtual_cursor_mode = enums.VirtualCursorMode(item.value)
		}
	case "ClipsDescendantsSupportsRotation":
		if item := enums.Arg_Item(L, value_index, enum_registry, "RolloutState"); item != nil {
			service.clips_descendants_supports_rotation = enums.RolloutState(item.value)
		}
	case:
		return false
	}
	return true
}

StarterGui_Render :: proc(object: ^classes.Object, ctx: ^classes.Class_Step_Context) {
	for child in object.children {
		if classes.Is_A(child, "ScreenGui") {
			classes.ScreenGui_render(child, ctx)
		}
	}
}

StarterGui_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	classes.Object_Destroy(object)
	free(cast(^StarterGui)object)
}

Register_StarterGui_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&StarterGui_Class,
		StarterGui_construct,
		StarterGui_destroy,
		get = StarterGui_get,
		set = StarterGui_set,
		properties = []string {
			"ShowDevelopmentGui",
			"ProcessUserInput",
			"ResetPlayerGuiOnSpawn",
			"ScreenOrientation",
			"RtlTextSupport",
			"VirtualCursorMode",
			"ClipsDescendantsSupportsRotation",
		},
		creatable = false,
	)
}
