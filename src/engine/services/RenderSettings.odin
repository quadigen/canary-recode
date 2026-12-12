package services
// wire:service global="RenderSettings"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import renderer "../renderer"
import vm "../vm"

RenderSettings_Class := classes.Class_Info {
	name   = "RenderSettings",
	parent = &Service_Class,
}

// RenderSettings holds the live VSync and frame-rate cap chosen for this
// process. The renderer asks for the effective values every frame (through
// the callbacks wired up in main), so changes made here — or by the editor
// settings UI, project settings, CLI flags, or an export payload — take
// effect without restarting.
//
// VSync:    true presents frames on the display refresh (FIFO); false uses
//           the low-latency performance policy.
// MaxFPS:   frames per second cap; 0 means unlimited.
// Backend:  "Vulkan" or "OpenGL". The backend is chosen when the renderer
//           starts, so changing it takes effect on the next launch.
//           Reading it returns the requested backend once set, otherwise
//           the backend actually in use.
// Potato:   extremely low quality mode for very weak devices. Renders the
//           3D view at quarter resolution with post-processing, shadows,
//           and effects disabled, and caps the frame rate at 30 unless a
//           lower cap already applies.
RenderSettings :: struct {
	using service: Service,
	vsync:         bool,
	vsync_set:     bool,
	max_fps:       int,
	max_fps_set:   bool,
	backend:       string,
	backend_set:   bool,
	potato:        bool,
	potato_set:    bool,
}

render_settings_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(RenderSettings)
	service.service = Service_Init(&RenderSettings_Class, "RenderSettings", data_model)
	return &service.object
}

render_settings_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	classes.Object_Destroy(object)
	free(cast(^RenderSettings)object)
}

Render_Settings_Service :: proc(registry: ^Registry) -> ^RenderSettings {
	if registry == nil {return nil}
	descriptor := Find_Service(registry, "RenderSettings")
	if descriptor == nil || descriptor.object == nil {return nil}
	return cast(^RenderSettings)descriptor.object
}

// Effective values delegate to the renderer callbacks (wired in main) when
// this service has not been given an explicit value, so scripts always read
// back what is actually being applied.
render_settings_effective_vsync :: proc(service: ^RenderSettings) -> bool {
	if service == nil {return false}
	if service.vsync_set {return service.vsync}
	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.classes != nil {
		renderer := service.data_model.registry.classes.renderer
		if renderer != nil && renderer.VSyncEnabled != nil {
			return renderer.VSyncEnabled(renderer.UserData)
		}
	}
	return service.vsync
}

render_settings_effective_max_fps :: proc(service: ^RenderSettings) -> int {
	if service == nil {return 0}
	if service.max_fps_set {return service.max_fps}
	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.classes != nil {
		renderer := service.data_model.registry.classes.renderer
		if renderer != nil && renderer.FrameLimitFPS != nil {
			return renderer.FrameLimitFPS(renderer.UserData)
		}
	}
	return service.max_fps
}

render_settings_effective_backend :: proc(service: ^RenderSettings) -> string {
	if service == nil {return "Vulkan"}
	if service.backend_set && service.backend != "" {return service.backend}
	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.classes != nil {
		if active := service.data_model.registry.classes.renderer; active != nil {
			return renderer.backend_name(active.Active_Backend)
		}
	}
	return "Vulkan"
}

render_settings_effective_potato :: proc(service: ^RenderSettings) -> bool {
	if service == nil {return false}
	if service.potato_set {return service.potato}
	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.mode == .Editor {
		registry := service.data_model.registry
		if descriptor := Find_Service(registry, "Studio");
		   descriptor != nil && descriptor.object != nil {
			studio := cast(^Studio)descriptor.object
			if setting, ok := studio.settings["potato"]; ok {
				if setting.kind == .Boolean {return setting.boolean}
				if setting.kind == .String {
					switch setting.string_val {
					case "On", "on", "true", "True":
						return true
					case "Off", "off", "false", "False":
						return false
					}
				}
			}
		}
	}
	return service.potato
}

render_settings_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^RenderSettings)object
	switch key {
	case "VSync":
		vm.PushBoolean(L, render_settings_effective_vsync(service))
	case "MaxFPS":
		vm.PushNumber(L, f64(render_settings_effective_max_fps(service)))
	case "Backend":
		vm.PushString(L, render_settings_effective_backend(service))
	case "Potato":
		vm.PushBoolean(L, render_settings_effective_potato(service))
	case:
		return false
	}
	return true
}

render_settings_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	service := cast(^RenderSettings)object
	switch key {
	case "VSync":
		if vm.TypeOf(L, value_index) != .Boolean {return false}
		service.vsync = vm.ArgBoolean(L, value_index)
		service.vsync_set = true
	case "MaxFPS":
		if vm.TypeOf(L, value_index) != .Number {return false}
		value := int(vm.ArgNumber(L, value_index))
		if value < 0 {value = 0}
		if value > 1000 {value = 1000}
		service.max_fps = value
		service.max_fps_set = true
	case "Backend":
		if vm.TypeOf(L, value_index) != .String {return false}
		backend, backend_ok := Render_Backend_From_String(vm.ArgString(L, value_index))
		if !backend_ok || backend == .Default {return false}
		service.backend = Render_Backend_Name(backend)
		service.backend_set = true
	case "Potato":
		if vm.TypeOf(L, value_index) != .Boolean {return false}
		service.potato = vm.ArgBoolean(L, value_index)
		service.potato_set = true
	case:
		return false
	}
	return true
}

Register_RenderSettings_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&RenderSettings_Class,
		render_settings_construct,
		render_settings_destroy,
		creatable = false,
		get = render_settings_get,
		set = render_settings_set,
		properties = []string{"VSync", "MaxFPS", "Backend", "Potato"},
	)
}
