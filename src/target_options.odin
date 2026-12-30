#+build !js
package main

import json "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import services "engine/services"
import target "engine/target"

Startup_Options :: struct {
	address:                 string,
	port:                    u16,
	map_path:                string,
	scene:                   string,
	game_library:            string,
	playtest:                bool,
	playtest_tree_dir:       string,
	native_extension_dir:    string,
	no_native_extensions:    bool,
	singleplayer:            bool,
	update_check:            bool,
	no_update:               bool,
	window:                  bool,
	headless:                bool,
	pause_on_error:          bool,
	mode:                    target.Mode,
	standalone:              bool,
	username:                string,
	username_given:          bool,
	project:                 string,
	fast_viewport:           bool,
	// Render defaults: CLI flags (--vsync/--no-vsync/--max-fps) win over
	// the export payload values (render_*).
	vsync:                   bool,
	vsync_given:             bool,
	max_fps:                 int,
	max_fps_given:           bool,
	backend:                 string,
	backend_given:           bool,
	potato:                  bool,
	potato_given:            bool,
	render_vsync:            bool,
	render_max_fps:          int,
	render_backend:          string,
	render_backend_given:    bool,
	render_potato:           bool,
	render_present:          services.Render_Present_Mode,
	render_images:           int,
	render_given:            bool,
	present:                 services.Render_Present_Mode,
	present_given:           bool,
	swapchain_images:        int,
	swapchain_images_given:  bool,
	render_quality:          services.Render_Quality_Preset,
	render_scale:            f32,
	render_dynamic_res:      services.Render_Toggle,
	render_aa:               services.Render_AA_Mode,
	render_shadow:           services.Render_Shadow_Quality,
	render_bloom:            services.Render_Toggle,
	render_ao:               services.Render_Toggle,
	render_ssr:              services.Render_Toggle,
	render_fullscreen:       bool,
	render_borderless:       bool,
	render_lock_size:        bool,
	render_window_width:     int,
	render_window_height:    int,
	render_ui_scale:         f32,
	render_crash:            bool,
	render_audio_volume:     int,
	render_audio_muted:      bool,
	render_physics_substeps: int,
	render_physics_max_dt:   f32,
	quality_preset:          services.Render_Quality_Preset,
	quality_given:           bool,
	render_scale_cli:        f32,
	render_scale_given:      bool,
	dynamic_res:             services.Render_Toggle,
	dynamic_res_given:       bool,
	aa_mode:                 services.Render_AA_Mode,
	aa_given:                bool,
	shadow_quality:          services.Render_Shadow_Quality,
	shadow_given:            bool,
	bloom:                   services.Render_Toggle,
	bloom_given:             bool,
	ambient_occlusion:       services.Render_Toggle,
	ao_given:                bool,
	screen_reflections:      services.Render_Toggle,
	ssr_given:               bool,
	window_fullscreen:       bool,
	window_fullscreen_given: bool,
	window_borderless:       bool,
	window_borderless_given: bool,
	window_lock_size:        bool,
	window_lock_size_given:  bool,
	window_width:            int,
	window_height:           int,
	window_size_given:       bool,
	ui_scale:                f32,
	ui_scale_given:          bool,
	crash_reporting:         bool,
	crash_given:             bool,
	audio_volume:            int,
	audio_volume_given:      bool,
	audio_muted:             bool,
	audio_muted_given:       bool,
	physics_substeps:        int,
	physics_substeps_given:  bool,
	physics_max_dt:          f32,
	physics_max_dt_given:    bool,
	no_sync:                 bool,
	playtest_terminal:       bool,
	script:                  string,
	script_arguments:        []string,
	script_exits:            bool,
	exit_after:              f64,
	fail_on_error:           bool,
}

startup_options_for :: proc(args: []string) -> (Startup_Options, bool) {
	options := Startup_Options {
		address = CONFIG_ADDRESS,
		port    = 1234,
		mode    = target.ACTIVE,
	}
	address_given := false
	port_given := false
	role_given := false
	if CONFIG_PORT != 0 {
		if CONFIG_PORT < 1 ||
		   CONFIG_PORT >
			   65535 {fmt.eprintf("Config port %d must be between 1 and 65535\n", CONFIG_PORT); return options, false}
		options.port = u16(CONFIG_PORT)
	}
	if CONFIG_MODE != "" {
		switch CONFIG_MODE {
		case "editor":
			options.mode = target.Mode.Editor
		case "client", "player":
			options.mode = target.Mode.Client
		case "server":
			options.mode = target.Mode.Server
		case:
			fmt.eprintf("Config mode %q must be editor, client, or server\n", CONFIG_MODE)
			return options, false
		}
	}
	if self, self_ok := self_payload(); self_ok {
		if self.render_given {
			options.render_given = true
			options.render_vsync = self.vsync
			options.render_max_fps = self.max_fps
			options.render_potato = self.potato
			options.render_present = self.present
			options.render_images = self.swapchain_images
			options.render_quality = self.quality_preset
			options.render_scale = self.render_scale
			options.render_dynamic_res = self.dynamic_res
			options.render_aa = self.aa_mode
			options.render_shadow = self.shadow_quality
			options.render_bloom = self.bloom
			options.render_ao = self.ambient_occlusion
			options.render_ssr = self.screen_reflections
			options.render_fullscreen = self.window_fullscreen
			options.render_borderless = self.window_borderless
			options.render_lock_size = self.window_lock_size
			options.render_window_width = self.window_width
			options.render_window_height = self.window_height
			options.render_ui_scale = self.ui_scale
			options.render_crash = self.crash_reporting
			options.render_audio_volume = self.audio_volume
			options.render_audio_muted = self.audio_muted
			options.render_physics_substeps = self.physics_substeps
			options.render_physics_max_dt = self.physics_max_dt
			if self.backend != .Default {
				options.render_backend_given = true
				options.render_backend = services.Render_Backend_Name(self.backend)
			}
		}
		if self.address != "" {
			options.address = self.address
		}
		if self.port != 0 {
			options.port = self.port
		}
		switch self.mode {
		case .Server, .Client:
			options.mode = self.mode
		case .Singleplayer:
			options.singleplayer = true
			options.no_update = true
		case .Editor, .Standalone:
		}
	}
	apply_engine_config_file(&options)
	for index := 1; index < len(args); index += 1 {
		arg := args[index]
		switch arg {
		case "--address":
			if index + 1 >=
			   len(args) {fmt.eprintln("--address requires a value"); return options, false}
			index += 1
			options.address = args[index]
			address_given = true
		case "--project":
			if index + 1 >=
			   len(args) {fmt.eprintln("--project requires a value"); return options, false}
			index += 1
			options.project = args[index]
		case "--port":
			if index + 1 >=
			   len(args) {fmt.eprintln("--port requires a value"); return options, false}
			index += 1
			value, ok := strconv.parse_int(args[index])
			if !ok ||
			   value < 1 ||
			   value >
				   65535 {fmt.eprintln("--port must be between 1 and 65535"); return options, false}
			options.port = u16(value)
			port_given = true
		case "--game-library":
			if index + 1 >= len(args) || strings.has_prefix(args[index + 1], "--") {
				fmt.eprintln("--game-library requires a shared library path")
				return options, false
			}
			index += 1
			options.game_library = args[index]
		case "--map":
			if index + 1 >=
			   len(args) {fmt.eprintln("--map requires a .kine file path"); return options, false}
			index += 1
			options.map_path = args[index]
		case "--playtest":
			if index + 1 >=
			   len(
				   args,
			   ) {fmt.eprintln("--playtest requires a .kine file path"); return options, false}
			index += 1
			options.map_path = args[index]
			options.playtest = true
		case "--scene":
			if index + 1 >= len(args) || strings.has_prefix(args[index + 1], "--") {
				fmt.eprintln("--scene requires a scene name")
				return options, false
			}
			index += 1
			options.scene = args[index]
		case "--playtest-tree-dir":
			if index + 1 >= len(args) {return options, false}
			index += 1
			options.playtest_tree_dir = args[index]
		case "--no-native-extensions":
			options.no_native_extensions = true
		case "--native-extension-dir":
			if index + 1 >= len(args) || strings.has_prefix(args[index + 1], "--") {
				fmt.eprintln("--native-extension-dir requires a directory path")
				return options, false
			}
			index += 1
			options.native_extension_dir = args[index]
		case "--playtest-host":
			options.playtest = true
		case "--playtest-terminal":
			options.playtest = true
			options.playtest_terminal = true
		case "--singleplayer":
			options.singleplayer = true
		case "--server":
			options.mode = target.Mode.Server
			role_given = true
		case "--client":
			options.mode = target.Mode.Client
			role_given = true
		case "--editor":
			options.mode = target.Mode.Editor
			role_given = true
		case "--fast-viewport":
			options.fast_viewport = true
		case "--vsync":
			options.vsync = true
			options.vsync_given = true
		case "--no-vsync":
			options.vsync = false
			options.vsync_given = true
		case "--potato":
			options.potato = true
			options.potato_given = true
		case "--no-potato":
			options.potato = false
			options.potato_given = true
		case "--backend":
			if index + 1 >= len(args) {
				fmt.eprintln("--backend requires vulkan or opengl")
				return options, false
			}
			index += 1
			backend, backend_ok := services.Render_Backend_From_String(args[index])
			if !backend_ok || backend == .Default {
				fmt.eprintln("--backend must be vulkan or opengl")
				return options, false
			}
			options.backend = services.Render_Backend_Name(backend)
			options.backend_given = true
		case "--max-fps":
			if index + 1 >= len(args) {
				fmt.eprintln("--max-fps requires a frame rate (0 = unlimited)")
				return options, false
			}
			index += 1
			value, ok := strconv.parse_int(args[index])
			if !ok || value < 0 || value > 1000 {
				fmt.eprintln("--max-fps must be between 0 and 1000 (0 = unlimited)")
				return options, false
			}
			options.max_fps = value
			options.max_fps_given = true
		case "--present-mode":
			if index + 1 >= len(args) {
				fmt.eprintln(
					"--present-mode requires a mode (default, immediate, mailbox, fifo, relaxed, fast)",
				)
				return options, false
			}
			index += 1
			mode, mode_ok := services.Render_Present_Mode_From_String(args[index])
			if !mode_ok {
				fmt.eprintln(
					"--present-mode must be one of default, immediate, mailbox, fifo, relaxed, fast",
				)
				return options, false
			}
			options.present = mode
			options.present_given = true
		case "--swapchain-images":
			if index + 1 >= len(args) {
				fmt.eprintln("--swapchain-images requires a count (0 = auto, 2-8)")
				return options, false
			}
			index += 1
			value, ok := strconv.parse_int(args[index])
			if !ok || !services.Render_Swapchain_Images_Valid(value) {
				fmt.eprintln("--swapchain-images must be 0 (auto) or between 2 and 8")
				return options, false
			}
			options.swapchain_images = value
			options.swapchain_images_given = true
		case "--quality":
			if index + 1 >= len(args) {
				fmt.eprintln("--quality requires a preset (default, low, medium, high, ultra)")
				return options, false
			}
			index += 1
			mode, mode_ok := services.Render_Quality_Preset_From_String(args[index])
			if !mode_ok {
				fmt.eprintln("--quality must be one of default, low, medium, high, ultra")
				return options, false
			}
			options.quality_preset = mode
			options.quality_given = true
		case "--render-scale":
			if index + 1 >= len(args) {
				fmt.eprintln("--render-scale requires a scale (0.25-2)")
				return options, false
			}
			index += 1
			value, parse_ok := strconv.parse_f32(args[index])
			if !parse_ok || value < 0.25 || value > 2 {
				fmt.eprintln("--render-scale must be between 0.25 and 2")
				return options, false
			}
			options.render_scale_cli = value
			options.render_scale_given = true
		case "--dynamic-resolution", "--no-dynamic-resolution":
			options.dynamic_res = .On if arg == "--dynamic-resolution" else .Off
			options.dynamic_res_given = true
		case "--aa":
			if index + 1 >= len(args) {
				fmt.eprintln("--aa requires a mode (default, off, fxaa, taa, msaa2, msaa4, msaa8)")
				return options, false
			}
			index += 1
			mode, mode_ok := services.Render_AA_Mode_From_String(args[index])
			if !mode_ok {
				fmt.eprintln("--aa must be one of default, off, fxaa, taa, msaa2, msaa4, msaa8")
				return options, false
			}
			options.aa_mode = mode
			options.aa_given = true
		case "--shadows":
			if index + 1 >= len(args) {
				fmt.eprintln("--shadows requires a quality (default, off, low, medium, high)")
				return options, false
			}
			index += 1
			mode, mode_ok := services.Render_Shadow_Quality_From_String(args[index])
			if !mode_ok {
				fmt.eprintln("--shadows must be one of default, off, low, medium, high")
				return options, false
			}
			options.shadow_quality = mode
			options.shadow_given = true
		case "--bloom", "--no-bloom":
			options.bloom = .On if arg == "--bloom" else .Off
			options.bloom_given = true
		case "--ambient-occlusion", "--no-ambient-occlusion":
			options.ambient_occlusion = .On if arg == "--ambient-occlusion" else .Off
			options.ao_given = true
		case "--screen-reflections", "--no-screen-reflections":
			options.screen_reflections = .On if arg == "--screen-reflections" else .Off
			options.ssr_given = true
		case "--fullscreen", "--windowed":
			options.window_fullscreen = arg == "--fullscreen"
			options.window_fullscreen_given = true
		case "--borderless", "--bordered":
			options.window_borderless = arg == "--borderless"
			options.window_borderless_given = true
		case "--lock-window-size", "--unlock-window-size":
			options.window_lock_size = arg == "--lock-window-size"
			options.window_lock_size_given = true
		case "--window-size":
			if index + 1 >= len(args) {
				fmt.eprintln("--window-size requires WIDTHxHEIGHT")
				return options, false
			}
			index += 1
			parts := strings.split(args[index], "x", context.temp_allocator)
			if len(parts) != 2 {
				fmt.eprintln("--window-size must be WIDTHxHEIGHT")
				return options, false
			}
			width, width_ok := strconv.parse_int(parts[0])
			height, height_ok := strconv.parse_int(parts[1])
			if !width_ok ||
			   !height_ok ||
			   width < 160 ||
			   width > 16384 ||
			   height < 120 ||
			   height > 16384 {
				fmt.eprintln("--window-size must be WIDTHxHEIGHT within 160x120..16384x16384")
				return options, false
			}
			options.window_width = width
			options.window_height = height
			options.window_size_given = true
		case "--ui-scale":
			if index + 1 >= len(args) {
				fmt.eprintln("--ui-scale requires a scale (0.5-3)")
				return options, false
			}
			index += 1
			value, parse_ok := strconv.parse_f32(args[index])
			if !parse_ok || value < 0.5 || value > 3 {
				fmt.eprintln("--ui-scale must be between 0.5 and 3")
				return options, false
			}
			options.ui_scale = value
			options.ui_scale_given = true
		case "--crash-reporting", "--no-crash-reporting":
			options.crash_reporting = arg == "--crash-reporting"
			options.crash_given = true
		case "--volume":
			if index + 1 >= len(args) {
				fmt.eprintln("--volume requires a percent (0-100)")
				return options, false
			}
			index += 1
			value, ok := strconv.parse_int(args[index])
			if !ok || value < 0 || value > 100 {
				fmt.eprintln("--volume must be between 0 and 100")
				return options, false
			}
			options.audio_volume = value
			options.audio_volume_given = true
		case "--mute", "--unmute":
			options.audio_muted = arg == "--mute"
			options.audio_muted_given = true
		case "--physics-substeps":
			if index + 1 >= len(args) {
				fmt.eprintln("--physics-substeps requires a count (0 = auto, 1-8)")
				return options, false
			}
			index += 1
			value, ok := strconv.parse_int(args[index])
			if !ok || value < 0 || value > 8 {
				fmt.eprintln("--physics-substeps must be between 0 and 8")
				return options, false
			}
			options.physics_substeps = value
			options.physics_substeps_given = true
		case "--physics-max-dt":
			if index + 1 >= len(args) {
				fmt.eprintln("--physics-max-dt requires seconds (0.001-1)")
				return options, false
			}
			index += 1
			value, parse_ok := strconv.parse_f32(args[index])
			if !parse_ok || value < 0.001 || value > 1 {
				fmt.eprintln("--physics-max-dt must be between 0.001 and 1")
				return options, false
			}
			options.physics_max_dt = value
			options.physics_max_dt_given = true
		case "--script":
			if index + 1 >=
			   len(args) {fmt.eprintln("--script requires a file path"); return options, false}
			index += 1
			options.script = args[index]
		case "--exit-after":
			if index + 1 >= len(args) {
				fmt.eprintln("--exit-after requires seconds")
				return options, false
			}
			index += 1
			value, ok := strconv.parse_f64(args[index])
			if !ok || !(value > 0) || value > 31_536_000 {
				fmt.eprintln("--exit-after must be a number of seconds greater than 0")
				return options, false
			}
			options.exit_after = value
		case "--no-sync":
			options.no_sync = true
		case "--fail-on-error":
			options.fail_on_error = true
		case "--update":
			options.update_check = true
		case "--no-update":
			options.no_update = true
		case "--pause-on-error":
			options.pause_on_error = true
		case "--headless":
			options.headless = true
		case "--window":
			options.window = true
		case "--username":
			if index + 1 >= len(args) {
				fmt.eprintln("--username requires a value")
				return options, false
			}
			index += 1
			if len(args[index]) < 1 || len(args[index]) > 32 {
				fmt.eprintln("--username must be 1 to 32 bytes long")
				return options, false
			}
			options.username = args[index]
		case:
			if strings.has_prefix(arg, "kinemium://") {
				query_start := strings.index(arg, "?")
				if query_start >= 0 {
					query := arg[query_start + 1:]
					parts := strings.split(query, "&")
					defer delete(parts)
					for p in parts {
						kv := strings.split(p, "=")
						if len(kv) == 2 {
							key := kv[0]; val := kv[1]
							if key == "username" {options.username = val}
							if key == "address" {options.address = val}
							if key == "port" {
								v, ok := strconv.parse_int(val)
								if ok && v >= 1 && v <= 65535 {options.port = u16(v)}
							}
							delete(kv)
						}
					}
				}
				options.mode = target.Mode.Client
				role_given = true
			} else if strings.has_suffix(arg, ".kine") || strings.has_suffix(arg, ".KINE") {
				if options.map_path !=
				   "" {fmt.eprintln("Only one .kine file can be loaded"); return options, false}
				options.map_path = arg
				options.playtest = true
			} else {
				fmt.eprintf("Unknown argument: %s\n", arg)
				return options, false
			}
		}
	}
	_, _, has_embedded := embedded_map()
	if options.game_library != "" {
		if !role_given {options.singleplayer = true}
		if role_given && options.mode == .Editor {
			fmt.eprintln("--game-library requires a game runtime")
			return options, false
		}
		options.no_update = true
	}
	if options.singleplayer {
		if role_given {
			fmt.eprintln("--singleplayer is its own mode; drop --server/--client/--editor")
			return options, false
		}
		if address_given || port_given {
			fmt.eprintln("--singleplayer does not use the network; drop --address/--port")
			return options, false
		}
		if options.map_path == "" && !has_embedded && options.game_library == "" {
			fmt.eprintln("--singleplayer requires --map with a .kine file path")
			return options, false
		}
		options.mode = target.Mode.Singleplayer
		options.address = ""
	}

	options.standalone =
		options.mode == target.Mode.Client && options.address == "" && has_embedded
	if options.fast_viewport && (options.mode != .Editor || options.playtest) {
		fmt.eprintln("--fast-viewport requires the editor outside playtest")
		return options, false
	}
	if options.standalone {
		options.address = ""
	}
	if options.singleplayer {
	} else if options.mode == target.Mode.Server && options.address == "" {
		options.address = "0.0.0.0"
	} else if options.address == "" && !options.standalone {
		options.address = "127.0.0.1"
	}
	options.username_given = options.username != ""
	if options.username == "" {
		if options.mode == target.Mode.Client || options.singleplayer {
			options.username = "Player"
		} else {
			options.username = "Server"
		}
	}
	if options.script != "" {
		if _, exported := self_payload(); exported {
			fmt.eprintln("--script doesn't work in exported games")
			return options, false
		}
		if options.mode == .Editor {
			fmt.eprintln("--script requires a running game; use kinemium exec for tools")
			return options, false
		}
	}
	if (options.exit_after > 0 || options.fail_on_error) &&
	   !options.headless &&
	   (options.mode != .Server || options.window) {
		fmt.eprintln("--exit-after and --fail-on-error require --headless")
		return options, false
	}
	if options.playtest_tree_dir != "" &&
	   (!options.playtest || options.mode == .Editor) {return options, false}
	return options, true
}

apply_engine_config_file :: proc(options: ^Startup_Options) {
	exe_path, exe_err := os.get_executable_path(context.temp_allocator)
	if exe_err != nil {return}
	path :=
		filepath.join(
			[]string{filepath.dir(exe_path), "engine.json"},
			context.temp_allocator,
		) or_else ""
	if path == "" || !os.is_file(path) {return}
	data, read_err := os.read_entire_file_from_path(path, context.temp_allocator)
	if read_err != nil || len(data) > 64 * 1024 {return}
	value, parse_err := json.parse(data, parse_integers = false)
	if parse_err != nil {return}
	defer json.destroy_value(value)
	object, object_ok := value.(json.Object)
	if !object_ok {return}
	if !options.render_given {
		if raw, found := object["vsync"]; found {
			if typed, ok := raw.(json.Boolean); ok {
				options.render_given = true
				options.render_vsync = bool(typed)
			}
		}
	}
	if !options.render_given {
		if raw, found := object["maxFPS"]; found {
			#partial switch typed in raw {
			case json.Integer:
				if typed >= 0 && typed <= 1000 {
					options.render_given = true
					options.render_max_fps = int(typed)
				}
			case json.Float:
				if typed >= 0 && typed <= 1000 && typed == f64(int(typed)) {
					options.render_given = true
					options.render_max_fps = int(typed)
				}
			}
		}
	}
	read_string := proc(object: json.Object, key: string) -> (string, bool) {
		if raw, found := object[key]; found {
			if typed, ok := raw.(json.String); ok {return string(typed), true}
		}
		return "", false
	}
	if options.render_quality == .Default {
		if text, found := read_string(object, "qualityPreset"); found {
			if mode, mode_ok := services.Render_Quality_Preset_From_String(text); mode_ok {
				options.render_quality = mode
			}
		}
	}
	if options.render_scale == 0 {
		if raw, found := object["renderScale"]; found {
			#partial switch typed in raw {
			case json.Integer:
				if typed >= 0 && typed <= 2 {options.render_scale = f32(typed)}
			case json.Float:
				if typed >= 0 && typed <= 2 {options.render_scale = f32(typed)}
			}
		}
	}
	if options.render_dynamic_res == .Default {
		if text, found := read_string(object, "dynamicResolution"); found {
			if mode, mode_ok := services.Render_Toggle_From_String(text); mode_ok {
				options.render_dynamic_res = mode
			}
		}
	}
	if options.render_aa == .Default {
		if text, found := read_string(object, "aaMode"); found {
			if mode, mode_ok := services.Render_AA_Mode_From_String(text); mode_ok {
				options.render_aa = mode
			}
		}
	}
	if options.render_shadow == .Default {
		if text, found := read_string(object, "shadowQuality"); found {
			if mode, mode_ok := services.Render_Shadow_Quality_From_String(text); mode_ok {
				options.render_shadow = mode
			}
		}
	}
	if options.render_bloom == .Default {
		if text, found := read_string(object, "bloom"); found {
			if mode, mode_ok := services.Render_Toggle_From_String(text); mode_ok {
				options.render_bloom = mode
			}
		}
	}
	if options.render_ao == .Default {
		if text, found := read_string(object, "ambientOcclusion"); found {
			if mode, mode_ok := services.Render_Toggle_From_String(text); mode_ok {
				options.render_ao = mode
			}
		}
	}
	if options.render_ssr == .Default {
		if text, found := read_string(object, "screenSpaceReflections"); found {
			if mode, mode_ok := services.Render_Toggle_From_String(text); mode_ok {
				options.render_ssr = mode
			}
		}
	}
	read_bool := proc(object: json.Object, key: string, target: ^bool) {
		if raw, found := object[key]; found {
			if typed, ok := raw.(json.Boolean); ok {target^ = bool(typed)}
		}
	}
	if !options.render_given {
		read_bool(object, "fullscreen", &options.render_fullscreen)
		read_bool(object, "borderless", &options.render_borderless)
		read_bool(object, "lockWindowSize", &options.render_lock_size)
	}
	if options.render_ui_scale == 0 {
		if raw, found := object["uiScale"]; found {
			#partial switch typed in raw {
			case json.Integer:
				if typed >= 0 && typed <= 3 {options.render_ui_scale = f32(typed)}
			case json.Float:
				if typed >= 0 && typed <= 3 {options.render_ui_scale = f32(typed)}
			}
		}
	}
	if options.render_audio_volume == 0 {
		if raw, found := object["audioVolume"]; found {
			#partial switch typed in raw {
			case json.Integer:
				if typed >= 0 && typed <= 100 {options.render_audio_volume = int(typed)}
			case json.Float:
				if typed >= 0 && typed <= 100 && typed == f64(int(typed)) {
					options.render_audio_volume = int(typed)
				}
			}
		}
	}
	if !options.render_given {
		read_bool(object, "audioMuted", &options.render_audio_muted)
	}
	if options.render_physics_substeps == 0 {
		if raw, found := object["physicsSubsteps"]; found {
			#partial switch typed in raw {
			case json.Integer:
				if typed >= 0 && typed <= 8 {options.render_physics_substeps = int(typed)}
			case json.Float:
				if typed >= 0 && typed <= 8 && typed == f64(int(typed)) {
					options.render_physics_substeps = int(typed)
				}
			}
		}
	}
	if options.render_physics_max_dt == 0 {
		if raw, found := object["physicsMaxDt"]; found {
			#partial switch typed in raw {
			case json.Integer:
				if typed >= 0 && typed <= 1 {options.render_physics_max_dt = f32(typed)}
			case json.Float:
				if typed >= 0 && typed <= 1 {options.render_physics_max_dt = f32(typed)}
			}
		}
	}
	if options.render_window_width == 0 {
		if raw, found := object["windowWidth"]; found {
			#partial switch typed in raw {
			case json.Integer:
				if typed >= 0 && typed <= 65535 {options.render_window_width = int(typed)}
			case json.Float:
				if typed >= 0 && typed <= 65535 && typed == f64(int(typed)) {
					options.render_window_width = int(typed)
				}
			}
		}
	}
	if options.render_window_height == 0 {
		if raw, found := object["windowHeight"]; found {
			#partial switch typed in raw {
			case json.Integer:
				if typed >= 0 && typed <= 65535 {options.render_window_height = int(typed)}
			case json.Float:
				if typed >= 0 && typed <= 65535 && typed == f64(int(typed)) {
					options.render_window_height = int(typed)
				}
			}
		}
	}
	if options.render_present == .Default {
		if text, found := read_string(object, "presentMode"); found {
			if mode, mode_ok := services.Render_Present_Mode_From_String(text); mode_ok {
				options.render_present = mode
			}
		}
	}
	if options.render_images == 0 {
		if raw, found := object["swapchainImages"]; found {
			#partial switch typed in raw {
			case json.Integer:
				if services.Render_Swapchain_Images_Valid(int(typed)) {
					options.render_images = int(typed)
				}
			case json.Float:
				if typed >= 0 &&
				   typed <= 8 &&
				   typed == f64(int(typed)) &&
				   services.Render_Swapchain_Images_Valid(int(typed)) {
					options.render_images = int(typed)
				}
			}
		}
	}
}
