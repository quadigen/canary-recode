package services
// wire:service

import "core:strings"

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

HTMLRenderer_Class := classes.Class_Info {
	name   = "HTMLRenderer",
	parent = &Service_Class,
}

HTMLRenderer :: struct {
	using service: Service,
	views:         [dynamic]u64,
	call_count:    i64,
	supported:     bool,
}

HTMLRenderer_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(HTMLRenderer)
	service.service = Service_Init(&HTMLRenderer_Class, "HTMLRenderer", data_model)
	when ODIN_OS == .JS {
		service.supported = false
	} else {
		service.supported =
			kineffi.Kine_Html_Ensure_Embedded() &&
			kineffi.Kine_Html_Initialize(cstring("src/engine/assets"))
	}
	return &service.object
}

HTMLRenderer_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^HTMLRenderer)object
	for handle in service.views {
		kineffi.Kine_Html_Destroy_View(handle)
	}
	delete(service.views)
	classes.Object_Destroy(object)
	free(service)
}

html_renderer_find_view :: proc(service: ^HTMLRenderer, handle: u64) -> bool {
	if service == nil || handle == 0 {return false}
	for existing in service.views {
		if existing == handle {return true}
	}
	return false
}

HTMLRenderer_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^HTMLRenderer)object
	switch key {
	case "IsSupported", "Available":
		vm.PushBoolean(L, service.supported)
	case "CallCount":
		vm.PushNumber(L, f64(service.call_count))
	case "CreateView",
	     "DestroyView",
	     "LoadHTML",
	     "LoadURL",
	     "Resize",
	     "ExecuteJavaScript",
	     "GetText",
	     "SetText",
	     "RenderView",
	     "Focus",
	     "Blur",
	     "MouseMove",
	     "MouseDown",
	     "MouseUp",
	     "Scroll",
	     "KeyDown",
	     "KeyUp",
	     "TextInput":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

HTMLRenderer_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^HTMLRenderer)object
	service.call_count += 1

	switch method {
	case "CreateView":
		width := u32(max(vm.ArgNumber(L, 2), 1))
		height := u32(max(vm.ArgNumber(L, 3), 1))
		handle := kineffi.Kine_Html_Create_View(width, height)
		if handle != 0 {append(&service.views, handle)}
		vm.PushNumber(L, f64(handle))
		return 1, true

	case "DestroyView":
		handle := u64(vm.ArgNumber(L, 2))
		if html_renderer_find_view(service, handle) {
			kineffi.Kine_Html_Destroy_View(handle)
			for i in 0 ..< len(service.views) {
				if service.views[i] == handle {
					ordered_remove(&service.views, i)
					break
				}
			}
			vm.PushBoolean(L, true)
		} else {
			vm.PushBoolean(L, false)
		}
		return 1, true

	case "LoadHTML":
		handle := u64(vm.ArgNumber(L, 2))
		html := strings.clone_to_cstring(vm.ArgString(L, 3))
		base_url := strings.clone_to_cstring(vm.ArgOptionalString(L, 4))
		ok :=
			html_renderer_find_view(service, handle) &&
			kineffi.Kine_Html_Load_HTML(handle, html, base_url)
		delete(html)
		delete(base_url)
		vm.PushBoolean(L, ok)
		return 1, true

	case "LoadURL":
		handle := u64(vm.ArgNumber(L, 2))
		url := strings.clone_to_cstring(vm.ArgString(L, 3))
		ok :=
			html_renderer_find_view(service, handle) &&
			kineffi.Kine_Html_Load_URL(handle, url)
		delete(url)
		vm.PushBoolean(L, ok)
		return 1, true

	case "Resize":
		handle := u64(vm.ArgNumber(L, 2))
		width := u32(max(vm.ArgNumber(L, 3), 1))
		height := u32(max(vm.ArgNumber(L, 4), 1))
		vm.PushBoolean(
			L,
			html_renderer_find_view(service, handle) &&
			kineffi.Kine_Html_Resize_View(handle, width, height),
		)
		return 1, true

	case "RenderView":
		handle := u64(vm.ArgNumber(L, 2))
		vm.PushBoolean(
			L,
			html_renderer_find_view(service, handle) &&
			kineffi.Kine_Html_Render_View(handle),
		)
		return 1, true

	case "SetText":
		handle := u64(vm.ArgNumber(L, 2))
		value := strings.clone_to_cstring(vm.ArgString(L, 3))
		ok :=
			html_renderer_find_view(service, handle) &&
			kineffi.Kine_Html_Set_Text(handle, value)
		delete(value)
		vm.PushBoolean(L, ok)
		return 1, true

	case "GetText":
		handle := u64(vm.ArgNumber(L, 2))
		buffer: [65536]u8
		length := kineffi.Kine_Html_Get_Text(handle, &buffer[0], u64(len(buffer)))
		length = min(length, u64(len(buffer) - 1))
		vm.PushString(L, string(buffer[:int(length)]))
		return 1, true

	case "ExecuteJavaScript":
		handle := u64(vm.ArgNumber(L, 2))
		script := strings.clone_to_cstring(vm.ArgString(L, 3))
		buffer: [16384]u8
		ok :=
			html_renderer_find_view(service, handle) &&
			kineffi.Kine_Html_Evaluate(handle, script, &buffer[0], u64(len(buffer)))
		delete(script)
		if ok {
			end := strings.index_byte(string(buffer[:]), 0)
			if end < 0 {end = len(buffer)}
			vm.PushString(L, string(buffer[:end]))
		} else {
			vm.PushNil(L)
		}
		return 1, true

	case "Focus", "Blur":
		handle := u64(vm.ArgNumber(L, 2))
		if html_renderer_find_view(service, handle) {
			kineffi.Kine_Html_Focus(handle, method == "Focus")
			vm.PushBoolean(L, true)
		} else {
			vm.PushBoolean(L, false)
		}
		return 1, true

	case "MouseMove", "MouseDown", "MouseUp":
		handle := u64(vm.ArgNumber(L, 2))
		event_type: i32 = 0
		if method == "MouseDown" {event_type = 1}
		if method == "MouseUp" {event_type = 2}
		x := i32(vm.ArgNumber(L, 3))
		y := i32(vm.ArgNumber(L, 4))
		button := i32(vm.ArgOptionalNumber(L, 5))
		if html_renderer_find_view(service, handle) {
			kineffi.Kine_Html_Mouse(handle, event_type, x, y, button)
			vm.PushBoolean(L, true)
		} else {
			vm.PushBoolean(L, false)
		}
		return 1, true

	case "Scroll":
		handle := u64(vm.ArgNumber(L, 2))
		delta_x := f32(vm.ArgNumber(L, 3))
		delta_y := f32(vm.ArgNumber(L, 4))
		if html_renderer_find_view(service, handle) {
			kineffi.Kine_Html_Scroll(handle, delta_x, delta_y)
			vm.PushBoolean(L, true)
		} else {
			vm.PushBoolean(L, false)
		}
		return 1, true

	case "KeyDown", "KeyUp":
		handle := u64(vm.ArgNumber(L, 2))
		scancode := i32(vm.ArgNumber(L, 3))
		modifiers := u32(vm.ArgOptionalNumber(L, 4))
		if html_renderer_find_view(service, handle) {
			event_type: i32 = 0
			if method == "KeyUp" {event_type = 1}
			kineffi.Kine_Html_Key(handle, event_type, scancode, modifiers)
			vm.PushBoolean(L, true)
		} else {
			vm.PushBoolean(L, false)
		}
		return 1, true

	case "TextInput":
		handle := u64(vm.ArgNumber(L, 2))
		value := strings.clone_to_cstring(vm.ArgString(L, 3))
		ok := html_renderer_find_view(service, handle)
		if ok {kineffi.Kine_Html_Text(handle, value)}
		delete(value)
		vm.PushBoolean(L, ok)
		return 1, true
	}
	return 0, false
}

Register_HTMLRenderer_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&HTMLRenderer_Class,
		HTMLRenderer_construct,
		HTMLRenderer_destroy,
		creatable = false,
		get = HTMLRenderer_get,
		namecall = HTMLRenderer_namecall,
	)
}
