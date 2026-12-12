#+build !js
package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import services "engine/services"
import target "engine/target"

Startup_Options :: struct {
	address:              string,
	port:                 u16,
	map_path:             string,
	scene:                string,
	game_library:         string,
	playtest:             bool,
	playtest_tree_dir:    string,
	native_extension_dir: string,
	singleplayer:         bool,
	update_check:         bool,
	no_update:            bool,
	window:               bool,
	headless:             bool,
	pause_on_error:       bool,
	mode:                 target.Mode,
	standalone:           bool,
	username:             string,
	project:              string,
	fast_viewport:        bool,
	// Render defaults: CLI flags (--vsync/--no-vsync/--max-fps) win over
	// the export payload values (render_*).
	vsync:                bool,
	vsync_given:          bool,
	max_fps:              int,
	max_fps_given:        bool,
	backend:              string,
	backend_given:        bool,
	potato:               bool,
	potato_given:         bool,
	render_vsync:         bool,
	render_max_fps:       int,
	render_backend:       string,
	render_backend_given: bool,
	render_potato:        bool,
	render_given:         bool,
}

startup_options :: proc() -> (Startup_Options, bool) {
	return startup_options_for(os.args)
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
		case "--native-extension-dir":
			if index + 1 >= len(args) || strings.has_prefix(args[index + 1], "--") {
				fmt.eprintln("--native-extension-dir requires a directory path")
				return options, false
			}
			index += 1
			options.native_extension_dir = args[index]
		case "--playtest-host":
			options.playtest = true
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
		case "--script":
			if index + 1 >=
			   len(args) {fmt.eprintln("--script requires a file path"); return options, false}
			index += 1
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
	if options.username == "" {
		if options.mode == target.Mode.Client || options.singleplayer {
			options.username = "Player"
		} else {
			options.username = "Server"
		}
	}
	if options.playtest_tree_dir != "" &&
	   (!options.playtest || options.mode == .Editor) {return options, false}
	return options, true
}
