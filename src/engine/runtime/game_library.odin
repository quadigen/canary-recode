package engine_runtime

import native_api "../native_api"
import services "../services"
import target "../target"
import odin_runtime "base:runtime"
import "core:dynlib"
import "core:fmt"
import "core:strings"

GAME_ABI_MAJOR :: u32(2)
GAME_ABI_MINOR :: u32(1)

Game_Role :: enum u32 {
	Singleplayer,
	Client,
	Server,
}

Game_Api :: struct {
	size, abi_major, abi_minor: u32,
	role:                       Game_Role,
	ctx:                        ^native_api.Context,
	user_data:                  rawptr,
	log:                        proc "c" (_: rawptr, _: cstring),
	get_service:                proc "c" (_: rawptr, _: cstring) -> u64,
	create:                     proc "c" (_: rawptr, _: cstring) -> u64,
	find_child:                 proc "c" (_: rawptr, _: u64, _: cstring) -> u64,
	get:                        proc "c" (
		_: rawptr,
		_: u64,
		_: cstring,
		_: ^native_api.SDK_Value,
		_: [^]u8,
		_: u64,
	) -> bool,
	set:                        proc "c" (
		_: rawptr,
		_: u64,
		_: cstring,
		_: ^native_api.SDK_Value,
	) -> bool,
	call:                       proc "c" (
		_: rawptr,
		_: u64,
		_: cstring,
		_: [^]native_api.SDK_Value,
		_: u32,
		_: ^native_api.SDK_Value,
		_: [^]u8,
		_: u64,
	) -> bool,
	copy_last_error:            proc "c" (_: rawptr, _: [^]u8, _: u64) -> u64,
	request_exit:               proc "c" (_: rawptr),
}

Game_Desc :: struct {
	size, abi_major, abi_minor, reserved: u32,
	start:                                proc "c" (_: ^Game_Api) -> bool,
	update:                               proc "c" (_: f64),
	stop:                                 proc "c" (),
}

Game_Library :: struct {
	ctx:            ^native_api.Context,
	library:        dynlib.Library,
	path:           string,
	desc:           ^Game_Desc,
	api:            Game_Api,
	start_called:   bool,
	exit_requested: bool,
}

Game_Load :: proc(
	game: ^Game_Library,
	ctx: ^native_api.Context,
	path: string,
	mode: target.Mode,
) -> string {
	if game == nil ||
	   ctx == nil ||
	   !ctx.active {return strings.clone("invalid game library context")}
	if game.desc != nil {return strings.clone("a game library is already loaded")}
	role: Game_Role
	switch mode {
	case .Singleplayer, .Standalone:
		role = .Singleplayer
	case .Client:
		role = .Client
	case .Server:
		role = .Server
	case .Editor:
		return strings.clone("game libraries require a game runtime")
	}

	when ODIN_OS == .JS || ODIN_OS == .WASI {
		_ = path
		_ = role
		return strings.clone("native game libraries are not supported on this platform")
	} else {
		library, loaded := dynlib.load_library(path)
		if !loaded {
			reason := dynlib.last_error()
			return fmt.aprintf("cannot load game library %s: %s", path, reason)
		}
		symbol, found := dynlib.symbol_address(library, "Kinemium_GameEntry")
		if !found {
			_ = dynlib.unload_library(library)
			return strings.clone("the game library does not export Kinemium_GameEntry")
		}
		entry := cast(proc "c" () -> ^Game_Desc)symbol
		desc := entry()
		if desc == nil ||
		   desc.size < u32(size_of(Game_Desc)) ||
		   desc.abi_major != GAME_ABI_MAJOR ||
		   desc.abi_minor > GAME_ABI_MINOR ||
		   desc.start == nil {
			_ = dynlib.unload_library(library)
			return strings.clone("invalid or unsupported Kinemium game ABI descriptor")
		}
		game^ = Game_Library {
			ctx     = ctx,
			library = library,
			path    = strings.clone(path),
			desc    = desc,
		}
		game.api = {
			size            = u32(size_of(Game_Api)),
			abi_major       = GAME_ABI_MAJOR,
			abi_minor       = GAME_ABI_MINOR,
			role            = role,
			ctx             = ctx,
			user_data       = game,
			log             = game_log,
			get_service     = game_service,
			create          = game_create,
			find_child      = game_find_child,
			get             = game_get,
			set             = game_set,
			call            = game_call,
			copy_last_error = game_copy_last_error,
			request_exit    = game_request_exit,
		}
		game.start_called = true
		ctx.scene.in_game_module = true
		started := desc.start(&game.api)
		ctx.scene.in_game_module = false
		if started {return ""}
		detail := "game start returned false"
		buffer := make([dynamic]u8, 4096)
		defer delete(buffer)
		length := native_api.Kinemium_CopyLastError(ctx, raw_data(buffer), u64(len(buffer)))
		if length > 0 {
			message_length := min(int(length), len(buffer) - 1)
			if message_length >
			   0 {detail = strings.string_from_ptr(raw_data(buffer), message_length)}
		}
		result := strings.clone(detail)
		Game_Unload(game)
		return result
	}
}

Game_Unload :: proc(game: ^Game_Library) {
	if game == nil || game.desc == nil {return}
	if game.start_called && game.desc.stop != nil {game.desc.stop()}
	native_api.Scene_Release_Owner(game.ctx, "")
	if game.library != nil {
		if !dynlib.unload_library(game.library) {
			err := dynlib.last_error()
			fmt.eprintln("Could not unload game library: ", err)
		}
	}
	delete(game.path)
	game^ = {}
}

Game_Update :: proc(game: ^Game_Library, delta_seconds: f64) {
	if game != nil && game.desc != nil && !game.exit_requested && game.desc.update != nil {
		game.ctx.scene.in_game_module = true
		game.desc.update(delta_seconds)
		game.ctx.scene.in_game_module = false
	}
}

Game_Exit_Requested :: proc(game: ^Game_Library) -> bool {
	return game != nil && game.exit_requested
}

game_log :: proc "c" (opaque: rawptr, message: cstring) {
	context = odin_runtime.default_context()
	game := cast(^Game_Library)opaque
	if game == nil || game.ctx == nil || message == nil {return}
	services.Log_Game_Message(game.ctx.services, string(message))
}

game_service :: proc "c" (opaque: rawptr, name: cstring) -> u64 {
	context = odin_runtime.default_context()
	game := cast(^Game_Library)opaque
	if game == nil || game.ctx == nil || name == nil {return 0}
	return native_api.Kinemium_HandleService(game.ctx, name)
}

game_create :: proc "c" (opaque: rawptr, name: cstring) -> u64 {
	context = odin_runtime.default_context()
	game := cast(^Game_Library)opaque
	if game == nil || game.ctx == nil || name == nil {return 0}
	return native_api.Kinemium_HandleCreateInstance(game.ctx, name)
}

game_find_child :: proc "c" (opaque: rawptr, instance: u64, name: cstring) -> u64 {
	context = odin_runtime.default_context()
	game := cast(^Game_Library)opaque
	if game == nil || game.ctx == nil || name == nil {return 0}
	return native_api.Kinemium_HandleFindChild(game.ctx, instance, name)
}

game_get :: proc "c" (
	opaque: rawptr,
	instance: u64,
	property: cstring,
	output: ^native_api.SDK_Value,
	text_buffer: [^]u8,
	text_capacity: u64,
) -> bool {
	context = odin_runtime.default_context()
	game := cast(^Game_Library)opaque
	if game == nil || game.ctx == nil {return false}
	return native_api.Kinemium_HandleGetValue(
		game.ctx,
		instance,
		property,
		output,
		text_buffer,
		text_capacity,
	)
}

game_set :: proc "c" (
	opaque: rawptr,
	instance: u64,
	property: cstring,
	value: ^native_api.SDK_Value,
) -> bool {
	context = odin_runtime.default_context()
	game := cast(^Game_Library)opaque
	if game == nil || game.ctx == nil {return false}
	return native_api.Kinemium_HandleSetValue(game.ctx, instance, property, value)
}

game_call :: proc "c" (
	opaque: rawptr,
	instance: u64,
	method: cstring,
	arguments: [^]native_api.SDK_Value,
	argument_count: u32,
	output: ^native_api.SDK_Value,
	text_buffer: [^]u8,
	text_capacity: u64,
) -> bool {
	context = odin_runtime.default_context()
	game := cast(^Game_Library)opaque
	if game == nil || game.ctx == nil || method == nil || argument_count > 32 {return false}
	return native_api.Kinemium_Invoke(
		game.ctx,
		instance,
		method,
		arguments,
		u64(argument_count),
		output,
		text_buffer,
		text_capacity,
	)
}

game_copy_last_error :: proc "c" (opaque: rawptr, buffer: [^]u8, capacity: u64) -> u64 {
	context = odin_runtime.default_context()
	game := cast(^Game_Library)opaque
	if game == nil || game.ctx == nil {return 0}
	return native_api.Kinemium_CopyLastError(game.ctx, buffer, capacity)
}

game_request_exit :: proc "c" (opaque: rawptr) {
	game := cast(^Game_Library)opaque
	if game != nil {game.exit_requested = true}
}
