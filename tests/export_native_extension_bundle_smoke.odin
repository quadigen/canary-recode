package main

import services "../src/engine/services"
import kineffi "../src/engine/bindings"
import "core:fmt"
import "core:os"
import "core:path/filepath"

main :: proc() {
	linux, platform_ok := services.Template_Platform_From("linux", "x86_64")
	assert(platform_ok, "Linux x86_64 target is supported")

	fixture_dir, fixture_err := os.make_directory_temp("", "kinemium-extension-export-fixture-*", context.allocator)
	assert(fixture_err == nil, "could not create the extension fixture directory")
	defer {
		_ = os.remove_all(fixture_dir)
		delete(fixture_dir)
	}

	extension_zip, extension_path_err := filepath.join(
		[]string{fixture_dir, "source-extension.zip"},
		context.allocator,
	)
	assert(extension_path_err == nil)
	defer delete(extension_zip)

	archive, archive_ok := kineffi.Zip_Create(extension_zip)
	assert(archive_ok, "could not create the native extension fixture ZIP")
	manifest := `{"schemaVersion":1,"id":"com.example.export-smoke","name":"Export Smoke Extension","version":"1.0.0","description":"Native extension export fixture","author":"Kinemium Tests","type":"native-plugin","libraries":{"windows":"native/plugin.dll","macos":"native/plugin.dylib","linux":"native/plugin.so"},"classes":["ExportSmokeClass"]}`
	zip_ok := kineffi.Zip_Add_String(archive, "extension.json", manifest)
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "native/plugin.dll", "windows fixture")
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "native/plugin.dylib", "macOS fixture")
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "native/plugin.so", "Linux fixture")
	zip_closed := kineffi.Zip_Close(archive)
	assert(zip_ok && zip_closed, "could not write the native extension fixture ZIP")

	output_dir, output_err := os.make_directory_temp("", "kinemium-extension-export-output-*", context.allocator)
	assert(output_err == nil, "could not create the export output directory")
	defer {
		_ = os.remove_all(output_dir)
		delete(output_dir)
	}
	extensions_dir, extensions_dir_err := filepath.join(
		[]string{output_dir, "extensions"},
		context.allocator,
	)
	assert(extensions_dir_err == nil)
	defer delete(extensions_dir)
	assert(os.mkdir_all(extensions_dir) == nil || os.is_directory(extensions_dir))
	stale_archive, stale_path_err := filepath.join(
		[]string{extensions_dir, "stale-extension.zip"},
		context.allocator,
	)
	assert(stale_path_err == nil)
	defer delete(stale_archive)
	assert(os.write_entire_file_from_string(stale_archive, "stale") == nil)

	map_bytes := []u8{1, 2, 3, 4, 5}
	native_extensions: [dynamic]string
	append(&native_extensions, extension_zip)
	defer delete(native_extensions)
	options := services.Exporter_Options{
		output_name = "ExtensionExportSmoke",
		native_extensions = native_extensions,
	}
	export_ok, export_error := services.Exporter_Bake(
		output_dir,
		"",
		0,
		"extension_export_smoke.kine",
		map_bytes,
		.Singleplayer,
		linux,
		options,
	)
	defer delete(export_error)
	assert(export_ok, fmt.tprintf("singleplayer export with native extensions failed: %s", export_error))

	packaged_extension_dir, packaged_dir_err := filepath.join(
		[]string{extensions_dir, "com.example.export-smoke"},
		context.allocator,
	)
	assert(packaged_dir_err == nil)
	defer delete(packaged_extension_dir)
	assert(os.is_directory(packaged_extension_dir), "the export did not create an unpacked extension package directory")

	manifest_path, manifest_path_err := filepath.join(
		[]string{packaged_extension_dir, "extension.json"},
		context.allocator,
	)
	assert(manifest_path_err == nil)
	defer delete(manifest_path)
	assert(os.is_file(manifest_path), "the export did not include extension.json")

	for library_name in ([]string{"plugin.dll", "plugin.dylib", "plugin.so"}) {
		library_path, library_path_err := filepath.join(
			[]string{packaged_extension_dir, "native", library_name},
			context.allocator,
		)
		assert(library_path_err == nil)
		assert(os.is_file(library_path), fmt.tprintf("the export is missing the %s platform library", library_name))
		delete(library_path)
	}
	packaged_archive, packaged_path_err := filepath.join(
		[]string{extensions_dir, "com.example.export-smoke.zip"},
		context.allocator,
	)
	assert(packaged_path_err == nil)
	defer delete(packaged_archive)
	assert(!os.exists(packaged_archive), "the export should contain native libraries, not an extension ZIP")
	assert(!os.is_file(stale_archive), "stale extension ZIPs were not removed from the export")

	fmt.println("EXPORT_NATIVE_EXTENSION_BUNDLE_SMOKE_PASSED")
}
