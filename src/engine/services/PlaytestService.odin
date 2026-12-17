#+build !js
// wire:service
package services

import tracy "../util/odin-tracy"


import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import serializer "../serializer"
import vm "../vm"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"
import "core:time"

PLAYTEST_INTERNALS_CAPABILITY :: datatypes.SECURITY_CAPABILITY_INTERNAL_SCRIPT_CONTEXT

PlaytestService_Class := classes.Class_Info {
	name   = "PlaytestService",
	parent = &Service_Class,
}

Playtest_Output :: struct {
	read:     ^os.File,
	pending:  [dynamic]u8,
	warnings: map[string]Playtest_Warning,
}

Playtest_Warning :: struct {
	last_emitted: time.Tick,
	suppressed:   int,
}

PlaytestService :: struct {
	using service:          Service,
	server_process:         os.Process,
	client_process:         os.Process,
	extra_client_processes: [dynamic]os.Process,
	extra_client_stderrs:   [dynamic]^os.File,
	server_output:          Playtest_Output,
	client_output:          Playtest_Output,
	forwarding_output:      bool,
	running:                bool,
	singleplayer:           bool,
	android_session:        bool,
	last_exit_code:         int,
	last_error:             string,
	map_path:               string,
	temp_map_dir:           string,
	temp_extension_dir:     string,
	tree_dir:               string,
	tree_sequence:          u32,
	tree_pending:           [2]Playtest_Tree_Pending,
}

PLAYTEST_ADDRESS :: "127.0.0.1"
PLAYTEST_PORT :: u16(1234)
PLAYTEST_STDERR_CHUNK :: 4096
PLAYTEST_WARNING_INTERVAL :: 5 * time.Second
PLAYTEST_WARNING_LIMIT :: 128

playtest_process_active :: proc(process: os.Process) -> bool {
	return process.pid != 0
}

playtest_set_error :: proc(service: ^PlaytestService, value: string) {
	delete(service.last_error)
	service.last_error = strings.clone(value)
}

playtest_cleanup_temp_map :: proc(service: ^PlaytestService) {
	if service == nil {return}
	service.tree_pending = {}
	if service.tree_dir != "" {
		_ = os.remove_all(service.tree_dir)
		delete(service.tree_dir)
		service.tree_dir = ""
	}
	if service.temp_map_dir != "" {
		if err := os.remove_all(service.temp_map_dir); err != nil {_ = err}
		delete(service.temp_map_dir)
		service.temp_map_dir = ""
	}
	if service.temp_extension_dir != "" {
		if err := os.remove_all(service.temp_extension_dir); err != nil {_ = err}
		delete(service.temp_extension_dir)
		service.temp_extension_dir = ""
	}
}

playtest_close_output :: proc(output: ^Playtest_Output) {
	if output == nil {return}
	if output.read != nil {
		_ = os.close(output.read)
		output.read = nil
	}
	if output.pending != nil {
		delete(output.pending)
		output.pending = nil
	}
	for message in output.warnings {delete(message)}
	delete(output.warnings)
	output.warnings = nil
}

playtest_log_line :: proc(service: ^PlaytestService, source, message, kind: string) {
	if service == nil || service.service.data_model == nil {return}
	registry := service.service.data_model.registry
	if registry == nil {return}
	descriptor := Find_Service(registry, "LogService")
	if descriptor == nil || descriptor.object == nil {return}
	log_service := cast(^LogService)descriptor.object
	full_message := strings.concatenate({"[Playtest ", source, "] ", message})
	defer delete(full_message)
	log_service_write(log_service, full_message, kind)
}

playtest_after_tag :: proc(line, tag: string) -> string {
	message := line[len(tag):]


	if len(message) > 0 && message[0] == ' ' {
		message = message[1:]
	}
	return message
}

playtest_forward_warning :: proc(
	service: ^PlaytestService,
	source: string,
	output: ^Playtest_Output,
	message: string,
) {
	now := time.tick_now()
	if warning, seen := output.warnings[message]; seen {
		if time.tick_diff(warning.last_emitted, now) < PLAYTEST_WARNING_INTERVAL {
			warning.suppressed += 1
			output.warnings[message] = warning
			return
		}
		output.warnings[message] = {
			last_emitted = now,
		}
		if warning.suppressed > 0 {
			message := fmt.tprintf("%s (%d repeats suppressed)", message, warning.suppressed)
			playtest_log_line(service, source, message, "Warn")
			return
		}
	} else if len(message) <= PLAYTEST_STDERR_CHUNK {
		if len(output.warnings) == PLAYTEST_WARNING_LIMIT {
			for tracked, warning in output.warnings {
				if time.tick_diff(warning.last_emitted, now) < PLAYTEST_WARNING_INTERVAL {continue}
				delete_key(&output.warnings, tracked)
				delete(tracked)
				break
			}
		}
		if len(output.warnings) < PLAYTEST_WARNING_LIMIT {
			output.warnings[strings.clone(message)] = {
				last_emitted = now,
			}
		}
	}
	playtest_log_line(service, source, message, "Warn")
}

playtest_forward_line :: proc(
	service: ^PlaytestService,
	source: string,
	output: ^Playtest_Output,
	raw_line: string,
) {
	line := strings.trim_space(raw_line)
	if line == "" {return}
	if strings.has_prefix(line, "KINE_FILAMENT_PASS ") {
		fmt.printf("[Playtest %s] %s\n", source, line)
		return
	}

	kind := ""
	message := line

	switch {
	case strings.has_prefix(line, "[ERROR]"):
		message = playtest_after_tag(line, "[ERROR]")
		kind = "Error"
	case strings.has_prefix(line, "[WARN]"):
		message = playtest_after_tag(line, "[WARN]")
		kind = "Warn"
	case strings.has_prefix(line, "[INFO]"):
		message = playtest_after_tag(line, "[INFO]")
		kind = "Info"
	case strings.has_prefix(line, "[LOG]"):
		message = playtest_after_tag(line, "[LOG]")
		kind = "Log"
	case:
		return
	}

	if kind == "Warn" {
		playtest_forward_warning(service, source, output, message)
		return
	}
	playtest_log_line(service, source, message, kind)
}


playtest_pump_output :: proc(service: ^PlaytestService, source: string, output: ^Playtest_Output) {
	if service == nil || output == nil || output.read == nil {return}

	for _ in 0 ..< 16 {
		has_data, has_error := os.pipe_has_data(output.read)
		if has_error != nil || !has_data {break}

		chunk: [PLAYTEST_STDERR_CHUNK]u8
		count, read_error := os.read(output.read, chunk[:])
		if read_error != nil || count <= 0 {break}
		append(&output.pending, ..chunk[:count])
	}

	line_start := 0
	for index in 0 ..< len(output.pending) {
		if output.pending[index] != '\n' {continue}
		playtest_forward_line(service, source, output, string(output.pending[line_start:index]))
		line_start = index + 1
	}

	if line_start > 0 {
		remove_range(&output.pending, 0, line_start)
	}
}

playtest_pump_outputs :: proc(service: ^PlaytestService) {
	if service == nil || service.forwarding_output || vm.Is_Closing() {return}

	service.forwarding_output = true
	defer service.forwarding_output = false
	playtest_pump_output(service, "server", &service.server_output)
	playtest_pump_output(service, "client", &service.client_output)
}


Playtest_Reap :: struct {
	exit_code: int,
	ok:        bool,
}

playtest_reap :: proc(process: os.Process) -> Playtest_Reap {
	result: Playtest_Reap
	if !playtest_process_active(process) {
		result.ok = true
		return result
	}
	kill_err := os.process_kill(process)
	state, wait_err := os.process_wait(process)
	result.exit_code = state.exit_code
	result.ok = kill_err == nil && wait_err == nil
	return result
}

playtest_refresh :: proc(service: ^PlaytestService) {
	if service == nil || !service.running || service.forwarding_output {return}

	playtest_pump_outputs(service)
	playtest_poll_extra_clients(service)

	server_started := playtest_process_active(service.server_process)
	client_started := playtest_process_active(service.client_process)
	server_alive := false
	client_alive := false
	server_exit := 0
	client_exit := 0

	if server_started {
		server_state, server_err := os.process_wait(service.server_process, timeout = 0)
		server_alive = server_err != nil || !server_state.exited
		if server_err == nil && server_state.exited {
			server_exit = server_state.exit_code
		}
	}
	if client_started {
		client_state, client_err := os.process_wait(service.client_process, timeout = 0)
		client_alive = client_err != nil || !client_state.exited
		if client_err == nil && client_state.exited {
			client_exit = client_state.exit_code
		}
	}

	if (server_alive || !server_started) && (client_alive || !client_started) {
		return
	}

	if playtest_process_active(service.server_process) && server_alive {
		_ = playtest_reap(service.server_process)
	}
	if playtest_process_active(service.client_process) && client_alive {
		_ = playtest_reap(service.client_process)
	}

	playtest_pump_outputs(service)
	playtest_clear_extra_clients(service)

	service.last_exit_code = client_exit != 0 ? client_exit : server_exit
	if service.last_exit_code != 0 {
		source := "client" if client_exit != 0 else "server"
		playtest_set_error(
			service,
			fmt.tprintf("Playtest %s exited with status %d", source, service.last_exit_code),
		)
	}
	service.server_process = {}
	service.client_process = {}
	playtest_close_output(&service.server_output)
	playtest_close_output(&service.client_output)
	service.running = false
	service.singleplayer = false
	playtest_cleanup_temp_map(service)
}

playtest_stop :: proc(service: ^PlaytestService) -> bool {
	if service == nil || service.forwarding_output {return false}
	playtest_refresh(service)
	if !service.running {return false}


	when #config(KINE_ANDROID, false) {
		if service.android_session {
			stopped := android_playtest_stop()
			service.running = false
			service.android_session = false
			service.singleplayer = false
			service.server_process = {}
			service.client_process = {}
			if !stopped {
				playtest_set_error(service, "failed to close the Android playtest window")
				return false
			}
			playtest_cleanup_temp_map(service)
			return true
		}
	}

	server_ok := true
	client_ok := true
	server_exit := 0
	client_exit := 0

	if playtest_process_active(service.server_process) {
		server_reap := playtest_reap(service.server_process)
		server_ok = server_reap.ok
		server_exit = server_reap.exit_code
	}
	if playtest_process_active(service.client_process) {
		client_reap := playtest_reap(service.client_process)
		client_ok = client_reap.ok
		client_exit = client_reap.exit_code
	}

	playtest_pump_outputs(service)
	playtest_clear_extra_clients(service)

	service.running = false
	service.singleplayer = false
	service.server_process = {}
	service.client_process = {}
	playtest_close_output(&service.server_output)
	playtest_close_output(&service.client_output)
	if !server_ok || !client_ok {
		playtest_set_error(service, "failed to stop the playtest processes")
		return false
	}
	service.last_exit_code = client_exit != 0 ? client_exit : server_exit
	playtest_cleanup_temp_map(service)
	return true
}

playtest_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(PlaytestService)
	service.service = Service_Init(&PlaytestService_Class, "PlaytestService", data_model)
	return &service.object
}

playtest_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^PlaytestService)object
	_ = playtest_stop(service)
	playtest_close_output(&service.server_output)
	playtest_close_output(&service.client_output)
	playtest_cleanup_temp_map(service)
	delete(service.extra_client_processes)
	delete(service.extra_client_stderrs)
	delete(service.last_error)
	delete(service.map_path)
	classes.Object_Destroy(object)
	free(service)
}

playtest_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^PlaytestService)object
	switch key {
	case "IsRunning":
		playtest_pump_outputs(service)
		vm.PushBoolean(L, service.running)
	case "IsSingleplayer":
		vm.PushBoolean(L, service.singleplayer)
	case "ProcessId":
		vm.PushNumber(L, service.running ? f64(service.client_process.pid) : 0)
	case "ServerProcessId":
		server_pid := 0.0
		if service.running && playtest_process_active(service.server_process) {
			server_pid = f64(service.server_process.pid)
		}
		vm.PushNumber(L, server_pid)
	case "ClientProcessId":
		vm.PushNumber(L, service.running ? f64(service.client_process.pid) : 0)
	case "ClientCount":
		count := 0
		if service.running {
			if playtest_process_active(service.client_process) {count += 1}
			count += len(service.extra_client_processes)
		}
		vm.PushNumber(L, f64(count))
	case "LastExitCode":
		vm.PushNumber(L, f64(service.last_exit_code))
	case "LastError":
		vm.PushString(L, service.last_error)
	case "MapPath":
		vm.PushString(L, service.map_path)
	case "Start", "StartServer", "StartClient", "StartSinglePlayer", "Stop":
		vm.PushUserdataMethod(L, key)
	case:
		if _, ok := playtest_tree_method(key); !ok && key != "PollTreeRequest" {return false}
		if !vm.ThreadHasSecurityCapability(L, PLAYTEST_INTERNALS_CAPABILITY) {return false}
		vm.PushUserdataMethod(L, key)
	}
	return true
}


Playtest_Session_Mode :: enum {
	Pair,
	Server_Only,
	Client_Only,
	Singleplayer,
}


Playtest_Launch :: struct {
	mode:                    Playtest_Session_Mode,
	map_path:                string,
	address:                 string,
	port:                    u16,
	client_count:            int,
	headless:                bool,
	client_headless:         bool,
	pause_on_error:          bool,
	tree_dir:                string,
	native_extensions:       [dynamic]string,
	native_extension_dir:    string,
	scene:                   string,
	vsync:                   bool,
	vsync_given:             bool,
	max_fps:                 int,
	max_fps_given:           bool,
	backend:                 string,
	backend_given:           bool,
	potato:                  bool,
	potato_given:            bool,
	present:                 Render_Present_Mode,
	present_given:           bool,
	swapchain_images:        int,
	swapchain_images_given:  bool,
	quality_preset:          Render_Quality_Preset,
	quality_given:           bool,
	render_scale:            f32,
	render_scale_given:      bool,
	dynamic_res:             Render_Toggle,
	dynamic_res_given:       bool,
	aa_mode:                 Render_AA_Mode,
	aa_given:                bool,
	shadow_quality:          Render_Shadow_Quality,
	shadow_given:            bool,
	bloom:                   Render_Toggle,
	bloom_given:             bool,
	ambient_occlusion:       Render_Toggle,
	ao_given:                bool,
	screen_reflections:      Render_Toggle,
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
}

playtest_default_launch :: proc(mode: Playtest_Session_Mode) -> Playtest_Launch {
	return Playtest_Launch {
		mode = mode,
		address = PLAYTEST_ADDRESS,
		port = PLAYTEST_PORT,
		client_count = 1,
		headless = mode == .Server_Only,
	}
}


playtest_command :: proc(
	args: []string,
	launch: Playtest_Launch,
	client := true,
	tree_role := "",
) -> []string {
	command := args
	if client && launch.client_headless {
		command = slice.concatenate([][]string{command, {"--headless"}}, context.temp_allocator)
	}
	if launch.pause_on_error {
		command = slice.concatenate(
			[][]string{command, {"--pause-on-error"}},
			context.temp_allocator,
		)
	}
	if launch.tree_dir != "" {
		role := tree_role
		if role == "" {role = "Client" if client else "Server"}
		command = slice.concatenate(
			[][]string{command, {"--playtest-tree-dir", pt_path(launch.tree_dir, role)}},
			context.temp_allocator,
		)
	}
	if launch.native_extension_dir != "" {
		command = slice.concatenate(
			[][]string{command, {"--native-extension-dir", launch.native_extension_dir}},
			context.temp_allocator,
		)
	}
	if launch.scene != "" && slice.contains(args, "--map") {
		command = slice.concatenate(
			[][]string{command, {"--scene", launch.scene}},
			context.temp_allocator,
		)
	}
	if launch.vsync_given {
		flag := "--vsync" if launch.vsync else "--no-vsync"
		command = slice.concatenate([][]string{command, {flag}}, context.temp_allocator)
	}
	if launch.max_fps_given {
		command = slice.concatenate(
			[][]string{command, {"--max-fps", fmt.tprintf("%d", launch.max_fps)}},
			context.temp_allocator,
		)
	}
	if launch.backend_given && launch.backend != "" {
		command = slice.concatenate(
			[][]string{command, {"--backend", launch.backend}},
			context.temp_allocator,
		)
	}
	if launch.potato_given {
		flag := "--potato" if launch.potato else "--no-potato"
		command = slice.concatenate([][]string{command, {flag}}, context.temp_allocator)
	}
	if launch.present_given {
		command = slice.concatenate(
			[][]string{command, {"--present-mode", Render_Present_Mode_Name(launch.present)}},
			context.temp_allocator,
		)
	}
	if launch.swapchain_images_given {
		command = slice.concatenate(
			[][]string {
				command,
				{"--swapchain-images", fmt.tprintf("%d", launch.swapchain_images)},
			},
			context.temp_allocator,
		)
	}
	if launch.quality_given {
		command = slice.concatenate(
			[][]string{command, {"--quality", Render_Quality_Preset_Name(launch.quality_preset)}},
			context.temp_allocator,
		)
	}
	if launch.render_scale_given && launch.render_scale > 0 {
		command = slice.concatenate(
			[][]string{command, {"--render-scale", fmt.tprintf("%v", launch.render_scale)}},
			context.temp_allocator,
		)
	}
	if launch.dynamic_res_given {
		switch launch.dynamic_res {
		case .On:
			command = slice.concatenate(
				[][]string{command, {"--dynamic-resolution"}},
				context.temp_allocator,
			)
		case .Off:
			command = slice.concatenate(
				[][]string{command, {"--no-dynamic-resolution"}},
				context.temp_allocator,
			)
		case .Default:
		}
	}
	if launch.aa_given {
		command = slice.concatenate(
			[][]string{command, {"--aa", Render_AA_Mode_Name(launch.aa_mode)}},
			context.temp_allocator,
		)
	}
	if launch.shadow_given {
		command = slice.concatenate(
			[][]string{command, {"--shadows", Render_Shadow_Quality_Name(launch.shadow_quality)}},
			context.temp_allocator,
		)
	}
	if launch.bloom_given {
		switch launch.bloom {
		case .On:
			command = slice.concatenate([][]string{command, {"--bloom"}}, context.temp_allocator)
		case .Off:
			command = slice.concatenate(
				[][]string{command, {"--no-bloom"}},
				context.temp_allocator,
			)
		case .Default:
		}
	}
	if launch.ao_given {
		switch launch.ambient_occlusion {
		case .On:
			command = slice.concatenate(
				[][]string{command, {"--ambient-occlusion"}},
				context.temp_allocator,
			)
		case .Off:
			command = slice.concatenate(
				[][]string{command, {"--no-ambient-occlusion"}},
				context.temp_allocator,
			)
		case .Default:
		}
	}
	if launch.ssr_given {
		switch launch.screen_reflections {
		case .On:
			command = slice.concatenate(
				[][]string{command, {"--screen-reflections"}},
				context.temp_allocator,
			)
		case .Off:
			command = slice.concatenate(
				[][]string{command, {"--no-screen-reflections"}},
				context.temp_allocator,
			)
		case .Default:
		}
	}
	if launch.window_fullscreen_given {
		flag := "--fullscreen" if launch.window_fullscreen else "--windowed"
		command = slice.concatenate([][]string{command, {flag}}, context.temp_allocator)
	}
	if launch.window_borderless_given {
		flag := "--borderless" if launch.window_borderless else "--bordered"
		command = slice.concatenate([][]string{command, {flag}}, context.temp_allocator)
	}
	if launch.window_lock_size_given {
		flag := "--lock-window-size" if launch.window_lock_size else "--unlock-window-size"
		command = slice.concatenate([][]string{command, {flag}}, context.temp_allocator)
	}
	if launch.window_size_given {
		command = slice.concatenate(
			[][]string {
				command,
				{"--window-size", fmt.tprintf("%dx%d", launch.window_width, launch.window_height)},
			},
			context.temp_allocator,
		)
	}
	if launch.ui_scale_given && launch.ui_scale > 0 {
		command = slice.concatenate(
			[][]string{command, {"--ui-scale", fmt.tprintf("%v", launch.ui_scale)}},
			context.temp_allocator,
		)
	}
	if launch.crash_given {
		flag := "--crash-reporting" if launch.crash_reporting else "--no-crash-reporting"
		command = slice.concatenate([][]string{command, {flag}}, context.temp_allocator)
	}
	if launch.audio_volume_given {
		command = slice.concatenate(
			[][]string{command, {"--volume", fmt.tprintf("%d", launch.audio_volume)}},
			context.temp_allocator,
		)
	}
	if launch.audio_muted_given {
		flag := "--mute" if launch.audio_muted else "--unmute"
		command = slice.concatenate([][]string{command, {flag}}, context.temp_allocator)
	}
	if launch.physics_substeps_given {
		command = slice.concatenate(
			[][]string {
				command,
				{"--physics-substeps", fmt.tprintf("%d", launch.physics_substeps)},
			},
			context.temp_allocator,
		)
	}
	if launch.physics_max_dt_given && launch.physics_max_dt > 0 {
		command = slice.concatenate(
			[][]string{command, {"--physics-max-dt", fmt.tprintf("%v", launch.physics_max_dt)}},
			context.temp_allocator,
		)
	}
	return command
}

playtest_stage_native_extensions :: proc(archives: []string) -> (string, bool, string) {
	directory, directory_err := os.make_directory_temp(
		"",
		"kinemium-playtest-extensions-*",
		context.allocator,
	)
	if directory_err != nil {
		return "", false, native_plugin_owned_error(
			"could not create the temporary native extension directory",
		)
	}
	when ODIN_OS != .Windows {
		if os.change_mode(directory, os.Permissions{.Read_User, .Write_User, .Execute_User}) !=
		   nil {
			_ = os.remove_all(directory)
			delete(directory)
			return "", false, native_plugin_owned_error(
				"could not secure the temporary native extension directory",
			)
		}
	}

	seen_ids: [dynamic]string
	defer {
		for id in seen_ids {delete(id)}
		delete(seen_ids)
	}
	for archive_path in archives {
		is_directory_package := os.is_directory(archive_path)
		is_zip_package := os.is_file(archive_path) && strings.has_suffix(archive_path, ".zip")
		if archive_path == "" || (!is_directory_package && !is_zip_package) {
			_ = os.remove_all(directory)
			delete(directory)
			return "", false, fmt.aprintf(
				"native extension package is missing or invalid: %s",
				archive_path,
			)
		}
		manifest, valid, manifest_error := native_plugin_package_manifest(archive_path)
		if !valid {
			_ = os.remove_all(directory)
			delete(directory)
			return "", false, manifest_error
		}
		duplicate := false
		for id in seen_ids {
			if id == manifest.id {duplicate = true; break}
		}
		if duplicate {
			message := fmt.aprintf(
				"duplicate native extension id in playtest dependencies: %s",
				manifest.id,
			)
			native_plugin_manifest_destroy(&manifest)
			_ = os.remove_all(directory)
			delete(directory)
			return "", false, message
		}
		append(&seen_ids, strings.clone(manifest.id))

		// A package may legitimately contain only the binaries it supports.
		// Stage it only when a native library exists for this playtest host.
		platform_warning := native_plugin_archive_warning(archive_path, manifest)
		if platform_warning != "" {
			fmt.printf(
				"[Playtest] skipped native extension %s on %s: %s\n",
				manifest.id,
				native_plugin_current_platform(),
				platform_warning,
			)
			delete(platform_warning)
			native_plugin_manifest_destroy(&manifest)
			continue
		}
		delete(platform_warning)

		package_dir, join_err := os.join_path({directory, manifest.id}, context.allocator)
		if join_err != nil {
			native_plugin_manifest_destroy(&manifest)
			_ = os.remove_all(directory)
			delete(directory)
			return "", false, native_plugin_owned_error(
				"could not build a temporary native extension package path",
			)
		}
		staged_package := native_plugin_extract_archive(archive_path, package_dir)
		if is_directory_package {
			staged_package = Project_Copy_Entry(archive_path, package_dir)
		}
		if !staged_package {
			message := fmt.aprintf("could not stage native extension %s for playtest", manifest.id)
			delete(package_dir)
			native_plugin_manifest_destroy(&manifest)
			_ = os.remove_all(directory)
			delete(directory)
			return "", false, message
		}
		fmt.printf("[Playtest] staged native extension %s as unpacked files\n", manifest.id)
		delete(package_dir)
		native_plugin_manifest_destroy(&manifest)
	}
	return directory, true, ""
}

playtest_native_extensions_destroy :: proc(paths: ^[dynamic]string) {
	if paths == nil {return}
	for path in paths^ {delete(path)}
	delete(paths^)
}

playtest_append_loaded_native_extensions :: proc(
	service: ^PlaytestService,
	paths: ^[dynamic]string,
) {
	if service == nil ||
	   service.data_model == nil ||
	   service.data_model.registry == nil ||
	   paths == nil {return}
	descriptor := Find_Service(service.data_model.registry, "NativePluginLoader")
	if descriptor == nil {return}
	loader := cast(^NativePluginLoader)descriptor.object
	if loader == nil {return}

	for plugin in loader.plugins {
		// Only trusted in-process plugins register native GuiObject classes into
		// the editor. Worker extensions do not provide classes to playtest maps.
		if plugin.execution != "trusted-in-process" || plugin.archive_path == "" {continue}
		if !os.is_directory(plugin.archive_path) &&
		   !(os.is_file(plugin.archive_path) && strings.has_suffix(plugin.archive_path, ".zip")) {
			fmt.printf(
				"[Playtest] unable to stage active native extension %s: package path is unavailable\n",
				plugin.id,
			)
			continue
		}

		duplicate := false
		for existing_path in paths^ {
			existing_manifest, existing_valid, existing_error := native_plugin_package_manifest(
				existing_path,
			)
			if existing_error != "" {delete(existing_error)}
			if existing_valid {
				duplicate = existing_manifest.id == plugin.id
				native_plugin_manifest_destroy(&existing_manifest)
			}
			if duplicate {break}
		}
		if !duplicate {append(paths, strings.clone(plugin.archive_path))}
	}
}

playtest_parse_native_extensions :: proc(L: ^vm.State, index: int) -> ([dynamic]string, bool) {
	paths: [dynamic]string
	if vm.IsNoneOrNil(L, index) {return paths, true}
	if !vm.IsTable(L, index) {return paths, false}
	count := vm.RawLen(L, index)
	if count > 128 {return paths, false}
	for item_index in 0 ..< count {
		if vm.RawGetIndex(L, index, item_index + 1) != .String {
			vm.Pop(L, 1)
			playtest_native_extensions_destroy(&paths)
			return paths, false
		}
		path := vm.ArgString(L, -1)
		if path == "" || len(path) > 4096 {
			vm.Pop(L, 1)
			playtest_native_extensions_destroy(&paths)
			return paths, false
		}
		append(&paths, strings.clone(path))
		vm.Pop(L, 1)
	}
	return paths, true
}

playtest_owns_map :: proc(mode: Playtest_Session_Mode) -> bool {
	return mode != .Client_Only
}


playtest_check_map_path :: proc(L: ^vm.State, method, path: string) -> bool {
	if path == "" {return true}
	if !strings.has_suffix(path, ".kine") && !strings.has_suffix(path, ".KINE") {
		detail := strings.concatenate({"PlaytestService:", method, " expects a .kine file path"})
		defer delete(detail)
		_ = vm.RaiseError(L, detail)
		return false
	}
	if !os.exists(path) {
		detail := strings.concatenate(
			{"PlaytestService:", method, " could not find the .kine file"},
		)
		defer delete(detail)
		_ = vm.RaiseError(L, detail)
		return false
	}
	return true
}


playtest_abandon_map :: proc(service: ^PlaytestService, path: string, owned: bool) {
	if owned {delete(path)}
	playtest_cleanup_temp_map(service)
}


playtest_resolve_map :: proc(
	L: ^vm.State,
	service: ^PlaytestService,
	map_path: string,
) -> (
	path: string,
	owned: bool,
	ok: bool,
) {
	if map_path != "" {
		return map_path, false, true
	}
	tracy.ZoneNC("Playtest Map Export", 0xD19A66)

	export_service := cast(^ExportService)Service_Get_Service(&service.service, "ExportService")
	if export_service == nil {
		_ = vm.RaiseError(L, "PlaytestService could not access ExportService")
		return "", false, false
	}

	temp_dir, temp_err := os.make_directory_temp("", "kinemium-playtest-*", context.allocator)
	if temp_err != nil {
		playtest_set_error(service, os.error_string(temp_err))
		return "", false, false
	}

	file_path, join_err := os.join_path({temp_dir, "map.kine"}, context.allocator)
	if join_err != nil {
		_ = os.remove_all(temp_dir)
		delete(temp_dir)
		playtest_set_error(service, os.error_string(join_err))
		return "", false, false
	}

	export_err := export_datamodel_to_file(export_service, L, file_path)
	if !serializer.Error_Is_None(export_err) {


		export_detail := serializer.Error_String(export_err)
		defer delete(export_detail)
		_ = os.remove_all(temp_dir)
		delete(temp_dir)
		delete(file_path)
		playtest_set_error(service, export_detail)
		serializer.Error_Delete(&export_err)
		return "", false, false
	}
	serializer.Error_Delete(&export_err)


	playtest_cleanup_temp_map(service)
	service.temp_map_dir = strings.clone(temp_dir)
	delete(temp_dir)
	return file_path, true, true
}


playtest_spawn :: proc(
	command: []string,
) -> (
	process: os.Process,
	stderr_read: ^os.File,
	failure: string,
	failed: bool,
) {
	read_end, write_end, pipe_error := os.pipe()
	if pipe_error != nil {
		return {}, nil, os.error_string(pipe_error), true
	}

	started, start_error := os.process_start(
		os.Process_Desc {
			command = command,
			stdin = os.stdin,
			stdout = os.stdout,
			stderr = write_end,
		},
	)

	_ = os.close(write_end)

	if start_error != nil {
		_ = os.close(read_end)
		return {}, nil, os.error_string(start_error), true
	}
	return started, read_end, "", false
}


playtest_record :: proc(
	service: ^PlaytestService,
	server_process: os.Process,
	server_stderr: ^os.File,
	client_process: os.Process,
	client_stderr: ^os.File,
	map_path: string,
	mode: Playtest_Session_Mode,
) {
	delete(service.map_path)
	service.map_path = strings.clone(map_path)
	service.server_process = server_process
	service.client_process = client_process
	service.server_output.read = server_stderr
	service.client_output.read = client_stderr
	service.singleplayer = mode == .Singleplayer
	service.running = true
	service.last_exit_code = 0
	playtest_set_error(service, "")
}

playtest_record_extra_client :: proc(
	service: ^PlaytestService,
	process: os.Process,
	stderr_pipe: ^os.File,
) {
	append(&service.extra_client_processes, process)
	append(&service.extra_client_stderrs, stderr_pipe)
}

playtest_clear_extra_clients :: proc(service: ^PlaytestService) {
	for process in service.extra_client_processes {
		if playtest_process_active(process) {_ = playtest_reap(process)}
	}
	for stderr_pipe in service.extra_client_stderrs {
		if stderr_pipe != nil {_ = os.close(stderr_pipe)}
	}
	clear(&service.extra_client_processes)
	clear(&service.extra_client_stderrs)
}

playtest_poll_extra_clients :: proc(service: ^PlaytestService) {
	for index := len(service.extra_client_processes) - 1; index >= 0; index -= 1 {
		process := service.extra_client_processes[index]
		if !playtest_process_active(process) {continue}
		state, wait_err := os.process_wait(process, timeout = 0)
		if wait_err != nil || !state.exited {continue}
		if state.exit_code != 0 {
			service.last_exit_code = state.exit_code
			playtest_set_error(
				service,
				fmt.tprintf("Playtest client exited with status %d", state.exit_code),
			)
		}
		if service.extra_client_stderrs[index] != nil {
			_ = os.close(service.extra_client_stderrs[index])
		}
		ordered_remove(&service.extra_client_processes, index)
		ordered_remove(&service.extra_client_stderrs, index)
	}
}


playtest_launch :: proc(
	L: ^vm.State,
	service: ^PlaytestService,
	requested: Playtest_Launch,
) -> (
	i32,
	bool,
) {
	launch := requested
	if launch.client_count < 1 {launch.client_count = 1}
	if launch.client_count > 8 {launch.client_count = 8}
	if service.forwarding_output {
		vm.PushBoolean(L, false)
		return 1, true
	}
	playtest_refresh(service)
	if service.running {_ = playtest_stop(service)}


	needs_map := playtest_owns_map(launch.mode)
	path := ""
	map_owned := false
	if needs_map {
		resolved, resolved_owned, resolved_ok := playtest_resolve_map(L, service, launch.map_path)
		if !resolved_ok {
			vm.PushBoolean(L, false)
			return 1, true
		}
		path = resolved
		map_owned = resolved_owned
		if map_owned {
			if scenes := Scene_Service_Find(service.data_model.registry); scenes != nil {
				launch.scene = Scene_Active_Name(scenes)
			}
		}
	}

	// Children run from a temp map and cannot read the project's
	// .kinemium folder, so forward its render defaults as CLI flags.
	if render, render_ok := Project_Render_Settings(service.data_model.registry); render_ok {
		launch.vsync = render.vsync
		launch.vsync_given = true
		launch.max_fps = render.max_fps
		launch.max_fps_given = true
		launch.backend = Render_Backend_Name(render.backend)
		launch.backend_given = true
		launch.potato = render.potato
		launch.potato_given = true
		launch.present = render.present
		launch.present_given = true
		launch.swapchain_images = render.swapchain_images
		launch.swapchain_images_given = true
		launch.quality_preset = render.quality_preset
		launch.quality_given = true
		launch.render_scale = render.render_scale
		launch.render_scale_given = render.render_scale > 0
		launch.dynamic_res = render.dynamic_res
		launch.dynamic_res_given = true
		launch.aa_mode = render.aa_mode
		launch.aa_given = true
		launch.shadow_quality = render.shadow_quality
		launch.shadow_given = true
		launch.bloom = render.bloom
		launch.bloom_given = true
		launch.ambient_occlusion = render.ambient_occlusion
		launch.ao_given = true
		launch.screen_reflections = render.screen_reflections
		launch.ssr_given = true
		launch.window_fullscreen = render.window_fullscreen
		launch.window_fullscreen_given = true
		launch.window_borderless = render.window_borderless
		launch.window_borderless_given = true
		launch.window_lock_size = render.window_lock_size
		launch.window_lock_size_given = true
		launch.window_width = render.window_width
		launch.window_height = render.window_height
		launch.window_size_given = render.window_width > 0 && render.window_height > 0
		launch.ui_scale = render.ui_scale
		launch.ui_scale_given = render.ui_scale > 0
		launch.crash_reporting = render.crash_reporting
		launch.crash_given = true
		launch.audio_volume = render.audio_volume
		launch.audio_volume_given = true
		launch.audio_muted = render.audio_muted
		launch.audio_muted_given = true
		launch.physics_substeps = render.physics_substeps
		launch.physics_substeps_given = true
		launch.physics_max_dt = render.physics_max_dt
		launch.physics_max_dt_given = render.physics_max_dt > 0
	}


	when #config(KINE_ANDROID, false) {
		if len(launch.native_extensions) > 0 {
			playtest_abandon_map(service, path, map_owned)
			playtest_set_error(service, "native extensions are not supported in Android playtests")
			vm.PushBoolean(L, false)
			return 1, true
		}
		return playtest_launch_android(L, service, launch, path, map_owned)
	}

	executable, executable_err := os.get_executable_path(context.temp_allocator)
	if executable_err != nil {
		playtest_abandon_map(service, path, map_owned)
		playtest_set_error(service, os.error_string(executable_err))
		vm.PushBoolean(L, false)
		return 1, true
	}


	tree_dir, tree_err := os.make_directory_temp("", "kinemium-playtest-tree-*", context.allocator)
	if tree_err != nil {
		playtest_abandon_map(service, path, map_owned)
		playtest_set_error(service, "could not create private playtest tree channel")
		vm.PushBoolean(L, false)
		return 1, true
	}
	service.tree_dir = tree_dir
	when ODIN_OS != .Windows {
		if os.change_mode(tree_dir, os.Permissions{.Read_User, .Write_User, .Execute_User}) !=
		   nil {
			playtest_abandon_map(service, path, map_owned)
			playtest_set_error(service, "could not secure playtest tree channel")
			vm.PushBoolean(L, false)
			return 1, true
		}
	}
	service.tree_sequence = 0
	launch.tree_dir = tree_dir
	for role in ([]string{"Server", "Client"}) {
		if os.make_directory(
			   pt_path(tree_dir, role),
			   os.Permissions{.Read_User, .Write_User, .Execute_User},
		   ) !=
		   nil {
			playtest_abandon_map(service, path, map_owned)
			playtest_set_error(service, "could not create playtest tree endpoint")
			vm.PushBoolean(L, false)
			return 1, true
		}
	}
	for client_index in 2 ..= launch.client_count {
		if os.make_directory(
			   pt_path(tree_dir, fmt.tprintf("Client%d", client_index)),
			   os.Permissions{.Read_User, .Write_User, .Execute_User},
		   ) !=
		   nil {
			playtest_abandon_map(service, path, map_owned)
			playtest_set_error(service, "could not create playtest tree endpoint")
			vm.PushBoolean(L, false)
			return 1, true
		}
	}
	playtest_append_loaded_native_extensions(service, &launch.native_extensions)
	extension_dir, extensions_ok, extensions_error := playtest_stage_native_extensions(
		launch.native_extensions[:],
	)
	if !extensions_ok {
		playtest_abandon_map(service, path, map_owned)
		playtest_set_error(service, extensions_error)
		delete(extensions_error)
		vm.PushBoolean(L, false)
		return 1, true
	}
	service.temp_extension_dir = extension_dir
	launch.native_extension_dir = extension_dir
	port := fmt.tprintf("%d", launch.port)

	switch launch.mode {
	case .Singleplayer:
		command := []string {
			executable,
			"--singleplayer",
			"--playtest-host",
			"--map",
			path,
			"--username",
			"SinglePlayer",
		}
		process, stderr_pipe, failure, failed := playtest_spawn(playtest_command(command, launch))
		if failed {
			playtest_abandon_map(service, path, map_owned)
			playtest_set_error(service, failure)
			vm.PushBoolean(L, false)
			return 1, true
		}
		playtest_record(service, {}, nil, process, stderr_pipe, path, .Singleplayer)

	case .Server_Only:
		command: []string
		if launch.headless {
			command = []string {
				executable,
				"--server",
				"--playtest-host",
				"--map",
				path,
				"--address",
				launch.address,
				"--port",
				port,
			}
		} else {
			command = []string {
				executable,
				"--server",
				"--window",
				"--playtest-host",
				"--map",
				path,
				"--address",
				launch.address,
				"--port",
				port,
			}
		}
		process, stderr_pipe, failure, failed := playtest_spawn(
			playtest_command(command, launch, false),
		)
		if failed {
			playtest_abandon_map(service, path, map_owned)
			playtest_set_error(service, failure)
			vm.PushBoolean(L, false)
			return 1, true
		}
		playtest_record(service, process, stderr_pipe, {}, nil, path, .Server_Only)

	case .Client_Only:
		first_process: os.Process
		first_stderr: ^os.File
		for client_index in 1 ..= launch.client_count {
			role_name := ""
			if client_index > 1 {role_name = fmt.tprintf("Client%d", client_index)}
			process, stderr_pipe, failure, failed := playtest_spawn(
				playtest_command(
					[]string {
						executable,
						"--client",
						"--playtest-host",
						"--address",
						launch.address,
						"--port",
						port,
					},
					launch,
					true,
					role_name,
				),
			)
			if failed {
				if playtest_process_active(first_process) {_ = playtest_reap(first_process)}
				if first_stderr != nil {_ = os.close(first_stderr)}
				playtest_clear_extra_clients(service)
				playtest_abandon_map(service, path, map_owned)
				playtest_set_error(service, failure)
				vm.PushBoolean(L, false)
				return 1, true
			}
			if client_index == 1 {
				first_process = process
				first_stderr = stderr_pipe
			} else {
				playtest_record_extra_client(service, process, stderr_pipe)
			}
		}
		playtest_record(service, {}, nil, first_process, first_stderr, "", .Client_Only)

	case .Pair:
		server_command := []string {
			executable,
			"--server",
			"--playtest-host",
			"--map",
			path,
			"--address",
			launch.address,
			"--port",
			port,
		}
		if !launch.headless {server_command = slice.concatenate([][]string{server_command, {"--window"}}, context.temp_allocator)}
		server_process, server_stderr, server_failure, server_failed := playtest_spawn(
			playtest_command(server_command, launch, false),
		)
		if server_failed {
			playtest_abandon_map(service, path, map_owned)
			playtest_set_error(service, server_failure)
			vm.PushBoolean(L, false)
			return 1, true
		}


		client_process, client_stderr, client_failure, client_failed := playtest_spawn(
			playtest_command(
				[]string {
					executable,
					"--client",
					"--playtest-host",
					"--address",
					launch.address,
					"--port",
					port,
				},
				launch,
			),
		)
		if client_failed {


			_ = playtest_reap(server_process)
			if server_stderr != nil {_ = os.close(server_stderr)}
			playtest_abandon_map(service, path, map_owned)
			playtest_set_error(service, client_failure)
			vm.PushBoolean(L, false)
			return 1, true
		}
		for client_index in 2 ..= launch.client_count {
			extra_process, extra_stderr, extra_failure, extra_failed := playtest_spawn(
				playtest_command(
					[]string {
						executable,
						"--client",
						"--playtest-host",
						"--address",
						launch.address,
						"--port",
						port,
					},
					launch,
					true,
					fmt.tprintf("Client%d", client_index),
				),
			)
			if extra_failed {
				_ = playtest_reap(server_process)
				_ = playtest_reap(client_process)
				if server_stderr != nil {_ = os.close(server_stderr)}
				if client_stderr != nil {_ = os.close(client_stderr)}
				playtest_clear_extra_clients(service)
				playtest_abandon_map(service, path, map_owned)
				playtest_set_error(service, extra_failure)
				vm.PushBoolean(L, false)
				return 1, true
			}
			playtest_record_extra_client(service, extra_process, extra_stderr)
		}
		playtest_record(
			service,
			server_process,
			server_stderr,
			client_process,
			client_stderr,
			path,
			.Pair,
		)
	}

	if map_owned {delete(path)}
	vm.PushBoolean(L, true)
	return 1, true
}

when #config(KINE_ANDROID, false) {


	playtest_record_android :: proc(
		service: ^PlaytestService,
		map_path: string,
		mode: Playtest_Session_Mode,
	) {
		delete(service.map_path)
		service.map_path = strings.clone(map_path)
		service.server_process = {}
		service.client_process = {}
		service.singleplayer = mode == .Singleplayer || mode == .Pair
		service.android_session = true
		service.running = true
		service.last_exit_code = 0
		playtest_set_error(service, "")
	}


	playtest_launch_android :: proc(
		L: ^vm.State,
		service: ^PlaytestService,
		launch: Playtest_Launch,
		path: string,
		map_owned: bool,
	) -> (
		i32,
		bool,
	) {
		args: [dynamic]string
		defer delete(args)


		port := fmt.tprintf("%d", launch.port)

		switch launch.mode {
		case .Singleplayer, .Pair:
			append(
				&args,
				"--singleplayer",
				"--playtest-host",
				"--map",
				path,
				"--username",
				"SinglePlayer",
			)
		case .Server_Only:
			append(
				&args,
				"--server",
				"--window",
				"--playtest-host",
				"--map",
				path,
				"--address",
				launch.address,
				"--port",
				port,
			)
		case .Client_Only:
			append(
				&args,
				"--client",
				"--playtest-host",
				"--address",
				launch.address,
				"--port",
				port,
			)
		}

		failure, launched := android_playtest_launch(args[:])
		if !launched {
			playtest_abandon_map(service, path, map_owned)
			playtest_set_error(service, failure)
			vm.PushBoolean(L, false)
			return 1, true
		}

		playtest_record_android(service, path, launch.mode)
		if map_owned {delete(path)}
		vm.PushBoolean(L, true)
		return 1, true
	}
}

playtest_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^PlaytestService)object
	switch method {
	case "Start", "StartServer", "StartClient", "StartSinglePlayer", "Stop":
		if !vm.ThreadHasSecurityCapability(L, PLAYTEST_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Playtest process control requires Internals capability"), true
		}
	}
	if method == "PollTreeRequest" {return playtest_tree_poll(L, service)}
	if op, ok := playtest_tree_method(method);
	   ok {return playtest_tree_namecall(L, service, op, strings.has_prefix(method, "Request"))}
	switch method {
	case "Start":
		launch := playtest_default_launch(.Pair)
		launch.map_path = vm.ArgOptionalString(L, 2)
		if vm.ArgOptionalBoolean(L, 3, false) {
			launch.mode = .Singleplayer
		}
		launch.headless = vm.ArgOptionalBoolean(L, 4, false)
		launch.client_headless = vm.ArgOptionalBoolean(L, 5, false)
		launch.pause_on_error = vm.ArgOptionalBoolean(L, 6, false)
		valid_extensions: bool
		launch.native_extensions, valid_extensions = playtest_parse_native_extensions(L, 7)
		if !valid_extensions {return vm.RaiseError(L, "PlaytestService nativeExtensions must be an array of at most 128 archive paths"), true}
		defer playtest_native_extensions_destroy(&launch.native_extensions)
		launch.client_count = int(vm.ArgOptionalNumber(L, 8, 1))
		if !playtest_check_map_path(L, method, launch.map_path) {return 1, true}
		return playtest_launch(L, service, launch)

	case "StartServer":
		launch := playtest_default_launch(.Server_Only)
		launch.map_path = vm.ArgOptionalString(L, 2)
		launch.headless = vm.ArgOptionalBoolean(L, 3, true)
		launch.pause_on_error = vm.ArgOptionalBoolean(L, 4, false)
		valid_extensions: bool
		launch.native_extensions, valid_extensions = playtest_parse_native_extensions(L, 5)
		if !valid_extensions {return vm.RaiseError(L, "PlaytestService nativeExtensions must be an array of at most 128 archive paths"), true}
		defer playtest_native_extensions_destroy(&launch.native_extensions)
		if !playtest_check_map_path(L, method, launch.map_path) {return 1, true}
		return playtest_launch(L, service, launch)

	case "StartClient":
		launch := playtest_default_launch(.Client_Only)
		launch.address = vm.ArgOptionalString(L, 2, PLAYTEST_ADDRESS)
		port_number := vm.ArgOptionalNumber(L, 3, f64(PLAYTEST_PORT))
		if port_number < 1 || port_number > 65535 {
			return vm.RaiseError(
					L,
					"PlaytestService:StartClient port must be between 1 and 65535",
				),
				true
		}
		launch.port = u16(i64(port_number))
		launch.client_headless = vm.ArgOptionalBoolean(L, 4, false)
		launch.pause_on_error = vm.ArgOptionalBoolean(L, 5, false)
		valid_extensions: bool
		launch.native_extensions, valid_extensions = playtest_parse_native_extensions(L, 6)
		if !valid_extensions {return vm.RaiseError(L, "PlaytestService nativeExtensions must be an array of at most 128 archive paths"), true}
		defer playtest_native_extensions_destroy(&launch.native_extensions)
		launch.client_count = int(vm.ArgOptionalNumber(L, 7, 1))
		return playtest_launch(L, service, launch)

	case "StartSinglePlayer":
		launch := playtest_default_launch(.Singleplayer)
		launch.map_path = vm.ArgOptionalString(L, 2)
		launch.client_headless = vm.ArgOptionalBoolean(L, 3, false)
		launch.pause_on_error = vm.ArgOptionalBoolean(L, 4, false)
		valid_extensions: bool
		launch.native_extensions, valid_extensions = playtest_parse_native_extensions(L, 5)
		if !valid_extensions {return vm.RaiseError(L, "PlaytestService nativeExtensions must be an array of at most 128 archive paths"), true}
		defer playtest_native_extensions_destroy(&launch.native_extensions)
		if !playtest_check_map_path(L, method, launch.map_path) {return 1, true}
		return playtest_launch(L, service, launch)

	case "Stop":
		vm.PushBoolean(L, playtest_stop(service))
		return 1, true
	}
	return 0, false
}

playtest_step :: proc(object: ^classes.Object, ctx: ^classes.Class_Step_Context) {
	service := cast(^PlaytestService)object
	if service == nil || !service.running {return}
	playtest_refresh(service)
}

Register_PlaytestService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&PlaytestService_Class,
		playtest_construct,
		playtest_destroy,
		creatable = false,
		get = playtest_get,
		namecall = playtest_namecall,
		_step = playtest_step,
		_step_phase = .Update,
		member_security = []classes.Member_Security {
			classes.Method_Security(
				"RequestCopyInstance",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"PollTreeRequest",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"RequestProfilerStats",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"RequestSetInstanceReference",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"RequestSetInstanceProperty",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"RequestInstanceProperties",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"RequestGameTree",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"GetGameTree",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"GetInstanceProperties",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"GetInstanceProperty",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"SetInstanceProperty",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"CreateInstance",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"DestroyInstance",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"ReparentInstance",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"SetInstanceReference",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"RequestCreateInstance",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"RequestDestroyInstance",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"RequestReparentInstance",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"RequestInsertInstances",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"InsertInstances",
				vm.SecurityRequirementFromValue(PLAYTEST_INTERNALS_CAPABILITY),
			),
		},
		methods = []string {
			"RequestCopyInstance",
			"PollTreeRequest",
			"RequestProfilerStats",
			"RequestSetInstanceReference",
			"RequestSetInstanceProperty",
			"RequestInstanceProperties",
			"RequestGameTree",
			"Start",
			"StartServer",
			"StartClient",
			"StartSinglePlayer",
			"Stop",
			"GetGameTree",
			"GetInstanceProperties",
			"GetInstanceProperty",
			"SetInstanceProperty",
			"CreateInstance",
			"DestroyInstance",
			"ReparentInstance",
			"SetInstanceReference",
			"RequestCreateInstance",
			"RequestDestroyInstance",
			"RequestReparentInstance",
			"RequestInsertInstances",
			"InsertInstances",
		},
	)
}
