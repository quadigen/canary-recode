package services

// wire:service

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import platform "../platform"
import vm "../vm"
import "core:strings"

WindowService_Class := classes.Class_Info {
	name   = "WindowService",
	parent = &Service_Class,
}

WindowService :: struct {
	using service: Service,
}

window_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(WindowService)
	service.service = Service_Init(&WindowService_Class, "WindowService", data_model)
	return &service.object
}

window_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	classes.Object_Destroy(object)
	free(cast(^WindowService)object)
}

window_service_window :: proc(service: ^WindowService) -> ^platform.Window {
	if service == nil || service.data_model == nil || service.data_model.registry == nil {
		return nil
	}
	renderer := service.data_model.registry.classes.renderer
	if renderer == nil {
		return nil
	}
	return renderer.Window
}

window_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^WindowService)object
	window := window_service_window(service)
	switch key {
	case "Title":
		if window == nil {
			vm.PushNil(L)
		} else {
			vm.PushString(L, string(platform.GetWindowTitle(window)))
		}
	case "Size":
		if window == nil {
			vm.PushNil(L)
		} else {
			width, height: i32
			if platform.GetWindowSize(window, &width, &height) {
				datatypes.Push_Vector2(L, datatype_registry, {f32(width), f32(height)})
			} else {
				vm.PushNil(L)
			}
		}
	case "GetSize", "SetSize", "SetTitle":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

window_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^WindowService)object
	window := window_service_window(service)

	switch method {
	case "GetSize":
		if window == nil {
			vm.PushNil(L)
		} else {
			width, height: i32
			if platform.GetWindowSize(window, &width, &height) {
				datatypes.Push_Vector2(L, datatype_registry, {f32(width), f32(height)})
			} else {
				vm.PushNil(L)
			}
		}
		return 1, true

	case "SetSize":
		width, height := vm.ArgNumber(L, 2), vm.ArgNumber(L, 3)
		valid := width >= 320 && width <= 7680 && height >= 240 && height <= 4320
		ok := window != nil && valid && platform.SetWindowSize(window, i32(width), i32(height))
		vm.PushBoolean(L, ok)
		return 1, true

	case "SetTitle":
		title := vm.ArgString(L, 2)
		if window == nil || len(title) == 0 || len(title) > 256 {
			vm.PushBoolean(L, false)
			return 1, true
		}
		c_title := strings.clone_to_cstring(title)
		defer delete(c_title)
		vm.PushBoolean(L, platform.SetWindowTitle(window, c_title))
		return 1, true

	}
	return 0, false
}

Register_WindowService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&WindowService_Class,
		window_service_construct,
		window_service_destroy,
		creatable = false,
		get = window_service_get,
		namecall = window_service_namecall,
		properties = []string{"Title", "Size"},
		methods = []string{"GetSize", "SetSize", "SetTitle"},
	)
}
