#+build !js
package main

import sandbox "./sandboxed"
import "core:c/libc"
import "core:fmt"
import "core:os"
import "core:sync"
import "core:time"
import classes "engine/classes"
import profiling "engine/profiling"
import engine_runtime "engine/runtime"
import services "engine/services"
import target "engine/target"
import tracy "engine/util/odin-tracy"
import vm "engine/vm"

HEADLESS_CLOSE_TIMEOUT :: 30 * time.Second

headless_stop_requested: i32

headless_on_signal :: proc "c" (signal: i32) {
	sync.atomic_store(&headless_stop_requested, 1)
}

headless_install_signals :: proc() {
	libc.signal(libc.SIGINT, headless_on_signal)
	libc.signal(libc.SIGTERM, headless_on_signal)
}

headless_close :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM) {
	fmt.println("[Server] shutting down; running BindToClose handlers")
	threads := services.DataModel_Begin_Close(script_vm.L, environment.services.data_model)
	defer services.DataModel_Close_Release(script_vm.L, &threads)
	started := time.tick_now()
	previous := time.now()
	for services.DataModel_Close_Pending(script_vm.L, &threads) &&
	    time.tick_since(started) < HEADLESS_CLOSE_TIMEOUT {
		now := time.now()
		delta_time := f32(time.diff(previous, now)) / f32(time.Second)
		previous = now
		engine_runtime.Environment_Update_Step(environment, script_vm, min(delta_time, 0.1))
		time.sleep(16 * time.Millisecond)
	}
	if len(threads) > 0 {
		fmt.eprintf("[Server] %d BindToClose handlers were still running after 30 s\n", len(threads))
	}
	services.DataStore_Flush(&environment.services, script_vm.L)
	if object := services.Find_Service(&environment.services, "ReplicatorService");
	   object != nil && object.object != nil {
		replicator := cast(^services.ReplicatorService)object.object
		services.Replication_Shutdown(replicator, script_vm.L, "The server is shutting down")
		for _ in 0 ..< 10 {
			services.Replication_Step(replicator, script_vm.L, 0.016)
			time.sleep(10 * time.Millisecond)
		}
	}
}

run_headless :: proc(options: Startup_Options) -> bool {
	tracy.SetThreadName("Main/Headless")
	services.Log_Pause_On_Playtest_Error(options.playtest && options.pause_on_error)
	profiling.set_tracking_default(false)
	script_vm := vm.New()
	environment: engine_runtime.Environment
	target.set_playtest(options.playtest)
	services.Log_Plain_Output(options.playtest_terminal)
	vm.AddGlobal_Boolean(&script_vm, "IsPlaytest", options.playtest)
	vm.AddGlobal_String(&script_vm, "ProjectPath", options.project)
	sandbox.init_runtime(
		cast(^vm.VM)uintptr(&script_vm),
		cast(^engine_runtime.Environment)uintptr(&environment),
		nil,
	)
	defer sandbox.shutdown()
	defer vm.Close(&script_vm)
	defer engine_runtime.Game_Unload(&environment.game_library)
	extensions_loaded, extension_error := services.NativePluginLoader_Load_Startup(
		&environment.services,
		options.native_extension_dir,
		true,
		options.playtest,
	)
	if !extensions_loaded {
		fmt.eprintf("Could not load game native extensions: %s\n", extension_error)
		delete(extension_error)
		return false
	}
	if extension_error != "" {delete(extension_error)}
	if options.singleplayer {
		vm.AddGlobal_Boolean(&script_vm, "IsServer", true)
		vm.AddGlobal_Boolean(&script_vm, "IsClient", true)
	}
	_ = services.Playtest_Debugger_Bootstrap(&script_vm, options.playtest_tree_dir)
	if !load_game_map(&environment, &script_vm, options) {return false}
	if options.singleplayer {
		players := cast(^services.Players)services.Ensure_Service(&environment.services, "Players")
		if players != nil && players.local_player == nil {
			players.local_player = services.Players_Add(players, script_vm.L, 1, options.username)
		}
	}

	if !load_game_library(&environment, options) {return false}

	if target.is_server() || options.singleplayer {
		server_scripts := services.Ensure_Service(&environment.services, "ServerScriptService")
		script_context := services.ScriptContext_From_Registry(&environment.services)
		if server_scripts != nil && services.ScriptContext_Runs_Server_Scripts(script_context) {
			services.ServerScriptService_RunScripts(
				environment.renderer,
				environment.services.data_model,
				server_scripts,
			)
		}
	}

	if options.singleplayer {
		services.CharacterService_Load_Local_Player(&environment.services)
	}

	if !options.singleplayer {
		mode := target.is_server() ? services.Replication_Mode.Server : .Client
		object := services.Ensure_Service(&environment.services, "ReplicatorService")
		if object == nil ||
		   !services.replication_start(
				   cast(^services.ReplicatorService)object,
				   options.address,
				   options.port,
				   mode,
				   options.username if options.username_given else "",
			   ) {
			fmt.eprintf(
				"Could not start the headless session on %s:%d\n",
				options.address,
				options.port,
			)
			return false
		}
	}
	headless_install_signals()
	if !options.singleplayer && options.mode == .Server {
		fmt.printf("Kinemium server listening on %s:%d\n", options.address, options.port)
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
	started := time.tick_now()
	previous := time.now()
	for !engine_runtime.Game_Exit_Requested(&environment.game_library) &&
	    sync.atomic_load(&headless_stop_requested) == 0 {
		if options.script_exits && g_script.finished {break}
		if options.exit_after > 0 &&
		   time.duration_seconds(time.tick_since(started)) >= options.exit_after {break}
		now := time.now()
		delta_time := f32(time.diff(previous, now)) / f32(time.Second)
		previous = now
		services.Playtest_Tree_Pump(options.playtest_tree_dir, &environment.services, script_vm.L)
		if !services.Log_Is_Playtest_Paused() {
			engine_runtime.Environment_Update_Step(&environment, &script_vm, min(delta_time, 0.1))
		}
		tracy.FrameMark()
		time.sleep(16 * time.Millisecond)
	}
	interrupted := sync.atomic_load(&headless_stop_requested) != 0
	headless_close(&environment, &script_vm)
	if options.script_exits && !g_script.finished && interrupted {
		os.exit(CLI_INTERRUPTED_EXIT_CODE)
	}
	if options.script_exits && g_script.code != 0 {os.exit(g_script.code)}
	if options.fail_on_error {
		if count := cli_error_count(&environment); count > 0 {
			fmt.eprintf("The game logged %d errors\n", count)
			return false
		}
	}
	return true
}
