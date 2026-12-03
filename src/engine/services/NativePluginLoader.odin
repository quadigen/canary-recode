#+build !js
// wire:service
package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import fsutil "../fsutil"
import vm "../vm"
import "core:dynlib"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

NATIVE_PLUGIN_ABI_MAJOR :: u32(1)
NATIVE_PLUGIN_ABI_MINOR :: u32(0)
NATIVE_PLUGIN_MANIFEST_FILE :: "extension.json"
NATIVE_PLUGIN_EXTENSIONS_DIR :: "extensions"
NATIVE_PLUGIN_CACHE_DIR :: "native-plugin-cache"
NATIVE_PLUGIN_MANIFEST_MAX_BYTES :: u64(1024 * 1024)
NATIVE_PLUGIN_LIBRARY_MAX_BYTES :: u64(256 * 1024 * 1024)
NATIVE_PLUGIN_MARKETPLACE_INFO_FILE :: "marketplace-package.txt"

native_plugin_owned_error :: proc(message: string) -> string {
	return strings.clone(message)
}

Native_Plugin_Desc :: struct {
	size: u32,
	abi_major: u32,
	abi_minor: u32,
	name: cstring,
	start: proc "c" (rawptr) -> bool,
	update: proc "c" (f64),
	stop: proc "c" (),
}

Native_Plugin_Entry :: proc "c" () -> ^Native_Plugin_Desc

Native_Plugin_Manifest :: struct {
	id: string,
	name: string,
	version: string,
	description: string,
	author: string,
	windows_library: string,
	macos_library: string,
	linux_library: string,
	capabilities: [dynamic]string,
	classes: [dynamic]string,
}

Native_Plugin :: struct {
	id: string,
	name: string,
	version: string,
	description: string,
	author: string,
	abi_name: string,
	archive_path: string,
	library_path: string,
	library_name: string,
	library_is_temporary: bool,
	capabilities: [dynamic]string,
	classes: [dynamic]string,
	library: dynlib.Library,
	desc: ^Native_Plugin_Desc,
	stopped: bool,
}

NativePluginLoader_Class := classes.Class_Info {
	name = "NativePluginLoader",
	parent = &Service_Class,
}

NativePluginLoader :: struct {
	using service: Service,
	native_context: rawptr,
	callback_active: bool,
	plugins: [dynamic]Native_Plugin,
}

native_plugin_json_string :: proc(value: json.Value) -> string {
	#partial switch v in value {
	case json.String:
		return string(v)
	}
	return ""
}

native_plugin_manifest_destroy :: proc(manifest: ^Native_Plugin_Manifest) {
	if manifest == nil {return}
	delete(manifest.id)
	delete(manifest.name)
	delete(manifest.version)
	delete(manifest.description)
	delete(manifest.author)
	delete(manifest.windows_library)
	delete(manifest.macos_library)
	delete(manifest.linux_library)
	for capability in manifest.capabilities {delete(capability)}
	delete(manifest.capabilities)
	for class_name in manifest.classes {delete(class_name)}
	delete(manifest.classes)
	manifest^ = {}
}

native_plugin_safe_library_path :: proc(path, extension: string) -> bool {
	if path == "" || len(path) > 256 ||
	   strings.has_prefix(path, "/") ||
	   strings.has_prefix(path, "\\") ||
	   strings.contains(path, "\\") ||
	   strings.contains(path, ":") ||
	   strings.contains(path, "\x00") ||
	   strings.contains(path, "..") {
		return false
	}
	return strings.has_suffix(path, extension)
}

native_plugin_parse_manifest :: proc(data: []u8) -> (Native_Plugin_Manifest, bool, string) {
	if len(data) == 0 || len(data) > int(NATIVE_PLUGIN_MANIFEST_MAX_BYTES) {
		return {}, false, native_plugin_owned_error("extension.json is empty or exceeds the 1 MiB limit")
	}
	value, parse_err := json.parse_string(
		string(data),
		parse_integers = true,
		allocator = context.allocator,
	)
	if parse_err != nil {
		return {}, false, native_plugin_owned_error("extension.json contains invalid JSON")
	}
	defer json.destroy_value(value)

	object, is_object := value.(json.Object)
	if !is_object {
		return {}, false, native_plugin_owned_error("extension.json must contain a JSON object")
	}

	schema, schema_ok := object["schemaVersion"].(json.Integer)
	if !schema_ok || i64(schema) != 1 {
		return {}, false, native_plugin_owned_error("unsupported extension.json schemaVersion; expected 1")
	}
	if !strings.equal_fold(native_plugin_json_string(object["type"]), "native-plugin") {
		return {}, false, native_plugin_owned_error("extension.json type must be native-plugin")
	}

	id := native_plugin_json_string(object["id"])
	name := native_plugin_json_string(object["name"])
	version := native_plugin_json_string(object["version"])
	id_component, id_ok := packages_safe_component(id)
	version_component, version_ok := packages_safe_component(version)
	defer delete(id_component)
	defer delete(version_component)
	if !id_ok || !version_ok || name == "" || len(name) > 128 {
		return {}, false, native_plugin_owned_error("extension.json requires a safe id, name, and version")
	}

	libraries, has_libraries := object["libraries"].(json.Object)
	if !has_libraries {
		return {}, false, native_plugin_owned_error("extension.json must define a libraries object")
	}

	windows_library := native_plugin_json_string(libraries["windows"])
	macos_library := native_plugin_json_string(libraries["macos"])
	linux_library := native_plugin_json_string(libraries["linux"])
	if windows_library != "" && !native_plugin_safe_library_path(windows_library, ".dll") {
		return {}, false, native_plugin_owned_error("libraries.windows must be a safe relative .dll path")
	}
	if macos_library != "" && !native_plugin_safe_library_path(macos_library, ".dylib") {
		return {}, false, native_plugin_owned_error("libraries.macos must be a safe relative .dylib path")
	}
	if linux_library != "" && !native_plugin_safe_library_path(linux_library, ".so") {
		return {}, false, native_plugin_owned_error("libraries.linux must be a safe relative .so path")
	}

	manifest := Native_Plugin_Manifest {
		id = strings.clone(id),
		name = strings.clone(name),
		version = strings.clone(version),
		description = strings.clone(native_plugin_json_string(object["description"])),
		author = strings.clone(native_plugin_json_string(object["author"])),
		windows_library = strings.clone(windows_library),
		macos_library = strings.clone(macos_library),
		linux_library = strings.clone(linux_library),
	}

	if capabilities, ok := object["capabilities"].(json.Array); ok {
		for capability_value in capabilities {
			capability := native_plugin_json_string(capability_value)
			if capability != "" && len(manifest.capabilities) < 64 {
				append(&manifest.capabilities, strings.clone(capability))
			}
		}
	}
	if class_values, ok := object["classes"].(json.Array); ok {
		for class_value in class_values {
			class_name := native_plugin_json_string(class_value)
			if class_name == "" || len(class_name) > 128 || len(manifest.classes) >= 128 {
				continue
			}
			duplicate := false
			for existing in manifest.classes {
				if existing == class_name {duplicate = true; break}
			}
			if !duplicate {append(&manifest.classes, strings.clone(class_name))}
		}
	}
	return manifest, true, ""
}

native_plugin_current_platform :: proc() -> string {
	when #config(KINE_ANDROID, false) {
		return "android"
	}
	when ODIN_OS == .Windows {
		return "windows"
	}
	when ODIN_OS == .Darwin {
		return "macos"
	}
	when ODIN_OS == .Linux {
		return "linux"
	}
	return "unsupported"
}

native_plugin_platform_library :: proc(manifest: Native_Plugin_Manifest) -> string {
	switch native_plugin_current_platform() {
	case "windows":
		return manifest.windows_library
	case "macos":
		return manifest.macos_library
	case "linux":
		return manifest.linux_library
	}
	return ""
}

native_plugin_extensions_directory :: proc() -> (string, bool) {
	data_dir, data_err := os.user_data_dir(context.allocator)
	if data_err != nil {return "", false}
	defer delete(data_dir)
	root, join_err := filepath.join(
		[]string{data_dir, "Kinemium", NATIVE_PLUGIN_EXTENSIONS_DIR},
		context.allocator,
	)
	if join_err != nil {return "", false}
	if !os.is_directory(root) {
		if err := fsutil.Make_Directory_All(root); err != nil && !os.is_directory(root) {
			delete(root)
			return "", false
		}
	}
	return root, true
}

native_plugin_cache_directory :: proc() -> (string, bool) {
	data_dir, data_err := os.user_data_dir(context.allocator)
	if data_err != nil {return "", false}
	defer delete(data_dir)
	root, join_err := filepath.join(
		[]string{data_dir, "Kinemium", NATIVE_PLUGIN_CACHE_DIR},
		context.allocator,
	)
	if join_err != nil {return "", false}
	if !os.is_directory(root) {
		if err := fsutil.Make_Directory_All(root); err != nil && !os.is_directory(root) {
			delete(root)
			return "", false
		}
	}
	return root, true
}

NativePluginLoader_Extensions_Directory :: proc() -> (string, bool) {
	return native_plugin_extensions_directory()
}

// Marketplace downloads are installed as an extracted extension directory
// plus a retained ZIP archive for compatibility with the native loader.
// This stages files for user review only; it never loads or executes native code.
NativePluginLoader_Install_Archive :: proc(archive_path: string) -> (bool, string) {
	manifest, valid, manifest_error := native_plugin_archive_manifest(archive_path)
	if !valid {return false, manifest_error}
	defer native_plugin_manifest_destroy(&manifest)

	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return false, native_plugin_owned_error("could not create the native extensions directory")}
	defer delete(root)

	directory_name := manifest.id
	staging_name := fmt.aprintf("%s.installing", manifest.id, allocator = context.allocator)
	backup_name := fmt.aprintf("%s.previous", manifest.id, allocator = context.allocator)
	archive_name := fmt.aprintf("%s.zip", manifest.id, allocator = context.allocator)
	staging_archive_name := fmt.aprintf("%s.zip.installing", manifest.id, allocator = context.allocator)
	backup_archive_name := fmt.aprintf("%s.zip.previous", manifest.id, allocator = context.allocator)
	defer delete(staging_name)
	defer delete(backup_name)
	defer delete(archive_name)
	defer delete(staging_archive_name)
	defer delete(backup_archive_name)

	destination_dir, destination_dir_err := filepath.join([]string{root, directory_name}, context.allocator)
	if destination_dir_err != nil {return false, native_plugin_owned_error("could not construct native plugin directory path")}
	defer delete(destination_dir)
	staging_dir, staging_dir_err := filepath.join([]string{root, staging_name}, context.allocator)
	if staging_dir_err != nil {return false, native_plugin_owned_error("could not construct native plugin staging directory")}
	defer delete(staging_dir)
	backup_dir, backup_dir_err := filepath.join([]string{root, backup_name}, context.allocator)
	if backup_dir_err != nil {return false, native_plugin_owned_error("could not construct native plugin backup directory")}
	defer delete(backup_dir)

	destination_archive, destination_archive_err := filepath.join([]string{root, archive_name}, context.allocator)
	if destination_archive_err != nil {return false, native_plugin_owned_error("could not construct native plugin archive path")}
	defer delete(destination_archive)
	staging_archive, staging_archive_err := filepath.join([]string{root, staging_archive_name}, context.allocator)
	if staging_archive_err != nil {return false, native_plugin_owned_error("could not construct native plugin archive staging path")}
	defer delete(staging_archive)
	backup_archive, backup_archive_err := filepath.join([]string{root, backup_archive_name}, context.allocator)
	if backup_archive_err != nil {return false, native_plugin_owned_error("could not construct native plugin archive backup path")}
	defer delete(backup_archive)

	// Extract into a fresh sibling directory first. Zip_Extract_All validates
	// every entry path and enforces per-file and total decompression limits.
	if os.exists(staging_dir) {_ = os.remove_all(staging_dir)}
	if os.exists(staging_archive) {_ = os.remove(staging_archive)}
	if os.exists(backup_dir) {_ = os.remove_all(backup_dir)}
	if os.exists(backup_archive) {_ = os.remove(backup_archive)}

	archive, archive_opened := kineffi.Zip_Open(archive_path)
	if !archive_opened {
		return false, native_plugin_owned_error("could not open downloaded native plugin archive")
	}
	extracted := kineffi.Zip_Extract_All(archive, staging_dir, false)
	_ = kineffi.Zip_Close(archive)
	if !extracted {
		_ = os.remove_all(staging_dir)
		return false, native_plugin_owned_error("native plugin archive contains invalid paths or could not be extracted")
	}

	staged_manifest, staged_manifest_ok := filepath.join([]string{staging_dir, NATIVE_PLUGIN_MANIFEST_FILE}, context.allocator)
	if staged_manifest_ok != nil {
		_ = os.remove_all(staging_dir)
		return false, native_plugin_owned_error("could not verify extracted native plugin manifest path")
	}
	defer delete(staged_manifest)
	if !os.is_file(staged_manifest) {
		_ = os.remove_all(staging_dir)
		return false, native_plugin_owned_error("extracted native plugin is missing extension.json")
	}

	data, read_err := os.read_entire_file(archive_path, context.allocator)
	if read_err != nil {
		_ = os.remove_all(staging_dir)
		return false, native_plugin_owned_error("could not read downloaded native plugin archive")
	}
	defer delete(data)
	if err := os.write_entire_file(staging_archive, data); err != nil {
		_ = os.remove_all(staging_dir)
		_ = os.remove(staging_archive)
		return false, fmt.aprintf("could not stage native plugin archive: %v", err)
	}

	// Back up any previous install so a failed update can restore it.
	backed_up_dir := false
	backed_up_archive := false
	if os.exists(destination_dir) {
		if err := os.rename(destination_dir, backup_dir); err != nil {
			_ = os.remove_all(staging_dir)
			_ = os.remove(staging_archive)
			return false, fmt.aprintf("could not back up the existing native plugin directory: %v", err)
		}
		backed_up_dir = true
	}
	if os.exists(destination_archive) {
		if err := os.rename(destination_archive, backup_archive); err != nil {
			if backed_up_dir {_ = os.rename(backup_dir, destination_dir)}
			_ = os.remove_all(staging_dir)
			_ = os.remove(staging_archive)
			return false, fmt.aprintf("could not back up the existing native plugin archive: %v", err)
		}
		backed_up_archive = true
	}

	if err := os.rename(staging_dir, destination_dir); err != nil {
		if backed_up_dir {_ = os.rename(backup_dir, destination_dir)}
		if backed_up_archive {_ = os.rename(backup_archive, destination_archive)}
		_ = os.remove_all(staging_dir)
		_ = os.remove(staging_archive)
		return false, fmt.aprintf("could not install native plugin directory: %v", err)
	}
	if err := os.rename(staging_archive, destination_archive); err != nil {
		_ = os.remove_all(destination_dir)
		if backed_up_dir {_ = os.rename(backup_dir, destination_dir)}
		if backed_up_archive {_ = os.rename(backup_archive, destination_archive)}
		_ = os.remove(staging_archive)
		return false, fmt.aprintf("could not install native plugin archive: %v", err)
	}

	if backed_up_dir {_ = os.remove_all(backup_dir)}
	if backed_up_archive {_ = os.remove(backup_archive)}
	return true, ""
}

// Keep Marketplace identity separate from extension.json because package names
// and native extension manifest names/IDs do not have to match.
NativePluginLoader_Set_Marketplace_Package :: proc(
	id, namespace, name, version: string,
) -> bool {
	id_component, id_ok := packages_safe_component(id)
	namespace_component, namespace_ok := packages_safe_component(namespace)
	name_component, name_ok := packages_safe_component(name)
	version_component, version_ok := packages_safe_component(version)
	defer delete(id_component)
	defer delete(namespace_component)
	defer delete(name_component)
	defer delete(version_component)
	if !id_ok || !namespace_ok || !name_ok || !version_ok {return false}

	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return false}
	defer delete(root)
	extension_dir, directory_err := filepath.join([]string{root, id_component}, context.allocator)
	if directory_err != nil {return false}
	defer delete(extension_dir)
	if !os.is_directory(extension_dir) {return false}

	info_path, info_err := filepath.join(
		[]string{extension_dir, NATIVE_PLUGIN_MARKETPLACE_INFO_FILE},
		context.allocator,
	)
	if info_err != nil {return false}
	defer delete(info_path)
	package_reference := fmt.aprintf(
		"%s/%s@%s",
		namespace_component,
		name_component,
		version_component,
		allocator = context.allocator,
	)
	defer delete(package_reference)
	return os.write_entire_file_from_string(info_path, package_reference) == nil
}

native_plugin_archive_manifest :: proc(path: string) -> (Native_Plugin_Manifest, bool, string) {
	archive, opened := kineffi.Zip_Open(path)
	if !opened {
		return {}, false, native_plugin_owned_error("could not open extension ZIP archive")
	}
	defer kineffi.Zip_Close(archive)
	data, read_ok := kineffi.Zip_Read_Limited(
		archive,
		NATIVE_PLUGIN_MANIFEST_FILE,
		NATIVE_PLUGIN_MANIFEST_MAX_BYTES,
	)
	if !read_ok {
		return {}, false, native_plugin_owned_error(
			"ZIP archive is missing extension.json or it exceeds the size limit",
		)
	}
	defer delete(data)
	return native_plugin_parse_manifest(data)
}

native_plugin_directory_manifest :: proc(path: string) -> (Native_Plugin_Manifest, bool, string) {
	if path == "" || !os.is_directory(path) {
		return {}, false, native_plugin_owned_error("native plugin package directory does not exist")
	}
	manifest_path, join_err := filepath.join(
		[]string{path, NATIVE_PLUGIN_MANIFEST_FILE},
		context.allocator,
	)
	if join_err != nil {
		return {}, false, native_plugin_owned_error("could not construct native plugin manifest path")
	}
	defer delete(manifest_path)
	data, read_err := os.read_entire_file(manifest_path, context.allocator)
	if read_err != nil {
		return {}, false, native_plugin_owned_error("native plugin package directory is missing extension.json")
	}
	defer delete(data)
	return native_plugin_parse_manifest(data)
}

native_plugin_package_manifest :: proc(path: string) -> (Native_Plugin_Manifest, bool, string) {
	if os.is_directory(path) {
		return native_plugin_directory_manifest(path)
	}
	return native_plugin_archive_manifest(path)
}

native_plugin_extract_archive :: proc(archive_path, destination: string) -> bool {
	if archive_path == "" || destination == "" || os.exists(destination) {return false}
	archive, opened := kineffi.Zip_Open(archive_path)
	if !opened {return false}
	extracted := kineffi.Zip_Extract_All(archive, destination, false)
	_ = kineffi.Zip_Close(archive)
	return extracted
}

native_plugin_archive_warning :: proc(path: string, manifest: Native_Plugin_Manifest) -> string {
	platform := native_plugin_current_platform()
	if platform == "unsupported" || platform == "android" {
		return fmt.aprintf("Native plugins are not supported on this platform (%s)", platform)
	}
	library_relative_path := native_plugin_platform_library(manifest)
	if library_relative_path == "" {
		return fmt.aprintf("extension.json does not declare a %s native library", platform)
	}
	if os.is_directory(path) {
		library_path, join_err := filepath.join(
			[]string{path, library_relative_path},
			context.temp_allocator,
		)
		if join_err != nil || !os.is_file(library_path) {
			return fmt.aprintf("native plugin package directory is missing its %s library: %s", platform, library_relative_path)
		}
		return ""
	}
	archive, opened := kineffi.Zip_Open(path)
	if !opened {
		return native_plugin_owned_error("could not open extension ZIP archive")
	}
	defer kineffi.Zip_Close(archive)
	if !kineffi.Zip_Has_File(archive, library_relative_path) {
		return fmt.aprintf("ZIP archive is missing its %s library: %s", platform, library_relative_path)
	}
	return ""
}

native_plugin_loader_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(NativePluginLoader)
	service.service = Service_Init(&NativePluginLoader_Class, "NativePluginLoader", data_model)
	if service.data_model != nil && service.data_model.registry != nil {
		service.native_context = service.data_model.registry.native_context
	}
	return &service.object
}

native_plugin_loader_find :: proc(service: ^NativePluginLoader, name_or_id: string) -> int {
	if service == nil {return -1}
	for plugin, index in service.plugins {
		if plugin.name == name_or_id || plugin.id == name_or_id || plugin.abi_name == name_or_id {return index}
	}
	return -1
}

native_plugin_loader_error :: proc(L: ^vm.State, message: string) -> (i32, bool) {
	vm.PushBoolean(L, false)
	vm.PushString(L, message)
	return 2, true
}

native_plugin_loader_resolve_archive :: proc(input: string) -> (string, bool, string) {
	if input == "" || len(input) > 4096 {
		return "", false, native_plugin_owned_error("plugin id or package path is empty or too long")
	}
	if os.is_directory(input) {
		return strings.clone(input), true, ""
	}
	if strings.has_suffix(input, ".zip") {
		if !os.is_file(input) {
			return "", false, native_plugin_owned_error("native plugin ZIP archive does not exist")
		}
		return strings.clone(input), true, ""
	}

	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {
		return "", false, native_plugin_owned_error("could not create the native extensions directory")
	}
	defer delete(root)
	entries, read_err := os.read_directory_by_path(root, -1, context.allocator)
	if read_err != nil {
		return "", false, native_plugin_owned_error("could not read the native extensions directory")
	}
	defer os.file_info_slice_delete(entries, context.allocator)

	// Prefer an unpacked package over its retained Marketplace ZIP.
	for entry in entries {
		if !os.is_directory(entry.fullpath) {continue}
		manifest, ok, manifest_error := native_plugin_directory_manifest(entry.fullpath)
		if !ok {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		matches := manifest.id == input
		native_plugin_manifest_destroy(&manifest)
		if matches {return strings.clone(entry.fullpath), true, ""}
	}
	for entry in entries {
		if entry.type != .Regular || !strings.has_suffix(entry.name, ".zip") {continue}
		manifest, ok, manifest_error := native_plugin_archive_manifest(entry.fullpath)
		if !ok {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		matches := manifest.id == input
		native_plugin_manifest_destroy(&manifest)
		if matches {return strings.clone(entry.fullpath), true, ""}
	}
	return "", false, fmt.aprintf("no installed native plugin with id %q was found", input)
}

native_plugin_remove_cached_library :: proc(library_path: string) {
	if library_path == "" {return}
	_ = os.remove(library_path)
	instance_dir := filepath.dir(library_path)
	// filepath.dir returns a view into library_path, not an owned string.
	if instance_dir != "" {_ = os.remove_all(instance_dir)}
}

native_plugin_cleanup_failed_load :: proc(
	library: dynlib.Library,
	library_path: string,
	library_is_temporary: bool,
) {
	if library != nil {_ = dynlib.unload_library(library)}
	if library_is_temporary {native_plugin_remove_cached_library(library_path)}
}

native_plugin_loader_load :: proc(service: ^NativePluginLoader, id_or_path: string) -> (bool, string) {
	if service == nil {return false, native_plugin_owned_error("native plugin loader is unavailable")}
	if service.callback_active {return false, native_plugin_owned_error("native plugin lifecycle callbacks cannot be re-entered")}
	if service.data_model == nil || service.data_model.registry == nil {
		return false, native_plugin_owned_error("native plugin host context is unavailable")
	}
	service.native_context = service.data_model.registry.native_context
	if service.native_context == nil {
		return false, native_plugin_owned_error("native plugin host context is unavailable")
	}

	package_path, package_ok, package_error := native_plugin_loader_resolve_archive(id_or_path)
	if !package_ok {return false, package_error}
	defer delete(package_path)

	manifest, manifest_ok, manifest_error := native_plugin_package_manifest(package_path)
	if !manifest_ok {return false, manifest_error}
	defer native_plugin_manifest_destroy(&manifest)

	if native_plugin_loader_find(service, manifest.id) >= 0 {
		return false, fmt.aprintf("native plugin %q is already loaded", manifest.id)
	}
	warning := native_plugin_archive_warning(package_path, manifest)
	if warning != "" {return false, warning}
	defer delete(warning)

	library_relative_path := native_plugin_platform_library(manifest)
	library_path := ""
	library_is_temporary := false
	library: dynlib.Library
	library_loaded := false

	if os.is_directory(package_path) {
		// Exported games and playtests load directly from their unpacked package.
		// Keeping the library in its original directory also preserves $ORIGIN,
		// @loader_path, and colocated dependency resolution.
		library_path, join_err := filepath.join(
			[]string{package_path, library_relative_path},
			context.allocator,
		)
		if join_err != nil || !os.is_file(library_path) {
			delete(library_path)
			return false, fmt.aprintf("native plugin package is missing library %q", library_relative_path)
		}
		library, library_loaded = dynlib.load_library(library_path)
	} else {
		archive, opened := kineffi.Zip_Open(package_path)
		if !opened {return false, native_plugin_owned_error("could not open extension ZIP archive")}
		library_data, read_ok := kineffi.Zip_Read_Limited(
			archive,
			library_relative_path,
			NATIVE_PLUGIN_LIBRARY_MAX_BYTES,
		)
		_ = kineffi.Zip_Close(archive)
		if !read_ok {
			return false, fmt.aprintf("could not read native library %q (maximum size is 256 MiB)", library_relative_path)
		}
		defer delete(library_data)

		cache_root, cache_ok := native_plugin_cache_directory()
		if !cache_ok {return false, native_plugin_owned_error("could not create the native plugin cache directory")}
		defer delete(cache_root)
		extension := ".so"
		switch native_plugin_current_platform() {
		case "windows":
			extension = ".dll"
		case "macos":
			extension = ".dylib"
		}
		cache_name := strings.concatenate({"plugin", extension}, context.allocator)
		defer delete(cache_name)
		cache_parent, parent_err := filepath.join(
			[]string{cache_root, manifest.id, manifest.version},
			context.allocator,
		)
		if parent_err != nil {return false, native_plugin_owned_error("could not construct the native plugin cache directory")}
		defer delete(cache_parent)
		if err := fsutil.Make_Directory_All(cache_parent); err != nil && !os.is_directory(cache_parent) {
			return false, native_plugin_owned_error("could not create the native plugin cache directory")
		}
		// A unique directory per load lets the editor, server, and client process
		// load the same extension concurrently. In particular, Windows cannot
		// overwrite a DLL that is already mapped by another process.
		instance_dir, instance_err := os.make_directory_temp(cache_parent, "plugin-*", context.allocator)
		if instance_err != nil {
			return false, native_plugin_owned_error("could not create a unique native plugin cache directory")
		}
		// Keep package resources next to the cached library. Plugins resolve
		// paths relative to their module, so extracting only the library breaks
		// RML, RCSS, image, font, and other package-relative resource loading.
		resource_archive, resource_archive_opened := kineffi.Zip_Open(package_path)
		if !resource_archive_opened {
			_ = os.remove_all(instance_dir)
			delete(instance_dir)
			return false, native_plugin_owned_error("could not reopen native plugin archive to extract its resources")
		}
		resources_extracted := kineffi.Zip_Extract_All(resource_archive, instance_dir, false)
		_ = kineffi.Zip_Close(resource_archive)
		if !resources_extracted {
			_ = os.remove_all(instance_dir)
			delete(instance_dir)
			return false, native_plugin_owned_error("native plugin resources contain invalid paths or exceed extraction limits")
		}
		cache_path, cache_err := filepath.join(
			[]string{instance_dir, cache_name},
			context.allocator,
		)
		if cache_err != nil {
			_ = os.remove_all(instance_dir)
			delete(instance_dir)
			return false, native_plugin_owned_error("could not construct the native plugin cache path")
		}
		delete(instance_dir)
		if err := os.write_entire_file(cache_path, library_data); err != nil {
			native_plugin_remove_cached_library(cache_path)
			delete(cache_path)
			return false, fmt.aprintf("could not write native plugin library: %v", err)
		}
		library_path = cache_path
		library_is_temporary = true
		library, library_loaded = dynlib.load_library(library_path)
	}

	defer delete(library_path)
	if !library_loaded {
		message := fmt.aprintf("could not load native plugin library: %s", dynlib.last_error())
		if library_is_temporary {native_plugin_remove_cached_library(library_path)}
		return false, message
	}
	symbol, found := dynlib.symbol_address(library, "Kinemium_PluginEntry")
	if !found {
		native_plugin_cleanup_failed_load(library, library_path, library_is_temporary)
		return false, native_plugin_owned_error("native plugin library does not export Kinemium_PluginEntry")
	}
	entry := cast(Native_Plugin_Entry)symbol
	desc := entry()
	if desc == nil ||
	   desc.size < u32(size_of(Native_Plugin_Desc)) ||
	   desc.abi_major != NATIVE_PLUGIN_ABI_MAJOR ||
	   desc.abi_minor > NATIVE_PLUGIN_ABI_MINOR ||
	   desc.name == nil ||
	   desc.start == nil {
		native_plugin_cleanup_failed_load(library, library_path, library_is_temporary)
		return false, native_plugin_owned_error("invalid or unsupported Kinemium native plugin ABI descriptor")
	}

	plugin_name := string(desc.name)
	if plugin_name == "" || len(plugin_name) > 128 ||
	   native_plugin_loader_find(service, plugin_name) >= 0 {
		native_plugin_cleanup_failed_load(library, library_path, library_is_temporary)
		return false, native_plugin_owned_error("native plugin name is empty, too long, or already loaded")
	}

	service.callback_active = true
	started := desc.start(service.native_context)
	service.callback_active = false
	if !started {
		if desc.stop != nil {
			service.callback_active = true
			desc.stop()
			service.callback_active = false
		}
		native_plugin_cleanup_failed_load(library, library_path, library_is_temporary)
		return false, fmt.aprintf("native plugin %q failed to start", plugin_name)
	}

	plugin := Native_Plugin {
		id = strings.clone(manifest.id),
		name = strings.clone(manifest.name),
		version = strings.clone(manifest.version),
		abi_name = strings.clone(plugin_name),
		description = strings.clone(manifest.description),
		author = strings.clone(manifest.author),
		archive_path = strings.clone(package_path),
		library_path = strings.clone(library_path),
		library_name = strings.clone(library_relative_path),
		library_is_temporary = library_is_temporary,
		library = library,
		desc = desc,
	}
	for capability in manifest.capabilities {
		append(&plugin.capabilities, strings.clone(capability))
	}
	for class_name in manifest.classes {
		append(&plugin.classes, strings.clone(class_name))
	}
	append(&service.plugins, plugin)
	return true, ""
}

native_plugin_loader_unload_at :: proc(service: ^NativePluginLoader, index: int) -> bool {
	if service == nil || service.callback_active || index < 0 || index >= len(service.plugins) {return false}
	plugin := &service.plugins[index]
	if !plugin.stopped && plugin.desc != nil && plugin.desc.stop != nil {
		service.callback_active = true
		plugin.desc.stop()
		service.callback_active = false
		plugin.stopped = true
	}
	if plugin.library != nil && !dynlib.unload_library(plugin.library) {
		fmt.eprintln("NativePluginLoader: failed to unload ", plugin.id, ": ", dynlib.last_error())
		return false
	}
	if plugin.library_is_temporary {
		native_plugin_remove_cached_library(plugin.library_path)
	}
	delete(plugin.id)
	delete(plugin.name)
	delete(plugin.version)
	delete(plugin.description)
	delete(plugin.author)
	delete(plugin.abi_name)
	delete(plugin.archive_path)
	delete(plugin.library_path)
	delete(plugin.library_name)
	for capability in plugin.capabilities {delete(capability)}
	delete(plugin.capabilities)
	for class_name in plugin.classes {delete(class_name)}
	delete(plugin.classes)
	ordered_remove(&service.plugins, index)
	return true
}

NativePluginLoader_Update :: proc(registry: ^Registry, delta_seconds: f64) {
	if registry == nil {return}
	descriptor := Find_Service(registry, "NativePluginLoader")
	if descriptor == nil || descriptor.object == nil {return}
	service := cast(^NativePluginLoader)descriptor.object
	if service.callback_active {return}
	for &plugin in service.plugins {
		if !plugin.stopped && plugin.desc != nil && plugin.desc.update != nil {
			service.callback_active = true
			plugin.desc.update(delta_seconds)
			service.callback_active = false
		}
	}
}

NativePluginLoader_Unload_All :: proc(registry: ^Registry) {
	if registry == nil {return}
	descriptor := Find_Service(registry, "NativePluginLoader")
	if descriptor == nil || descriptor.object == nil {return}
	service := cast(^NativePluginLoader)descriptor.object
	for index := len(service.plugins)-1; index >= 0; index -= 1 {
		_ = native_plugin_loader_unload_at(service, index)
	}
}

// Load every extension archive in a supplied directory. Exported games and
// playtests call this before map deserialization so native classes exist first.
NativePluginLoader_Load_From_Directory :: proc(registry: ^Registry, root: string) -> (bool, string) {
	if registry == nil || root == "" || !os.is_directory(root) {
		return false, native_plugin_owned_error("native extension directory does not exist")
	}
	object := Ensure_Service(registry, "NativePluginLoader")
	if object == nil {
		return false, native_plugin_owned_error("NativePluginLoader service is unavailable")
	}
	service := cast(^NativePluginLoader)object
	entries, read_err := os.read_directory_by_path(root, -1, context.allocator)
	if read_err != nil {
		return false, native_plugin_owned_error("could not scan native extension directory")
	}
	defer os.file_info_slice_delete(entries, context.allocator)

	// Load unpacked packages first. Marketplace installations may retain a ZIP
	// beside the extracted folder; preferring the folder avoids an unnecessary
	// copy and uses the actual shared library in place.
	for entry in entries {
		if !os.is_directory(entry.fullpath) {continue}
		manifest, valid, manifest_error := native_plugin_directory_manifest(entry.fullpath)
		if !valid {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		if native_plugin_loader_find(service, manifest.id) >= 0 {
			native_plugin_manifest_destroy(&manifest)
			continue
		}
		platform_warning := native_plugin_archive_warning(entry.fullpath, manifest)
		if platform_warning != "" {
			fmt.printf(
				"[NativePluginLoader] skipped %s on %s: %s\n",
				manifest.id,
				native_plugin_current_platform(),
				platform_warning,
			)
			delete(platform_warning)
			native_plugin_manifest_destroy(&manifest)
			continue
		}
		delete(platform_warning)
		id := strings.clone(manifest.id)
		native_plugin_manifest_destroy(&manifest)
		loaded, load_error := native_plugin_loader_load(service, entry.fullpath)
		if !loaded {
			message := fmt.aprintf("could not load bundled extension %s: %s", id, load_error)
			delete(id)
			delete(load_error)
			return false, message
		}
		delete(id)
		if load_error != "" {delete(load_error)}
		fmt.printf("[NativePluginLoader] loaded bundled extension %s\n", entry.name)
	}
	for entry in entries {
		if entry.type != .Regular || !strings.has_suffix(entry.name, ".zip") {continue}
		manifest, valid, manifest_error := native_plugin_archive_manifest(entry.fullpath)
		if !valid {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		if native_plugin_loader_find(service, manifest.id) >= 0 {
			native_plugin_manifest_destroy(&manifest)
			continue
		}
		platform_warning := native_plugin_archive_warning(entry.fullpath, manifest)
		if platform_warning != "" {
			fmt.printf(
				"[NativePluginLoader] skipped %s on %s: %s\n",
				manifest.id,
				native_plugin_current_platform(),
				platform_warning,
			)
			delete(platform_warning)
			native_plugin_manifest_destroy(&manifest)
			continue
		}
		delete(platform_warning)
		id := strings.clone(manifest.id)
		native_plugin_manifest_destroy(&manifest)
		loaded, load_error := native_plugin_loader_load(service, entry.fullpath)
		if !loaded {
			message := fmt.aprintf("could not load bundled extension %s: %s", id, load_error)
			delete(id)
			delete(load_error)
			return false, message
		}
		delete(id)
		if load_error != "" {delete(load_error)}
		fmt.printf("[NativePluginLoader] loaded bundled extension %s\n", entry.name)
	}
	return true, ""
}

// Resolve and load the runtime's sibling extensions directory. An explicit
// directory is treated as required; the default executable-relative directory
// is optional so ordinary engine launches still work without bundled plugins.
NativePluginLoader_Load_Startup :: proc(
	registry: ^Registry,
	explicit_root: string = "",
	use_executable_sibling := true,
) -> (bool, string) {
	root := explicit_root
	default_root: string
	if root == "" && use_executable_sibling {
		executable_path, executable_error := os.get_executable_path(context.temp_allocator)
		if executable_error == nil {
			default_root, _ = filepath.join(
				[]string{filepath.dir(executable_path), NATIVE_PLUGIN_EXTENSIONS_DIR},
				context.allocator,
			)
			root = default_root
		}
	}
	defer if default_root != "" {delete(default_root)}

	if root == "" {return true, ""}
	if !os.is_directory(root) {
		if explicit_root != "" {
			return false, fmt.aprintf("native extension directory does not exist: %s", root)
		}
		return true, ""
	}
	return NativePluginLoader_Load_From_Directory(registry, root)
}

native_plugin_loader_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^NativePluginLoader)object
	for index := len(service.plugins)-1; index >= 0; index -= 1 {
		_ = native_plugin_loader_unload_at(service, index)
	}
	delete(service.plugins)
	classes.Object_Destroy(object)
	free(service)
}

native_plugin_loader_marketplace_package :: proc(id: string) -> string {
	id_component, id_ok := packages_safe_component(id)
	if !id_ok {return ""}
	defer delete(id_component)

	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return ""}
	defer delete(root)
	extension_dir, directory_err := filepath.join([]string{root, id_component}, context.allocator)
	if directory_err != nil {return ""}
	defer delete(extension_dir)
	info_path, info_err := filepath.join(
		[]string{extension_dir, NATIVE_PLUGIN_MARKETPLACE_INFO_FILE},
		context.allocator,
	)
	if info_err != nil {return ""}
	defer delete(info_path)

	data, read_err := os.read_entire_file(info_path, context.allocator)
	if read_err != nil {return ""}
	defer delete(data)
	if len(data) == 0 || len(data) > 512 {return ""}
	return strings.clone(string(data))
}

native_plugin_loader_push_plugin_record :: proc(
	L: ^vm.State,
	manifest: Native_Plugin_Manifest,
	path, warning, marketplace_package: string,
	loaded: bool,
) {
	vm.NewTable(L, 0, 14)
	vm.PushString(L, manifest.id)
	vm.SetField(L, -2, "Id")
	vm.PushString(L, manifest.name)
	vm.SetField(L, -2, "Name")
	vm.PushString(L, marketplace_package)
	vm.SetField(L, -2, "MarketplacePackage")
	vm.PushString(L, manifest.version)
	vm.SetField(L, -2, "Version")
	vm.PushString(L, manifest.description)
	vm.SetField(L, -2, "Description")
	vm.PushString(L, manifest.author)
	vm.SetField(L, -2, "Author")
	vm.PushString(L, path)
	vm.SetField(L, -2, "Path")
	vm.PushString(L, native_plugin_platform_library(manifest))
	vm.SetField(L, -2, "Library")
	vm.PushString(L, warning)
	vm.SetField(L, -2, "Warning")
	vm.PushBoolean(L, loaded)
	vm.SetField(L, -2, "Loaded")
	vm.PushBoolean(L, true)
	vm.SetField(L, -2, "Enabled")
	missing_library := strings.contains(warning, "does not declare") || strings.contains(warning, "is missing its")
	vm.PushBoolean(L, missing_library)
	vm.SetField(L, -2, "MissingLibrary")
	vm.NewTable(L, len(manifest.capabilities), 0)
	for capability, index in manifest.capabilities {
		vm.PushString(L, capability)
		vm.RawSetIndex(L, -2, index + 1)
	}
	vm.SetField(L, -2, "Capabilities")
	vm.NewTable(L, len(manifest.classes), 0)
	for class_name, index in manifest.classes {
		vm.PushString(L, class_name)
		vm.RawSetIndex(L, -2, index + 1)
	}
	vm.SetField(L, -2, "Classes")
}

native_plugin_loader_push_plugin_list :: proc(L: ^vm.State, service: ^NativePluginLoader) -> bool {
	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return false}
	defer delete(root)
	entries, read_err := os.read_directory_by_path(root, -1, context.allocator)
	if read_err != nil {return false}
	defer os.file_info_slice_delete(entries, context.allocator)

	// Keep the editor-facing path as the original package ZIP. Export and
	// playtest services consume this package and unpack it into runtime folders.
	vm.NewTable(L, len(entries), 0)
	output_index := 0
	for entry in entries {
		if entry.type != .Regular || !strings.has_suffix(entry.name, ".zip") {continue}
		manifest, manifest_ok, manifest_error := native_plugin_archive_manifest(entry.fullpath)
		if !manifest_ok {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		warning := native_plugin_archive_warning(entry.fullpath, manifest)
		marketplace_package := native_plugin_loader_marketplace_package(manifest.id)
		loaded := service != nil && native_plugin_loader_find(service, manifest.id) >= 0
		native_plugin_loader_push_plugin_record(
			L,
			manifest,
			entry.fullpath,
			warning,
			marketplace_package,
			loaded,
		)
		if marketplace_package != "" {delete(marketplace_package)}
		vm.RawSetIndex(L, -2, output_index + 1)
		output_index += 1
		native_plugin_manifest_destroy(&manifest)
		delete(warning)
	}
	return true
}

native_plugin_loader_internal_access :: proc(L: ^vm.State) -> bool {
	return vm.ThreadHasSecurityCapability(
		L,
		datatypes.SECURITY_CAPABILITY_INTERNAL_SECURITY_ADMIN,
	)
}

native_plugin_loader_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	if !native_plugin_loader_internal_access(L) {return false}
	switch key {
	case "Load", "LoadNativePlugin", "Unload", "UnloadNativePlugin", "UnloadAll",
	     "GetLoadedPlugins", "GetNativePlugins", "GetExtensionDirectory":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

native_plugin_loader_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (i32, bool) {
	if !native_plugin_loader_internal_access(L) {
		return vm.RaiseError(L, "NativePluginLoader requires Internal security capability"), true
	}
	service := cast(^NativePluginLoader)object
	switch method {
	case "Load", "LoadNativePlugin":
		ok, err := native_plugin_loader_load(service, vm.ArgString(L, 2))
		vm.PushBoolean(L, ok)
		vm.PushString(L, err)
		delete(err)
		return 2, true
	case "Unload", "UnloadNativePlugin":
		name := vm.ArgString(L, 2)
		index := native_plugin_loader_find(service, name)
		if index < 0 {return native_plugin_loader_error(L, "native plugin is not loaded")}
		vm.PushBoolean(L, native_plugin_loader_unload_at(service, index))
		return 1, true
	case "UnloadAll":
		all_unloaded := true
		for index := len(service.plugins)-1; index >= 0; index -= 1 {
			if !native_plugin_loader_unload_at(service, index) {all_unloaded = false}
		}
		vm.PushBoolean(L, all_unloaded)
		return 1, true
	case "GetLoadedPlugins":
		vm.NewTable(L, len(service.plugins), 0)
		for plugin, index in service.plugins {
			vm.NewTable(L, 0, 6)
			vm.PushString(L, plugin.id)
			vm.SetField(L, -2, "Id")
			vm.PushString(L, plugin.name)
			vm.SetField(L, -2, "Name")
			vm.PushString(L, plugin.version)
			vm.SetField(L, -2, "Version")
			vm.PushString(L, plugin.archive_path)
			vm.SetField(L, -2, "Path")
			vm.PushString(L, plugin.library_name)
			vm.SetField(L, -2, "Library")
			vm.NewTable(L, len(plugin.classes), 0)
			for class_name, class_index in plugin.classes {
				vm.PushString(L, class_name)
				vm.RawSetIndex(L, -2, class_index + 1)
			}
			vm.SetField(L, -2, "Classes")
			vm.RawSetIndex(L, -2, index + 1)
		}
		return 1, true
	case "GetNativePlugins":
		if !native_plugin_loader_push_plugin_list(L, service) {
			return vm.RaiseError(L, "could not scan the native extensions directory"), true
		}
		return 1, true
	case "GetExtensionDirectory":
		root, ok := native_plugin_extensions_directory()
		if !ok {return vm.RaiseError(L, "could not create the native extensions directory"), true}
		vm.PushString(L, root)
		delete(root)
		return 1, true
	}
	return 0, false
}

Register_NativePluginLoader_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&NativePluginLoader_Class,
		native_plugin_loader_construct,
		native_plugin_loader_destroy,
		creatable = false,
		get = native_plugin_loader_get,
		namecall = native_plugin_loader_namecall,
		methods = []string{
			"Load", "LoadNativePlugin", "Unload", "UnloadNativePlugin",
			"UnloadAll", "GetLoadedPlugins", "GetNativePlugins", "GetExtensionDirectory",
		},
	)
}
