#+build js
package main

import sandbox "./sandboxed"
import base_runtime "base:runtime"
import "core:fmt"
import "core:strings"
import kineffi "engine/bindings"
import classes "engine/classes"
import crash "engine/crash"
import globals "engine/global"
import material_manager "engine/material"
import sdl3 "engine/platform"
import profiling "engine/profiling"
import renderer "engine/renderer"
import engine_runtime "engine/runtime"
import services "engine/services"
import target "engine/target"
import vm "engine/vm"

Runtime_Render_Context :: struct {
	environment: ^engine_runtime.Environment,
	vm_state:    ^vm.VM,
}

script_vm: vm.VM
environment: engine_runtime.Environment
render_context: Runtime_Render_Context
renderer_object: renderer.RendererObject

runtime_update_step :: proc(user_data: rawptr, delta_time: f32) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx !=
	   nil {engine_runtime.Environment_Update_Step(ctx.environment, ctx.vm_state, delta_time)}
}
runtime_render_3d :: proc(
	user_data: rawptr,
	filament: ^renderer.Filament_Context,
	delta_time: f32,
) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx != nil {engine_runtime.Environment_Render_3D(ctx.environment, ctx.vm_state, delta_time)}
}
runtime_render_2d :: proc(
	user_data: rawptr,
	surface: ^renderer.Skia_Surface,
	width, height: i32,
	delta_time: f32,
) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx !=
	   nil {engine_runtime.Environment_Render_2D(ctx.environment, ctx.vm_state, surface, width, height, delta_time)}
}
runtime_render_overlay :: proc(
	user_data: rawptr,
	surface: ^renderer.Skia_Surface,
	width, height: i32,
	delta_time: f32,
) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx !=
	   nil {engine_runtime.Environment_Render_Overlay(ctx.environment, ctx.vm_state, surface, width, height, delta_time)}
}
runtime_input_event :: proc(user_data: rawptr, event: sdl3.Event) {
	ctx := cast(^Runtime_Render_Context)user_data
	if ctx != nil {engine_runtime.Environment_SetEvent(ctx.environment, ctx.vm_state, event)}
}

main :: proc() {
	sdl3.DebugPhase(100)
	profiling.set_tracking_default(target.is_editor())
	script_vm = vm.New()
	sdl3.DebugPhase(101)
	render_context = {
		environment = &environment,
		vm_state    = &script_vm,
	}
	renderer_object = {
		Step = runtime_update_step,
		Draw3D = runtime_render_3d,
		Draw2D = runtime_render_2d,
		DrawOverlay = runtime_render_overlay,
		UserData = &render_context,
		KeyDown = proc(scancode: sdl3.Scancode) {},
		KeyUp = proc(scancode: sdl3.Scancode) {},
		MouseClick = proc(button: sdl3.MouseButtonEvent) {},
		OnEvent = runtime_input_event,
	}
}


@(export)
crash_report_config :: proc() -> cstring {
	release := crash.SENTRY_RELEASE
	environment := "local"
	if release != "" {
		environment = "development" if strings.contains(release, "-dev") else "production"
	} else {
		release = globals.RUNTIME_VERSION_DISPLAY
	}
	quote :: proc(value: string) -> string {
		builder := strings.builder_make(context.temp_allocator)
		strings.write_quoted_string(&builder, value)
		return strings.to_string(builder)
	}
	return fmt.caprintf(
		`{{"dsn":%s,"release":%s,"environment":%s,"build_target":%s}}`,
		quote(crash.SENTRY_DSN),
		quote(release),
		quote(environment),
		quote(target.name()),
	)
}

@(export)
initialize_environment :: proc() -> bool {
	sandbox.init_runtime(&script_vm, &environment, &renderer_object)
	return true
}

@(export)
initialize_scripts :: proc() -> bool {
	sandbox.init_scripts()
	if payload, ok := services.Payload_Read_Self(); ok && payload.mode == .Singleplayer {
		return boot_web_singleplayer(payload)
	}
	boot_web_client()
	return true
}

web_payload_pending: []u8

@(export)
web_payload_alloc :: proc(size: i32) -> [^]u8 {
	delete(web_payload_pending)
	web_payload_pending = make([]u8, int(max(size, 0)))
	return raw_data(web_payload_pending)
}

@(export)
web_payload_commit :: proc() -> bool {
	region := web_payload_pending
	web_payload_pending = nil
	if !services.Payload_Set_Region(region) {
		fmt.eprintln("[Export] game.kinepayload is not a valid Kinemium game payload")
		delete(region)
		return false
	}
	payload, _ := services.Payload_Read_Self()
	if payload.mode == .Singleplayer {
		target.set_mode(.Singleplayer)
		fmt.println(services.SINGLEPLAYER_EXPORT_MARKER)
	}
	fmt.println(services.PROJECT_ASSET_EXPORT_MARKER)
	fmt.println(services.EXPORT_FORMAT_MARKER)
	return true
}

boot_web_singleplayer :: proc(payload: services.Payload) -> bool {
	vm.AddGlobal_Boolean(&script_vm, "IsServer", true)
	vm.AddGlobal_Boolean(&script_vm, "IsClient", true)
	if payload.render_given {
		if service := services.Render_Settings_Service(&environment.services); service != nil {
			service.vsync = payload.vsync
			service.vsync_set = true
			service.max_fps = payload.max_fps
			service.max_fps_set = true
			service.potato = payload.potato
			service.potato_set = true
			if payload.backend != .Default {
				// Web export payloads name a backend, but the web
				// renderer always runs on OpenGL (WebGL2).
				service.backend = services.Render_Backend_Name(payload.backend)
				service.backend_set = true
			}
		}
	}
	if !engine_runtime.Load_Map_From_Data(
		&environment,
		&script_vm,
		payload.map_bytes,
		payload.name,
	) {
		fmt.eprintln("[Export] could not load the exported game")
		return false
	}
	if !services.Scene_Start_In(
		&environment.services,
		script_vm.L,
		services.Scene_Start_Name(&environment.services),
	) {
		fmt.eprintln("[Export] could not load the game's start scene")
		return false
	}
	if players_object := services.Ensure_Service(&environment.services, "Players");
	   players_object != nil {
		players := cast(^services.Players)players_object
		if players.local_player == nil {
			players.local_player = services.Players_Add(players, script_vm.L, 1, "")
		}
	}
	server_script_service := cast(^services.ServerScriptService)services.Ensure_Service(
		&environment.services,
		"ServerScriptService",
	)
	if server_script_service != nil {
		script_context := services.ScriptContext_From_Registry(&environment.services)
		if services.ScriptContext_Runs_Server_Scripts(script_context) {
			services.ServerScriptService_RunScripts(
				environment.renderer,
				environment.services.data_model,
				&server_script_service.object,
			)
		}
	}
	services.CharacterService_Load_Local_Player(&environment.services)
	return true
}

boot_web_client :: proc() {
	if !target.is_client() {return}
	object := services.Ensure_Service(&environment.services, "ReplicatorService")
	if object == nil {return}
	address := web_client_address()
	defer delete(address)
	port := web_client_port()
	if payload, ok := services.Payload_Read_Self(); ok && payload.address != "" {
		delete(address)
		address = strings.clone(payload.address)
		if payload.port != 0 {port = payload.port}
	}


	if address == "" || (port == 0 && !strings.contains(address, "://")) {
		fmt.eprintln(
			"[Replication] the browser client needs a server address and port; pass ?address=host&port=1234 or build with -define:KINE_ADDRESS / -define:KINE_PORT",
		)
		return
	}
	if !services.replication_start(
		cast(^services.ReplicatorService)object,
		address,
		port,
		.Client,
	) {
		fmt.eprintf("[Replication] could not connect to %s:%d\n", address, port)
		return
	}
	fmt.printf("Kinemium client connecting to %s:%d...\n", address, port)
}

@(export)
initialize_renderer :: proc() -> bool {
	title := "Kinemium Engine"
	if payload, ok := services.Payload_Read_Self(); ok && payload.name != "" {title = payload.name}
	renderer.init(title, 1280, 720, &renderer_object)
	return renderer_object.Ready
}

@(export)
step :: proc(delta_time: f64) -> bool {
	return renderer.frame(delta_time)
}


@(export, link_name = "kine_heap_alloc")
kine_heap_alloc :: proc "c" (size, alignment: uint) -> rawptr {
	context = base_runtime.default_context()
	heap := &base_runtime.global_default_wasm_allocator_data
	bytes, _ := base_runtime.wasm_allocator_proc(
		heap,
		.Alloc_Non_Zeroed,
		int(max(size, 1)),
		int(max(alignment, 16)),
		nil,
		0,
	)
	return raw_data(bytes)
}

@(export, link_name = "kine_heap_realloc")
kine_heap_realloc :: proc "c" (pointer: rawptr, alignment, size: uint) -> rawptr {
	context = base_runtime.default_context()
	heap := &base_runtime.global_default_wasm_allocator_data
	bytes, _ := base_runtime.wasm_allocator_proc(
		heap,
		.Resize_Non_Zeroed,
		int(max(size, 1)),
		int(max(alignment, 16)),
		pointer,
		0,
	)
	return raw_data(bytes)
}

@(export, link_name = "kine_heap_free")
kine_heap_free :: proc "c" (pointer: rawptr) {
	context = base_runtime.default_context()
	if pointer != nil {
		_, _ = base_runtime.wasm_allocator_proc(
			&base_runtime.global_default_wasm_allocator_data,
			.Free,
			0,
			0,
			pointer,
			0,
		)
	}
}

@(export)
web_builtin_material_ready :: proc(
	material: i32,
	albedo: rawptr,
	albedo_width, albedo_height: i32,
	normal: rawptr,
	normal_width, normal_height: i32,
	orm: rawptr,
	orm_width, orm_height: i32,
	height: rawptr,
	height_width, height_height: i32,
) {
	material_manager.Web_Builtin_Material_Ready(
		material,
		albedo,
		albedo_width,
		albedo_height,
		normal,
		normal_width,
		normal_height,
		orm,
		orm_width,
		orm_height,
		height,
		height_width,
		height_height,
	)
}

@(export)
web_font_ready :: proc(face: ^kineffi.KineSkiaTypeface) {
	classes.TextLabel_Web_Font_Ready(&environment.classes, face)
}
