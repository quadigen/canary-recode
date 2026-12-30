#+build !js
package main

import sandbox "./sandboxed"
import "base:runtime"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"
import engine_runtime "engine/runtime"
import services "engine/services"
import target "engine/target"
import vm "engine/vm"

CLI_TIMEOUT_EXIT_CODE :: 124
CLI_INTERRUPTED_EXIT_CODE :: 130
CLI_USAGE_EXIT_CODE :: 2

Cli_Flag_Group :: enum {
	Game,
	Automation,
	Graphics,
	Window,
	Audio,
	Physics,
	Other,
}

Cli_Flag :: struct {
	names: string,
	value: string,
	group: Cli_Flag_Group,
	text:  string,
}

CLI_FLAGS := [?]Cli_Flag {
	{"--map", "FILE", .Game, "The .kine file or project folder to load"},
	{"--no-sync", "", .Game, "Use the scripts saved in a project, not its files"},
	{"--scene", "NAME", .Game, "Start in this scene"},
	{"--address", "ADDRESS", .Game, "Address to listen on or connect to"},
	{"--port", "PORT", .Game, "Port, 1-65535 (default 1234)"},
	{"--username", "NAME", .Game, "Player name"},
	{"--server", "", .Game, "Run as a server"},
	{"--client", "", .Game, "Run as a client"},
	{"--singleplayer", "", .Game, "Run without a network"},
	{"--editor", "", .Game, "Open the editor"},
	{"--project", "FOLDER", .Game, "Project the editor opens"},
	{"--headless", "", .Automation, "Run without a window"},
	{"--window", "", .Automation, "Show a window for a server"},
	{"--script", "FILE", .Automation, "Also run a Luau file with full access"},
	{"--exit-after", "SECONDS", .Automation, "Stop a headless game after this time"},
	{"--fail-on-error", "", .Automation, "Exit with 1 if a headless game logged an error"},
	{"--vsync --no-vsync", "", .Graphics, "Vertical sync"},
	{"--max-fps", "NUMBER", .Graphics, "Frame rate limit, 0-1000 (0 = unlimited)"},
	{"--backend", "NAME", .Graphics, "vulkan or opengl"},
	{"--potato --no-potato", "", .Graphics, "Lowest graphics for slow computers"},
	{"--quality", "PRESET", .Graphics, "default, low, medium, high or ultra"},
	{"--render-scale", "SCALE", .Graphics, "3D resolution scale, 0.25-2"},
	{"--dynamic-resolution --no-dynamic-resolution", "", .Graphics, "Lower the resolution under load"},
	{"--aa", "MODE", .Graphics, "default, off, fxaa, taa, msaa2, msaa4 or msaa8"},
	{"--shadows", "QUALITY", .Graphics, "default, off, low, medium or high"},
	{"--bloom --no-bloom", "", .Graphics, "Bloom"},
	{"--ambient-occlusion --no-ambient-occlusion", "", .Graphics, "Ambient occlusion"},
	{"--screen-reflections --no-screen-reflections", "", .Graphics, "Screen space reflections"},
	{"--present-mode", "MODE", .Graphics, "default, immediate, mailbox, fifo, relaxed or fast"},
	{"--swapchain-images", "NUMBER", .Graphics, "0 (automatic) or 2-8"},
	{"--fullscreen --windowed", "", .Window, "Fullscreen or a normal window"},
	{"--borderless --bordered", "", .Window, "Window border"},
	{"--lock-window-size --unlock-window-size", "", .Window, "Whether players can resize the window"},
	{"--window-size", "WIDTHxHEIGHT", .Window, "Window size"},
	{"--ui-scale", "SCALE", .Window, "Interface scale, 0.5-3"},
	{"--volume", "PERCENT", .Audio, "Volume, 0-100"},
	{"--mute --unmute", "", .Audio, "Sound off or on"},
	{"--physics-substeps", "NUMBER", .Physics, "0 (automatic) or 1-8"},
	{"--physics-max-dt", "SECONDS", .Physics, "Longest physics step, 0.001-1"},
	{"--crash-reporting --no-crash-reporting", "", .Other, "Send crash reports"},
	{"--native-extension-dir", "FOLDER", .Other, "Load the native extensions in this folder"},
	{"--no-native-extensions", "", .Other, "Open a project without its native extensions"},
	{"--game-library", "FILE", .Other, "Run a game built as a shared library"},
	{"--update --no-update", "", .Other, "Check for updates, or skip the check"},
	{"--version", "", .Other, "Print the version"},
	{"--help", "", .Other, "Print this help"},
}

CLI_EXPORT_FLAGS := [?]Cli_Flag {
	{"--output", "FOLDER", .Game, "Where to put the build (default ./export)"},
	{"--target", "TARGET", .Game, "singleplayer (default), server, client or both"},
	{"--platform", "PLATFORM", .Game, "windows, linux, linux-arm64, macos, macos-x86_64, web or android; repeat it for more"},
	{"--address", "ADDRESS", .Game, "Address clients connect to"},
	{"--port", "PORT", .Game, "Server port (default 1234)"},
	{"--name", "NAME", .Game, "File name of the build"},
	{"--title", "TITLE", .Game, "Name players see"},
	{"--icon", "FILE", .Game, "Windows icon"},
	{"--android-package", "ID", .Game, "Android application ID"},
	{"--compression", "MODE", .Game, "keep, none or best"},
	{"--no-optimize", "", .Game, "Keep script source and pack the game as it is"},
	{"--clean", "", .Game, "Remove older builds from the folder"},
	{"--console --no-console", "", .Game, "Windows console window"},
	{"--native-extension", "FILE", .Game, "Also ship this native extension; repeat it for more"},
	{"--native-extension-dir", "FOLDER", .Game, "Load the native extensions in this folder"},
	{"--no-native-extensions", "", .Game, "Export a project without its native extensions"},
	{"--no-sync", "", .Game, "Use the scripts saved in a project, not its files"},
	{"--timeout", "SECONDS", .Game, "Give up after this time and exit with 124"},
}

cli_print_flags :: proc(flags: []Cli_Flag, group: Cli_Flag_Group, any_group := false) {
	for flag in flags {
		if !any_group && flag.group != group {continue}
		names, _ := strings.replace_all(flag.names, " ", ", ", context.temp_allocator)
		label := fmt.tprintf("%s %s", names, flag.value) if flag.value != "" else names
		if len(label) > 32 {
			fmt.printf("  %s\n  %-32s  %s\n", label, "", flag.text)
		} else {
			fmt.printf("  %-32s  %s\n", label, flag.text)
		}
	}
}

cli_print_usage :: proc(command: string) {
	switch command {
	case "run":
		fmt.println(
			"Usage: kinemium run GAME [flags]\n\nPlays a .kine file or project folder without a network. Add --headless to run it without a window.\nTakes every flag in kinemium --help.",
		)
	case "serve":
		fmt.println(
			"Usage: kinemium serve GAME [--address ADDRESS] [--port PORT] [flags]\n\nHosts a .kine file or project folder without a window. Listens on 0.0.0.0:1234 unless told otherwise.\nTakes every flag in kinemium --help.",
		)
	case "playtest":
		fmt.println(
			"Usage: kinemium playtest GAME [--clients NUMBER] [flags]\n\nTests a .kine file or project folder the way the editor does. A project first gets\nthe scripts from its files. Nothing in the project changes.\n\nWithout --clients you play alone. With it, a server and 1-8 clients start on this\ncomputer, and closing every client stops the server. --headless hides all windows,\nand --window shows the server's.\nTakes every flag in kinemium --help.",
		)
	case "connect":
		fmt.println(
			"Usage: kinemium connect ADDRESS[:PORT] [--username NAME] [flags]\n\nJoins a server. Write IPv6 addresses with a port as [ADDRESS]:PORT.\nTakes every flag in kinemium --help.",
		)
	case "edit":
		fmt.println("Usage: kinemium edit [PROJECT FOLDER] [flags]\n\nOpens the editor.")
	case "info":
		fmt.println(
			"Usage: kinemium info GAME [--json]\n\nChecks that a .kine file or project folder loads and describes it.\nA project is described with the scripts from its files, unless you add --no-sync.\nExits with 1 if it doesn't load.",
		)
	case "exec":
		fmt.println(
			"Usage: kinemium exec SCRIPT.luau [GAME] [--play] [--timeout SECONDS] [flags] [-- arguments]\n\nRuns a Luau file with full access to the engine, then exits. The script gets the\narguments as `...`. It can yield, and the number it returns is the exit code.\n\nGAME is a .kine file or a project folder to load first. Its own scripts stay off\nunless you add --play. A project gets the scripts from its files, unless you add\n--no-sync.",
		)
	case "extension":
		cli_extension_usage()
	case "export":
		fmt.println(
			"Usage: kinemium export GAME [flags]\n\nBuilds a .kine file or project folder into something players can run.\nA project first gets the scripts from its files.\n\nFlags:",
		)
		cli_print_flags(CLI_EXPORT_FLAGS[:], .Game, true)
		fmt.println(
			"\nThe Graphics, Window, Audio and Physics flags and --crash-reporting in\nkinemium --help set the build's defaults.",
		)
	case:
		fmt.println(
			"Usage: kinemium [command] [flags]\n\nCommands:\n  run GAME                          Play a game\n  serve GAME                        Host a game\n  playtest GAME                     Test a game alone or with several clients\n  connect ADDRESS[:PORT]            Join a server\n  edit [PROJECT]                    Open the editor\n  export GAME                       Build a game for players\n  exec SCRIPT.luau [GAME]           Run a script, then exit\n  info GAME                         Describe a game\n  extension COMMAND                 Manage native extensions\n  help [COMMAND]                    Explain a command\n\nGAME is a .kine file or a project folder.\n\nWithout a command, Kinemium opens the editor or does what the flags say.",
		)
		titles := [Cli_Flag_Group]string {
			.Game       = "Game",
			.Automation = "Automation",
			.Graphics   = "Graphics",
			.Window     = "Window",
			.Audio      = "Audio",
			.Physics    = "Physics",
			.Other      = "Other",
		}
		for title, group in titles {
			fmt.printf("\n%s:\n", title)
			cli_print_flags(CLI_FLAGS[:], group)
		}
	}
}

cli_find_flag :: proc(flags: []Cli_Flag, name: string) -> (Cli_Flag, bool) {
	for flag in flags {
		names := flag.names
		for candidate in strings.split_iterator(&names, " ") {
			if candidate == name {return flag, true}
		}
	}
	return {}, false
}

cli_fail :: proc(format: string, arguments: ..any) -> ! {
	fmt.eprintf(format, ..arguments)
	fmt.eprintln()
	os.exit(CLI_USAGE_EXIT_CODE)
}

cli_is_command :: proc(name: string) -> bool {
	switch name {
	case "run",
	     "serve",
	     "playtest",
	     "connect",
	     "edit",
	     "export",
	     "exec",
	     "info",
	     "extension",
	     "help",
	     "version":
		return true
	}
	return false
}

cli_is_kine :: proc(path: string) -> bool {
	return strings.has_suffix(path, ".kine") || strings.has_suffix(path, ".KINE")
}

cli_split_address :: proc(text: string) -> (address, port: string) {
	if strings.has_prefix(text, "[") {
		if end := strings.index(text, "]"); end > 0 {
			rest := text[end + 1:]
			return text[1:end], rest[1:] if strings.has_prefix(rest, ":") else ""
		}
	}
	if strings.count(text, ":") == 1 {
		index := strings.index(text, ":")
		return text[:index], text[index + 1:]
	}
	return text, ""
}

cli_expand :: proc(args: []string, allocator := context.allocator) -> ([]string, bool) {
	command := args[1]
	rest := args[2:]
	positional := ""
	if len(rest) > 0 && !strings.has_prefix(rest[0], "-") {
		positional = rest[0]
		rest = rest[1:]
	}
	expanded := make([dynamic]string, allocator)
	append(&expanded, args[0])
	switch command {
	case "run", "serve":
		append(&expanded, "--singleplayer" if command == "run" else "--server")
		if positional != "" {
			cli_check_game(positional)
			append(&expanded, "--map", positional)
		} else {
			has_map := false
			for arg in rest {has_map ||= arg == "--map" || cli_is_kine(arg)}
			if !has_map {
				fmt.eprintf("kinemium %s needs a .kine file or a project folder\n", command)
				return nil, false
			}
		}
	case "connect":
		if positional == "" {
			fmt.eprintln("kinemium connect needs an address")
			return nil, false
		}
		address, port := cli_split_address(positional)
		append(&expanded, "--client", "--address", address)
		if port != "" {append(&expanded, "--port", port)}
	case "edit":
		append(&expanded, "--editor")
		if positional != "" {append(&expanded, "--project", positional)}
	}
	append(&expanded, ..rest)
	return expanded[:], true
}

Cli_Script :: struct {
	started:  bool,
	finished: bool,
	code:     int,
}

g_script: Cli_Script

cli_script_finish :: proc "c" (L: ^vm.State) -> i32 {
	context = runtime.default_context()
	g_script.finished = true
	if !vm.ArgBoolean(L, 1) {
		fmt.eprintln(vm.ArgString(L, 2))
		g_script.code = 1
	} else if vm.TypeOf(L, 2) == .Number {
		g_script.code = int(vm.ArgNumber(L, 2)) & 0xff
	} else if vm.TypeOf(L, 2) == .Boolean && !vm.ArgBoolean(L, 2) {
		g_script.code = 1
	}
	return 0
}

cli_script_start :: proc(
	environment: ^engine_runtime.Environment,
	script_vm: ^vm.VM,
	source, name: string,
	arguments: []string,
) -> bool {
	L := script_vm.L
	previous := vm.GetThreadSecurityCapabilities(L)
	vm.SetThreadSecurityCapabilities(L, vm.THREAD_SECURITY_ALL)
	defer vm.SetThreadSecurityCapabilities(L, previous)
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	descriptor := services.Find_Service(&environment.services, "TaskScheduler")
	if descriptor == nil || descriptor.object == nil {return false}
	ok, problem := vm.LoadSource(script_vm, L, #load("cli/wrapper.luau", string), "=kinemium")
	if ok {
		ok, problem = vm.LoadSource(script_vm, L, source, fmt.tprintf("@%s", name))
	}
	if ok {
		vm.PushFunction(L, "finish", cli_script_finish)
		ok, problem = vm.ProtectedCall(L, 2, 1)
	}
	if !ok {
		fmt.eprintln(problem)
		delete(problem)
		return false
	}
	function_index := vm.StackTop(L)
	for argument in arguments {vm.PushString(L, argument)}
	g_script.started = true
	_ = services.queue_function(
		cast(^services.TaskScheduler)descriptor.object,
		L,
		function_index,
		function_index + 1,
		0,
		false,
		name,
		immediate = true,
	)
	return true
}

cli_script_start_file :: proc(
	environment: ^engine_runtime.Environment,
	script_vm: ^vm.VM,
	path: string,
	arguments: []string,
) -> bool {
	data, read_err := os.read_entire_file_from_path(path, context.allocator)
	if read_err != nil {
		fmt.eprintf("Could not read the script %s\n", path)
		return false
	}
	defer delete(data)
	return cli_script_start(environment, script_vm, string(data), path, arguments)
}

cli_error_count :: proc(environment: ^engine_runtime.Environment) -> i64 {
	descriptor := services.Find_Service(&environment.services, "LogService")
	if descriptor == nil || descriptor.object == nil {return 0}
	return (cast(^services.LogService)descriptor.object).error_count
}

g_timeout: f64

cli_start_timeout :: proc(seconds: f64) {
	if seconds <= 0 {return}
	g_timeout = seconds
	thread.create_and_start(proc() {
			time.sleep(time.Duration(g_timeout * f64(time.Second)))
			fmt.eprintf("Stopped after %v seconds\n", g_timeout)
			os.exit(CLI_TIMEOUT_EXIT_CODE)
		})
}

cli_seconds :: proc(flag, text: string) -> f64 {
	value, ok := strconv.parse_f64(text)
	if !ok || !(value > 0) || value > 31_536_000 {
		cli_fail("%s needs a number of seconds greater than 0", flag)
	}
	return value
}

Cli_Tool :: struct {
	game:          string,
	no_sync:       bool,
	no_extensions: bool,
	verbose:       bool,
	prepared:      ^Cli_Prepared,
	extension_dir: string,
	source, name:  string,
	arguments:     []string,
}

cli_run_tool :: proc(tool: Cli_Tool) -> int {
	target.set_mode(.Editor)
	script_vm := vm.New()
	environment: engine_runtime.Environment
	project := tool.game != "" && os.is_directory(tool.game)
	vm.AddGlobal_Boolean(&script_vm, "IsPlaytest", false)
	vm.AddGlobal_String(&script_vm, "ProjectPath", tool.game if project else "")
	sandbox.init_runtime(&script_vm, &environment, nil)
	defer sandbox.shutdown()
	defer vm.Close(&script_vm)
	if tool.no_extensions {
		services.NativePluginLoader_Set_Safe_Mode(&environment.services, true)
	}
	loaded, problem := services.NativePluginLoader_Load_Startup(
		&environment.services,
		tool.extension_dir,
		false,
	)
	if !loaded {
		fmt.eprintf("Could not load native extensions: %s\n", problem)
		delete(problem)
		return 1
	}
	if project {
		service := cast(^services.ProjectService)services.Ensure_Service(
			&environment.services,
			"Project",
		)
		if service == nil {return 1}
		services.Project_Bind_State(service, script_vm.L)
		if tool.extension_dir != "" {
			services.NativePluginLoader_Keep_Loaded(&environment.services)
		}
		if !services.Project_Open_Temporarily(service, tool.game) {return 1}
		if tool.no_extensions {
			if services.Project_Save_Block(&environment.services) != "" {
				fmt.eprintln(
					"Objects that come from native extensions are plain Folders without those extensions",
				)
			}
		} else if tool.name != "info" {
			problems := services.NativePluginLoader_Project_Problems(&environment.services)
			for extension in problems {cli_extension_project_problem(tool.game, extension)}
			if settings_error := services.NativePluginLoader_Settings_Error(&environment.services);
			   settings_error != "" {return 1}
			if len(problems) > 0 {
				fmt.eprintln("Add --no-native-extensions to continue without them")
				return 1
			}
		}
	} else if tool.game != "" {
		if !engine_runtime.Load_Map(&environment, &script_vm, tool.game) {return 1}
		services.DataModel_Mark_Loaded(environment.services.data_model)
	}
	headless_install_signals()
	if project && !tool.no_sync {
		code := cli_script_wait(
			&environment,
			&script_vm,
			#load("cli/sync.luau", string),
			"sync",
			{tool.game, "verbose" if tool.verbose else ""},
		)
		if code != 0 {return code}
	}
	code := cli_script_wait(&environment, &script_vm, tool.source, tool.name, tool.arguments)
	services.DataStore_Flush(&environment.services, script_vm.L)
	if code == 0 && tool.prepared != nil {
		ok: bool
		tool.prepared.flags, tool.prepared.extension_dir, ok, problem = services.Playtest_Prepare(
			&environment.services,
		)
		if !ok {
			fmt.eprintf("Could not prepare the project's native extensions: %s\n", problem)
			delete(problem)
			return 1
		}
	}
	return code
}

cli_script_wait :: proc(
	environment: ^engine_runtime.Environment,
	script_vm: ^vm.VM,
	source, name: string,
	arguments: []string,
) -> int {
	g_script = {}
	if !cli_script_start(environment, script_vm, source, name, arguments) {return 1}
	previous := time.now()
	for !g_script.finished {
		if sync.atomic_load(&headless_stop_requested) != 0 {return CLI_INTERRUPTED_EXIT_CODE}
		now := time.now()
		delta_time := f32(time.diff(previous, now)) / f32(time.Second)
		previous = now
		engine_runtime.Environment_Update_Step(environment, script_vm, min(delta_time, 0.1))
		time.sleep(2 * time.Millisecond)
	}
	return g_script.code
}

Cli_Prepared :: struct {
	map_path:      string,
	folder:        string,
	flags:         []string,
	extension_dir: string,
}

cli_prepare :: proc(
	game, extension_dir: string,
	no_sync, no_extensions: bool,
) -> (
	prepared: Cli_Prepared,
	code: int,
) {
	if !os.is_directory(game) {
		prepared.map_path = game
		return
	}
	folder, folder_err := os.make_directory_temp("", "kinemium-play-*", context.allocator)
	if folder_err != nil {
		fmt.eprintln("Could not create a temporary folder")
		return prepared, 1
	}
	prepared.folder = folder
	prepared.map_path, _ = filepath.join({folder, "map.kine"}, context.allocator)
	code = cli_run_tool(
		{
			game = cli_absolute(game),
			extension_dir = extension_dir,
			no_sync = no_sync,
			no_extensions = no_extensions,
			verbose = true,
			source = #load("cli/prepare.luau", string),
			name = "prepare",
			arguments = {prepared.map_path},
			prepared = &prepared,
		},
	)
	return
}

cli_prepared_destroy :: proc(prepared: Cli_Prepared) {
	if prepared.folder != "" {_ = os.remove_all(prepared.folder)}
	if prepared.extension_dir != "" {_ = os.remove_all(prepared.extension_dir)}
}

Cli_Child :: struct {
	process: os.Process,
	running: bool,
	server:  bool,
}

cli_child_start :: proc(children: ^[dynamic]Cli_Child, server: bool, arguments: ..[]string) -> bool {
	executable, executable_err := os.get_executable_path(context.allocator)
	if executable_err != nil {
		fmt.eprintln("Could not find the Kinemium executable")
		return false
	}
	command: [dynamic]string
	append(&command, executable)
	for list in arguments {append(&command, ..list)}
	process, start_err := os.process_start(
		{command = command[:], stdin = os.stdin, stdout = os.stdout, stderr = os.stderr},
	)
	if start_err != nil {
		fmt.eprintf("Could not start the game: %s\n", os.error_string(start_err))
		return false
	}
	append(children, Cli_Child{process, true, server})
	return true
}

cli_children_stop :: proc(children: []Cli_Child, force := false) {
	for child in children {
		if !child.running {continue}
		if force || os.process_terminate(child.process) != nil {_ = os.process_kill(child.process)}
	}
}

cli_children_wait :: proc(children: []Cli_Child, started: bool) -> int {
	code := 0 if started else 1
	stopping := !started
	if stopping {cli_children_stop(children)}
	stop_started := time.tick_now()
	killed := false
	has_server := len(children) > 1
	for {
		servers, clients := 0, 0
		for &child in children {
			if !child.running {continue}
			state, wait_err := os.process_wait(child.process, 0)
			if wait_err == nil && state.exited {
				child.running = false
				if code == 0 {code = state.exit_code}
				continue
			}
			if wait_err != nil && wait_err != os.General_Error.Timeout {
				child.running = false
				if code == 0 {code = 1}
				continue
			}
			if child.server {servers += 1} else {clients += 1}
		}
		if servers + clients == 0 {return code}
		interrupted := sync.atomic_load(&headless_stop_requested) != 0
		if !stopping && (interrupted || (has_server && (servers == 0 || clients == 0))) {
			stopping = true
			stop_started = time.tick_now()
			cli_children_stop(children)
		}
		if stopping && !killed && time.tick_since(stop_started) > HEADLESS_CLOSE_TIMEOUT + 10 * time.Second {
			killed = true
			cli_children_stop(children, true)
		}
		time.sleep(20 * time.Millisecond)
	}
}

cli_run_project :: proc(args: []string, options: Startup_Options) -> int {
	rest: [dynamic]string
	for index := 1; index < len(args); index += 1 {
		if args[index] == "--map" {
			index += 1
			continue
		}
		append(&rest, args[index])
	}
	cli_check_game(options.map_path)
	prepared, code := cli_prepare(
		options.map_path,
		options.native_extension_dir,
		options.no_sync,
		options.no_native_extensions,
	)
	defer cli_prepared_destroy(prepared)
	if code != 0 {return code}
	children: [dynamic]Cli_Child
	started := cli_child_start(
		&children,
		options.mode == .Server,
		{"--map", prepared.map_path},
		prepared.flags,
		rest[:],
	)
	return cli_children_wait(children[:], started)
}

cli_playtest :: proc(args: []string) -> int {
	game := ""
	clients := 0
	headless, window: bool
	rest, server_only: [dynamic]string
	for index := 0; index < len(args); index += 1 {
		arg := args[index]
		if !strings.has_prefix(arg, "-") {
			if game != "" {cli_fail("Unknown argument: %s", arg)}
			game = arg
			continue
		}
		if arg == "--clients" {
			index += 1
			parsed, ok := strconv.parse_int(args[index] if index < len(args) else "")
			if !ok || parsed < 1 || parsed > 8 {cli_fail("--clients must be between 1 and 8")}
			clients = parsed
			continue
		}
		flag, found := cli_find_flag(CLI_FLAGS[:], arg)
		if !found {cli_fail("Unknown argument: %s", arg)}
		value := ""
		if flag.value != "" {
			index += 1
			if index >= len(args) {cli_fail("%s needs a value", arg)}
			value = args[index]
		}
		list := &rest
		switch arg {
		case "--server", "--client", "--singleplayer", "--editor", "--project", "--game-library":
			cli_fail("%s doesn't work with playtest", arg)
		case "--map":
			if game != "" {cli_fail("Only one game can be tested")}
			game = value
			continue
		case "--headless":
			headless = true
			continue
		case "--window":
			window = true
			continue
		case "--script", "--exit-after", "--scene":
			list = &server_only
		}
		append(list, arg)
		if flag.value != "" {append(list, value)}
	}
	if game == "" {cli_fail("kinemium playtest needs a .kine file or a project folder")}
	if clients == 0 && window {cli_fail("--window needs --clients")}
	cli_check_game(game)

	server_mode, client_mode: [dynamic]string
	if clients == 0 {
		append(&client_mode, "--singleplayer")
		if headless {append(&client_mode, "--headless")}
	} else {
		append(&server_mode, "--server")
		if window && !headless {append(&server_mode, "--window")}
		append(&client_mode, "--client")
		if headless {append(&client_mode, "--headless")}
	}
	client_rest: [dynamic]string
	for flag in rest {
		if flag == "--fail-on-error" && !headless {
			append(&server_only, flag)
			continue
		}
		append(&client_rest, flag)
	}
	checked: [dynamic]string
	append(&checked, "kinemium", "--playtest-terminal", "--map", "game.kine")
	append(&checked, ..(client_mode[:] if clients == 0 else server_mode[:]))
	append(&checked, ..client_rest[:])
	append(&checked, ..server_only[:])
	options, valid := startup_options_for(checked[:])
	if !valid {return CLI_USAGE_EXIT_CODE}

	prepared, code := cli_prepare(
		game,
		options.native_extension_dir,
		options.no_sync,
		options.no_native_extensions,
	)
	defer cli_prepared_destroy(prepared)
	if code != 0 {return code}
	headless_install_signals()
	children: [dynamic]Cli_Child
	game_flags := []string{"--playtest-terminal", "--map", prepared.map_path}
	if clients == 0 {
		started := cli_child_start(
			&children,
			false,
			client_mode[:],
			game_flags,
			prepared.flags,
			client_rest[:],
			server_only[:],
		)
		return cli_children_wait(children[:], started)
	}
	network: [dynamic]string
	address_given, port_given := false, false
	for flag in client_rest {
		address_given ||= flag == "--address"
		port_given ||= flag == "--port"
	}
	if !address_given {append(&network, "--address", "127.0.0.1")}
	if !port_given {append(&network, "--port", "1234")}
	started := cli_child_start(
		&children,
		true,
		server_mode[:],
		game_flags,
		network[:],
		prepared.flags,
		client_rest[:],
		server_only[:],
	)
	for _ in 0 ..< clients {
		if !started {break}
		started = cli_child_start(
			&children,
			false,
			client_mode[:],
			{"--playtest-terminal"},
			network[:],
			prepared.flags,
			client_rest[:],
		)
	}
	return cli_children_wait(children[:], started)
}

cli_write_string :: proc(builder: ^strings.Builder, text: string) {
	strings.write_byte(builder, '"')
	for index in 0 ..< len(text) {fmt.sbprintf(builder, "\\%03d", text[index])}
	strings.write_byte(builder, '"')
}

cli_write_field :: proc(builder: ^strings.Builder, name: string, value: any) {
	fmt.sbprintf(builder, "%s=", name)
	switch typed in value {
	case string:
		cli_write_string(builder, typed)
	case bool:
		strings.write_string(builder, "true" if typed else "false")
	case int:
		strings.write_int(builder, typed)
	case f32:
		fmt.sbprintf(builder, "%.6f", typed)
	}
	strings.write_byte(builder, ',')
}

cli_game_name :: proc(path: string) -> string {
	return filepath.stem(path) if !os.is_directory(path) else filepath.base(path)
}

cli_absolute :: proc(path: string) -> string {
	normalized, ok := services.Project_Normalize_Path(path)
	return normalized if ok else path
}

cli_check_game :: proc(path: string) {
	if !os.exists(path) {cli_fail("%s doesn't exist", path)}
	if os.is_directory(path) {
		snapshot, _ := filepath.join({path, "autosave.kine"}, context.temp_allocator)
		manifest, _ := filepath.join({path, "default.project.json"}, context.temp_allocator)
		if !os.is_file(snapshot) && !os.is_file(manifest) {
			cli_fail("%s isn't a Kinemium project", path)
		}
	} else if !cli_is_kine(path) {
		cli_fail("%s isn't a .kine file or a project folder", path)
	}
}

cli_info :: proc(args: []string) -> int {
	game, extension_dir := "", ""
	json, no_sync := false, false
	for index := 0; index < len(args); index += 1 {
		arg := args[index]
		switch {
		case arg == "--json":
			json = true
		case arg == "--no-sync":
			no_sync = true
		case arg == "--native-extension-dir" && index + 1 < len(args):
			index += 1
			extension_dir = args[index]
		case strings.has_prefix(arg, "-") || game != "":
			cli_fail("Unknown argument: %s", arg)
		case:
			game = arg
		}
	}
	if game == "" {cli_fail("kinemium info needs a .kine file or a project folder")}
	cli_check_game(game)
	game = cli_absolute(game)
	builder := strings.builder_make()
	strings.write_string(&builder, "local options={")
	cli_write_field(&builder, "file", game)
	cli_write_field(&builder, "name", cli_game_name(game))
	cli_write_field(&builder, "json", json)
	strings.write_string(&builder, "} ")
	strings.write_string(&builder, #load("cli/info.luau", string))
	return cli_run_tool(
		{
			game = game,
			extension_dir = extension_dir,
			no_sync = no_sync,
			source = strings.to_string(builder),
			name = "info",
		},
	)
}

cli_exec :: proc(args: []string) -> (options: Startup_Options, code: int, play: bool) {
	script, game, extension_dir: string
	arguments, rest: [dynamic]string
	timeout: f64
	no_sync, no_extensions := false, false
	for index := 0; index < len(args); index += 1 {
		arg := args[index]
		if arg == "--" {
			append(&arguments, ..args[index + 1:])
			break
		}
		switch arg {
		case "--play":
			play = true
			continue
		case "--no-sync":
			no_sync = true
			continue
		case "--no-native-extensions":
			no_extensions = true
			continue
		case "--timeout", "--map", "--native-extension-dir":
			index += 1
			if index >= len(args) {cli_fail("%s needs a value", arg)}
			switch arg {
			case "--timeout":
				timeout = cli_seconds(arg, args[index])
			case "--map":
				game = args[index]
			case "--native-extension-dir":
				extension_dir = args[index]
			}
			continue
		}
		if strings.has_prefix(arg, "-") {
			flag, found := cli_find_flag(CLI_FLAGS[:], arg)
			if !found {cli_fail("Unknown argument: %s", arg)}
			append(&rest, arg)
			if flag.value != "" && index + 1 < len(args) {
				index += 1
				append(&rest, args[index])
			}
		} else if script == "" {
			script = arg
		} else if game == "" {
			game = arg
		} else {
			cli_fail("Unknown argument: %s. Put arguments for the script after --", arg)
		}
	}
	if script == "" {cli_fail("kinemium exec needs a Luau file")}
	if !os.is_file(script) {cli_fail("%s doesn't exist", script)}
	if game != "" {cli_check_game(game)}
	if play {
		if game == "" {cli_fail("--play needs a game")}
		if os.is_directory(game) {
			checked: [dynamic]string
			append(&checked, "kinemium", "--singleplayer", "--headless", "--map", "game.kine")
			append(&checked, ..rest[:])
			if _, ok := startup_options_for(checked[:]); !ok {os.exit(CLI_USAGE_EXIT_CODE)}
			play = false
			prepared: Cli_Prepared
			prepared, code = cli_prepare(game, extension_dir, no_sync, no_extensions)
			defer cli_prepared_destroy(prepared)
			if code != 0 {return}
			limit: [dynamic]string
			if timeout > 0 {append(&limit, "--timeout", fmt.aprintf("%v", timeout))}
			children: [dynamic]Cli_Child
			started := cli_child_start(
				&children,
				false,
				{"exec", script, prepared.map_path, "--play"},
				limit[:],
				prepared.flags,
				rest[:],
				{"--"},
				arguments[:],
			)
			code = cli_children_wait(children[:], started)
			return
		}
		expanded: [dynamic]string
		append(&expanded, "kinemium", "--singleplayer", "--headless", "--map", game, "--script", script)
		if extension_dir != "" {append(&expanded, "--native-extension-dir", extension_dir)}
		append(&expanded, ..rest[:])
		ok: bool
		options, ok = startup_options_for(expanded[:])
		if !ok {os.exit(CLI_USAGE_EXIT_CODE)}
		options.script_arguments = arguments[:]
		options.script_exits = true
		cli_start_timeout(timeout)
		return
	}
	if len(rest) > 0 {cli_fail("%s only works together with --play", rest[0])}
	source, read_err := os.read_entire_file_from_path(script, context.allocator)
	if read_err != nil {cli_fail("Could not read %s", script)}
	cli_start_timeout(timeout)
	code = cli_run_tool(
		{
			game = cli_absolute(game) if game != "" else "",
			extension_dir = extension_dir,
			no_sync = no_sync,
			no_extensions = no_extensions,
			source = string(source),
			name = script,
			arguments = arguments[:],
		},
	)
	return
}

cli_platform :: proc(text: string) -> (os_name, arch: string) {
	os_name = text
	if index := strings.index_any(text, "-/"); index > 0 {
		os_name, arch = text[:index], text[index + 1:]
	}
	platform, ok := services.Template_Platform_From(os_name, arch)
	if !ok {cli_fail("Unknown platform: %s", text)}
	if arch == "" {
		host := services.Template_Host_Platform()
		switch {
		case platform.os_name == host.os_name:
			arch = host.arch_name
		case platform.os_name == "macos":
			arch = "arm64"
		case platform.os_name == "windows" || platform.os_name == "linux":
			arch = "x86_64"
		case:
			arch = platform.arch_name
		}
	}
	return platform.os_name, arch
}

cli_export :: proc(args: []string) -> int {
	game, address, name, title, icon, android_package, extension_dir: string
	output := "export"
	kind := "Singleplayer"
	compression := ""
	port := 1234
	timeout: f64
	clean, console, console_given, no_sync, no_extensions: bool
	optimized := true
	platforms: [dynamic][2]string
	extensions, rest: [dynamic]string
	append(&rest, "kinemium", "--editor")
	for index := 0; index < len(args); index += 1 {
		arg := args[index]
		if !strings.has_prefix(arg, "-") {
			if game != "" {cli_fail("Unknown argument: %s", arg)}
			game = arg
			continue
		}
		flag, found := cli_find_flag(CLI_EXPORT_FLAGS[:], arg)
		engine_flag := false
		if !found {
			flag, found = cli_find_flag(CLI_FLAGS[:], arg)
			engine_flag = true
			#partial switch flag.group {
			case .Graphics, .Window, .Audio, .Physics:
			case:
				if !strings.contains(flag.names, "crash-reporting") {found = false}
			}
		}
		if !found {cli_fail("Unknown argument: %s", arg)}
		value := ""
		if flag.value != "" {
			index += 1
			if index >= len(args) {cli_fail("%s needs a value", arg)}
			value = args[index]
		}
		if engine_flag {
			append(&rest, arg)
			if flag.value != "" {append(&rest, value)}
			continue
		}
		switch arg {
		case "--output":
			output = value
		case "--target":
			switch value {
			case "singleplayer":
				kind = "Singleplayer"
			case "server":
				kind = "Server"
			case "client":
				kind = "Client"
			case "both":
				kind = "Both"
			case:
				cli_fail("--target must be singleplayer, server, client or both")
			}
		case "--platform":
			os_name, arch := cli_platform(value)
			append(&platforms, [2]string{os_name, arch})
		case "--address":
			address = value
		case "--port":
			parsed, ok := strconv.parse_int(value)
			if !ok || parsed < 1 || parsed > 65535 {cli_fail("--port must be between 1 and 65535")}
			port = parsed
		case "--name":
			name = value
		case "--title":
			title = value
		case "--icon":
			if !os.is_file(value) {cli_fail("%s doesn't exist", value)}
			icon = cli_absolute(value)
		case "--android-package":
			android_package = value
		case "--compression":
			switch value {
			case "keep":
				compression = ""
			case "none":
				compression = "None"
			case "best":
				compression = "Best"
			case:
				cli_fail("--compression must be keep, none or best")
			}
		case "--no-optimize":
			optimized = false
		case "--clean":
			clean = true
		case "--no-sync":
			no_sync = true
		case "--no-native-extensions":
			no_extensions = true
		case "--console", "--no-console":
			console = arg == "--console"
			console_given = true
		case "--native-extension":
			if !os.is_file(value) {cli_fail("%s doesn't exist", value)}
			append(&extensions, cli_absolute(value))
		case "--native-extension-dir":
			extension_dir = value
		case "--timeout":
			timeout = cli_seconds(arg, value)
		}
	}
	if game == "" {cli_fail("kinemium export needs a .kine file or a project folder")}
	cli_check_game(game)
	game = cli_absolute(game)
	if address == "" && kind == "Server" {address = "0.0.0.0"}
	if address == "" && kind != "Singleplayer" {
		cli_fail("--address is required: it's where players' clients connect")
	}
	render, render_ok := startup_options_for(rest[:])
	if !render_ok {return CLI_USAGE_EXIT_CODE}
	if len(platforms) == 0 {
		host := services.Template_Host_Platform()
		append(&platforms, [2]string{host.os_name, host.arch_name})
	}
	project := os.is_directory(game)
	if title == "" && !project {title = cli_game_name(game)}
	game_file := game
	staging := ""
	if project {
		temporary, temporary_err := os.make_directory_temp("", "kinemium-export-*", context.allocator)
		if temporary_err != nil {
			fmt.eprintln("Could not create a temporary folder")
			return 1
		}
		staging = temporary
		game_file, _ = filepath.join({staging, "game.kine"}, context.allocator)
	}
	defer if staging != "" {_ = os.remove_all(staging)}

	b := strings.builder_make()
	strings.write_string(&b, "local options={")
	cli_write_field(&b, "target", kind)
	cli_write_field(&b, "output", cli_absolute(output))
	cli_write_field(&b, "address", address)
	cli_write_field(&b, "port", port)
	cli_write_field(&b, "gameFile", game_file)
	cli_write_field(&b, "project", project)
	strings.write_string(&b, "platforms={")
	for platform in platforms {
		strings.write_string(&b, "{")
		cli_write_field(&b, "os", platform[0])
		cli_write_field(&b, "arch", platform[1])
		strings.write_string(&b, "},")
	}
	strings.write_string(&b, "},settings={")
	cli_write_field(&b, "outputName", name)
	cli_write_field(&b, "title", title)
	cli_write_field(&b, "icon", icon)
	cli_write_field(&b, "androidPackage", android_package)
	cli_write_field(&b, "clean", clean)
	cli_write_field(&b, "optimized", optimized)
	if compression != "" {cli_write_field(&b, "compression", compression)}
	if console_given {cli_write_field(&b, "console", console)}
	cli_write_render_settings(&b, render)
	strings.write_string(&b, "nativeExtensions={")
	for path in extensions {
		cli_write_string(&b, path)
		strings.write_byte(&b, ',')
	}
	strings.write_string(&b, "}}} ")
	strings.write_string(&b, #load("cli/export.luau", string))
	cli_start_timeout(timeout)
	return cli_run_tool(
		{
			game = game,
			extension_dir = extension_dir,
			no_sync = no_sync,
			no_extensions = no_extensions,
			verbose = true,
			source = strings.to_string(b),
			name = "export",
		},
	)
}

cli_write_render_settings :: proc(b: ^strings.Builder, o: Startup_Options) {
	if o.vsync_given {cli_write_field(b, "vsync", o.vsync)}
	if o.max_fps_given {cli_write_field(b, "maxFPS", o.max_fps)}
	if o.backend_given {cli_write_field(b, "backend", o.backend)}
	if o.potato_given {cli_write_field(b, "potato", o.potato)}
	if o.present_given {
		cli_write_field(b, "presentMode", services.Render_Present_Mode_Name(o.present))
	}
	if o.swapchain_images_given {cli_write_field(b, "swapchainImages", o.swapchain_images)}
	if o.quality_given {
		cli_write_field(b, "qualityPreset", services.Render_Quality_Preset_Name(o.quality_preset))
	}
	if o.render_scale_given {cli_write_field(b, "renderScale", o.render_scale_cli)}
	if o.dynamic_res_given {
		cli_write_field(b, "dynamicResolution", services.Render_Toggle_Name(o.dynamic_res))
	}
	if o.aa_given {cli_write_field(b, "aaMode", services.Render_AA_Mode_Name(o.aa_mode))}
	if o.shadow_given {
		cli_write_field(b, "shadowQuality", services.Render_Shadow_Quality_Name(o.shadow_quality))
	}
	if o.bloom_given {cli_write_field(b, "bloom", services.Render_Toggle_Name(o.bloom))}
	if o.ao_given {
		cli_write_field(b, "ambientOcclusion", services.Render_Toggle_Name(o.ambient_occlusion))
	}
	if o.ssr_given {
		cli_write_field(b, "screenReflections", services.Render_Toggle_Name(o.screen_reflections))
	}
	if o.window_fullscreen_given {cli_write_field(b, "fullscreen", o.window_fullscreen)}
	if o.window_borderless_given {cli_write_field(b, "borderless", o.window_borderless)}
	if o.window_lock_size_given {cli_write_field(b, "lockWindowSize", o.window_lock_size)}
	if o.window_size_given {
		cli_write_field(b, "windowWidth", o.window_width)
		cli_write_field(b, "windowHeight", o.window_height)
	}
	if o.ui_scale_given {cli_write_field(b, "uiScale", o.ui_scale)}
	if o.crash_given {cli_write_field(b, "crashReporting", o.crash_reporting)}
	if o.audio_volume_given {cli_write_field(b, "audioVolume", o.audio_volume)}
	if o.audio_muted_given {cli_write_field(b, "audioMuted", o.audio_muted)}
	if o.physics_substeps_given {cli_write_field(b, "physicsSubsteps", o.physics_substeps)}
	if o.physics_max_dt_given {cli_write_field(b, "physicsMaxDt", o.physics_max_dt)}
}

cli_startup_options :: proc() -> Startup_Options {
	args := os.args
	if len(args) > 1 {
		if _, exported := self_payload(); !exported {
			command := args[1]
			for arg in args[1:] {
				if arg == "--" {break}
				if arg == "--help" || arg == "-h" {
					cli_print_usage(command)
					os.exit(0)
				}
			}
			switch command {
			case "help":
				if len(args) > 2 && !cli_is_command(args[2]) {
					cli_fail("Unknown command: %s", args[2])
				}
				cli_print_usage(args[2] if len(args) > 2 else "")
				os.exit(0)
			case "info":
				os.exit(cli_info(args[2:]))
			case "export":
				os.exit(cli_export(args[2:]))
			case "extension":
				os.exit(cli_extension(args[2:]))
			case "playtest":
				os.exit(cli_playtest(args[2:]))
			case "exec":
				options, code, play := cli_exec(args[2:])
				if !play {os.exit(code)}
				return options
			case "run", "serve", "connect", "edit":
				expanded, ok := cli_expand(args)
				if !ok {os.exit(CLI_USAGE_EXIT_CODE)}
				args = expanded
			}
		}
	}
	options, ok := startup_options_for(args)
	if !ok {
		fmt.eprintln("Run kinemium --help to see the commands and flags")
		os.exit(1)
	}
	if options.map_path != "" &&
	   os.is_directory(options.map_path) &&
	   (options.mode == .Server || options.singleplayer) {
		if _, exported := self_payload(); !exported {os.exit(cli_run_project(args, options))}
	}
	return options
}
