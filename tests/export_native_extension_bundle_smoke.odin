package main

import kineffi "../src/engine/bindings"
import services "../src/engine/services"
import "core:fmt"
import "core:os"
import "core:path/filepath"

main :: proc() {
	linux, platform_ok := services.Template_Platform_From("linux", "x86_64")
	assert(platform_ok, "Linux x86_64 target is supported")

	fixture_dir, fixture_err := os.make_directory_temp(
		"",
		"kinemium-extension-export-fixture-*",
		context.allocator,
	)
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
	manifest := `{"schemaVersion":1,"id":"com.example.export-smoke","name":"Export Smoke Extension","version":"1.0.0","description":"Native extension export fixture","author":"Kinemium Tests","type":"native-plugin","execution":"trusted-in-process","libraries":{"windows":"native/plugin.dll","macos":"native/plugin.dylib","linux":"native/plugin.so"},"classes":["ExportSmokeClass"],"files":{"all":["data/common"],"linux-x86_64":["data/linux"],"windows":["data/windows"]},"editorFiles":{"all":["data/editor"]}}`
	zip_ok := kineffi.Zip_Add_String(archive, "extension.json", manifest)
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "native/plugin.dll", "windows fixture")
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "native/plugin.dylib", "macOS fixture")
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "native/plugin.so", "Linux fixture")
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "data/common/deep/a.txt", "common")
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "data/linux/b.txt", "linux")
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "data/windows/c.txt", "windows")
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "data/commonly.txt", "not listed")
	zip_ok = zip_ok && kineffi.Zip_Add_String(archive, "data/editor/d.txt", "editor")
	zip_closed := kineffi.Zip_Close(archive)
	assert(zip_ok && zip_closed, "could not write the native extension fixture ZIP")

	output_dir, output_err := os.make_directory_temp(
		"",
		"kinemium-extension-export-output-*",
		context.allocator,
	)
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
	options := services.Exporter_Options {
		output_name       = "ExtensionExportSmoke",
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
	assert(
		export_ok,
		fmt.tprintf("singleplayer export with native extensions failed: %s", export_error),
	)

	files_dir := fmt.tprintf("%s/com.example.export-smoke.files", output_dir)
	assert(os.is_file(fmt.tprintf("%s/data/common/deep/a.txt", files_dir)), "shared file missing")
	assert(os.is_file(fmt.tprintf("%s/data/linux/b.txt", files_dir)), "Linux file missing")
	assert(!os.exists(fmt.tprintf("%s/data/editor", files_dir)), "editor files were exported")
	assert(!os.exists(fmt.tprintf("%s/data/windows", files_dir)), "Windows files were exported")
	assert(!os.exists(fmt.tprintf("%s/data/commonly.txt", files_dir)), "unlisted file exported")
	stale_file := fmt.tprintf("%s/data/old.txt", files_dir)
	assert(os.write_entire_file_from_string(stale_file, "old") == nil)
	again_ok, again_error := services.Exporter_Bake(
		output_dir,
		"",
		0,
		"extension_export_smoke.kine",
		map_bytes,
		.Singleplayer,
		linux,
		options,
	)
	assert(again_ok, again_error)
	assert(!os.exists(stale_file), "exporting again kept old extension files")
	assert(os.remove(fmt.tprintf("%s/.kinemium-extension-files", files_dir)) == nil)
	blocked_ok, blocked_error := services.Exporter_Bake(
		output_dir,
		"",
		0,
		"extension_export_smoke.kine",
		map_bytes,
		.Singleplayer,
		linux,
		options,
	)
	assert(!blocked_ok && os.is_file(fmt.tprintf("%s/data/common/deep/a.txt", files_dir)))
	fmt.println("refused to replace an unknown folder:", blocked_error)

	linux_library_name := "libcom.example.export-smoke.so"
	linux_library_path, linux_library_path_err := filepath.join(
		[]string{output_dir, linux_library_name},
		context.allocator,
	)
	assert(linux_library_path_err == nil)
	defer delete(linux_library_path)
	assert(
		os.is_file(linux_library_path),
		"the export did not place the Linux native library beside the executable",
	)
	linux_library_bytes, linux_library_read_err := os.read_entire_file(
		linux_library_path,
		context.allocator,
	)
	assert(linux_library_read_err == nil && string(linux_library_bytes) == "Linux fixture")
	delete(linux_library_bytes)

	for library_name in ([]string{"com.example.export-smoke.dll", "libcom.example.export-smoke.dylib"}) {
		other_library_path, other_library_path_err := filepath.join(
			[]string{output_dir, library_name},
			context.allocator,
		)
		assert(other_library_path_err == nil)
		assert(
			!os.exists(other_library_path),
			fmt.tprintf("the Linux export incorrectly includes %s", library_name),
		)
		delete(other_library_path)
	}
	assert(
		!os.is_directory(extensions_dir),
		"the export should not create the legacy extensions directory",
	)
	assert(!os.is_file(stale_archive), "the legacy extensions directory was not cleaned up")

	executable_path, executable_path_err := filepath.join(
		[]string{output_dir, "ExtensionExportSmoke"},
		context.allocator,
	)
	assert(executable_path_err == nil)
	defer delete(executable_path)
	executable_bytes, executable_read_err := os.read_entire_file(
		executable_path,
		context.allocator,
	)
	assert(executable_read_err == nil, "could not read the exported executable")
	defer delete(executable_bytes)
	embedded_payload, embedded_ok := services.Payload_Read_Back(executable_bytes)
	assert(embedded_ok, "the exported executable does not contain a readable payload")
	assert(
		len(embedded_payload.native_extensions) == 1,
		"the executable payload should contain one native extension",
	)
	assert(
		embedded_payload.native_extensions[0].manifest_json == manifest,
		"the executable payload did not embed the original extension.json",
	)
	assert(
		embedded_payload.native_extensions[0].library_name == linux_library_name,
		"the executable payload did not record the sibling native library path",
	)
	delete(embedded_payload.native_extensions)

	fmt.println("EXPORT_NATIVE_EXTENSION_BUNDLE_SMOKE_PASSED")
}
