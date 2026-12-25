#+build !js
package main

import kineffi "../src/engine/bindings"
import enums "../src/engine/enum"
import fsutil "../src/engine/fsutil"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

PLUGIN_LIBRARY_EXTENSION :: ".dll" when ODIN_OS == .Windows else ".dylib" when ODIN_OS == .Darwin else ".so"
PLUGIN_LIBRARY_NAME :: "plugin" + PLUGIN_LIBRARY_EXTENSION
PLUGIN_LIBRARY_PATH :: "native/" + PLUGIN_LIBRARY_NAME
PLUGIN_PLATFORM :: "windows" when ODIN_OS == .Windows else "macos" when ODIN_OS == .Darwin else "linux"

expect :: proc(ok: bool, message: string) {
	if !ok {panic(message)}
}

write_extension_zip :: proc(path, library_source, manifest: string) -> bool {
	archive, opened := kineffi.Zip_Create(path)
	if !opened {return false}
	ok := kineffi.Zip_Add_String(archive, "extension.json", manifest)
	if !strings.contains(manifest, "native/missing") {
		ok = ok && kineffi.Zip_Add_File(archive, "native/plugin.dll", library_source)
		ok = ok && kineffi.Zip_Add_File(archive, "native/plugin.dylib", library_source)
		ok = ok && kineffi.Zip_Add_File(archive, "native/plugin.so", library_source)
	}
	closed := kineffi.Zip_Close(archive)
	return ok && closed
}

make_resolved_temp_directory :: proc(pattern: string) -> (string, bool) {
	created, create_err := os.make_directory_temp("", pattern, context.allocator)
	if create_err != nil {return "", false}
	defer delete(created)
	resolved, resolve_err := os.get_absolute_path(created, context.allocator)
	return resolved, resolve_err == nil
}

write_regular_package_zip :: proc(path: string) -> bool {
	archive, opened := kineffi.Zip_Create(path)
	if !opened {return false}
	ok := kineffi.Zip_Add_String(archive, "main.kine", "return {}")
	closed := kineffi.Zip_Close(archive)
	return ok && closed
}

main :: proc() {
	expect(len(os.args) > 1, "usage: native_plugin_loader_smoke <plugin-library>")
	plugin_source := os.args[1]


	extensions_dir, dir_ok := services.NativePluginLoader_Extensions_Directory()
	expect(dir_ok, "could not create native extensions directory")
	defer delete(extensions_dir)

	extension_zip, zip_err := filepath.join(
		[]string{extensions_dir, "native-loader-smoke.zip"},
		context.allocator,
	)
	expect(zip_err == nil, "could not construct the extension ZIP path")
	defer {
		_ = os.remove(extension_zip)
		delete(extension_zip)
	}

	missing_zip, missing_err := filepath.join(
		[]string{extensions_dir, "native-loader-missing-platform.zip"},
		context.allocator,
	)
	expect(missing_err == nil, "could not construct the missing-platform ZIP path")
	defer {
		_ = os.remove(missing_zip)
		delete(missing_zip)
	}

	manifest := `{"schemaVersion":1,"id":"quadigen.native-loader-smoke","name":"Native Loader Smoke","version":"1.0.0","description":"Native plugin loader integration test","author":"Kinemium Tests","type":"native-plugin","execution":"trusted-in-process","libraries":{"windows":"native/plugin.dll","macos":"native/plugin.dylib","linux":"native/plugin.so"},"capabilities":["native-test"],"settings":[{"key":"smoke_enabled","label":"Smoke enabled","type":"boolean","default":true}],"classes":["NativeLoaderSmokeClass"]}`
	missing_manifest := `{"schemaVersion":1,"id":"quadigen.native-loader-missing","name":"Native Loader Missing Platform","version":"1.0.0","description":"Missing platform binary test","author":"Kinemium Tests","type":"native-plugin","execution":"trusted-in-process","libraries":{"windows":"native/missing.dll","macos":"native/missing.dylib","linux":"native/missing.so"}}`
	expect(
		write_extension_zip(extension_zip, plugin_source, manifest),
		"could not create the native plugin ZIP fixture",
	)
	expect(
		write_extension_zip(missing_zip, plugin_source, missing_manifest),
		"could not create the missing-platform ZIP fixture",
	)

	// Exercise the actual Marketplace package install path. Native extensions
	// must be copied to the review queue, not deserialized as Luau plugins.
	marketplace_version_dir, marketplace_temp_err := os.make_directory_temp(
		"",
		"kinemium-marketplace-native-plugin-*",
		context.allocator,
	)
	expect(marketplace_temp_err == nil, "could not create the Marketplace package fixture")
	defer {
		_ = os.remove_all(marketplace_version_dir)
		delete(marketplace_version_dir)
	}

	marketplace_metadata_dir, marketplace_metadata_dir_ok := filepath.join(
		[]string{marketplace_version_dir, ".kinemium-package"},
		context.allocator,
	)
	expect(
		marketplace_metadata_dir_ok == nil,
		"could not construct Marketplace metadata directory",
	)
	defer delete(marketplace_metadata_dir)
	expect(
		fsutil.Make_Directory_All(marketplace_metadata_dir) == nil,
		"could not create Marketplace metadata directory",
	)

	marketplace_archive, marketplace_archive_ok := filepath.join(
		[]string{marketplace_metadata_dir, "package.zip"},
		context.allocator,
	)
	expect(marketplace_archive_ok == nil, "could not construct Marketplace archive path")
	defer delete(marketplace_archive)
	marketplace_manifest := `{"schemaVersion":1,"id":"quadigen.marketplace-native-smoke","name":"Marketplace Native Smoke","version":"1.0.0","description":"Marketplace native archive install test","author":"Kinemium Tests","type":"native-plugin","execution":"trusted-in-process","libraries":{"windows":"native/plugin.dll","macos":"native/plugin.dylib","linux":"native/plugin.so"}}`
	expect(
		write_extension_zip(marketplace_archive, plugin_source, marketplace_manifest),
		"could not create Marketplace native extension archive",
	)

	marketplace_metadata_path, marketplace_metadata_path_ok := filepath.join(
		[]string{marketplace_metadata_dir, "metadata.json"},
		context.allocator,
	)
	expect(marketplace_metadata_path_ok == nil, "could not construct Marketplace metadata path")
	defer delete(marketplace_metadata_path)
	marketplace_metadata := `{"namespace":"quadigen","name":"native-gui-plugin","version":"1.0.0","downloadedAt":1,"packageData":{"package":{"itemType":"plugin","native":true,"runtime":"native","tags":["plugin","native","native-plugin"]},"version":{"entrypoint":"extension.json","manifest":{"type":"plugin","native":true,"runtime":"native","tags":["plugin","native","native-plugin"],"entrypoint":"extension.json"}}}}`
	expect(
		os.write_entire_file_from_string(marketplace_metadata_path, marketplace_metadata) == nil,
		"could not write Marketplace package metadata",
	)

	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, nil, .Editor)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	packages_object := services.Ensure_Service(&environment.services, "Packages")
	expect(
		packages_object != nil,
		"Packages service is unavailable for Marketplace native install",
	)
	packages := cast(^services.Packages)packages_object
	expect(
		services.Packages_Run_Plugin_Directory(packages, marketplace_version_dir),
		"Marketplace native plugin archive was not staged",
	)

	marketplace_installed_path, marketplace_installed_path_ok := filepath.join(
		[]string{extensions_dir, "quadigen.marketplace-native-smoke.zip"},
		context.allocator,
	)
	expect(
		marketplace_installed_path_ok == nil,
		"could not construct staged Marketplace extension archive path",
	)
	defer delete(marketplace_installed_path)
	expect(
		os.is_file(marketplace_installed_path),
		"Marketplace native plugin ZIP was not retained in the NativePluginLoader review folder",
	)

	marketplace_installed_dir, marketplace_installed_dir_err := filepath.join(
		[]string{extensions_dir, "quadigen.marketplace-native-smoke"},
		context.allocator,
	)
	expect(
		marketplace_installed_dir_err == nil,
		"could not construct staged Marketplace extension directory",
	)
	defer {
		_ = os.remove_all(marketplace_installed_dir)
		delete(marketplace_installed_dir)
	}
	marketplace_installed_manifest, marketplace_installed_manifest_err := filepath.join(
		[]string{marketplace_installed_dir, "extension.json"},
		context.allocator,
	)
	expect(
		marketplace_installed_manifest_err == nil,
		"could not construct extracted extension manifest path",
	)
	defer delete(marketplace_installed_manifest)
	marketplace_installed_library, marketplace_installed_library_err := filepath.join(
		[]string{marketplace_installed_dir, "native", PLUGIN_LIBRARY_NAME},
		context.allocator,
	)
	expect(
		marketplace_installed_library_err == nil,
		"could not construct extracted native library path",
	)
	defer delete(marketplace_installed_library)
	expect(
		os.is_file(marketplace_installed_manifest) && os.is_file(marketplace_installed_library),
		"Marketplace native plugin was not extracted into its extensions/<manifest-id> directory",
	)

	// Regular Marketplace package ZIPs do not have extension.json. Probing
	// these archives must return an owned error string because the package
	// installer frees the diagnostic after checking the archive type.
	_ = os.remove(marketplace_archive)
	expect(
		write_regular_package_zip(marketplace_archive),
		"could not create regular Marketplace package archive",
	)
	regular_metadata := `{"namespace":"quadigen","name":"regular-package","version":"1.0.0","downloadedAt":1,"packageData":{"package":{"itemType":"package"},"version":{"entrypoint":"main.kine"}}}`
	expect(
		os.write_entire_file_from_string(marketplace_metadata_path, regular_metadata) == nil,
		"could not write regular Marketplace package metadata",
	)
	expect(
		!services.Packages_Run_Plugin_Directory(packages, marketplace_version_dir),
		"regular Marketplace package should not be installed as a Luau plugin",
	)
	nonnative_load_source := fmt.aprintf(
		"local ok, err = game:GetService('NativePluginLoader'):LoadNativePlugin(%q)\nassert(not ok and err ~= '', 'non-native ZIP should fail with a manifest diagnostic')",
		marketplace_archive,
		allocator = context.allocator,
	)
	nonnative_load_ok, nonnative_load_error := vm.RunInternal(
		&script_vm,
		nonnative_load_source,
		"NativePluginLoaderRejectsRegularPackageZIP",
	)
	delete(nonnative_load_source)
	expect(nonnative_load_ok, nonnative_load_error)
	delete(nonnative_load_error)

	internal_ok, internal_error := vm.RunInternal(
		&script_vm,
		`assert(game:GetService("NativePluginLoader"):GetExtensionDirectory() ~= "", "extension directory is unavailable")
local loader = game:GetService("NativePluginLoader")
local found, missing, marketplace
for _, plugin in loader:GetNativePlugins() do
    if plugin.Id == "quadigen.native-loader-smoke" then found = plugin end
    if plugin.Id == "quadigen.native-loader-missing" then missing = plugin end
    if plugin.Id == "quadigen.marketplace-native-smoke" then marketplace = plugin end
end
assert(found ~= nil and found.Warning == "", "the complete ZIP extension was not discovered")
assert(found.Library == "` + PLUGIN_LIBRARY_PATH + `", "the current platform library was not selected")
assert(missing ~= nil and missing.Warning ~= "", "missing current-platform library did not produce a warning")
assert(missing.MissingLibrary == true, "MissingLibrary was not set")
assert(marketplace ~= nil and marketplace.Warning == "", "Marketplace native archive was not discovered after staging")
assert(marketplace.MarketplacePackage == "quadigen/native-gui-plugin@1.0.0", "Marketplace package identity was not retained for native extension discovery")
assert(marketplace.Loaded == false, "Marketplace native extension was executed before internal review")`,
		"NativePluginLoaderDiscovery",
	)
	expect(internal_ok, internal_error)
	delete(internal_error)

	denied, denied_error := vm.Run(
		&script_vm,
		"game:GetService(\"NativePluginLoader\")",
		"NativePluginLoaderDenied",
	)
	expect(!denied, "an ordinary game script accessed NativePluginLoader")
	delete(denied_error)

	plugin_capabilities := vm.ThreadSecurityAddCapability(
		vm.THREAD_SECURITY_NONE,
		i64(enums.SecurityCapability.Plugin),
	)
	plugin_access_ok, plugin_access_error := vm.RunWithSecurityCapabilities(
		&script_vm,
		`local loader = game:GetService("NativePluginLoader")
loader:GetExtensionDirectory()`,
		plugin_capabilities,
		"NativePluginLoaderPluginCapabilityDenied",
	)
	expect(!plugin_access_ok, "Plugin capability must not grant NativePluginLoader access")
	delete(plugin_access_error)

	load_ok, load_error := vm.RunInternal(
		&script_vm,
		`local loader = game:GetService("NativePluginLoader")
local ok, err = loader:LoadNativePlugin("quadigen.native-loader-smoke")
assert(ok, err)
local loaded = loader:GetLoadedPlugins()
assert(#loaded == 1 and loaded[1].Id == "quadigen.native-loader-smoke", "loaded plugin listing is incorrect")
assert(loaded[1].Name == "Native Loader Smoke", "manifest name was not retained")
assert(loaded[1].Classes[1] == "NativeLoaderSmokeClass", "provided class metadata was not retained")
local missing_ok, missing_error = loader:LoadNativePlugin("quadigen.native-loader-missing")
assert(not missing_ok and string.find(missing_error, "` + PLUGIN_PLATFORM + `", 1, true), "missing platform library did not fail with a platform warning")
local installed
for _, plugin in loader:GetNativePlugins() do
    if plugin.Id == "quadigen.native-loader-smoke" then installed = plugin end
end
assert(installed ~= nil and installed.Loaded, "discovery did not mark the running plugin as loaded")
assert(installed.Classes[1] == "NativeLoaderSmokeClass", "discovery did not expose provided class metadata")`,
		"NativePluginLoaderLoad",
	)
	expect(load_ok, load_error)
	delete(load_error)
	start_check, start_check_error := vm.RunInternal(
		&script_vm,
		`assert(native_plugin_start_count == 1, "plugin start callback did not run")`,
		"NativePluginLoaderStartCallback",
	)
	expect(start_check, start_check_error)
	delete(start_check_error)

	engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
	update_check, update_check_error := vm.RunInternal(
		&script_vm,
		`assert(native_plugin_update_count > 0, "plugin update callback did not run")
assert(native_plugin_setting_update_success == 1, "native plugin settings API failed during update")`,
		"NativePluginLoaderUpdateCallback",
	)
	expect(update_check, update_check_error)
	delete(update_check_error)

	unload_ok, unload_error := vm.RunInternal(
		&script_vm,
		`local loader = game:GetService("NativePluginLoader")
assert(loader:UnloadNativePlugin("quadigen.native-loader-smoke"), "plugin unload failed")
assert(#loader:GetLoadedPlugins() == 0, "plugin list did not clear after unload")`,
		"NativePluginLoaderUnload",
	)
	expect(unload_ok, unload_error)
	delete(unload_error)
	stop_check, stop_check_error := vm.RunInternal(
		&script_vm,
		`assert(native_plugin_stop_count == 1, "plugin stop callback did not run")
assert(native_plugin_setting_stop_success == 1, "native plugin settings API failed during stop")`,
		"NativePluginLoaderStopCallback",
	)
	expect(stop_check, stop_check_error)
	delete(stop_check_error)

	// Exported games and playtests use this same directory loader before map
	// deserialization so custom classes are registered before instances load.
	bundle_dir, bundle_dir_ok := make_resolved_temp_directory("kinemium-native-bundle-smoke-*")
	expect(bundle_dir_ok, "could not create the bundled extension directory fixture")
	defer {
		_ = os.remove_all(bundle_dir)
		delete(bundle_dir)
	}
	bundle_archive, bundle_archive_err := filepath.join(
		[]string{bundle_dir, "arbitrary-name.zip"},
		context.allocator,
	)
	expect(bundle_archive_err == nil, "could not create the bundled extension archive path")
	defer delete(bundle_archive)
	bundle_bytes, bundle_read_err := os.read_entire_file_from_path(
		extension_zip,
		context.allocator,
	)
	expect(
		bundle_read_err == nil,
		"could not read the extension ZIP fixture for directory loading",
	)
	expect(
		os.write_entire_file(bundle_archive, bundle_bytes) == nil,
		"could not copy the bundled extension fixture",
	)
	delete(bundle_bytes)

	bundle_package_dir, bundle_package_dir_err := filepath.join(
		[]string{bundle_dir, "quadigen.native-loader-smoke"},
		context.allocator,
	)
	expect(bundle_package_dir_err == nil, "could not construct unpacked native package path")
	defer delete(bundle_package_dir)
	bundle_source_archive, bundle_source_opened := kineffi.Zip_Open(extension_zip)
	expect(bundle_source_opened, "could not open source package for unpacked bundle test")
	bundle_extracted := kineffi.Zip_Extract_All(bundle_source_archive, bundle_package_dir, false)
	_ = kineffi.Zip_Close(bundle_source_archive)
	expect(bundle_extracted, "could not extract unpacked native package fixture")
	bundle_library_path, bundle_library_err := filepath.join(
		[]string{bundle_package_dir, "native", PLUGIN_LIBRARY_NAME},
		context.allocator,
	)
	expect(
		bundle_library_err == nil && os.is_file(bundle_library_path),
		"unpacked native library fixture is missing",
	)
	defer delete(bundle_library_path)

	bundle_load_ok, bundle_load_error := services.NativePluginLoader_Load_Startup(
		&environment.services,
		bundle_dir,
		false,
	)
	expect(bundle_load_ok, bundle_load_error)
	delete(bundle_load_error)
	bundle_check_source := fmt.aprintf(
		`local loaded = game:GetService("NativePluginLoader"):GetLoadedPlugins()
assert(#loaded == 1, "bundled directory loader did not load exactly one extension")
assert(loaded[1].Id == "quadigen.native-loader-smoke", "bundled directory loader loaded the wrong extension")
assert(loaded[1].Path == %q, "unpacked plugin did not load from its directory")
assert(loaded[1].Library == "` + PLUGIN_LIBRARY_PATH + `", "the direct library path was not retained")
assert(loaded[1].Classes[1] == "NativeLoaderSmokeClass", "bundled class metadata was not available before map loading")`,
		bundle_package_dir,
		allocator = context.allocator,
	)
	bundle_check_ok, bundle_check_error := vm.RunInternal(
		&script_vm,
		bundle_check_source,
		"NativePluginLoaderBundleDirectory",
	)
	delete(bundle_check_source)
	expect(bundle_check_ok, bundle_check_error)
	delete(bundle_check_error)

	bundle_unload_ok, bundle_unload_error := vm.RunInternal(
		&script_vm,
		`assert(game:GetService("NativePluginLoader"):UnloadAll(), "unpacked bundle extension did not unload")`,
		"NativePluginLoaderBundleUnload",
	)
	expect(bundle_unload_ok, bundle_unload_error)
	delete(bundle_unload_error)
	expect(
		os.is_file(bundle_library_path),
		"unloading an unpacked extension deleted its bundled shared library",
	)

	// Embedded exports keep extension.json in the executable payload and only
	// place the selected platform library beside the executable.
	embedded_bundle_dir, embedded_bundle_ok := make_resolved_temp_directory("kinemium-native-embedded-smoke-*")
	expect(embedded_bundle_ok, "could not create the embedded extension directory fixture")
	defer {
		_ = os.remove_all(embedded_bundle_dir)
		delete(embedded_bundle_dir)
	}
	embedded_library_name := "libquadigen.native-loader-smoke" + PLUGIN_LIBRARY_EXTENSION
	embedded_library_path, embedded_library_err := filepath.join(
		[]string{embedded_bundle_dir, embedded_library_name},
		context.allocator,
	)
	expect(embedded_library_err == nil, "could not create the embedded sibling library path")
	defer delete(embedded_library_path)
	expect(
		os.copy_file(embedded_library_path, plugin_source) == nil,
		"could not place the embedded extension library beside the executable fixture",
	)
	embedded_load_ok, embedded_load_error := services.NativePluginLoader_Load_Embedded(
		&environment.services,
		embedded_bundle_dir,
		manifest,
		embedded_library_name,
	)
	expect(embedded_load_ok, embedded_load_error)
	delete(embedded_load_error)
	embedded_check_source := fmt.aprintf(
		`local loaded = game:GetService("NativePluginLoader"):GetLoadedPlugins()
assert(#loaded == 1, "embedded loader did not load exactly one extension")
assert(loaded[1].Id == "quadigen.native-loader-smoke", "embedded loader loaded the wrong extension")
assert(loaded[1].Path == %q, "embedded extension path did not resolve to the executable directory")
assert(loaded[1].Library == %q, "embedded extension did not retain its flat sibling library filename")
assert(loaded[1].Classes[1] == "NativeLoaderSmokeClass", "embedded manifest class metadata was lost")`,
		embedded_bundle_dir,
		embedded_library_name,
		allocator = context.allocator,
	)
	embedded_check_ok, embedded_check_error := vm.RunInternal(
		&script_vm,
		embedded_check_source,
		"NativePluginLoaderEmbedded",
	)
	delete(embedded_check_source)
	expect(embedded_check_ok, embedded_check_error)
	delete(embedded_check_error)
	embedded_unload_ok, embedded_unload_error := vm.RunInternal(
		&script_vm,
		`assert(game:GetService("NativePluginLoader"):UnloadAll(), "embedded extension did not unload")`,
		"NativePluginLoaderEmbeddedUnload",
	)
	expect(embedded_unload_ok, embedded_unload_error)
	delete(embedded_unload_error)
	expect(
		os.is_file(embedded_library_path),
		"unloading an embedded extension deleted its sibling library",
	)

	fmt.println("NATIVE_PLUGIN_LOADER_PACKAGE_AND_EMBEDDED_SMOKE_PASSED")
}
