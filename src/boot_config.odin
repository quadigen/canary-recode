#+build !js
package main

import "core:fmt"
import "core:path/filepath"
import engine_runtime "engine/runtime"
import serializer "engine/serializer"
import services "engine/services"
import vm "engine/vm"

CONFIG_ADDRESS :: #config(KINE_ADDRESS, "")
CONFIG_PORT :: #config(KINE_PORT, 0)
CONFIG_MODE :: #config(KINE_MODE, "")
CONFIG_EMBED :: #config(KINE_EMBED, "")

when CONFIG_EMBED != "" {
	EMBEDDED_MAP_BYTES: []u8 = #load(CONFIG_EMBED)
}

g_self_checked: bool
g_self_payload: services.Payload
g_self_ok: bool

self_payload :: proc() -> (services.Payload, bool) {
	if !g_self_checked {
		g_self_checked = true
		g_self_payload, g_self_ok = services.Payload_Read_Self()
		if g_self_ok {
			fmt.println(services.PROJECT_ASSET_EXPORT_MARKER)
			fmt.println(services.EXPORT_FORMAT_MARKER)
		}
	}
	return g_self_payload, g_self_ok
}

embedded_map :: proc() -> (data: []u8, name: string, ok: bool) {
	if self, self_ok := self_payload(); self_ok && len(self.map_bytes) > 0 {
		return self.map_bytes, self.name, true
	}
	when CONFIG_EMBED != "" {
		return EMBEDDED_MAP_BYTES, CONFIG_EMBED, true
	}
	return nil, "", false
}

load_game_map :: proc(
	environment: ^engine_runtime.Environment,
	script_vm: ^vm.VM,
	options: Startup_Options,
) -> bool {
	loaded := true
	if options.map_path != "" {
		loaded = engine_runtime.Load_Map(environment, script_vm, options.map_path)
	} else if data, name, ok := embedded_map(); ok {
		loaded = engine_runtime.Load_Map_From_Data(environment, script_vm, data, name)
	}
	if loaded {
		scene := options.scene
		if scene == "" {scene = services.Scene_Start_Name(&environment.services)}
		loaded = services.Scene_Start_In(&environment.services, script_vm.L, scene)
	}
	if loaded {services.DataModel_Mark_Loaded(environment.services.data_model)}
	return loaded
}
load_client_asset_bundle :: proc(environment: ^engine_runtime.Environment, L: ^vm.State) -> bool {
	payload, ok := self_payload()
	if !ok || len(payload.map_bytes) == 0 {return true}
	err := serializer.Load_Embedded_Assets(payload.map_bytes)
	defer serializer.Error_Delete(&err)
	if !serializer.Error_Is_None(err) {
		serializer.Error_Print(err, "Could not load the executable's embedded assets: ")
		return false
	}
	services.Shipped_Scripts_Collect_Data(&environment.classes, L, payload.map_bytes)
	return true
}

load_game_library :: proc(
	environment: ^engine_runtime.Environment,
	options: Startup_Options,
) -> bool {
	if options.game_library == "" {return true}
	path, path_err := filepath.abs(options.game_library)
	if path_err != nil {
		fmt.eprintf("Could not find game library %q: %v\n", options.game_library, path_err)
		return false
	}
	defer delete(path)
	if err := engine_runtime.Game_Load(
		&environment.game_library,
		&environment.native_context,
		path,
		options.mode,
	); err != "" {
		fmt.eprintf("Could not start game library %q: %s\n", path, err)
		delete(err)
		return false
	}
	return true
}
