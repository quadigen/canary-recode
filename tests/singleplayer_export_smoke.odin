package main

import services "../src/engine/services"
import target "../src/engine/target"
import "core:bytes"
import "core:fmt"
import "core:os"
import "core:path/filepath"

main :: proc() {
	linux, platform_ok := services.Template_Platform_From("linux", "x86_64")
	assert(platform_ok, "Linux x86_64 target is supported")

	output_dir := "build/singleplayer_export_smoke"
	_ = os.remove_all(output_dir)
	assert(os.mkdir_all(output_dir) == nil || os.is_directory(output_dir))
	defer _ = os.remove_all(output_dir)

	map_bytes := []u8{1, 2, 3, 4, 5}
	export_ok, message := services.Exporter_Bake(
		output_dir,
		"",
		0,
		"singleplayer_export_smoke.kine",
		map_bytes,
		.Singleplayer,
		linux,
		services.Exporter_Options{output_name = "SingleplayerSmoke"},
	)
	defer delete(message)
	assert(export_ok, fmt.tprintf("Singleplayer export failed: %s", message))

	executable_path, path_err := filepath.join(
		[]string{output_dir, "SingleplayerSmoke"},
		context.allocator,
	)
	assert(path_err == nil)
	defer delete(executable_path)
	executable, read_err := os.read_entire_file(executable_path, context.allocator)
	assert(read_err == nil, "singleplayer executable was not written")
	defer delete(executable)

	payload, payload_ok := services.Payload_Read_Back(executable)
	assert(payload_ok, "exported executable has no payload")
	assert(payload.mode == target.Mode.Singleplayer, "export lost Singleplayer mode")
	assert(bytes.equal(payload.map_bytes, map_bytes), "export payload changed the KINE file")
	fmt.println("SINGLEPLAYER_EXPORT_SMOKE_PASSED")
}
