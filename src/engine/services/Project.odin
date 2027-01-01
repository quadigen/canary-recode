#+build !js
// wire:service
package services
import assetstore "../assetstore"
import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import fsutil "../fsutil"
import profiling "../profiling"
import serializer "../serializer"
import git "../util/git"
import tracy "../util/odin-tracy"
import vm "../vm"
import "base:runtime"
import "core:bytes"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"
import "vendor:sdl3"

Project_Class := classes.Class_Info {
	name   = "Project",
	parent = &Service_Class,
}

Project_State_Provider :: proc(service: ^ProjectService) -> ^vm.State

Project_Entry :: struct {
	name:      string,
	path:      string,
	type_name: string,
}

Project_Directory_Job :: struct {
	path:    string,
	entries: []Project_Entry,
	worker:  ^thread.Thread,
	ok:      bool,
}

Project_Directory_Cache :: struct {
	entries:   []Project_Entry,
	last_scan: time.Time,
	loaded:    bool,
	pending:   bool,
}

PROJECT_DIRECTORY_MAX_WORKERS :: 4
PROJECT_DIRECTORY_REFRESH_INTERVAL :: 2 * time.Second

ProjectService :: struct {
	using service:       Service,
	call_count:          i64,
	projects:            [dynamic]KinemiumProject,
	registry_path:       string,
	active_project_path: string,
	autosave_elapsed:    f32,
	autosave_worker:     ^thread.Thread,
	autosave_suspended:  bool,
	exit_approved:       bool,
	skip_exit_save:      bool,
	snapshot_stamp:      Project_Snapshot_Stamp,
	vm_state:            ^vm.State,
	vm_state_provider:   Project_State_Provider,
	directory_cache:     map[string]Project_Directory_Cache,
	directory_jobs:      [dynamic]^Project_Directory_Job,
}

KinemiumProject :: struct {
	name:           string,
	engine_version: string,
	icon:           string,
	path:           string,
	description:    string,
	dimension:      string,
}

KinemiumProjectList :: struct {
	projects: []KinemiumProject,
}

PROJECT_ENGINE_VERSION :: "1.19.0-dev"


Project_Bind_State :: proc(service: ^ProjectService, state: ^vm.State) {
	if service != nil {service.vm_state = state}
}

Project_Set_State_Provider :: proc(service: ^ProjectService, provider: Project_State_Provider) {
	if service != nil {service.vm_state_provider = provider}
}

Project_Resolve_State :: proc(service: ^ProjectService) -> ^vm.State {
	if service == nil {return nil}
	if service.vm_state_provider != nil {
		return service.vm_state_provider(service)
	}
	return service.vm_state
}

Project_Get_Projects :: proc(service: ^ProjectService) -> []KinemiumProject {
	if service == nil {return nil}
	return service.projects[:]
}

Project_Get_By_Path :: proc(service: ^ProjectService, path: string) -> ^KinemiumProject {
	if service == nil {return nil}
	index, found := Project_Find_By_Path(service, path)
	if !found {return nil}
	return &service.projects[index]
}

Project_Name_Is_Valid :: proc(name: string) -> bool {
	_, ok := Project_Name_Validation_Error(name)
	return ok
}

Project_Game_Settings :: struct {
	name:               string,
	version:            string,
	icon:               string,
	vsync:              bool,
	max_fps:            int,
	backend:            string,
	potato:             bool,
	present_mode:       string,
	swapchain_images:   int,
	quality_preset:     string,
	render_scale:       f32,
	dynamic_res:        string,
	aa_mode:            string,
	shadow_quality:     string,
	bloom:              string,
	ambient_occlusion:  string,
	screen_reflections: string,
	window_fullscreen:  bool,
	window_borderless:  bool,
	window_lock_size:   bool,
	window_width:       int,
	window_height:      int,
	ui_scale:           f32,
	crash_reporting:    bool,
	audio_volume:       int,
	audio_muted:        bool,
	physics_substeps:   int,
	physics_max_dt:     f32,
}

project_game_settings_destroy :: proc(settings: ^Project_Game_Settings) {
	if settings == nil {return}
	delete(settings.name)
	delete(settings.version)
	delete(settings.icon)
	delete(settings.backend)
	delete(settings.present_mode)
	delete(settings.quality_preset)
	delete(settings.dynamic_res)
	delete(settings.aa_mode)
	delete(settings.shadow_quality)
	delete(settings.bloom)
	delete(settings.ambient_occlusion)
	delete(settings.screen_reflections)
	settings^ = {}
}

project_game_settings_path :: proc(
	project_path: string,
	create_directory: bool = false,
) -> (
	string,
	bool,
) {
	if project_path == "" {return "", false}
	directory, directory_err := filepath.join(
		[]string{project_path, ".kinemium"},
		context.allocator,
	)
	if directory_err != nil {return "", false}
	defer delete(directory)
	if create_directory && !os.is_directory(directory) {
		if err := fsutil.Make_Directory_All(directory); err != nil && !os.is_directory(directory) {
			return "", false
		}
	}
	path, path_err := filepath.join([]string{directory, "game-settings.json"}, context.allocator)
	return path, path_err == nil
}

project_game_settings_defaults :: proc(project: ^KinemiumProject) -> Project_Game_Settings {
	if project == nil {return {}}
	name := project.name
	if name == "" {name = "Untitled Game"}
	return Project_Game_Settings {
		name = strings.clone(name),
		version = strings.clone("1.0.0"),
		icon = "",
		vsync = true,
		max_fps = 0,
		backend = strings.clone("Vulkan"),
		present_mode = strings.clone("Default"),
		quality_preset = strings.clone("Default"),
		dynamic_res = strings.clone("Default"),
		aa_mode = strings.clone("Default"),
		shadow_quality = strings.clone("Default"),
		bloom = strings.clone("Default"),
		ambient_occlusion = strings.clone("Default"),
		screen_reflections = strings.clone("Default"),
		crash_reporting = true,
		audio_volume = 100,
	}
}

project_game_settings_read :: proc(service: ^ProjectService) -> (Project_Game_Settings, bool) {
	project := Project_Get_Active(service)
	if project == nil {return {}, false}
	settings := project_game_settings_defaults(project)
	path, path_ok := project_game_settings_path(project.path)
	if !path_ok {return settings, true}
	defer delete(path)
	if !os.is_file(path) || !project_file_size_bounded(path, 64 * 1024) {
		return settings, true
	}
	data, read_err := os.read_entire_file(path, context.allocator)
	if read_err != nil {return settings, true}
	defer delete(data)
	value, parse_err := json.parse_string(
		string(data),
		parse_integers = false,
		allocator = context.allocator,
	)
	if parse_err != nil {return settings, true}
	defer json.destroy_value(value)
	object, object_ok := value.(json.Object)
	if !object_ok {return settings, true}
	if raw, found := object["name"]; found {
		if typed, ok := raw.(json.String); ok && project_game_name_valid(string(typed)) {
			delete(settings.name)
			settings.name = strings.clone(string(typed))
		}
	}
	if raw, found := object["version"]; found {
		if typed, ok := raw.(json.String); ok && project_game_version_valid(string(typed)) {
			delete(settings.version)
			settings.version = strings.clone(string(typed))
		}
	}
	if raw, found := object["icon"]; found {
		if typed, ok := raw.(json.String);
		   ok && project_game_icon_valid(project.path, string(typed)) {
			delete(settings.icon)
			settings.icon = strings.clone(string(typed))
		}
	}
	if raw, found := object["vsync"]; found {
		if typed, ok := raw.(json.Boolean); ok {
			settings.vsync = bool(typed)
		}
	}
	if raw, found := object["maxFPS"]; found {
		#partial switch typed in raw {
		case json.Integer:
			if typed >= 0 && typed <= 1000 {settings.max_fps = int(typed)}
		case json.Float:
			if typed >= 0 && typed <= 1000 && typed == f64(int(typed)) {
				settings.max_fps = int(typed)
			}
		}
	}
	if raw, found := object["rendererBackend"]; found {
		if typed, ok := raw.(json.String); ok {
			if backend, backend_ok := Render_Backend_From_String(string(typed));
			   backend_ok && backend != .Default {
				delete(settings.backend)
				settings.backend = strings.clone(Render_Backend_Name(backend))
			}
		}
	}
	if raw, found := object["potato"]; found {
		if typed, ok := raw.(json.Boolean); ok {
			settings.potato = bool(typed)
		}
	}
	if raw, found := object["presentMode"]; found {
		if typed, ok := raw.(json.String); ok {
			if mode, mode_ok := Render_Present_Mode_From_String(string(typed)); mode_ok {
				delete(settings.present_mode)
				settings.present_mode = strings.clone(Render_Present_Mode_Name(mode))
			}
		}
	}
	if raw, found := object["swapchainImages"]; found {
		#partial switch typed in raw {
		case json.Integer:
			if Render_Swapchain_Images_Valid(int(typed)) {settings.swapchain_images = int(typed)}
		case json.Float:
			if typed >= 0 &&
			   typed <= 8 &&
			   typed == f64(int(typed)) &&
			   Render_Swapchain_Images_Valid(int(typed)) {
				settings.swapchain_images = int(typed)
			}
		}
	}
	read_mode_string :: proc(object: json.Object, key: string, target: ^string) {
		if raw, found := object[key]; found {
			if typed, ok := raw.(json.String); ok {
				delete(target^)
				target^ = strings.clone(string(typed))
			}
		}
	}
	read_mode_string(object, "qualityPreset", &settings.quality_preset)
	read_mode_string(object, "dynamicResolution", &settings.dynamic_res)
	read_mode_string(object, "aaMode", &settings.aa_mode)
	read_mode_string(object, "shadowQuality", &settings.shadow_quality)
	read_mode_string(object, "bloom", &settings.bloom)
	read_mode_string(object, "ambientOcclusion", &settings.ambient_occlusion)
	read_mode_string(object, "screenSpaceReflections", &settings.screen_reflections)
	read_number :: proc(
		object: json.Object,
		key: string,
		target: ^f32,
		min_value: f32,
		max_value: f32,
	) {
		if raw, found := object[key]; found {
			#partial switch typed in raw {
			case json.Integer:
				if f32(typed) >= min_value && f32(typed) <= max_value {target^ = f32(typed)}
			case json.Float:
				if f32(typed) >= min_value && f32(typed) <= max_value {target^ = f32(typed)}
			}
		}
	}
	read_number(object, "renderScale", &settings.render_scale, 0, 2)
	read_number(object, "uiScale", &settings.ui_scale, 0, 3)
	read_number(object, "physicsMaxDt", &settings.physics_max_dt, 0, 1)
	read_int :: proc(
		object: json.Object,
		key: string,
		target: ^int,
		min_value: int,
		max_value: int,
	) {
		if raw, found := object[key]; found {
			#partial switch typed in raw {
			case json.Integer:
				if int(typed) >= min_value && int(typed) <= max_value {target^ = int(typed)}
			case json.Float:
				if typed >= f64(min_value) && typed <= f64(max_value) && typed == f64(int(typed)) {
					target^ = int(typed)
				}
			}
		}
	}
	read_int(object, "windowWidth", &settings.window_width, 0, 65535)
	read_int(object, "windowHeight", &settings.window_height, 0, 65535)
	read_int(object, "audioVolume", &settings.audio_volume, 0, 100)
	read_int(object, "physicsSubsteps", &settings.physics_substeps, 0, 8)
	read_bool :: proc(object: json.Object, key: string, target: ^bool) {
		if raw, found := object[key]; found {
			if typed, ok := raw.(json.Boolean); ok {target^ = bool(typed)}
		}
	}
	read_bool(object, "fullscreen", &settings.window_fullscreen)
	read_bool(object, "borderless", &settings.window_borderless)
	read_bool(object, "lockWindowSize", &settings.window_lock_size)
	read_bool(object, "crashReporting", &settings.crash_reporting)
	read_bool(object, "audioMuted", &settings.audio_muted)
	return settings, true
}

project_game_version_valid :: proc(version: string) -> bool {
	if len(version) == 0 || len(version) > 32 {return false}
	components := 1
	component_digits := 0
	for c in version {
		if c == '.' {
			if component_digits == 0 || components >= 3 {return false}
			components += 1
			component_digits = 0
		} else if c >= '0' && c <= '9' {
			component_digits += 1
		} else {
			return false
		}
	}
	return components == 3 && component_digits > 0
}

project_game_name_valid :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > 128 {return false}
	has_non_whitespace := false
	for c in name {
		if c < 32 || c == 127 {return false}
		if c != ' ' && c != '\t' {
			has_non_whitespace = true
		}
	}
	return has_non_whitespace
}


project_game_icon_valid :: proc(project_path, icon: string) -> bool {
	if icon == "" {return true}
	ext := filepath.ext(icon)
	is_ico := strings.equal_fold(ext, ".ico")
	is_png := strings.equal_fold(ext, ".png")
	if len(icon) > 512 ||
	   !strings.has_prefix(icon, "assets/") ||
	   strings.contains(icon, "..") ||
	   strings.contains(icon, "\\") ||
	   strings.contains(icon, ":") ||
	   (!is_ico && !is_png) {
		return false
	}
	absolute, err := filepath.join([]string{project_path, icon}, context.allocator)
	if err != nil {return false}
	defer delete(absolute)
	info, stat_err := os.lstat(absolute, context.allocator)
	if stat_err != nil {return false}
	defer os.file_info_delete(info, context.allocator)
	if info.type != .Regular || info.size > 16 * 1024 * 1024 {return false}
	header, header_err := os.read_entire_file(absolute, context.allocator)
	if header_err != nil {return false}
	defer delete(header)
	if is_png {
		signature := [8]u8{0x89, 'P', 'N', 'G', 0x0d, 0x0a, 0x1a, 0x0a}
		if len(header) < len(signature) {return false}
		for byte, i in signature {
			if header[i] != byte {return false}
		}
		return true
	}

	return(
		len(header) >= 4 &&
		header[0] == 0 &&
		header[1] == 0 &&
		(header[2] == 1 || header[2] == 2) &&
		(header[3] != 0 || len(header) > 4) \
	)
}

Project_Get_Game_Settings :: proc(service: ^ProjectService) -> (Project_Game_Settings, bool) {
	return project_game_settings_read(service)
}


Project_Render_Settings :: proc(registry: ^Registry) -> (Render_Settings, bool) {
	if registry == nil {return {}, false}
	descriptor := Find_Service(registry, "Project")
	if descriptor == nil || descriptor.object == nil {return {}, false}
	settings, ok := Project_Get_Game_Settings(cast(^ProjectService)descriptor.object)
	if !ok {return {}, false}
	defer project_game_settings_destroy(&settings)
	backend, backend_ok := Render_Backend_From_String(settings.backend)
	if !backend_ok {backend = .Vulkan}
	present, present_ok := Render_Present_Mode_From_String(settings.present_mode)
	if !present_ok {present = .Default}
	quality, quality_ok := Render_Quality_Preset_From_String(settings.quality_preset)
	if !quality_ok {quality = .Default}
	dyn_res, dyn_ok := Render_Toggle_From_String(settings.dynamic_res)
	if !dyn_ok {dyn_res = .Default}
	aa_mode, aa_ok := Render_AA_Mode_From_String(settings.aa_mode)
	if !aa_ok {aa_mode = .Default}
	shadow_quality, shadow_ok := Render_Shadow_Quality_From_String(settings.shadow_quality)
	if !shadow_ok {shadow_quality = .Default}
	bloom, bloom_ok := Render_Toggle_From_String(settings.bloom)
	if !bloom_ok {bloom = .Default}
	ao, ao_ok := Render_Toggle_From_String(settings.ambient_occlusion)
	if !ao_ok {ao = .Default}
	ssr, ssr_ok := Render_Toggle_From_String(settings.screen_reflections)
	if !ssr_ok {ssr = .Default}
	return Render_Settings {
			vsync = settings.vsync,
			max_fps = settings.max_fps,
			backend = backend,
			potato = settings.potato,
			present = present,
			swapchain_images = settings.swapchain_images,
			quality_preset = quality,
			render_scale = settings.render_scale,
			dynamic_res = dyn_res,
			aa_mode = aa_mode,
			shadow_quality = shadow_quality,
			bloom = bloom,
			ambient_occlusion = ao,
			screen_reflections = ssr,
			window_fullscreen = settings.window_fullscreen,
			window_borderless = settings.window_borderless,
			window_lock_size = settings.window_lock_size,
			window_width = settings.window_width,
			window_height = settings.window_height,
			ui_scale = settings.ui_scale,
			crash_reporting = settings.crash_reporting,
			audio_volume = settings.audio_volume,
			audio_muted = settings.audio_muted,
			physics_substeps = settings.physics_substeps,
			physics_max_dt = settings.physics_max_dt,
		},
		true
}

Project_Set_Game_Settings :: proc(
	service: ^ProjectService,
	name, version, icon: string,
	vsync: bool = true,
	max_fps: int = 0,
	backend: string = "Vulkan",
	potato: bool = false,
	present_mode: string = "Default",
	swapchain_images: int = 0,
	quality_preset: string = "Default",
	render_scale: f32 = 0,
	dynamic_res: string = "Default",
	aa_mode: string = "Default",
	shadow_quality: string = "Default",
	bloom: string = "Default",
	ambient_occlusion: string = "Default",
	screen_reflections: string = "Default",
	window_fullscreen: bool = false,
	window_borderless: bool = false,
	window_lock_size: bool = false,
	window_width: int = 0,
	window_height: int = 0,
	ui_scale: f32 = 0,
	crash_reporting: bool = true,
	audio_volume: int = 100,
	audio_muted: bool = false,
	physics_substeps: int = 0,
	physics_max_dt: f32 = 0,
) -> bool {
	backend_value, backend_ok := Render_Backend_From_String(backend)
	present_value, present_ok := Render_Present_Mode_From_String(present_mode)
	quality_value, quality_ok := Render_Quality_Preset_From_String(quality_preset)
	dyn_value, dyn_ok := Render_Toggle_From_String(dynamic_res)
	aa_value, aa_ok := Render_AA_Mode_From_String(aa_mode)
	shadow_value, shadow_ok := Render_Shadow_Quality_From_String(shadow_quality)
	bloom_value, bloom_ok := Render_Toggle_From_String(bloom)
	ao_value, ao_ok := Render_Toggle_From_String(ambient_occlusion)
	ssr_value, ssr_ok := Render_Toggle_From_String(screen_reflections)
	project := Project_Get_Active(service)
	if project == nil ||
	   !project_game_name_valid(name) ||
	   !project_game_version_valid(version) ||
	   !project_game_icon_valid(project.path, icon) ||
	   max_fps < 0 ||
	   max_fps > 1000 ||
	   !backend_ok ||
	   backend_value == .Default ||
	   !present_ok ||
	   !Render_Swapchain_Images_Valid(swapchain_images) ||
	   !quality_ok ||
	   render_scale < 0 ||
	   render_scale > 2 ||
	   !dyn_ok ||
	   !aa_ok ||
	   !shadow_ok ||
	   !bloom_ok ||
	   !ao_ok ||
	   !ssr_ok ||
	   window_width < 0 ||
	   window_width > 65535 ||
	   window_height < 0 ||
	   window_height > 65535 ||
	   (window_width > 0) != (window_height > 0) ||
	   ui_scale < 0 ||
	   ui_scale > 3 ||
	   audio_volume < 0 ||
	   audio_volume > 100 ||
	   physics_substeps < 0 ||
	   physics_substeps > 8 ||
	   physics_max_dt < 0 ||
	   physics_max_dt > 1 {
		return false
	}
	path, path_ok := project_game_settings_path(project.path, true)
	if !path_ok {return false}
	defer delete(path)
	object := make(json.Object, context.temp_allocator)
	object["schemaVersion"] = json.Integer(1)
	object["name"] = json.String(name)
	object["version"] = json.String(version)
	object["icon"] = json.String(icon)
	object["vsync"] = json.Boolean(vsync)
	object["maxFPS"] = json.Integer(max_fps)
	object["rendererBackend"] = json.String(Render_Backend_Name(backend_value))
	object["potato"] = json.Boolean(potato)
	object["presentMode"] = json.String(Render_Present_Mode_Name(present_value))
	object["swapchainImages"] = json.Integer(swapchain_images)
	object["qualityPreset"] = json.String(Render_Quality_Preset_Name(quality_value))
	object["renderScale"] = json.Float(render_scale)
	object["dynamicResolution"] = json.String(Render_Toggle_Name(dyn_value))
	object["aaMode"] = json.String(Render_AA_Mode_Name(aa_value))
	object["shadowQuality"] = json.String(Render_Shadow_Quality_Name(shadow_value))
	object["bloom"] = json.String(Render_Toggle_Name(bloom_value))
	object["ambientOcclusion"] = json.String(Render_Toggle_Name(ao_value))
	object["screenSpaceReflections"] = json.String(Render_Toggle_Name(ssr_value))
	object["fullscreen"] = json.Boolean(window_fullscreen)
	object["borderless"] = json.Boolean(window_borderless)
	object["lockWindowSize"] = json.Boolean(window_lock_size)
	object["windowWidth"] = json.Integer(window_width)
	object["windowHeight"] = json.Integer(window_height)
	object["uiScale"] = json.Float(ui_scale)
	object["crashReporting"] = json.Boolean(crash_reporting)
	object["audioVolume"] = json.Integer(audio_volume)
	object["audioMuted"] = json.Boolean(audio_muted)
	object["physicsSubsteps"] = json.Integer(physics_substeps)
	object["physicsMaxDt"] = json.Float(physics_max_dt)
	data, marshal_err := json.marshal(json.Value(object), {spec = .JSON}, context.temp_allocator)
	if marshal_err != nil {return false}
	return project_write_atomic(path, string(data))
}

Project_push_game_settings :: proc(L: ^vm.State, service: ^ProjectService) {
	settings, ok := Project_Get_Game_Settings(service)
	if !ok {
		vm.PushNil(L)
		return
	}
	defer project_game_settings_destroy(&settings)
	vm.NewTable(L, 0, 28)
	vm.PushString(L, settings.name)
	vm.SetField(L, -2, "Name")
	vm.PushString(L, settings.version)
	vm.SetField(L, -2, "Version")
	vm.PushString(L, settings.icon)
	vm.SetField(L, -2, "Icon")
	vm.PushBoolean(L, settings.vsync)
	vm.SetField(L, -2, "VSync")
	vm.PushNumber(L, f64(settings.max_fps))
	vm.SetField(L, -2, "MaxFPS")
	vm.PushString(L, settings.backend)
	vm.SetField(L, -2, "Backend")
	vm.PushBoolean(L, settings.potato)
	vm.SetField(L, -2, "Potato")
	vm.PushString(L, settings.present_mode)
	vm.SetField(L, -2, "PresentMode")
	vm.PushNumber(L, f64(settings.swapchain_images))
	vm.SetField(L, -2, "SwapchainImages")
	vm.PushString(L, settings.quality_preset)
	vm.SetField(L, -2, "QualityPreset")
	vm.PushNumber(L, f64(settings.render_scale))
	vm.SetField(L, -2, "RenderScale")
	vm.PushString(L, settings.dynamic_res)
	vm.SetField(L, -2, "DynamicResolution")
	vm.PushString(L, settings.aa_mode)
	vm.SetField(L, -2, "AAMode")
	vm.PushString(L, settings.shadow_quality)
	vm.SetField(L, -2, "ShadowQuality")
	vm.PushString(L, settings.bloom)
	vm.SetField(L, -2, "Bloom")
	vm.PushString(L, settings.ambient_occlusion)
	vm.SetField(L, -2, "AmbientOcclusion")
	vm.PushString(L, settings.screen_reflections)
	vm.SetField(L, -2, "ScreenReflections")
	vm.PushBoolean(L, settings.window_fullscreen)
	vm.SetField(L, -2, "Fullscreen")
	vm.PushBoolean(L, settings.window_borderless)
	vm.SetField(L, -2, "Borderless")
	vm.PushBoolean(L, settings.window_lock_size)
	vm.SetField(L, -2, "LockWindowSize")
	vm.PushNumber(L, f64(settings.window_width))
	vm.SetField(L, -2, "WindowWidth")
	vm.PushNumber(L, f64(settings.window_height))
	vm.SetField(L, -2, "WindowHeight")
	vm.PushNumber(L, f64(settings.ui_scale))
	vm.SetField(L, -2, "UIScale")
	vm.PushBoolean(L, settings.crash_reporting)
	vm.SetField(L, -2, "CrashReporting")
	vm.PushNumber(L, f64(settings.audio_volume))
	vm.SetField(L, -2, "AudioVolume")
	vm.PushBoolean(L, settings.audio_muted)
	vm.SetField(L, -2, "AudioMuted")
	vm.PushNumber(L, f64(settings.physics_substeps))
	vm.SetField(L, -2, "PhysicsSubsteps")
	vm.PushNumber(L, f64(settings.physics_max_dt))
	vm.SetField(L, -2, "PhysicsMaxDt")
}

Project_CreateFolders :: proc(project: KinemiumProject) -> bool {
	folders := []string {
		"assets",
		"scripts",
		"scripts/client",
		"scripts/server",
		"assets/replicated",
		"assets/server",
		"assets/client",
	}
	for folder in folders {
		path := fmt.tprintf("%s/%s", project.path, folder)
		if err := fsutil.Make_Directory_All(path); err != nil {
			fmt.eprintf("[Project] could not create %q: %v\n", path, err)
			return false
		}
	}
	return true
}


Project_Create :: proc(
	service: ^ProjectService,
	name: string,
	folder_path: string,
	description: string = "",
	icon: string = "",
	enable_git: bool = true,
	dimension: f64 = 1,
) -> bool {
	ok, _ := project_create_impl(
		service,
		Project_Resolve_State(service),
		name,
		folder_path,
		description,
		icon,
		enable_git,
		dimension,
	)
	return ok
}

project_create_impl :: proc(
	service: ^ProjectService,
	L: ^vm.State,
	name: string,
	folder_path: string,
	description: string,
	icon: string,
	enable_git: bool,
	dimension: f64,
) -> (
	bool,
	string,
) {
	fail :: proc(message: string) -> (bool, string) {
		fmt.eprintf("[Project] create failed: %s\n", message)
		return false, message
	}
	if service == nil {
		return fail("The project service is unavailable.")
	}
	if message, valid := Project_Name_Validation_Error(name); !valid {
		return fail(message)
	}
	if dimension != 1 && dimension != 2 {
		return fail("The project dimension must be 2D or 3D.")
	}
	if Project_Get_Active(service) != nil && L == nil {
		return fail("A live editor VM is required to clear the current scene.")
	}
	base_path: string
	base_ok := false
	if len(folder_path) > 0 {
		base_path, base_ok = Project_Normalize_Path(folder_path)
	}
	if !base_ok {
		base_path, base_ok = Project_Default_Projects_Dir(context.allocator)
		if !base_ok {
			return fail("Could not resolve the default projects folder.")
		}
	}
	defer delete(base_path)
	if err := fsutil.Make_Directory_All(base_path); err != nil {
		return fail(fmt.tprintf("Could not create the folder %q: %v", base_path, err))
	}
	project_path, join_err := os.join_path({base_path, name}, context.allocator)
	if join_err != nil {
		return fail("Could not build the project path.")
	}
	defer delete(project_path)
	if _, registered := Project_Find_By_Path(service, project_path); registered {
		return fail(
			fmt.tprintf(
				"A project at %q is already in your project list. Remove it from the list or choose another name.",
				project_path,
			),
		)
	}
	if os.exists(project_path) {
		return fail(
			fmt.tprintf(
				"A folder named %q already exists in %q. Choose another name or folder.",
				name,
				base_path,
			),
		)
	}
	if err := fsutil.Make_Directory_All(project_path); err != nil {
		return fail(fmt.tprintf("Could not create the folder %q: %v", project_path, err))
	}
	project := KinemiumProject {
		name           = name,
		engine_version = PROJECT_ENGINE_VERSION,
		icon           = icon,
		path           = project_path,
		description    = description,
		dimension      = "1",
	}
	if dimension == 2 {project.dimension = "2"}
	if !Project_CreateFolders(project) {
		_ = os.remove_all(project_path)
		return fail(fmt.tprintf("Could not create the project folders inside %q.", project_path))
	}
	if enable_git {
		git.init(project_path, initial_branch = "main")
	}
	if !Project_Add(service, project) {
		_ = os.remove_all(project_path)
		return fail("Could not save the project list.")
	}
	if Project_Get_Active(service) != nil {
		project_clear_map_impl(service, L)
	}
	if !Project_Activate(service, len(service.projects) - 1) {
		return fail("The project was created but could not be opened.")
	}
	return true, ""
}

Project_push_project :: proc(L: ^vm.State, project: ^KinemiumProject) {
	if project == nil {
		vm.PushNil(L)
		return
	}
	vm.NewTable(L, 0, 6)
	vm.PushString(L, project.name)
	vm.SetField(L, -2, "Name")
	vm.PushString(L, project.engine_version)
	vm.SetField(L, -2, "EngineVersion")
	vm.PushString(L, project.icon)
	vm.SetField(L, -2, "Icon")
	vm.PushString(L, project.path)
	vm.SetField(L, -2, "Path")
	vm.PushString(L, project.description)
	vm.SetField(L, -2, "Description")
	vm.PushString(L, project.dimension)
	vm.SetField(L, -2, "Dimension")
}

Project_push_projects :: proc(L: ^vm.State, service: ^ProjectService) {
	vm.NewTable(L, len(service.projects))
	for &project, index in service.projects {
		Project_push_project(L, &project)
		vm.SetArrayValue(L, -2, index + 1)
	}
}

Project_Get_Active :: proc(service: ^ProjectService) -> ^KinemiumProject {
	if service == nil {return nil}
	if len(service.active_project_path) == 0 {
		return nil
	}
	for &project in service.projects {
		if os.are_paths_identical(project.path, service.active_project_path) {
			return &project
		}
	}
	return nil
}


Project_Set_Active :: proc(service: ^ProjectService, path: string) -> bool {
	if service == nil {return false}
	index, found := Project_Find_By_Path(service, path)
	if !found {return false}
	return Project_Activate(service, index)
}

Project_Activate :: proc(service: ^ProjectService, index: int) -> bool {
	if service == nil || index < 0 || index >= len(service.projects) {return false}
	new_path := strings.clone(service.projects[index].path)
	project_directory_cache_clear(service)
	if len(service.active_project_path) > 0 {delete(service.active_project_path)}
	service.active_project_path = new_path
	assetstore.Set_Project_Root(service.active_project_path)
	service.autosave_elapsed = 0
	DataModel_Mark_Loaded(service.data_model)
	return true
}

Project_Normalize_Path :: proc(path: string) -> (string, bool) {
	if len(path) == 0 {
		return "", false
	}
	absolute, err := filepath.abs(path)
	if err == nil && absolute != "" {
		return absolute, true
	}
	delete(absolute)

	when ODIN_OS == .Linux {
		if err == nil || err == .Not_Exist {
			if filepath.is_abs(path) {
				cleaned, clean_err := filepath.clean(path)
				return cleaned, clean_err == nil
			}
			cwd, cwd_err := os.get_working_directory(context.allocator)
			if cwd_err == nil {
				defer delete(cwd)
				joined, join_err := os.join_path({cwd, path}, context.allocator)
				return joined, join_err == nil
			}
		}
	}
	return "", false
}

Project_Default_Projects_Dir :: proc(allocator := context.allocator) -> (string, bool) {
	data_dir, err := os.user_data_dir(allocator)
	if err != nil {
		return "", false
	}
	defer delete(data_dir, allocator)
	base, err2 := os.join_path({data_dir, "Kinemium", "projects"}, allocator)
	if err2 != nil {
		return "", false
	}
	return base, true
}

Project_Find_By_Path :: proc(service: ^ProjectService, path: string) -> (int, bool) {
	if service == nil {return -1, false}
	normalized, ok := Project_Normalize_Path(path)
	if !ok {
		return -1, false
	}
	defer delete(normalized)
	for project, index in service.projects {
		if os.are_paths_identical(project.path, path) ||
		   os.are_paths_identical(project.path, normalized) {
			return index, true
		}

		if stored, valid := Project_Normalize_Path(project.path); valid {
			defer delete(stored)
			if os.are_paths_identical(stored, normalized) {
				return index, true
			}
		}
	}
	return -1, false
}

Project_Separator_Index :: proc(path: string) -> int {
	index := strings.last_index(path, "/")
	if backslash := strings.last_index(path, "\\"); backslash > index {
		index = backslash
	}
	return index
}

Project_Entry_Name :: proc(path: string) -> string {
	if index := Project_Separator_Index(path); index >= 0 {
		return path[index + 1:]
	}
	return path
}

Project_Entry_Parent :: proc(path: string) -> (string, bool) {
	index := Project_Separator_Index(path)
	if index <= 0 {
		return "", false
	}
	return path[:index], true
}

Project_Join_Path :: proc(parent, name: string) -> (string, bool) {
	if len(parent) == 0 || len(name) == 0 {
		return "", false
	}
	path, err := os.join_path({parent, name}, context.allocator)
	if err != nil {
		return "", false
	}
	return path, true
}

Project_Is_Same_Or_Descendant :: proc(path, ancestor: string) -> bool {
	if len(path) == 0 || len(ancestor) == 0 {
		return false
	}
	if path == ancestor {
		return true
	}
	for separator in ([]string{"/", "\\"}) {
		probe := strings.concatenate({ancestor, separator})
		defer delete(probe)
		if strings.has_prefix(path, probe) {
			return true
		}
	}
	return false
}

Project_Unique_Child_Path :: proc(parent, name: string) -> (string, bool) {
	if len(parent) == 0 || len(name) == 0 {
		return "", false
	}
	extension := filepath.ext(name)
	stem := name[:len(name) - len(extension)]
	candidate := strings.clone(name)
	defer delete(candidate)
	for index := 2;; index += 1 {
		path, ok := Project_Join_Path(parent, candidate)
		if !ok {
			return "", false
		}
		defer delete(path)
		if !os.exists(path) {
			return strings.clone(path), true
		}
		delete(candidate)
		candidate = ""
		candidate = fmt.aprintf("%s (%d)%s", stem, index, extension)
	}
	return "", false
}


Project_Copy_File_Bytes :: proc(from, to: string) -> bool {
	return os.copy_file(to, from) == nil
}

Project_Copy_Entry :: proc(from, to: string) -> bool {
	if os.is_directory(from) {
		if err := fsutil.Make_Directory_All(to); err != nil {
			return false
		}
		dir, open_err := os.open(from)
		if open_err != nil {
			return false
		}
		defer os.close(dir)
		entries, read_err := os.read_dir(dir, -1, context.allocator)
		if read_err != nil {
			return false
		}
		defer os.file_info_slice_delete(entries, context.allocator)
		for entry in entries {
			child_to, ok := Project_Join_Path(to, entry.name)
			if !ok {
				return false
			}
			defer delete(child_to)
			if !Project_Copy_Entry(entry.fullpath, child_to) {
				return false
			}
		}
		return true
	}
	return Project_Copy_File_Bytes(from, to)
}

Project_Is_Case_Only_Rename :: proc(path, destination: string) -> bool {
	return os.exists(destination) && strings.equal_fold(destination, path)
}

Project_Registry_Path :: proc() -> (string, bool) {
	data_dir, err := os.user_data_dir(context.allocator)
	if err != nil {
		return "", false
	}
	defer delete(data_dir)
	kinemium_dir, alloc_err := os.join_path({data_dir, "Kinemium"}, context.allocator)
	if alloc_err != nil {
		return "", false
	}
	defer delete(kinemium_dir)
	if !os.exists(kinemium_dir) {
		if err := fsutil.Make_Directory_All(kinemium_dir); err != nil {
			return "", false
		}
	}
	path, alloc_err2 := os.join_path({kinemium_dir, "projects.yaml"}, context.allocator)
	if alloc_err2 != nil {
		return "", false
	}
	return path, true
}

Project_Register :: proc(service: ^ProjectService, path, name: string) -> bool {
	if service == nil || !Project_Name_Is_Valid(name) {return false}
	normalized, ok := Project_Normalize_Path(path)
	if !ok {return false}
	defer delete(normalized)
	if !os.is_directory(normalized) {return false}
	if !os.is_file(fmt.tprintf("%s/default.project.json", normalized)) {return false}
	return Project_Add(
		service,
		KinemiumProject {
			name = name,
			engine_version = PROJECT_ENGINE_VERSION,
			path = normalized,
			dimension = "1",
		},
	)
}

Project_Path_Exists :: proc(path: string) -> bool {
	return os.exists(path)
}

Project_Is_Directory :: proc(path: string) -> bool {
	return os.is_directory(path)
}


Project_Get_Entries :: proc(path: string) -> ([]Project_Entry, bool) {
	dir, open_err := os.open(path)
	if open_err != nil {return nil, false}
	defer os.close(dir)
	entries, read_err := os.read_dir(dir, -1, context.allocator)
	if read_err != nil {return nil, false}
	defer os.file_info_slice_delete(entries, context.allocator)
	result := make([]Project_Entry, len(entries))
	for entry, i in entries {
		type_name := "Other"
		#partial switch entry.type {
		case .Directory:
			type_name = "Directory"
		case .Regular:
			type_name = "File"
		case .Symlink:
			type_name = "Symlink"
		case:
			type_name = "Other"
		}
		result[i] = Project_Entry {
			name      = strings.clone(entry.name),
			path      = strings.clone(entry.fullpath),
			type_name = type_name,
		}
	}
	return result, true
}

Project_Free_Entries :: proc(entries: []Project_Entry) {
	for entry in entries {
		delete(entry.name)
		delete(entry.path)
	}
	delete(entries)
}

project_directory_entries_free :: proc(entries: []Project_Entry) {
	allocator := runtime.heap_allocator()
	for entry in entries {
		delete(entry.name, allocator)
		delete(entry.path, allocator)
	}
	delete(entries, allocator)
}

// Reads a directory now. Safe to call from a worker thread.
project_directory_scan :: proc(
	path: string,
	allocator: runtime.Allocator,
) -> (
	result: []Project_Entry,
	ok: bool,
) {
	dir, open_err := os.open(path)
	if open_err != nil {return nil, false}
	defer os.close(dir)
	entries, read_err := os.read_dir(dir, -1, allocator)
	if read_err != nil {return nil, false}
	defer os.file_info_slice_delete(entries, allocator)
	result = make([]Project_Entry, len(entries), allocator)
	for entry, index in entries {
		type_name := "Other"
		#partial switch entry.type {
		case .Directory:
			type_name = "Directory"
		case .Regular:
			type_name = "File"
		case .Symlink:
			type_name = "Symlink"
		case:
			type_name = "Other"
		}
		result[index] = Project_Entry {
			name      = strings.clone(entry.name, allocator),
			path      = strings.clone(entry.fullpath, allocator),
			type_name = type_name,
		}
	}
	return result, true
}

project_directory_scan_worker :: proc(worker: ^thread.Thread) {
	tracy.ZoneNC("Project Directory Scan (Worker)", 0x59B6D8)
	job := cast(^Project_Directory_Job)worker.data
	job.entries, job.ok = project_directory_scan(job.path, runtime.heap_allocator())
}

project_directory_cache_clear :: proc(service: ^ProjectService) {
	if service == nil {return}
	keys := make([dynamic]string)
	for path, cache in service.directory_cache {
		project_directory_entries_free(cache.entries)
		append(&keys, path)
	}
	delete(service.directory_cache)
	service.directory_cache = nil
	for path in keys {delete(path, runtime.heap_allocator())}
	delete(keys)
}

project_directory_jobs_pump :: proc(service: ^ProjectService) {
	if service == nil {return}
	for index := len(service.directory_jobs) - 1; index >= 0; index -= 1 {
		job := service.directory_jobs[index]
		if job == nil || job.worker == nil || !thread.is_done(job.worker) {continue}
		thread.join(job.worker)
		if cache, found := service.directory_cache[job.path]; found {
			cache.pending = false
			cache.last_scan = time.now()
			if job.ok {
				project_directory_entries_free(cache.entries)
				cache.entries = job.entries
				job.entries = nil
				cache.loaded = true
			}
			service.directory_cache[job.path] = cache
		}
		thread.destroy(job.worker)
		project_directory_entries_free(job.entries)
		delete(job.path, runtime.heap_allocator())
		free(job)
		ordered_remove(&service.directory_jobs, index)
	}
}

project_directory_scan_start :: proc(service: ^ProjectService, path: string) -> bool {
	if service == nil ||
	   len(service.directory_jobs) >= PROJECT_DIRECTORY_MAX_WORKERS {return false}
	job := new(Project_Directory_Job)
	job.path = strings.clone(path, runtime.heap_allocator())
	worker := thread.create(project_directory_scan_worker)
	if worker == nil {
		delete(job.path, runtime.heap_allocator())
		free(job)
		return false
	}
	job.worker = worker
	worker.data = job
	append(&service.directory_jobs, job)
	thread.start(worker)
	return true
}

Project_Get_Cached_Entries :: proc(
	service: ^ProjectService,
	path: string,
) -> (
	entries: []Project_Entry,
	ready: bool,
) {
	z := profiling.Begin("Project Directory Cache Bridge", 0x59B6D8)
	defer profiling.End(z)
	if service == nil || path == "" {return nil, false}
	project_directory_jobs_pump(service)
	if service.directory_cache == nil {
		service.directory_cache = make(map[string]Project_Directory_Cache)
	}
	cache, found := service.directory_cache[path]
	if !found {
		cache = {}
		service.directory_cache[strings.clone(path, runtime.heap_allocator())] = cache
	}
	refresh_due :=
		!cache.loaded || time.since(cache.last_scan) >= PROJECT_DIRECTORY_REFRESH_INTERVAL
	if refresh_due && !cache.pending {
		cache.pending = project_directory_scan_start(service, path)
	}
	service.directory_cache[path] = cache
	return cache.entries, cache.loaded
}

Project_Push_Entries :: proc(L: ^vm.State, entries: []Project_Entry) {
	vm.NewTable(L, len(entries), 0)
	for entry, index in entries {
		vm.NewTable(L, 0, 4)
		vm.PushString(L, entry.name)
		vm.SetField(L, -2, "Name")
		vm.PushString(L, entry.path)
		vm.SetField(L, -2, "Path")
		vm.PushString(L, entry.type_name)
		vm.SetField(L, -2, "Type")
		vm.SetArrayValue(L, -2, index + 1)
	}
}

Project_Copy_Path_Window :: proc(path: string) -> bool {
	text := strings.clone_to_cstring(path)
	defer delete(text)
	return sdl3.SetClipboardText(text)
}


Project_Exit_Editor :: proc(service: ^ProjectService, skip_exit_save: bool = false) -> bool {
	if service == nil || service.data_model.registry.mode != .Editor {return false}
	event: sdl3.Event
	event.type = .QUIT
	ok := sdl3.PushEvent(&event)
	service.exit_approved = ok
	service.skip_exit_save = ok && skip_exit_save
	if ok && skip_exit_save {
		service.autosave_suspended = true
		project_cancel_autosave(service)
	}
	return ok
}


Project_Request_Exit :: proc(service: ^ProjectService, skip_exit_save: bool = false) -> bool {
	return Project_Exit_Editor(service, skip_exit_save)
}


Project_Reset_Exit_Request :: proc(service: ^ProjectService) {
	if service == nil {return}
	service.exit_approved = false
	service.skip_exit_save = false
}

Project_Keep_Editor_Scene_Helper :: proc(
	service: ^ProjectService,
	helper: ^classes.Object,
) -> bool {
	if service == nil || service.data_model.registry.mode != .Editor {return false}
	if helper == nil || helper.destroyed || classes.Is_A(helper, "Service") {return false}
	helper.editor_scene_helper = true
	helper.archivable = false
	classes.Set_Can_Replicate(helper, false)
	return true
}

Project_Yaml_Node_String :: proc(node: ^kineffi.yaml_node_t) -> string {
	if node == nil || node.type != .SCALAR_NODE {
		return ""
	}
	return strings.string_from_ptr(node.data.scalar.value, int(node.data.scalar.length))
}

Project_Yaml_Get :: proc(
	document: ^kineffi.yaml_document_t,
	mapping: ^kineffi.yaml_node_t,
	key: string,
) -> ^kineffi.yaml_node_t {
	if mapping == nil || mapping.type != .MAPPING_NODE {
		return nil
	}
	start := mapping.data.mapping.pairs.start
	top := mapping.data.mapping.pairs.top
	if start == nil || top == nil {
		return nil
	}
	count := int((uintptr(top) - uintptr(start)) / size_of(kineffi.yaml_node_pair_t))
	pairs := ([^]kineffi.yaml_node_pair_t)(start)[:count]
	for pair in pairs {
		key_node := kineffi.yaml_document_get_node(document, pair.key)
		if key_node == nil || key_node.type != .SCALAR_NODE {
			continue
		}
		key_value := Project_Yaml_Node_String(key_node)
		if key_value == key {
			return kineffi.yaml_document_get_node(document, pair.value)
		}
	}
	return nil
}


project_file_size_bounded :: proc(path: string, limit: u64) -> bool {
	info, err := os.stat(path, context.allocator)
	if err != nil {return false}
	defer os.file_info_delete(info, context.allocator)
	return info.type == .Regular && info.size >= 0 && u64(info.size) <= limit
}

Project_Load :: proc(service: ^ProjectService) -> bool {
	if service == nil || len(service.registry_path) == 0 {return false}
	if !os.is_file(service.registry_path) {
		return Project_Save(service)
	}
	if !project_file_size_bounded(service.registry_path, 16 * 1024 * 1024) {return false}
	data, err := os.read_entire_file(service.registry_path, context.allocator)
	if err != nil {
		return false
	}
	defer delete(data)
	parser: kineffi.yaml_parser_t
	if kineffi.yaml_parser_initialize(&parser) == 0 {
		return false
	}
	defer kineffi.yaml_parser_delete(&parser)
	input: ^u8 = nil
	if len(data) > 0 {
		input = raw_data(data)
	}
	kineffi.yaml_parser_set_input_string(&parser, input, len(data))
	document: kineffi.yaml_document_t
	if kineffi.yaml_parser_load(&parser, &document) == 0 {
		return false
	}
	defer kineffi.yaml_document_delete(&document)
	root := kineffi.yaml_document_get_root_node(&document)
	if root == nil {
		return true
	}
	projects_node := Project_Yaml_Get(&document, root, "projects")
	if projects_node == nil || projects_node.type != .SEQUENCE_NODE {
		return true
	}
	start := projects_node.data.sequence.items.start
	top := projects_node.data.sequence.items.top
	if start == nil || top == nil {
		return true
	}
	count := int((uintptr(top) - uintptr(start)) / size_of(kineffi.yaml_node_item_t))
	items := ([^]kineffi.yaml_node_item_t)(start)[:count]
	for node_id in items {
		node := kineffi.yaml_document_get_node(&document, node_id)
		if node == nil || node.type != .MAPPING_NODE {
			continue
		}
		name := Project_Yaml_Get(&document, node, "name")
		version := Project_Yaml_Get(&document, node, "engine_version")
		icon := Project_Yaml_Get(&document, node, "icon")
		path := Project_Yaml_Get(&document, node, "path")
		description := Project_Yaml_Get(&document, node, "description")
		dimension := Project_Yaml_Get(&document, node, "dimension")
		dimension_value := Project_Yaml_Node_String(dimension)
		if len(dimension_value) == 0 {dimension_value = "1"}
		project := KinemiumProject {
			name           = strings.clone(Project_Yaml_Node_String(name)),
			engine_version = strings.clone(Project_Yaml_Node_String(version)),
			icon           = strings.clone(Project_Yaml_Node_String(icon)),
			path           = strings.clone(Project_Yaml_Node_String(path)),
			description    = strings.clone(Project_Yaml_Node_String(description)),
			dimension      = strings.clone(dimension_value),
		}
		append(&service.projects, project)
	}
	return true
}


Project_Delete :: proc(service: ^ProjectService, path: string) -> bool {
	if service == nil {return false}
	normalized, valid := Project_Normalize_Path(path)
	if !valid {return false}
	defer delete(normalized)
	index, found := Project_Find_By_Path(service, normalized)
	if !found {return false}
	project_to_delete := service.projects[index]
	was_active :=
		len(service.active_project_path) > 0 &&
		os.are_paths_identical(project_to_delete.path, service.active_project_path)

	if service.autosave_worker != nil {
		job := cast(^Project_Autosave_Job)service.autosave_worker.data
		if os.are_paths_identical(job.path, project_to_delete.path) {
			_ = project_finish_autosave(service, true)
		}
	}
	if err := os.remove_all(project_to_delete.path); err != nil {
		fmt.eprintf(
			"[Project] delete failed: could not remove directory %q: %v\n",
			project_to_delete.path,
			err,
		)
		return false
	}
	if was_active {
		delete(service.active_project_path)
		service.active_project_path = ""
		assetstore.Set_Project_Root("")
	}
	delete(project_to_delete.name)
	delete(project_to_delete.engine_version)
	delete(project_to_delete.icon)
	delete(project_to_delete.path)
	delete(project_to_delete.description)
	delete(project_to_delete.dimension)
	ordered_remove(&service.projects, index)
	if !Project_Save(service) {
		fmt.eprintf("[Project] delete warning: project removed but registry update failed\n")
		return false
	}
	return true
}

Project_Write_Field :: proc(
	builder: ^strings.Builder,
	name: string,
	value: string,
	indent: string,
) {
	strings.write_string(builder, indent)
	strings.write_string(builder, name)
	strings.write_string(builder, ": ")
	strings.write_quoted_string(builder, value)
	strings.write_byte(builder, '\n')
}

Project_Save :: proc(service: ^ProjectService) -> bool {
	if service == nil || len(service.registry_path) == 0 {return false}
	builder := strings.builder_make()
	defer strings.builder_destroy(&builder)
	strings.write_string(&builder, "projects:\n")
	for project in service.projects {
		strings.write_string(&builder, "  - ")
		strings.write_string(&builder, "name: ")
		strings.write_quoted_string(&builder, project.name)
		strings.write_byte(&builder, '\n')
		Project_Write_Field(&builder, "engine_version", project.engine_version, "    ")
		Project_Write_Field(&builder, "icon", project.icon, "    ")
		Project_Write_Field(&builder, "path", project.path, "    ")
		Project_Write_Field(&builder, "description", project.description, "    ")
		Project_Write_Field(&builder, "dimension", project.dimension, "    ")
	}
	data := strings.to_string(builder)
	return project_write_atomic(service.registry_path, data)
}

project_write_atomic :: proc(path, data: string) -> bool {
	directory, ok := Project_Entry_Parent(path)
	if !ok {return false}
	staging, staging_err := os.make_directory_temp(directory, ".project-save-*", context.allocator)
	if staging_err != nil {
		fmt.eprintf("[Project] could not stage a write to %q: %v\n", path, staging_err)
		return false
	}
	defer delete(staging)
	defer os.remove(staging)
	pending := fmt.tprintf("%s/pending", staging)
	defer os.remove(pending)
	if write_err := os.write_entire_file(pending, data); write_err != nil {
		fmt.eprintf("[Project] could not write %q: %v\n", pending, write_err)
		return false
	}
	if !project_sync_file(pending) {return false}
	if rename_err := os.rename(pending, path); rename_err != nil {
		fmt.eprintf("[Project] could not replace %q: %v\n", path, rename_err)
		return false
	}
	return project_sync_directory(directory)
}

Project_Add :: proc(service: ^ProjectService, project: KinemiumProject) -> bool {
	if service == nil || !Project_Name_Is_Valid(project.name) {return false}
	normalized_path, ok := Project_Normalize_Path(project.path)
	if !ok {
		return false
	}
	if _, exists := Project_Find_By_Path(service, normalized_path); exists {
		delete(normalized_path)
		return false
	}
	dimension := project.dimension
	if len(dimension) == 0 {dimension = "1"}
	append(
		&service.projects,
		KinemiumProject {
			name = strings.clone(project.name),
			engine_version = strings.clone(project.engine_version),
			icon = strings.clone(project.icon),
			path = normalized_path,
			description = strings.clone(project.description),
			dimension = strings.clone(dimension),
		},
	)
	if !Project_Save(service) {
		index := len(service.projects) - 1
		added := &service.projects[index]
		delete(added.name)
		delete(added.engine_version)
		delete(added.icon)
		delete(added.path)
		delete(added.description)
		delete(added.dimension)
		resize(&service.projects, index)
		return false
	}
	return true
}

Project_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^ProjectService)object
	_ = project_finish_autosave(service, true)
	Project_Clear(service)
	classes.Object_Destroy(object)
	free(service)
}

Project_Clear :: proc(service: ^ProjectService) {
	if service == nil {return}
	project_directory_cache_clear(service)
	for job in service.directory_jobs {
		if job == nil {continue}
		if job.worker != nil {
			thread.join(job.worker)
			thread.destroy(job.worker)
		}
		project_directory_entries_free(job.entries)
		delete(job.path, runtime.heap_allocator())
		free(job)
	}
	delete(service.directory_jobs)
	for &project in service.projects {
		delete(project.name)
		delete(project.engine_version)
		delete(project.icon)
		delete(project.path)
		delete(project.description)
		delete(project.dimension)
	}
	delete(service.projects)
	if len(service.registry_path) > 0 {
		delete(service.registry_path)
		service.registry_path = ""
	}
	if len(service.active_project_path) > 0 {
		delete(service.active_project_path)
		service.active_project_path = ""
		assetstore.Set_Project_Root("")
	}
}

Project_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(ProjectService)
	service.service = Service_Init(&Project_Class, "Project", data_model)
	service.projects = make([dynamic]KinemiumProject)
	registry_path, ok := Project_Registry_Path()
	if ok {
		service.registry_path = registry_path
		Project_Load(service)
	}
	return &service.object
}

project_is_method :: proc(method: string) -> bool {
	switch method {
	case "GetProjects",
	     "GetActiveProject",
	     "SetActiveProject",
	     "CreateProject",
	     "UpdateProject",
	     "OpenProject",
	     "OpenProjectWindow",
	     "GetProject",
	     "RegisterProject",
	     "DeleteProject",
	     "SaveProject",
	     "GetProjectBackups",
	     "RestoreProjectBackup",
	     "HasUnsavedChanges",
	     "ResumeAutoSave",
	     "ExitEditor",
	     "KeepEditorSceneHelper",
	     "GetProjectEntries",
	     "GetProjectEntriesAsync",
	     "GetSaveBlock",
	     "GetGameSettings",
	     "SetGameSettings",
	     "PathExists",
	     "IsDirectory",
	     "CopyPathWindow":
		return true
	}
	return false
}

Project_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {

	if !project_is_method(key) ||
	   key == "GetProject" ||
	   key == "OpenProjectWindow" ||
	   !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
		return false
	}
	vm.PushUserdataMethod(L, key)
	return true
}

Project_New_Window_Log_File :: proc() -> ^os.File {
	when ODIN_OS == .Linux {
		if data_dir, dir_error := os.user_data_dir(context.temp_allocator); dir_error == nil {
			directory := fmt.tprintf("%s/Kinemium/project-window-logs", data_dir)
			if os.is_directory(directory) || fsutil.Make_Directory_All(directory) == nil {
				path := fmt.tprintf(
					"%s/editor-%d.log",
					directory,
					time.to_unix_nanoseconds(time.now()),
				)
				if file, open_error := os.open(
					path,
					{.Write, .Create, .Trunc},
					{.Read_User, .Write_User},
				); open_error == nil {
					return file
				}
			}
		}
		file, _ := os.open("/dev/null", {.Write})
		return file
	}
	return nil
}

Project_New_Window_With_Project :: proc(
	service: ^ProjectService,
	L: ^vm.State,
	projectPath: string,
	safe_mode := false,
) -> (
	i32,
	bool,
) {
	executable, executable_err := Engine_Launch_Path(context.temp_allocator)
	if executable_err != nil {
		vm.PushBoolean(L, false)
		return 1, true
	}
	command := []string{executable, "--project", projectPath}
	when ODIN_OS == .Linux {
		if os.exists("/usr/bin/setsid") {
			command = []string{"/usr/bin/setsid", executable, "--project", projectPath}
		} else if os.exists("/bin/setsid") {
			command = []string{"/bin/setsid", executable, "--project", projectPath}
		}
	}
	arguments := make([dynamic]string, context.temp_allocator)
	append(&arguments, ..command)
	if safe_mode {append(&arguments, "--no-native-extensions")}
	child_stdin := os.stdin
	child_stdout := os.stdout
	child_stderr := os.stderr
	when ODIN_OS == .Linux {
		output := Project_New_Window_Log_File()
		if output == nil {
			fmt.eprintln("[Project] could not open project editor output log")
			vm.PushBoolean(L, false)
			return 1, true
		}
		defer os.close(output)
		child_stdin = nil
		child_stdout = output
		child_stderr = output
	}
	_, spawn_error := os.process_start(
		os.Process_Desc {
			command = arguments[:],
			stdin = child_stdin,
			stdout = child_stdout,
			stderr = child_stderr,
		},
	)
	if spawn_error != nil {
		fmt.eprintf("[Project] failed to open project window: %s\n", os.error_string(spawn_error))
	}
	vm.PushBoolean(L, spawn_error == nil)
	return 1, true
}

Project_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if !project_is_method(method) {return 0, false}
	if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
		return vm.RaiseError(L, "Project APIs require Internals capability"), true
	}
	service := cast(^ProjectService)object
	switch method {
	case "ResumeAutoSave":
		service.autosave_suspended = false
		service.autosave_elapsed = 0
		return 0, true

	case "UpdateProject",
	     "OpenProject",
	     "RegisterProject",
	     "SaveProject",
	     "GetProjectBackups",
	     "RestoreProjectBackup",
	     "DeleteProject",
	     "HasUnsavedChanges",
	     "GetProject",
	     "OpenProjectWindow",
	     "ExitEditor",
	     "KeepEditorSceneHelper",
	     "SetGameSettings":
		ok: bool
		switch method {
		case "UpdateProject":
			ok = Project_Update(
				service,
				vm.ArgString(L, 2),
				vm.ArgString(L, 3),
				vm.ArgOptionalString(L, 4, ""),
				vm.ArgOptionalString(L, 5, ""),
			)
		case "OpenProjectWindow":
			path := vm.ArgString(L, 2)
			return Project_New_Window_With_Project(
				service,
				L,
				path,
				vm.ArgOptionalBoolean(L, 3, false),
			)
		case "GetProject":
			path := vm.ArgString(L, 2)
			project := Project_Get_By_Path(service, path)
			Project_push_project(L, project)
			return 1, true
		case "OpenProject":
			ok = project_open_impl(service, L, vm.ArgString(L, 2))
		case "RegisterProject":
			ok = Project_Register(service, vm.ArgString(L, 2), vm.ArgString(L, 3))
		case "SaveProject":
			ok = project_save_to_file_impl(service, L)
		case "GetProjectBackups":
			project_push_backups(service, L)
			return 1, true
		case "DeleteProject":
			ok = Project_Delete(service, vm.ArgString(L, 2))
		case "RestoreProjectBackup":
			ok = project_restore_backup(service, L, vm.ArgString(L, 2))
		case "HasUnsavedChanges":
			ok = project_has_unsaved_changes(service, L)
		case "KeepEditorSceneHelper":
			helper := classes.Object_From_Argument(L, 2)
			ok = Project_Keep_Editor_Scene_Helper(service, helper)
		case "ExitEditor":
			ok = Project_Exit_Editor(service, vm.ArgOptionalBoolean(L, 2, false))
		case "SetGameSettings":
			existing, existing_ok := Project_Get_Game_Settings(service)
			default_vsync := existing_ok && existing.vsync
			default_max_fps := existing_ok ? existing.max_fps : 0
			default_backend := existing_ok ? existing.backend : "Vulkan"
			default_potato := existing_ok && existing.potato
			default_present := existing_ok ? existing.present_mode : "Default"
			default_images := existing_ok ? existing.swapchain_images : 0
			default_quality := existing_ok ? existing.quality_preset : "Default"
			default_scale := existing_ok ? existing.render_scale : f32(0)
			default_dyn := existing_ok ? existing.dynamic_res : "Default"
			default_aa := existing_ok ? existing.aa_mode : "Default"
			default_shadow := existing_ok ? existing.shadow_quality : "Default"
			default_bloom := existing_ok ? existing.bloom : "Default"
			default_ao := existing_ok ? existing.ambient_occlusion : "Default"
			default_ssr := existing_ok ? existing.screen_reflections : "Default"
			default_fullscreen := existing_ok && existing.window_fullscreen
			default_borderless := existing_ok && existing.window_borderless
			default_lock_size := existing_ok && existing.window_lock_size
			default_win_w := existing_ok ? existing.window_width : 0
			default_win_h := existing_ok ? existing.window_height : 0
			default_ui_scale := existing_ok ? existing.ui_scale : f32(0)
			default_crash := !existing_ok || existing.crash_reporting
			default_volume := existing_ok ? existing.audio_volume : 100
			default_muted := existing_ok && existing.audio_muted
			default_substeps := existing_ok ? existing.physics_substeps : 0
			default_max_dt := existing_ok ? existing.physics_max_dt : f32(0)
			ok = Project_Set_Game_Settings(
				service,
				vm.ArgString(L, 2),
				vm.ArgString(L, 3),
				vm.ArgOptionalString(L, 4, ""),
				vm.ArgOptionalBoolean(L, 5, default_vsync),
				int(vm.ArgOptionalNumber(L, 6, f64(default_max_fps))),
				vm.ArgOptionalString(L, 7, default_backend),
				vm.ArgOptionalBoolean(L, 8, default_potato),
				vm.ArgOptionalString(L, 9, default_present),
				int(vm.ArgOptionalNumber(L, 10, f64(default_images))),
				vm.ArgOptionalString(L, 11, default_quality),
				f32(vm.ArgOptionalNumber(L, 12, f64(default_scale))),
				vm.ArgOptionalString(L, 13, default_dyn),
				vm.ArgOptionalString(L, 14, default_aa),
				vm.ArgOptionalString(L, 15, default_shadow),
				vm.ArgOptionalString(L, 16, default_bloom),
				vm.ArgOptionalString(L, 17, default_ao),
				vm.ArgOptionalString(L, 18, default_ssr),
				vm.ArgOptionalBoolean(L, 19, default_fullscreen),
				vm.ArgOptionalBoolean(L, 20, default_borderless),
				vm.ArgOptionalBoolean(L, 21, default_lock_size),
				int(vm.ArgOptionalNumber(L, 22, f64(default_win_w))),
				int(vm.ArgOptionalNumber(L, 23, f64(default_win_h))),
				f32(vm.ArgOptionalNumber(L, 24, f64(default_ui_scale))),
				vm.ArgOptionalBoolean(L, 25, default_crash),
				int(vm.ArgOptionalNumber(L, 26, f64(default_volume))),
				vm.ArgOptionalBoolean(L, 27, default_muted),
				int(vm.ArgOptionalNumber(L, 28, f64(default_substeps))),
				f32(vm.ArgOptionalNumber(L, 29, f64(default_max_dt))),
			)
			if existing_ok {project_game_settings_destroy(&existing)}
		}
		vm.PushBoolean(L, ok)
		return 1, true
	case "GetProjects":
		Project_push_projects(L, service)
		return 1, true
	case "GetActiveProject":
		Project_push_project(L, Project_Get_Active(service))
		return 1, true
	case "GetSaveBlock":
		vm.PushString(L, Project_Save_Block(service.data_model.registry))
		return 1, true
	case "GetGameSettings":
		Project_push_game_settings(L, service)
		return 1, true
	case "CreateProject":
		name := vm.ArgString(L, 2)
		folder_path := vm.ArgString(L, 3)
		description := vm.ArgOptionalString(L, 4, "")
		icon := vm.ArgOptionalString(L, 5, "")
		enable_git := vm.ArgOptionalBoolean(L, 6, true)
		dimension := vm.ArgNumber(L, 7)
		created, reason := project_create_impl(
			service,
			L,
			name,
			folder_path,
			description,
			icon,
			enable_git,
			dimension,
		)
		vm.PushBoolean(L, created)
		if !created {
			vm.PushString(L, reason)
			return 2, true
		}
		return 1, true
	case "SetActiveProject":
		path := vm.ArgString(L, 2)
		if !Project_Set_Active(service, path) {
			vm.PushBoolean(L, false)
			return 1, true
		}
		vm.PushBoolean(L, true)
		return 1, true
	case "GetProjectEntries":
		path := vm.ArgString(L, 2)
		entries, ok := Project_Get_Entries(path)
		if !ok {
			return vm.RaiseError(L, "Project:GetProjectEntries() failed to read directory"), true
		}
		defer Project_Free_Entries(entries)
		Project_Push_Entries(L, entries)
		return 1, true
	case "GetProjectEntriesAsync":
		tracy.ZoneNC("Project Directory Lua Bridge", 0x59B6D8)
		z := profiling.Begin("Project Directory Lua Bridge", 0x59B6D8)
		defer profiling.End(z)
		path := vm.ArgString(L, 2)
		entries, ready := Project_Get_Cached_Entries(service, path)
		if !ready {
			vm.PushNil(L)
			return 1, true
		}
		Project_Push_Entries(L, entries)
		return 1, true
	case "PathExists":
		vm.PushBoolean(L, Project_Path_Exists(vm.ArgString(L, 2)))
		return 1, true
	case "IsDirectory":
		vm.PushBoolean(L, Project_Is_Directory(vm.ArgString(L, 2)))
		return 1, true
	case "CopyPathWindow":
		vm.PushBoolean(L, Project_Copy_Path_Window(vm.ArgString(L, 2)))
		return 1, true
	}
	return 0, false
}

Project_Update :: proc(service: ^ProjectService, path, name, description, icon: string) -> bool {
	if service == nil {return false}
	if !Project_Name_Is_Valid(name) {return false}
	normalized, valid := Project_Normalize_Path(path)
	if !valid {return false}
	defer delete(normalized)
	index, found := Project_Find_By_Path(service, normalized)
	if !found {return false}
	project := &service.projects[index]
	previous := project^
	project.name = strings.clone(name)
	project.description = strings.clone(description)
	project.icon = strings.clone(icon)
	if !Project_Save(service) {
		delete(project.name)
		delete(project.description)
		delete(project.icon)
		project^ = previous
		return false
	}
	delete(previous.name)
	delete(previous.description)
	delete(previous.icon)
	return true
}


Project_Clear_Map :: proc(service: ^ProjectService) -> bool {
	L := Project_Resolve_State(service)
	if L == nil {return false}
	project_clear_map_impl(service, L)
	return true
}

project_clear_map_impl :: proc(service: ^ProjectService, L: ^vm.State) {
	registry := service.data_model.registry
	Clear_Map_Content(registry, L)
	Scene_Library_Reset(Scene_Service_Of(registry))
}


Project_Open :: proc(service: ^ProjectService, path: string) -> bool {
	return project_open_impl(service, Project_Resolve_State(service), path)
}

Project_Open_Temporarily :: proc(service: ^ProjectService, path: string) -> bool {
	if service == nil {return false}
	service.autosave_suspended = true
	normalized, valid := Project_Normalize_Path(path)
	if !valid {return false}
	if _, found := Project_Find_By_Path(service, normalized); found {
		delete(normalized)
	} else {
		append(
			&service.projects,
			KinemiumProject {
				name = strings.clone(filepath.base(normalized)),
				path = normalized,
				dimension = strings.clone("1"),
			},
		)
	}
	return Project_Open(service, path)
}

project_open_impl :: proc(service: ^ProjectService, L: ^vm.State, path: string) -> bool {
	if service == nil {return false}
	normalized, valid := Project_Normalize_Path(path)
	if !valid {
		fmt.eprintf("[Project] open failed: could not resolve %q\n", path)
		return false
	}
	defer delete(normalized)
	index, found := Project_Find_By_Path(service, normalized)
	if !found {
		fmt.eprintf("[Project] open failed: %q is not registered\n", normalized)
		return false
	}
	info, stat_err := os.stat(normalized, context.allocator)
	if stat_err != nil {
		fmt.eprintf("[Project] open failed: checking %q: %v\n", normalized, stat_err)
		return false
	}
	defer os.file_info_delete(info, context.allocator)
	if info.type != .Directory {
		fmt.eprintf("[Project] open failed: %q is not a directory\n", normalized)
		return false
	}
	target := service.projects[index].path
	if len(service.active_project_path) > 0 &&
	   os.are_paths_identical(service.active_project_path, target) {
		return true
	}
	if L == nil {
		fmt.eprintf("[Project] open failed: bind a live VM state or state provider first\n")
		return false
	}
	if worker := service.autosave_worker; worker != nil {
		job := cast(^Project_Autosave_Job)worker.data
		if os.are_paths_identical(job.path, target) {
			_ = project_finish_autosave(service, true)
		}
	}

	previous_project_path := strings.clone(service.active_project_path)
	plugins_applied := false
	project_opened := false
	if descriptor := Find_Service(service.data_model.registry, "NativePluginLoader");
	   descriptor != nil {
		applied, apply_error := NativePluginLoader_Apply_Project(
			service.data_model.registry,
			target,
		)
		if !applied {
			fmt.eprintf(
				"[Project] native extensions could not be applied for %q: %s\\n",
				target,
				apply_error,
			)
			delete(apply_error)
			_, rollback_error := NativePluginLoader_Apply_Project(
				service.data_model.registry,
				previous_project_path,
			)
			if rollback_error != "" {delete(rollback_error)}
			delete(previous_project_path)
			return false
		}
		if apply_error != "" {delete(apply_error)}
		plugins_applied = true
	}
	defer {
		if plugins_applied && !project_opened {
			_, rollback_error := NativePluginLoader_Apply_Project(
				service.data_model.registry,
				previous_project_path,
			)
			if rollback_error != "" {delete(rollback_error)}
		}
		delete(previous_project_path)
	}

	if !project_restore_snapshot(service, L, target) {return false}
	opened := Project_Activate(service, index)
	project_opened = opened
	return opened
}


project_restore_snapshot :: proc(service: ^ProjectService, L: ^vm.State, path: string) -> bool {
	registry := service.data_model.registry
	Registry_Clear_Missing_Map_Classes(registry)
	snapshot := fmt.tprintf("%s/autosave.kine", path)
	stamp: Project_Snapshot_Stamp
	project_snapshot_stamp_update(&stamp, path)
	if !os.exists(snapshot) {
		project_clear_map_impl(service, L)
		service.snapshot_stamp = stamp
		return true
	}
	if !project_file_size_bounded(snapshot, serializer.KINE_MAX_STREAM_BYTES) {
		fmt.eprintf(
			"[Project] open failed: snapshot is not a bounded regular file: %q\n",
			snapshot,
		)
		return false
	}
	data, read_err := os.read_entire_file(snapshot, context.allocator)
	if read_err != nil {
		fmt.eprintf("[Project] open failed: reading %q: %v\n", snapshot, read_err)
		return false
	}
	defer delete(data)
	assetstore.Set_Project_Root(path)
	if !Restore_Map(registry, L, data, snapshot, clear_assets = false) {
		assetstore.Set_Project_Root(service.active_project_path)
		return false
	}
	service.snapshot_stamp = stamp
	return true
}

project_reload_map :: proc(service: ^ProjectService, L: ^vm.State) -> bool {
	project := Project_Get_Active(service)
	if project == nil || L == nil {return false}
	project_cancel_autosave(service)
	_ = project_finish_autosave(service, true)
	path := strings.clone(project.path)
	defer delete(path)
	if !project_restore_snapshot(service, L, path) {return false}
	scene_reset_history(service.data_model.registry)
	service.autosave_elapsed = 0
	service.autosave_suspended = false
	return true
}

Project_Save_To_File :: proc(service: ^ProjectService) -> bool {
	return project_save_to_file_impl(service, Project_Resolve_State(service))
}

Project_Save_Active :: proc(service: ^ProjectService) -> bool {
	return Project_Save_To_File(service)
}

project_save_to_file_impl :: proc(
	service: ^ProjectService,
	L: ^vm.State,
	automatic := false,
) -> bool {
	tracy.ZoneNC("Project Save", 0xD19A66)
	if service == nil || L == nil {return false}
	current := Project_Get_Active(service)
	if current == nil {return false}
	if message := Project_Save_Block(service.data_model.registry); message != "" {
		fmt.eprintf("[Project] save failed: %s\n", message)
		return false
	}
	_ = project_finish_autosave(service, true)
	data, ok := project_snapshot(service, L)
	if !ok {return false}
	defer delete(data)
	if !project_write_snapshot(
		current.path,
		data,
		stamp = &service.snapshot_stamp,
		automatic = automatic,
	) {return false}
	service.autosave_elapsed = 0
	return true
}

Project_Restore_Backup :: proc(service: ^ProjectService, path: string) -> bool {
	if service == nil {return false}
	L := Project_Resolve_State(service)
	if L == nil {return false}
	return project_restore_backup(service, L, path)
}

project_snapshot :: proc(service: ^ProjectService, L: ^vm.State) -> ([]u8, bool) {
	exporter := cast(^ExportService)Service_Get_Service(&service.service, "ExportService")
	if exporter == nil {return nil, false}
	data, err := export_datamodel_snapshot(exporter, L)
	defer serializer.Error_Delete(&err)
	if !serializer.Error_Is_None(err) {
		serializer.Error_Print(err, "Could not save project: ")
		return nil, false
	}
	return data, true
}

// The map file as this editor last read or wrote it, to notice when something else replaces it.
Project_Snapshot_Stamp :: struct {
	size:        i64,
	modified:    i64,
	set_aside:   i64,
	known:       bool,
}

project_snapshot_stamp_read :: proc(path: string) -> (size, modified: i64, ok: bool) {
	info, err := os.stat(fmt.tprintf("%s/autosave.kine", path), context.allocator)
	if err != nil {return 0, 0, false}
	defer os.file_info_delete(info, context.allocator)
	return info.size, time.to_unix_nanoseconds(info.modification_time), true
}

project_snapshot_stamp_update :: proc(stamp: ^Project_Snapshot_Stamp, path: string) {
	if stamp == nil {return}
	stamp^ = {}
	stamp.size, stamp.modified, stamp.known = project_snapshot_stamp_read(path)
}

project_snapshot_replaced :: proc(stamp: ^Project_Snapshot_Stamp, path: string) -> bool {
	if stamp == nil || !stamp.known {return false}
	size, modified, ok := project_snapshot_stamp_read(path)
	return ok && (size != stamp.size || modified != stamp.modified)
}

project_write_snapshot :: proc(
	path: string,
	data: []u8,
	cancel: ^i32 = nil,
	commit_mutex: ^sync.Mutex = nil,
	stamp: ^Project_Snapshot_Stamp = nil,
	automatic := false,
) -> bool {
	tracy.ZoneNC("Project Snapshot Write", 0xD19A66)
	staging, staging_err := os.make_directory_temp(path, ".project-save-*", context.allocator)
	if staging_err != nil {
		fmt.eprintf("[Project] save failed: staging in %q: %v\n", path, staging_err)
		return false
	}
	defer delete(staging)
	defer os.remove(staging)
	pending := fmt.tprintf("%s/autosave.kine", staging)
	defer os.remove(pending)
	err := serializer.Write_File_Data(pending, data)
	defer serializer.Error_Delete(&err)
	if !serializer.Error_Is_None(err) {
		serializer.Error_Print(err, "Could not save project: ")
		return false
	}
	if !project_sync_file(pending) {return false}
	if cancel != nil && sync.atomic_load(cancel) != 0 {return false}
	if automatic && project_snapshot_replaced(stamp, path) {
		return project_set_aside(path, pending, stamp)
	}
	snapshot := fmt.tprintf("%s/autosave.kine", path)
	backed_up, unchanged := project_backup_previous(path, snapshot, pending)
	if !backed_up {
		fmt.eprintf("[Project] save failed: could not back up %q\n", snapshot)
		return false
	}
	if !unchanged {
		if commit_mutex != nil {
			sync.mutex_lock(commit_mutex)
			defer sync.mutex_unlock(commit_mutex)
		}
		if cancel != nil && sync.atomic_load(cancel) != 0 {return false}
		if rename_err := os.rename(pending, snapshot); rename_err != nil {
			fmt.eprintf("[Project] save failed: replacing %q: %v\n", snapshot, rename_err)
			return false
		}
		if !project_sync_directory(path) {return false}
	}
	project_snapshot_stamp_update(stamp, path)
	return true
}

Register_Project_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&Project_Class,
		Project_construct,
		Project_destroy,
		creatable = false,
		get = Project_get,
		namecall = Project_namecall,
	)
}


Project_Has_Unsaved_Changes :: proc(service: ^ProjectService) -> bool {
	if service == nil || Project_Get_Active(service) == nil {return false}
	L := Project_Resolve_State(service)
	if L == nil {
		service.autosave_suspended = true
		project_cancel_autosave(service)
		return true
	}
	return project_has_unsaved_changes(service, L)
}


project_has_unsaved_changes :: proc(service: ^ProjectService, L: ^vm.State) -> bool {
	if service == nil {return false}
	current := Project_Get_Active(service)
	if current == nil {return false}
	if L == nil {
		service.autosave_suspended = true
		project_cancel_autosave(service)
		return true
	}

	data, snapshot_ok := project_snapshot(service, L)
	defer delete(data)


	project_cancel_autosave(service)
	_ = project_finish_autosave(service, true)

	if !snapshot_ok {
		service.autosave_suspended = true
		return true
	}

	previous_path := fmt.tprintf("%s/autosave.kine", current.path)
	if !project_file_size_bounded(previous_path, serializer.KINE_MAX_STREAM_BYTES) {
		service.autosave_suspended = true
		return true
	}
	previous, read_err := os.read_entire_file(previous_path, context.allocator)
	if read_err != nil {
		service.autosave_suspended = true
		return true
	}
	defer delete(previous)
	dirty := !serializer.File_Data_Equal(previous, data)
	service.autosave_suspended = dirty
	if dirty {service.autosave_elapsed = 0}
	return dirty
}


Project_Request_Window_Close :: proc(registry: ^Registry, L: ^vm.State = nil) -> bool {
	if registry == nil || registry.mode != .Editor {return true}
	studio := cast(^Studio)DataModel_Get_Service(registry.data_model, "Studio")
	project := cast(^ProjectService)DataModel_Get_Service(registry.data_model, "Project")
	if project == nil || project.exit_approved || studio == nil {return true}
	if setting, found := studio.settings["confirmExit"];
	   found && setting.kind == .Boolean && !setting.boolean {
		return true
	}

	live_state := L
	if live_state == nil {live_state = Project_Resolve_State(project)}
	if live_state == nil {
		if Project_Get_Active(project) == nil {return true}
		project.autosave_suspended = true
		project_cancel_autosave(project)
		Studio_Send_Through_Pipe(studio, "ConfirmExit", true)
		return false
	}

	previous := vm.GetThreadSecurityCapabilities(live_state)
	vm.SetThreadSecurityCapabilities(live_state, vm.THREAD_SECURITY_ALL)
	defer vm.SetThreadSecurityCapabilities(live_state, previous)
	if !project_has_unsaved_changes(project, live_state) {return true}
	Studio_Send_Through_Pipe(studio, "ConfirmExit", true)
	return false
}
