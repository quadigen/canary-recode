package services
// wire:service

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import renderer "../renderer"
import vm "../vm"

RenderSettings_Class := classes.Class_Info {
	name   = "RenderSettings",
	parent = &Service_Class,
}

RenderSettings :: struct {
	using service:          Service,
	vsync:                  bool,
	vsync_set:              bool,
	max_fps:                int,
	max_fps_set:            bool,
	backend:                string,
	backend_set:            bool,
	potato:                 bool,
	potato_set:             bool,
	present:                Render_Present_Mode,
	present_set:            bool,
	render_scale:           f32,
	render_scale_set:       bool,
	dynamic_res:            Render_Toggle,
	dynamic_res_set:        bool,
	aa_mode:                Render_AA_Mode,
	aa_set:                 bool,
	shadow_quality:         Render_Shadow_Quality,
	shadow_set:             bool,
	bloom:                  Render_Toggle,
	bloom_set:              bool,
	ambient_occlusion:      Render_Toggle,
	ambient_occlusion_set:  bool,
	screen_reflections:     Render_Toggle,
	screen_reflections_set: bool,
	mobile_optimizations:   Render_Toggle,
	occlusion_culling:      Render_Toggle,
	automatic_lod:          Render_Toggle,
	lod_pixel_error:        f32,
	small_object_pixels:    f32,
}

RENDER_LOD_PIXEL_ERROR :: f32(0.75)
RENDER_SMALL_OBJECT_PIXELS :: f32(0.5)

render_settings_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(RenderSettings)
	service.service = Service_Init(&RenderSettings_Class, "RenderSettings", data_model)
	service.lod_pixel_error = RENDER_LOD_PIXEL_ERROR
	service.small_object_pixels = RENDER_SMALL_OBJECT_PIXELS
	return &service.object
}

render_settings_apply_culling :: proc(
	service: ^RenderSettings,
	filament: ^kineffi.KineFilamentContext,
	potato: bool,
) {
	when ODIN_OS != .JS {
		occlusion, lod := true, true
		pixel_error, small := RENDER_LOD_PIXEL_ERROR, RENDER_SMALL_OBJECT_PIXELS
		if service != nil {
			occlusion = service.occlusion_culling != .Off
			lod = service.automatic_lod != .Off
			pixel_error = service.lod_pixel_error
			small = service.small_object_pixels
		}
		if potato {
			pixel_error = max(pixel_error, 2)
			small = max(small, 1.5)
		}
		kineffi.Kine_Filament_SetCullingOptions(filament, occlusion, lod, small, pixel_error)
	}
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

render_settings_effective_mobile :: proc(service: ^RenderSettings) -> bool {
	if service != nil && service.mobile_optimizations != .Default {
		return service.mobile_optimizations == .On
	}
	return #config(KINE_ANDROID, false)
}

render_settings_effective_present :: proc(service: ^RenderSettings) -> string {
	if service == nil {return "Default"}
	if service.present_set {return Render_Present_Mode_Name(service.present)}
	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.classes != nil {
		renderer := service.data_model.registry.classes.renderer
		if renderer != nil && renderer.PresentPolicy != nil {
			switch renderer.PresentPolicy(renderer.UserData) {
			case 0:
				return "Fast"
			case 2:
				return "FIFO"
			case 3:
				return "Mailbox"
			case 4:
				return "Immediate"
			case 5:
				return "Relaxed"
			}
		}
	}
	return "Default"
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
	case "PresentMode":
		vm.PushString(L, render_settings_effective_present(service))
	case "RenderScale":
		vm.PushNumber(L, f64(service.render_scale_set ? service.render_scale : 1))
	case "DynamicResolution":
		vm.PushString(
			L,
			Render_Toggle_Name(service.dynamic_res_set ? service.dynamic_res : .Default),
		)
	case "AntiAliasing":
		vm.PushString(L, Render_AA_Mode_Name(service.aa_set ? service.aa_mode : .Default))
	case "ShadowQuality":
		vm.PushString(
			L,
			Render_Shadow_Quality_Name(service.shadow_set ? service.shadow_quality : .Default),
		)
	case "Bloom":
		vm.PushString(L, Render_Toggle_Name(service.bloom_set ? service.bloom : .Default))
	case "AmbientOcclusion":
		vm.PushString(
			L,
			Render_Toggle_Name(
				service.ambient_occlusion_set ? service.ambient_occlusion : .Default,
			),
		)
	case "ScreenReflections":
		vm.PushString(
			L,
			Render_Toggle_Name(
				service.screen_reflections_set ? service.screen_reflections : .Default,
			),
		)
	case "MobileOptimizations":
		vm.PushString(L, Render_Toggle_Name(service.mobile_optimizations))
	case "OcclusionCulling":
		vm.PushString(L, Render_Toggle_Name(service.occlusion_culling))
	case "AutomaticLOD":
		vm.PushString(L, Render_Toggle_Name(service.automatic_lod))
	case "LODPixelError":
		vm.PushNumber(L, f64(service.lod_pixel_error))
	case "SmallObjectPixels":
		vm.PushNumber(L, f64(service.small_object_pixels))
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
	case "PresentMode":
		if vm.TypeOf(L, value_index) != .String {return false}
		mode, mode_ok := Render_Present_Mode_From_String(vm.ArgString(L, value_index))
		if !mode_ok {return false}
		service.present = mode
		service.present_set = true
	case "RenderScale":
		if vm.TypeOf(L, value_index) != .Number {return false}
		value := f32(vm.ArgNumber(L, value_index))
		if value < 0.25 || value > 2 {return false}
		service.render_scale = value
		service.render_scale_set = true
	case "DynamicResolution":
		if vm.TypeOf(L, value_index) != .String {return false}
		mode, mode_ok := Render_Toggle_From_String(vm.ArgString(L, value_index))
		if !mode_ok {return false}
		service.dynamic_res = mode
		service.dynamic_res_set = true
	case "AntiAliasing":
		if vm.TypeOf(L, value_index) != .String {return false}
		mode, mode_ok := Render_AA_Mode_From_String(vm.ArgString(L, value_index))
		if !mode_ok {return false}
		service.aa_mode = mode
		service.aa_set = true
	case "ShadowQuality":
		if vm.TypeOf(L, value_index) != .String {return false}
		mode, mode_ok := Render_Shadow_Quality_From_String(vm.ArgString(L, value_index))
		if !mode_ok {return false}
		service.shadow_quality = mode
		service.shadow_set = true
	case "Bloom":
		if vm.TypeOf(L, value_index) != .String {return false}
		mode, mode_ok := Render_Toggle_From_String(vm.ArgString(L, value_index))
		if !mode_ok {return false}
		service.bloom = mode
		service.bloom_set = true
	case "AmbientOcclusion":
		if vm.TypeOf(L, value_index) != .String {return false}
		mode, mode_ok := Render_Toggle_From_String(vm.ArgString(L, value_index))
		if !mode_ok {return false}
		service.ambient_occlusion = mode
		service.ambient_occlusion_set = true
	case "ScreenReflections":
		if vm.TypeOf(L, value_index) != .String {return false}
		mode, mode_ok := Render_Toggle_From_String(vm.ArgString(L, value_index))
		if !mode_ok {return false}
		service.screen_reflections = mode
		service.screen_reflections_set = true
	case "OcclusionCulling", "AutomaticLOD", "MobileOptimizations":
		if vm.TypeOf(L, value_index) != .String {return false}
		mode, mode_ok := Render_Toggle_From_String(vm.ArgString(L, value_index))
		if !mode_ok {return false}
		if key == "MobileOptimizations" {
			service.mobile_optimizations = mode
		} else if key == "OcclusionCulling" {
			service.occlusion_culling = mode
		} else {
			service.automatic_lod = mode
		}
	case "LODPixelError", "SmallObjectPixels":
		if vm.TypeOf(L, value_index) != .Number {return false}
		value := f32(vm.ArgNumber(L, value_index))
		if !(value >= 0 && value <= 16) {return false}
		if key == "LODPixelError" {
			service.lod_pixel_error = value
		} else {
			service.small_object_pixels = value
		}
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
		properties = []string {
			"VSync",
			"MaxFPS",
			"Backend",
			"Potato",
			"PresentMode",
			"RenderScale",
			"DynamicResolution",
			"AntiAliasing",
			"ShadowQuality",
			"Bloom",
			"AmbientOcclusion",
			"ScreenReflections",
			"MobileOptimizations",
			"OcclusionCulling",
			"AutomaticLOD",
			"LODPixelError",
			"SmallObjectPixels",
		},
	)
}
