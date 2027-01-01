#+build !js
package main

import tracy "./engine/util/odin-tracy"
import sandbox "./sandboxed"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"
import audio "engine/audio"
import classes "engine/classes"
import crash "engine/crash"
import globals "engine/global"
import sdl3 "engine/platform"
import profiling "engine/profiling"
import renderer "engine/renderer"
import native_compositor "engine/renderer/compositor"
import engine_runtime "engine/runtime"
import services "engine/services"
import target "engine/target"
import vm "engine/vm"
import native_sdl "vendor:sdl3"

Runtime_Render_Context :: struct {
	environment:            ^engine_runtime.Environment,
	vm_state:               ^vm.VM,
	playtest_tree_dir:      string,
	cli_vsync:              bool,
	cli_vsync_given:        bool,
	cli_max_fps:            int,
	cli_max_fps_given:      bool,
	default_vsync:          bool,
	default_max_fps:        int,
	cli_backend:            string,
	cli_backend_given:      bool,
	cli_potato:             bool,
	cli_potato_given:       bool,
	default_backend:        string,
	default_backend_given:  bool,
	default_potato:         bool,
	defaults_given:         bool,
	cli_present:            services.Render_Present_Mode,
	cli_present_given:      bool,
	cli_images:             int,
	cli_images_given:       bool,
	default_present:        services.Render_Present_Mode,
	default_images:         int,
	cli_quality:            services.Render_Quality_Preset,
	cli_quality_given:      bool,
	cli_render_scale:       f32,
	cli_render_scale_given: bool,
	cli_dynamic_res:        services.Render_Toggle,
	cli_dynamic_res_given:  bool,
	cli_aa:                 services.Render_AA_Mode,
	cli_aa_given:           bool,
	cli_shadow:             services.Render_Shadow_Quality,
	cli_shadow_given:       bool,
	cli_bloom:              services.Render_Toggle,
	cli_bloom_given:        bool,
	cli_ao:                 services.Render_Toggle,
	cli_ao_given:           bool,
	cli_ssr:                services.Render_Toggle,
	cli_ssr_given:          bool,
	cli_fullscreen:         bool,
	cli_fullscreen_given:   bool,
	cli_borderless:         bool,
	cli_borderless_given:   bool,
	cli_lock_size:          bool,
	cli_lock_size_given:    bool,
	cli_window_width:       int,
	cli_window_height:      int,
	cli_window_size_given:  bool,
	cli_ui_scale:           f32,
	cli_ui_scale_given:     bool,
	cli_crash:              bool,
	cli_crash_given:        bool,
	cli_volume:             int,
	cli_volume_given:       bool,
	cli_muted:              bool,
	cli_muted_given:        bool,
	cli_substeps:           int,
	cli_substeps_given:     bool,
	cli_max_dt:             f32,
	cli_max_dt_given:       bool,
	default_quality:        services.Render_Quality_Preset,
	default_render_scale:   f32,
	default_dynamic_res:    services.Render_Toggle,
	default_aa:             services.Render_AA_Mode,
	default_shadow:         services.Render_Shadow_Quality,
	default_bloom:          services.Render_Toggle,
	default_ao:             services.Render_Toggle,
	default_ssr:            services.Render_Toggle,
	default_fullscreen:     bool,
	default_borderless:     bool,
	default_lock_size:      bool,
	default_window_width:   int,
	default_window_height:  int,
	default_ui_scale:       f32,
	default_crash:          bool,
	default_volume:         int,
	default_muted:          bool,
	default_substeps:       int,
	default_max_dt:         f32,
}

runtime_update_step :: proc(user_data: rawptr, delta_time: f32) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {
		return
	}
	services.Playtest_Tree_Pump(ctx.playtest_tree_dir, &ctx.environment.services, ctx.vm_state.L)
	if !services.Log_Is_Playtest_Paused() {
		engine_runtime.Environment_Update_Step(ctx.environment, ctx.vm_state, delta_time)
		if engine_runtime.Game_Exit_Requested(&ctx.environment.game_library) {
			event := native_sdl.Event{}
			event.type = .QUIT
			_ = native_sdl.PushEvent(&event)
		}
	}
}

runtime_render_3d :: proc(
	user_data: rawptr,
	filament: ^renderer.Filament_Context,
	delta_time: f32,
) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {return}
	engine_runtime.Environment_Render_3D(ctx.environment, ctx.vm_state, delta_time)
}

runtime_resize :: proc(user_data: rawptr, width, height: i32) {
	ctx := cast(^Runtime_Render_Context)user_data

	if ctx == nil || ctx.environment == nil {
		return
	}

	services.Resize(&ctx.environment.services, &ctx.environment.datatypes, width, height)
}

last_ui_width: i32 = -1
last_ui_height: i32 = -1

runtime_background_playtest :: proc(user_data: rawptr) -> bool {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil || ctx.environment == nil {return false}
	descriptor := services.Find_Service(&ctx.environment.services, "PlaytestService")
	if descriptor == nil || descriptor.object == nil {return false}
	service := cast(^services.PlaytestService)descriptor.object
	return service.running && service.client_process.pid != 0
}


runtime_unfocused_fps :: proc(user_data: rawptr) -> int {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil || ctx.environment == nil {return 10}
	desc := services.Find_Service(&ctx.environment.services, "Studio")
	if desc == nil || desc.object == nil {return 10}
	studio := cast(^services.Studio)desc.object
	if setting, ok := studio.settings["unfocusedFPS"]; ok && setting.kind == .String {
		switch setting.string_val {
		case "Unlimited":
			return 0
		case "5 FPS":
			return 5
		case "10 FPS":
			return 10
		case "15 FPS":
			return 15
		case "30 FPS":
			return 30
		case "60 FPS":
			return 60
		case "120 FPS":
			return 120
		}
	}
	return 10
}

runtime_render_settings :: proc(ctx: ^Runtime_Render_Context) -> ^services.RenderSettings {
	if ctx == nil || ctx.environment == nil {return nil}
	return services.Render_Settings_Service(&ctx.environment.services)
}

runtime_vsync_enabled :: proc(user_data: rawptr) -> bool {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {return false}
	if service := runtime_render_settings(ctx); service != nil && service.vsync_set {
		return service.vsync
	}
	if ctx.cli_vsync_given {return ctx.cli_vsync}
	if target.is_editor() && ctx.environment != nil {
		if desc := services.Find_Service(&ctx.environment.services, "Studio");
		   desc != nil && desc.object != nil {
			studio := cast(^services.Studio)desc.object
			if setting, ok := studio.settings["vsync"]; ok {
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
		// Matches the editor preferences default (vsync on) for users
		// who have never toggled the setting.
		return true
	}
	if ctx.defaults_given {return ctx.default_vsync}
	switch os.get_env("KINE_VULKAN_PRESENT", context.temp_allocator) {
	case "vsync", "fifo", "on":
		return true
	}
	return false
}

runtime_present_policy_for_mode :: proc(
	mode: services.Render_Present_Mode,
) -> native_compositor.Present_Policy {
	switch mode {
	case .Immediate:
		return .Immediate
	case .Mailbox:
		return .Mailbox
	case .Fifo:
		return .Fifo
	case .Relaxed:
		return .Relaxed
	case .Fast:
		return .Fast
	case .Default:
	}
	return .Performance
}

runtime_present_policy :: proc(user_data: rawptr) -> u32 {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {return u32(native_compositor.Present_Policy.Performance)}
	if service := runtime_render_settings(ctx);
	   service != nil && service.present_set && service.present != .Default {
		return u32(runtime_present_policy_for_mode(service.present))
	}
	if ctx.cli_present_given && ctx.cli_present != .Default {
		return u32(runtime_present_policy_for_mode(ctx.cli_present))
	}
	if target.is_editor() && ctx.environment != nil {
		if desc := services.Find_Service(&ctx.environment.services, "Studio");
		   desc != nil && desc.object != nil {
			studio := cast(^services.Studio)desc.object
			if setting, ok := studio.settings["present_mode"]; ok && setting.kind == .String {
				if mode, mode_ok := services.Render_Present_Mode_From_String(setting.string_val);
				   mode_ok && mode != .Default {
					return u32(runtime_present_policy_for_mode(mode))
				}
			}
		}
	}
	if ctx.defaults_given && ctx.default_present != .Default {
		return u32(runtime_present_policy_for_mode(ctx.default_present))
	}
	if env_present := os.get_env("KINE_VULKAN_PRESENT", context.temp_allocator);
	   env_present != "" {
		policy, _ := native_compositor.parse_present_policy(env_present)
		return u32(policy)
	}
	if runtime_vsync_enabled(user_data) {return u32(native_compositor.Present_Policy.Fifo)}
	return u32(native_compositor.Present_Policy.Performance)
}

// Effective potato mode priority: script (RenderSettings.Potato) > CLI
// flag > editor setting > export payload default > KINE_POTATO env.
runtime_potato_enabled :: proc(user_data: rawptr) -> bool {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {return false}
	if service := runtime_render_settings(ctx); service != nil && service.potato_set {
		return service.potato
	}
	if ctx.cli_potato_given {return ctx.cli_potato}
	if target.is_editor() && ctx.environment != nil {
		if desc := services.Find_Service(&ctx.environment.services, "Studio");
		   desc != nil && desc.object != nil {
			studio := cast(^services.Studio)desc.object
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
		// Editor default is off; fall through to payload/env below.
	}
	if ctx.defaults_given {return ctx.default_potato}
	return os.get_env("KINE_POTATO", context.temp_allocator) == "1"
}

MOBILE_DEFAULT_FPS :: 60

runtime_frame_limit_fps :: proc(user_data: rawptr) -> int {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {return 0}
	if service := runtime_render_settings(ctx); service != nil && service.max_fps_set {
		return service.max_fps
	}
	cap_fps := -1
	if ctx.cli_max_fps_given {
		cap_fps = ctx.cli_max_fps
	} else if target.is_editor() && ctx.environment != nil {
		if desc := services.Find_Service(&ctx.environment.services, "Studio");
		   desc != nil && desc.object != nil {
			studio := cast(^services.Studio)desc.object
			if setting, ok := studio.settings["maxFPS"]; ok {
				if setting.kind == .Number {
					cap_fps = clamp(int(setting.number), 0, 1000)
				} else if setting.kind == .String {
					switch setting.string_val {
					case "Unlimited":
						cap_fps = 0
					case "30 FPS":
						cap_fps = 30
					case "60 FPS":
						cap_fps = 60
					case "120 FPS":
						cap_fps = 120
					case "240 FPS":
						cap_fps = 240
					}
				}
			}
		}
	}
	if cap_fps < 0 && ctx.defaults_given {cap_fps = ctx.default_max_fps}
	if runtime_potato_enabled(user_data) {
		if cap_fps <= 0 || cap_fps > 30 {return 30}
	}
	when #config(KINE_ANDROID, false) {
		if cap_fps < 0 || (cap_fps == 0 && !target.is_editor()) {return MOBILE_DEFAULT_FPS}
	}
	return cap_fps > 0 ? cap_fps : 0
}

// Desired renderer backend priority: CLI flag > export payload > editor
// setting > Vulkan. The backend is fixed once the renderer starts.
runtime_desired_backend :: proc(ctx: ^Runtime_Render_Context) -> renderer.Backend {
	if ctx == nil {return .Vulkan}
	if ctx.cli_backend_given {
		if backend, ok := services.Render_Backend_From_String(ctx.cli_backend); ok {
			return backend == .OpenGL ? .OpenGL : .Vulkan
		}
	}
	if ctx.default_backend_given {
		if backend, ok := services.Render_Backend_From_String(ctx.default_backend); ok {
			return backend == .OpenGL ? .OpenGL : .Vulkan
		}
	}
	if target.is_editor() && ctx.environment != nil {
		if desc := services.Find_Service(&ctx.environment.services, "Studio");
		   desc != nil && desc.object != nil {
			studio := cast(^services.Studio)desc.object
			if setting, ok := studio.settings["rendererBackend"]; ok && setting.kind == .String {
				if backend, backend_ok := services.Render_Backend_From_String(setting.string_val);
				   backend_ok {
					return backend == .OpenGL ? .OpenGL : .Vulkan
				}
			}
		}
	}
	return .Vulkan
}

runtime_focus_recovery_delay_ms :: proc(user_data: rawptr) -> int {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil || ctx.environment == nil {return 0}
	desc := services.Find_Service(&ctx.environment.services, "Studio")
	if desc == nil || desc.object == nil {return 0}
	studio := cast(^services.Studio)desc.object
	if setting, ok := studio.settings["focusRecoveryDelay"]; ok && setting.kind == .String {
		switch setting.string_val {
		case "50 ms":
			return 50
		case "100 ms":
			return 100
		case "250 ms":
			return 250
		case "500 ms":
			return 500
		case "1 second":
			return 1000
		case "2 seconds":
			return 2000
		}
	}
	return 0
}

runtime_render_2d :: proc(
	user_data: rawptr,
	surface: ^renderer.Skia_Surface,
	width, height: i32,
	delta_time: f32,
) {
	if width != last_ui_width || height != last_ui_height {
		last_ui_width = width
		last_ui_height = height
	}

	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {return}
	engine_runtime.Environment_Render_2D(
		ctx.environment,
		ctx.vm_state,
		surface,
		width,
		height,
		delta_time,
	)
}

runtime_global_settings :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^services.Registry)vm.UpvaluePointer(L)
	if registry == nil || registry.data_model == nil {
		vm.PushNil(L)
		return 1
	}
	classes.Push_Object(L, &registry.data_model.object)
	return 1
}

runtime_render_overlay :: proc(
	user_data: rawptr,
	surface: ^renderer.Skia_Surface,
	width, height: i32,
	delta_time: f32,
) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {return}
	engine_runtime.Environment_Render_Overlay(
		ctx.environment,
		ctx.vm_state,
		surface,
		width,
		height,
		delta_time,
	)
}

runtime_render_vr_ui :: proc(
	user_data: rawptr,
	surface: ^renderer.Skia_Surface,
	width, height, panel_width, panel_height: i32,
) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {return}
	engine_runtime.Environment_Update_VR_Pointer(
		ctx.environment,
		ctx.vm_state,
		width,
		height,
		surface != nil,
	)
	if surface == nil {return}
	engine_runtime.Environment_Render_VR_UI(
		ctx.environment,
		ctx.vm_state,
		surface,
		width,
		height,
		panel_width,
		panel_height,
	)
}

runtime_frame_maintenance :: proc(user_data: rawptr, budget_ns: u64) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil || ctx.vm_state == nil || services.Log_Is_Playtest_Paused() {return}
	z := profiling.Begin("Luau GC Maintenance", 0xB48EAD)
	_ = vm.GC_Step_Budgeted(ctx.vm_state.L, budget_ns)
}

runtime_overlay_needs_backdrop :: proc(user_data: rawptr) -> bool {
	ctx := cast(^Runtime_Render_Context)user_data
	return(
		ctx != nil &&
		ctx.environment != nil &&
		classes.Gui_Overlay_Needs_Backdrop(&ctx.environment.classes) \
	)
}

runtime_viewport_backdrop_needs_capture :: proc(user_data: rawptr) -> bool {
	ctx := cast(^Runtime_Render_Context)user_data
	return(
		ctx != nil &&
		ctx.environment != nil &&
		classes.Gui_Viewport_Needs_Backdrop(&ctx.environment.classes) \
	)
}

runtime_input_event :: proc(user_data: rawptr, event: sdl3.Event) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx == nil {return}
	if services.Log_Is_Playtest_Paused() {
		if event.type == .KEY_DOWN && event.key.scancode == .F6 {
			services.Log_Resume_Playtest()
		}
		return
	}
	if !target.is_editor() || services.Studio_Keyboard_Shortcuts(&ctx.environment.services) {
		profiling.trigger_event(event)
	}
	engine_runtime.Environment_SetEvent(ctx.environment, ctx.vm_state, event)
}

run_desktop :: proc(options: Startup_Options) -> bool {
	tracy.SetThreadName("Main")
	startup_started := time.tick_now()
	if target.is_client() && !options.standalone {
		if !options.playtest && (options.address == "" || options.address == "0.0.0.0") {
			fmt.eprintln(
				"Network client needs a reachable server address; use 127.0.0.1 for a server on this computer",
			)
			return false
		}
		if options.map_path != "" && !options.playtest {
			fmt.eprintln(
				"Load the map on the server with --map; clients receive it through replication",
			)
			return false
		}
	}
	// Tracking records every script allocation, which makes scripts that create tables,
	// strings or datatypes two to three times slower. The profiler turns it on in a
	// playtest when it is opened.
	profiling.set_tracking_default(target.is_editor())
	script_vm := vm.New()
	services.Log_Pause_On_Playtest_Error(options.playtest && options.pause_on_error)
	audio_period: u32 = 0
	when #config(KINE_ANDROID, false) {
		if target.is_editor() && !options.playtest {audio_period = 40}
	}
	if !audio.init(audio_period) {
		return false
	}
	defer audio.shutdown()

	environment: engine_runtime.Environment
	render_context := Runtime_Render_Context {
		environment            = &environment,
		vm_state               = &script_vm,
		playtest_tree_dir      = options.playtest_tree_dir,
		cli_vsync              = options.vsync,
		cli_vsync_given        = options.vsync_given,
		cli_max_fps            = options.max_fps,
		cli_max_fps_given      = options.max_fps_given,
		default_vsync          = options.render_vsync,
		default_max_fps        = options.render_max_fps,
		cli_backend            = options.backend,
		cli_backend_given      = options.backend_given,
		cli_potato             = options.potato,
		cli_potato_given       = options.potato_given,
		default_backend        = options.render_backend,
		default_backend_given  = options.render_backend_given,
		default_potato         = options.render_potato,
		defaults_given         = options.render_given,
		cli_present            = options.present,
		cli_present_given      = options.present_given,
		cli_images             = options.swapchain_images,
		cli_images_given       = options.swapchain_images_given,
		default_present        = options.render_present,
		default_images         = options.render_images,
		cli_quality            = options.quality_preset,
		cli_quality_given      = options.quality_given,
		cli_render_scale       = options.render_scale_cli,
		cli_render_scale_given = options.render_scale_given,
		cli_dynamic_res        = options.dynamic_res,
		cli_dynamic_res_given  = options.dynamic_res_given,
		cli_aa                 = options.aa_mode,
		cli_aa_given           = options.aa_given,
		cli_shadow             = options.shadow_quality,
		cli_shadow_given       = options.shadow_given,
		cli_bloom              = options.bloom,
		cli_bloom_given        = options.bloom_given,
		cli_ao                 = options.ambient_occlusion,
		cli_ao_given           = options.ao_given,
		cli_ssr                = options.screen_reflections,
		cli_ssr_given          = options.ssr_given,
		cli_fullscreen         = options.window_fullscreen,
		cli_fullscreen_given   = options.window_fullscreen_given,
		cli_borderless         = options.window_borderless,
		cli_borderless_given   = options.window_borderless_given,
		cli_lock_size          = options.window_lock_size,
		cli_lock_size_given    = options.window_lock_size_given,
		cli_window_width       = options.window_width,
		cli_window_height      = options.window_height,
		cli_window_size_given  = options.window_size_given,
		cli_ui_scale           = options.ui_scale,
		cli_ui_scale_given     = options.ui_scale_given,
		cli_crash              = options.crash_reporting,
		cli_crash_given        = options.crash_given,
		cli_volume             = options.audio_volume,
		cli_volume_given       = options.audio_volume_given,
		cli_muted              = options.audio_muted,
		cli_muted_given        = options.audio_muted_given,
		cli_substeps           = options.physics_substeps,
		cli_substeps_given     = options.physics_substeps_given,
		cli_max_dt             = options.physics_max_dt,
		cli_max_dt_given       = options.physics_max_dt_given,
		default_quality        = options.render_quality,
		default_render_scale   = options.render_scale,
		default_dynamic_res    = options.render_dynamic_res,
		default_aa             = options.render_aa,
		default_shadow         = options.render_shadow,
		default_bloom          = options.render_bloom,
		default_ao             = options.render_ao,
		default_ssr            = options.render_ssr,
		default_fullscreen     = options.render_fullscreen,
		default_borderless     = options.render_borderless,
		default_lock_size      = options.render_lock_size,
		default_window_width   = options.render_window_width,
		default_window_height  = options.render_window_height,
		default_ui_scale       = options.render_ui_scale,
		default_crash          = options.render_crash,
		default_volume         = options.render_audio_volume,
		default_muted          = options.render_audio_muted,
		default_substeps       = options.render_physics_substeps,
		default_max_dt         = options.render_physics_max_dt,
	}
	{
		effective_images := 0
		if render_context.cli_images_given {
			effective_images = render_context.cli_images
		} else if render_context.defaults_given {
			effective_images = render_context.default_images
		}
		native_compositor.Set_Swapchain_Images(u32(effective_images))
	}

	renderer_object := renderer.RendererObject {
		Step = runtime_update_step,
		Draw3D = runtime_render_3d,
		Draw2D = runtime_render_2d,
		DrawOverlay = runtime_render_overlay,
		DrawVRUI = runtime_render_vr_ui,
		UserData = &render_context,
		RenderFilament = true,
		KeyDown = proc(scancode: sdl3.Scancode) {
		},
		KeyUp = proc(scancode: sdl3.Scancode) {
		},
		MouseClick = proc(button: sdl3.MouseButtonEvent) {
		},
		OnClose = proc(user_data: rawptr) {
			render_context := cast(^Runtime_Render_Context)user_data
			if render_context.vm_state.L == nil {return}
			services.Project_Autosave(
				&render_context.environment.services,
				render_context.vm_state.L,
				closing = true,
			)
			services.data_model_runclose(
				render_context.vm_state.L,
				render_context.environment.services.data_model,
			)
			when ODIN_OS != .JS {
				services.DataStore_Flush(
					&render_context.environment.services,
					render_context.vm_state.L,
				)
			}
			engine_runtime.Game_Unload(&render_context.environment.game_library)
			vm.Close(render_context.vm_state)
		},
		CanClose = proc(user_data: rawptr) -> bool {
			ctx := cast(^Runtime_Render_Context)user_data
			return services.Project_Request_Window_Close(&ctx.environment.services, ctx.vm_state.L)
		},
		OnResize = runtime_resize,
		OnEvent = runtime_input_event,
	}
	when ODIN_OS != .JS {
		renderer_object.Cache2D = true
	}
	when !renderer.KINE_RENDERER_GL {
		renderer_object.BackgroundPlaytest = runtime_background_playtest
		renderer_object.UnfocusedFPS = runtime_unfocused_fps
		renderer_object.FocusRecoveryDelayMS = runtime_focus_recovery_delay_ms
		renderer_object.FrameLimitFPS = runtime_frame_limit_fps
		renderer_object.VSyncEnabled = runtime_vsync_enabled
		renderer_object.PresentPolicy = runtime_present_policy
		renderer_object.OverlayNeedsBackdrop = runtime_overlay_needs_backdrop
		renderer_object.ViewportBackdropNeedsCapture = runtime_viewport_backdrop_needs_capture
		if !target.is_editor() && os.get_env("KINE_GC_PACING", context.temp_allocator) == "1" {
			renderer_object.FrameMaintenance = runtime_frame_maintenance
		}
	}
	when renderer.KINE_RENDERER_GL {
		// GL path: frame cap only (no live VSync swap).
		renderer_object.FrameLimitFPS = runtime_frame_limit_fps
		renderer_object.VSyncEnabled = runtime_vsync_enabled
	}

	target.set_playtest(options.playtest)
	services.Log_Plain_Output(options.playtest_terminal)
	vm.AddGlobal_Boolean(&script_vm, "IsPlaytest", options.playtest)
	vm.AddGlobal_String(&script_vm, "ProjectPath", options.project)
	vm.PushLightUserdata(script_vm.L, &environment.services)
	vm.PushFunction(script_vm.L, "settings", runtime_global_settings, 1)
	vm.SetGlobalFromStack(&script_vm, "settings")

	fmt.eprintf(
		"[Startup] VM and audio: %.1f ms\n",
		time.duration_milliseconds(time.tick_since(startup_started)),
	)
	if options.standalone {
		sandbox.init_runtime(
			cast(^vm.VM)uintptr(&script_vm),
			cast(^engine_runtime.Environment)uintptr(&environment),
			cast(^renderer.RendererObject)uintptr(&renderer_object),
		)
	} else {
		sandbox.init(
			cast(^vm.VM)uintptr(&script_vm),
			cast(^engine_runtime.Environment)uintptr(&environment),
			cast(^renderer.RendererObject)uintptr(&renderer_object),
		)
	}
	defer sandbox.shutdown()
	defer vm.Close(&script_vm)
	defer engine_runtime.Game_Unload(&environment.game_library)

	extensions_loaded, extension_error := services.NativePluginLoader_Load_Startup(
		&environment.services,
		options.native_extension_dir,
		!target.is_editor(),
		options.playtest,
	)
	if !extensions_loaded {
		fmt.eprintf("Could not load game native extensions: %s\n", extension_error)
		delete(extension_error)
		return false
	}
	if extension_error != "" {delete(extension_error)}
	if options.standalone {
		engine_runtime.Environment_Set_Mode(&environment, target.Mode.Standalone)
		vm.AddGlobal_Boolean(&script_vm, "IsServer", true)
		vm.AddGlobal_Boolean(&script_vm, "IsClient", true)
	}
	fmt.eprintf(
		"[Startup] runtime and editor initialized: %.1f ms\n",
		time.duration_milliseconds(time.tick_since(startup_started)),
	)
	environment.services.fast_editor_viewport = options.fast_viewport


	if options.singleplayer {
		vm.AddGlobal_Boolean(&script_vm, "IsServer", true)
		vm.AddGlobal_Boolean(&script_vm, "IsClient", true)
	}
	_ = services.Playtest_Debugger_Bootstrap(&script_vm, options.playtest_tree_dir)
	if target.is_server() || options.singleplayer {
		if !load_game_map(&environment, &script_vm, options) {
			return false
		}
	} else if options.playtest || options.standalone {
		if !load_game_map(&environment, &script_vm, options) {
			return false
		}
		if target.is_client() {
			services.Shipped_Scripts_Collect(
				&environment.classes,
				&environment.services.data_model.object,
			)
		}
	} else if target.is_client() && !load_client_asset_bundle(&environment, script_vm.L) {
		return false
	}

	if options.standalone || options.singleplayer {
		players_object := services.Ensure_Service(&environment.services, "Players")
		if players_object != nil {
			players := cast(^services.Players)players_object
			if players != nil && players.local_player == nil {
				players.local_player = services.Players_Add(
					players,
					script_vm.L,
					1,
					options.username,
				)
			}
		}
	}

	if !load_game_library(&environment, options) {return false}

	if target.is_server() || options.singleplayer || options.standalone {
		server_script_service := cast(^services.ServerScriptService)(services.Ensure_Service(
				&environment.services,
				"ServerScriptService",
			))
		if server_script_service != nil {
			script_context := services.ScriptContext_From_Registry(&environment.services)
			if services.ScriptContext_Runs_Server_Scripts(script_context) {
				fmt.println("Running scripts")
				services.ServerScriptService_RunScripts(
					environment.renderer,
					environment.services.data_model,
					&server_script_service.object,
				)
				fmt.println("Finished running scripts")
			}
		}
	}

	if options.singleplayer || options.standalone {
		services.CharacterService_Load_Local_Player(&environment.services)
	}
	if options.script != "" &&
	   !cli_script_start_file(
			   &environment,
			   &script_vm,
			   options.script,
			   options.script_arguments,
		   ) {
		return false
	}

	if target.is_server() {
		object := services.Ensure_Service(&environment.services, "ReplicatorService")
		if object == nil ||
		   !services.replication_start(
				   cast(^services.ReplicatorService)object,
				   options.address,
				   options.port,
				   .Server,
			   ) {
			fmt.eprintf("Could not start the server on %s:%d\n", options.address, options.port)
			return false
		}
		fmt.printf("Kinemium server listening on %s:%d\n", options.address, options.port)
	} else if target.is_client() {
		if !options.standalone {
			object := services.Ensure_Service(&environment.services, "ReplicatorService")
			if object == nil ||
			   !services.replication_start(
					   cast(^services.ReplicatorService)object,
					   options.address,
					   options.port,
					   .Client,
					   options.username if options.username_given else "",
				   ) {
				fmt.eprintf("Could not connect to %s:%d\n", options.address, options.port)
				return false
			}
			fmt.printf("Kinemium client connecting to %s:%d...\n", options.address, options.port)
		}
	}

	if !target.is_server() {
		services.Update_Service_Boot(
			&environment.services,
			!options.playtest,
			options.update_check,
			options.no_update,
		)
	}

	profiling.init()
	defer profiling.shutdown()

	title := "Kinemium Engine"
	if options.standalone {
		title = "Kinemium Engine"
	}
	if options.singleplayer {
		title = "Kinemium Singleplayer"
		if payload, ok := self_payload(); ok && payload.mode == .Singleplayer {
			fmt.println(services.SINGLEPLAYER_EXPORT_MARKER)
			fmt.println(services.EXPORT_FORMAT_MARKER)
			if payload.name != "" {
				title = payload.name
			}
		}
	} else if target.is_server() {
		title = "Kinemium Server"
	} else if target.is_client() {
		title = "Kinemium Client"
	} else if !options.playtest && !options.standalone {
		title = "Kinemium Engine"
	}

	if len(options.project) > 0 && options.mode == target.Mode.Editor {
		datamodel := cast(^services.DataModel)environment.classes.data_model
		project := cast(^services.ProjectService)services.DataModel_Get_Service(
			datamodel,
			"Project",
		)
		services.Project_Bind_State(project, script_vm.L)
		if options.no_native_extensions {
			services.NativePluginLoader_Set_Safe_Mode(&environment.services, true)
		}
		if project == nil || !services.Project_Open(project, options.project) {
			fmt.eprintf("Could not open project %q\n", options.project)
			return false
		}
	}
	// Seed RenderSettings from CLI flags, falling back to the export
	// payload defaults, so scripts read back the values actually applied.
	// (In the editor these stay unset unless flags were passed, leaving
	// the editor settings in charge.)
	if service := runtime_render_settings(&render_context); service != nil {
		if render_context.cli_vsync_given {
			service.vsync = render_context.cli_vsync
			service.vsync_set = true
		} else if render_context.defaults_given {
			service.vsync = render_context.default_vsync
			service.vsync_set = true
		}
		if render_context.cli_max_fps_given {
			service.max_fps = render_context.cli_max_fps
			service.max_fps_set = true
		} else if render_context.defaults_given {
			service.max_fps = render_context.default_max_fps
			service.max_fps_set = !#config(KINE_ANDROID, false) || service.max_fps > 0
		}
		if render_context.cli_potato_given {
			service.potato = render_context.cli_potato
			service.potato_set = true
		} else if render_context.defaults_given {
			service.potato = render_context.default_potato
			service.potato_set = true
		} else if os.get_env("KINE_POTATO", context.temp_allocator) == "1" {
			service.potato = true
			service.potato_set = true
		}
		if render_context.cli_present_given {
			service.present = render_context.cli_present
			service.present_set = true
		} else if render_context.defaults_given && render_context.default_present != .Default {
			service.present = render_context.default_present
			service.present_set = true
		}
		if render_context.cli_render_scale_given {
			service.render_scale = render_context.cli_render_scale
			service.render_scale_set = true
		} else if render_context.defaults_given && render_context.default_render_scale > 0 {
			service.render_scale = render_context.default_render_scale
			service.render_scale_set = true
		}
		if render_context.cli_dynamic_res_given {
			service.dynamic_res = render_context.cli_dynamic_res
			service.dynamic_res_set = true
		} else if render_context.defaults_given && render_context.default_dynamic_res != .Default {
			service.dynamic_res = render_context.default_dynamic_res
			service.dynamic_res_set = true
		}
		if render_context.cli_aa_given {
			service.aa_mode = render_context.cli_aa
			service.aa_set = true
		} else if render_context.defaults_given && render_context.default_aa != .Default {
			service.aa_mode = render_context.default_aa
			service.aa_set = true
		}
		if render_context.cli_shadow_given {
			service.shadow_quality = render_context.cli_shadow
			service.shadow_set = true
		} else if render_context.defaults_given && render_context.default_shadow != .Default {
			service.shadow_quality = render_context.default_shadow
			service.shadow_set = true
		}
		if render_context.cli_bloom_given {
			service.bloom = render_context.cli_bloom
			service.bloom_set = true
		} else if render_context.defaults_given && render_context.default_bloom != .Default {
			service.bloom = render_context.default_bloom
			service.bloom_set = true
		}
		if render_context.cli_ao_given {
			service.ambient_occlusion = render_context.cli_ao
			service.ambient_occlusion_set = true
		} else if render_context.defaults_given && render_context.default_ao != .Default {
			service.ambient_occlusion = render_context.default_ao
			service.ambient_occlusion_set = true
		}
		if render_context.cli_ssr_given {
			service.screen_reflections = render_context.cli_ssr
			service.screen_reflections_set = true
		} else if render_context.defaults_given && render_context.default_ssr != .Default {
			service.screen_reflections = render_context.default_ssr
			service.screen_reflections_set = true
		}
	}
	{
		quality := render_context.default_quality
		if render_context.defaults_given && render_context.default_quality != .Default {
			quality = render_context.default_quality
		}
		if render_context.cli_quality_given && render_context.cli_quality != .Default {
			quality = render_context.cli_quality
		}
		if quality == .Default && target.is_editor() {
			if desc := services.Find_Service(&render_context.environment.services, "Studio");
			   desc != nil && desc.object != nil {
				studio := cast(^services.Studio)desc.object
				if setting, ok := studio.settings["quality_preset"];
				   ok && setting.kind == .String {
					if mode, mode_ok := services.Render_Quality_Preset_From_String(
						setting.string_val,
					); mode_ok {
						quality = mode
					}
				}
			}
		}
		if quality != .Default {
			if desc := services.Find_Service(&render_context.environment.services, "Lighting");
			   desc != nil && desc.object != nil {
				lighting := cast(^services.Lighting)desc.object
				switch quality {
				case .Low:
					lighting.quality_preset = .Low
				case .Medium:
					lighting.quality_preset = .Medium
				case .High:
					lighting.quality_preset = .High
				case .Ultra:
					lighting.quality_preset = .Ultra
				case .Default:
				}
			}
		}
	}
	{
		effective_substeps := 0
		if render_context.cli_substeps_given {
			effective_substeps = render_context.cli_substeps
		} else if render_context.defaults_given {
			effective_substeps = render_context.default_substeps
		}
		effective_max_dt: f32
		if render_context.cli_max_dt_given {
			effective_max_dt = render_context.cli_max_dt
		} else if render_context.defaults_given {
			effective_max_dt = render_context.default_max_dt
		}
		if (effective_substeps > 0 || effective_max_dt > 0) {
			if desc := services.Find_Service(&render_context.environment.services, "Physics");
			   desc != nil && desc.object != nil {
				physics := cast(^services.Physics)desc.object
				if effective_substeps > 0 {
					services.Physics_Set_Collision_Substeps(physics, effective_substeps)
				}
				if effective_max_dt > 0 {physics.step_clamp = effective_max_dt}
			}
		}
	}
	{
		effective_volume := 100
		effective_muted := false
		if render_context.cli_volume_given {
			effective_volume = render_context.cli_volume
		} else if render_context.defaults_given && render_context.default_volume != 100 {
			effective_volume = render_context.default_volume
		}
		if render_context.cli_muted_given {
			effective_muted = render_context.cli_muted
		} else if render_context.defaults_given {
			effective_muted = render_context.default_muted
		}
		volume := f32(effective_volume) / 100
		if effective_muted {volume = 0}
		audio.set_master_volume(volume)
	}
	if os.get_env("KINE_DUMP_OPTIONS", context.temp_allocator) == "1" ||
	   os.get_env("KINE_DUMP_OPTIONS", context.temp_allocator) == "true" {
		fmt.eprintf(
			"[Startup] render options: quality=%s scale=%.2f dynres=%s aa=%s shadows=%s bloom=%s ao=%s ssr=%s present=%s images=%d window=%dx%d fullscreen=%v borderless=%v lock=%v uiScale=%.2f volume=%d muted=%v crash=%v substeps=%d maxDt=%.3f\n",
			services.Render_Quality_Preset_Name(
				render_context.cli_quality_given ? render_context.cli_quality : render_context.default_quality,
			),
			render_context.cli_render_scale_given ? render_context.cli_render_scale : render_context.default_render_scale,
			services.Render_Toggle_Name(
				render_context.cli_dynamic_res_given ? render_context.cli_dynamic_res : render_context.default_dynamic_res,
			),
			services.Render_AA_Mode_Name(
				render_context.cli_aa_given ? render_context.cli_aa : render_context.default_aa,
			),
			services.Render_Shadow_Quality_Name(
				render_context.cli_shadow_given ? render_context.cli_shadow : render_context.default_shadow,
			),
			services.Render_Toggle_Name(
				render_context.cli_bloom_given ? render_context.cli_bloom : render_context.default_bloom,
			),
			services.Render_Toggle_Name(
				render_context.cli_ao_given ? render_context.cli_ao : render_context.default_ao,
			),
			services.Render_Toggle_Name(
				render_context.cli_ssr_given ? render_context.cli_ssr : render_context.default_ssr,
			),
			services.Render_Present_Mode_Name(
				render_context.cli_present_given ? render_context.cli_present : render_context.default_present,
			),
			render_context.cli_images_given ? render_context.cli_images : render_context.default_images,
			render_context.cli_window_size_given ? render_context.cli_window_width : render_context.default_window_width,
			render_context.cli_window_size_given ? render_context.cli_window_height : render_context.default_window_height,
			render_context.cli_fullscreen_given ? render_context.cli_fullscreen : render_context.default_fullscreen,
			render_context.cli_borderless_given ? render_context.cli_borderless : render_context.default_borderless,
			render_context.cli_lock_size_given ? render_context.cli_lock_size : render_context.default_lock_size,
			render_context.cli_ui_scale_given ? render_context.cli_ui_scale : render_context.default_ui_scale,
			render_context.cli_volume_given ? render_context.cli_volume : render_context.default_volume,
			render_context.cli_muted_given ? render_context.cli_muted : render_context.default_muted,
			render_context.cli_crash_given ? render_context.cli_crash : (!render_context.defaults_given || render_context.default_crash),
			render_context.cli_substeps_given ? render_context.cli_substeps : render_context.default_substeps,
			render_context.cli_max_dt_given ? render_context.cli_max_dt : render_context.default_max_dt,
		)
	}
	// The backend is resolved once, before the renderer starts.
	{
		desired := runtime_desired_backend(&render_context)
		renderer_object.Requested_Backend = desired
		if service := runtime_render_settings(&render_context); service != nil {
			service.backend = renderer.backend_name(desired)
			service.backend_set = true
		}
	}
	fmt.eprintf(
		"[Startup] entering renderer: %.1f ms\n",
		time.duration_milliseconds(time.tick_since(startup_started)),
	)
	{
		window_width := 800
		window_height := 600
		if render_context.cli_window_size_given {
			window_width = render_context.cli_window_width
			window_height = render_context.cli_window_height
		} else if render_context.defaults_given && render_context.default_window_width > 0 {
			window_width = render_context.default_window_width
			window_height = render_context.default_window_height
		}
		renderer_object.Window_Fullscreen =
			render_context.cli_fullscreen_given ? render_context.cli_fullscreen : (render_context.defaults_given ? render_context.default_fullscreen : false)
		renderer_object.Window_Borderless =
			render_context.cli_borderless_given ? render_context.cli_borderless : (render_context.defaults_given ? render_context.default_borderless : false)
		renderer_object.Window_Lock_Size =
			render_context.cli_lock_size_given ? render_context.cli_lock_size : (render_context.defaults_given ? render_context.default_lock_size : false)
		if render_context.cli_ui_scale_given {
			renderer_object.UI_Scale_Override = render_context.cli_ui_scale
		} else if render_context.defaults_given {
			renderer_object.UI_Scale_Override = render_context.default_ui_scale
		}
		renderer.init(title, i32(window_width), i32(window_height), &renderer_object)
	}

	if !options.playtest {
		services.Update_Service_Shutdown()
	}
	return true
}

install_crash_reporting :: proc(options: Startup_Options) {
	crash_enabled := true
	if options.crash_given {
		crash_enabled = options.crash_reporting
	} else if options.render_given {
		crash_enabled = options.render_crash
	}
	if !crash_enabled {return}

	release := crash.SENTRY_RELEASE
	environment := "local"
	if release != "" {
		environment = "development" if strings.contains(release, "-dev") else "production"
	} else {
		release = globals.RUNTIME_VERSION_DISPLAY
	}
	tags := [?]crash.Annotation {
		{"build_target", target.name()},
		{"playtest", "true" if options.playtest else "false"},
		{"git_commit", globals.RUNTIME_GIT_COMMIT},
		{"git_branch", globals.RUNTIME_GIT_BRANCH},
	}
	crash.install(
		crash.Install_Options{release = release, environment = environment, tags = tags[:]},
	)
}

main :: proc() {


	if crash.is_watchdog_invocation(os.args) {
		os.exit(crash.run_watchdog(os.args))
	}

	crash.scrub_process_strings()

	for arg, index in os.args[min(1, len(os.args)):] {
		if arg == "--" {break}
		if arg == "--version" || (index == 0 && arg == "version") {
			fmt.println(globals.RUNTIME_VERSION_DISPLAY)
			return
		}
	}

	when tracy.TRACY_ENABLE {
		context.allocator = tracy.InitDefaultAllocator(
			callstack_size = #config(TRACY_ALLOC_CALLSTACK, 0),
		)
	}

	services.Update_Handle_Command_Line()

	when ODIN_OS == .Windows {
		exe_path, err := os.get_executable_path(context.allocator)
		if err == nil {
			sdl3.register_protocol(exe_path)
		}
	}

	options := cli_startup_options()

	target.set_mode(options.mode)
	install_crash_reporting(options)

	if options.headless || (target.is_server() && !options.window) {
		crash.set_annotation("sentry[tags][gpu]", "none (headless)")

		if !run_headless(options) {os.exit(1)}
	} else {

		if !run_desktop(options) {os.exit(1)}
	}
}
