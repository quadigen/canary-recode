#+build !js
package services

import classes "../classes"
import vm "../vm"
import "core:crypto/sha2"
import "core:encoding/hex"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:slice"
import "core:strings"

NATIVE_EXTENSION_APPROVALS_FILE :: "native-extension-approvals.json"
NATIVE_EXTENSION_MAX_DEPTH :: 32
NATIVE_EXTENSION_MAX_FILES :: 100_000

Native_Extension_State :: enum {
	Loaded,
	Needs_Approval,
	Not_Installed,
	Unavailable,
	Failed,
	Skipped,
}

Native_Project_Extension :: struct {
	id:                string,
	state:             Native_Extension_State,
	message:           string,
	package_reference: string,
}

Native_Extension_Approval :: struct {
	fingerprint:  string,
	version:      string,
	execution:    string,
	capabilities: []string,
}

native_extension_state_name :: proc(state: Native_Extension_State) -> string {
	switch state {
	case .Loaded:
		return "Loaded"
	case .Needs_Approval:
		return "NeedsApproval"
	case .Not_Installed:
		return "NotInstalled"
	case .Unavailable:
		return "Unavailable"
	case .Failed:
		return "Failed"
	case .Skipped:
		return "Skipped"
	}
	return "Failed"
}

NativePluginLoader_Keep_Loaded :: proc(registry: ^Registry) {
	service := cast(^NativePluginLoader)Ensure_Service(registry, "NativePluginLoader")
	if service != nil {service.keep_loaded = true}
}

NativePluginLoader_Set_Safe_Mode :: proc(registry: ^Registry, enabled: bool) {
	if registry == nil {return}
	object := Ensure_Service(registry, "NativePluginLoader")
	if object != nil {(cast(^NativePluginLoader)object).safe_mode = enabled}
}

native_extension_clear_status :: proc(service: ^NativePluginLoader) {
	for &extension in service.project_extensions {native_extension_destroy(&extension)}
	clear(&service.project_extensions)
	delete(service.project_settings_error)
	service.project_settings_error = ""
}

native_extension_destroy :: proc(extension: ^Native_Project_Extension) {
	delete(extension.id)
	delete(extension.message)
	delete(extension.package_reference)
	extension^ = {}
}

native_extension_find :: proc(service: ^NativePluginLoader, id: string) -> int {
	for extension, index in service.project_extensions {
		if extension.id == id {return index}
	}
	return -1
}

native_extension_collect_files :: proc(
	root, relative: string,
	depth: int,
	files: ^[dynamic]string,
) -> bool {
	if depth > NATIVE_EXTENSION_MAX_DEPTH {return false}
	directory := root
	if relative != "" {directory = fmt.tprintf("%s/%s", root, relative)}
	entries, read_error := os.read_directory_by_path(directory, -1, context.allocator)
	if read_error != nil {return false}
	defer os.file_info_slice_delete(entries, context.allocator)
	for entry in entries {
		if relative == "" && entry.name == NATIVE_PLUGIN_MARKETPLACE_INFO_FILE {continue}
		path := strings.clone(entry.name, context.temp_allocator)
		if relative != "" {path = fmt.tprintf("%s/%s", relative, entry.name)}
		if os.is_directory(fmt.tprintf("%s/%s", root, path)) {
			if !native_extension_collect_files(root, path, depth + 1, files) {return false}
			continue
		}
		if len(files) >= NATIVE_EXTENSION_MAX_FILES {return false}
		append(files, path)
	}
	return true
}

native_extension_hash_file :: proc(ctx: ^sha2.Context_256, path: string) -> bool {
	file, open_error := os.open(path)
	if open_error != nil {return false}
	defer os.close(file)
	buffer := make([]u8, 1024 * 1024)
	defer delete(buffer)
	total: u64
	for {
		count, read_error := os.read(file, buffer)
		if count > 0 {
			sha2.update(ctx, buffer[:count])
			total += u64(count)
		}
		if read_error == .EOF || (read_error == nil && count == 0) {break}
		if read_error != nil {return false}
	}
	size := transmute([8]u8)u64le(total)
	sha2.update(ctx, size[:])
	return true
}

native_extension_fingerprint :: proc(path: string) -> (string, bool) {
	ctx: sha2.Context_256
	sha2.init_256(&ctx)
	if os.is_directory(path) {
		files := make([dynamic]string, context.temp_allocator)
		if !native_extension_collect_files(path, "", 0, &files) {return "", false}
		slice.sort(files[:])
		for file in files {
			size := transmute([8]u8)u64le(len(file))
			sha2.update(&ctx, size[:])
			sha2.update(&ctx, transmute([]u8)file)
			if !native_extension_hash_file(&ctx, fmt.tprintf("%s/%s", path, file)) {
				return "", false
			}
		}
	} else if !native_extension_hash_file(&ctx, path) {
		return "", false
	}
	digest: [sha2.DIGEST_SIZE_256]u8
	sha2.final(&ctx, digest[:])
	encoded, encode_error := hex.encode(digest[:], context.temp_allocator)
	if encode_error != nil {return "", false}
	kind := "directory" if os.is_directory(path) else "archive"
	return fmt.aprintf("%s-sha256:%s", kind, string(encoded)), true
}

native_extension_read_object :: proc(path: string) -> json.Object {
	empty := make(json.Object, context.temp_allocator)
	data, read_error := os.read_entire_file(path, context.temp_allocator)
	if read_error != nil {return empty}
	value, parse_error := json.parse_string(
		string(data),
		parse_integers = true,
		allocator = context.temp_allocator,
	)
	if parse_error != nil {return empty}
	object, is_object := value.(json.Object)
	return object if is_object else empty
}

native_extension_write_object :: proc(path: string, object: json.Object) -> bool {
	encoded, marshal_error := json.marshal(
		json.Value(object),
		{spec = .JSON, pretty = true, sort_maps_by_key = true},
		context.temp_allocator,
	)
	if marshal_error != nil {return false}
	pending := fmt.tprintf("%s.pending-%d", path, os.get_pid())
	if os.write_entire_file(pending, encoded) != nil || os.rename(pending, path) != nil {
		_ = os.remove(pending)
		return false
	}
	return true
}

native_extension_approvals_path :: proc() -> (string, bool) {
	settings_path, path_ok := native_plugin_user_settings_path()
	if !path_ok {return "", false}
	defer delete(settings_path)
	root := strings.trim_suffix(settings_path, NATIVE_PLUGIN_USER_SETTINGS_FILE)
	return fmt.aprintf("%s%s", root, NATIVE_EXTENSION_APPROVALS_FILE), true
}

native_extension_approval :: proc(
	project_path, id: string,
) -> (
	approval: Native_Extension_Approval,
	found: bool,
) {
	path, path_ok := native_extension_approvals_path()
	if !path_ok {return}
	defer delete(path)
	projects := native_extension_read_object(path)["projects"].(json.Object) or_return
	project := projects[project_path].(json.Object) or_return
	entry := project[id].(json.Object) or_return
	approval.fingerprint = native_plugin_json_string(entry["fingerprint"])
	approval.version = native_plugin_json_string(entry["version"])
	approval.execution = native_plugin_json_string(entry["execution"])
	if values, is_array := entry["capabilities"].(json.Array); is_array {
		capabilities := make([dynamic]string, context.temp_allocator)
		for value in values {append(&capabilities, native_plugin_json_string(value))}
		approval.capabilities = capabilities[:]
	}
	return approval, approval.fingerprint != ""
}

native_extension_set_approval :: proc(
	project_path: string,
	manifest: Native_Plugin_Manifest,
	fingerprint: string,
) -> bool {
	path, path_ok := native_extension_approvals_path()
	if !path_ok {return false}
	defer delete(path)
	context.allocator = context.temp_allocator
	root := native_extension_read_object(path)
	projects, projects_ok := root["projects"].(json.Object)
	if !projects_ok {projects = make(json.Object)}
	project, project_ok := projects[project_path].(json.Object)
	if !project_ok {project = make(json.Object)}
	capabilities := make(json.Array)
	for capability in manifest.capabilities {append(&capabilities, json.String(capability))}
	entry := make(json.Object)
	entry["fingerprint"] = json.String(fingerprint)
	entry["version"] = json.String(manifest.version)
	entry["execution"] = json.String(manifest.execution)
	entry["capabilities"] = capabilities
	project[manifest.id] = entry
	projects[project_path] = project
	root["schemaVersion"] = json.Integer(1)
	root["projects"] = projects
	return native_extension_write_object(path, root)
}

native_extension_forget_approvals :: proc(id: string, project_path := "") -> bool {
	path, path_ok := native_extension_approvals_path()
	if !path_ok {return false}
	defer delete(path)
	context.allocator = context.temp_allocator
	root := native_extension_read_object(path)
	projects, projects_ok := root["projects"].(json.Object)
	if !projects_ok {return true}
	changed := false
	for key, &value in projects {
		if project_path != "" && key != project_path {continue}
		project, is_object := value.(json.Object)
		if !is_object || id not_in project {continue}
		delete_key(&project, id)
		value = project
		changed = true
	}
	if !changed {return true}
	root["projects"] = projects
	return native_extension_write_object(path, root)
}

native_extension_project_packages :: proc(project_path: string) -> json.Object {
	path, path_ok := native_plugin_project_settings_path(project_path, false)
	if !path_ok {return nil}
	defer delete(path)
	packages, _ := native_extension_read_object(path)["packages"].(json.Object)
	return packages
}

native_extension_set_state :: proc(
	extension: ^Native_Project_Extension,
	state: Native_Extension_State,
	message := "",
) {
	replacement := strings.clone(message)
	delete(extension.message)
	extension.state = state
	extension.message = replacement
}

native_extension_check :: proc(
	project_path, id: string,
) -> (
	package_path: string,
	state: Native_Extension_State,
	message: string,
) {
	resolved_path, resolved, resolve_error := native_plugin_resolve_installed(id)
	defer delete(resolve_error)
	if !resolved {
		return "", .Not_Installed, "This extension is not installed on this computer."
	}
	defer delete(resolved_path)
	package_path = strings.clone(resolved_path, context.temp_allocator)
	manifest, manifest_ok, manifest_error := native_plugin_package_manifest(package_path)
	defer delete(manifest_error)
	if !manifest_ok {
		return package_path, .Unavailable, strings.clone(manifest_error, context.temp_allocator)
	}
	defer native_plugin_manifest_destroy(&manifest)
	warning := native_plugin_archive_warning(package_path, manifest)
	defer delete(warning)
	if warning != "" {
		return package_path, .Unavailable, strings.clone(warning, context.temp_allocator)
	}
	fingerprint, fingerprint_ok := native_extension_fingerprint(package_path)
	defer delete(fingerprint)
	if !fingerprint_ok {
		return package_path, .Unavailable, "The extension's files could not be read."
	}
	approval, approved := native_extension_approval(project_path, id)
	if !approved {
		return package_path,
			.Needs_Approval,
			"You haven't approved this extension for this project on this computer."
	}
	if approval.fingerprint != fingerprint {
		return package_path,
			.Needs_Approval,
			"The extension's files changed since you approved it."
	}
	return package_path, .Loaded, ""
}

native_extension_start :: proc(service: ^NativePluginLoader, project_path, id: string) {
	index := native_extension_find(service, id)
	if index < 0 {return}
	extension := &service.project_extensions[index]
	if native_plugin_loader_find(service, id) >= 0 {
		native_extension_set_state(extension, .Loaded)
		return
	}
	if service.safe_mode {
		native_extension_set_state(
			extension,
			.Skipped,
			"This project was opened without native extensions.",
		)
		return
	}
	package_path, state, message := native_extension_check(project_path, id)
	if state != .Loaded {
		native_extension_set_state(extension, state, message)
		return
	}
	loaded, load_error := native_plugin_loader_load(service, package_path)
	defer delete(load_error)
	if !loaded {
		native_extension_set_state(extension, .Failed, load_error)
		return
	}
	native_extension_set_state(extension, .Loaded)
}

native_extension_track :: proc(service: ^NativePluginLoader, id, package_reference: string) {
	if native_extension_find(service, id) >= 0 {return}
	append(
		&service.project_extensions,
		Native_Project_Extension {
			id = strings.clone(id),
			state = .Not_Installed,
			package_reference = strings.clone(package_reference),
		},
	)
}

NativePluginLoader_Apply_Project :: proc(
	registry: ^Registry,
	project_path: string,
) -> (
	bool,
	string,
) {
	if registry == nil || (project_path != "" && !os.is_directory(project_path)) {
		return false, native_plugin_owned_error("the requested project folder is unavailable")
	}
	object := Ensure_Service(registry, "NativePluginLoader")
	if object == nil {
		return false, native_plugin_owned_error("NativePluginLoader service is unavailable")
	}
	service := cast(^NativePluginLoader)object
	for index := len(service.plugins) - 1; index >= 0 && !service.keep_loaded; index -= 1 {
		if !native_plugin_loader_unload_at(service, index) {
			return false, native_plugin_owned_error(
				"a previously loaded native extension could not be unloaded",
			)
		}
	}
	native_extension_clear_status(service)

	ids, settings_ok := native_plugin_project_enabled_ids(project_path)
	defer {
		for id in ids {delete(id)}
		delete(ids)
	}
	if !settings_ok {
		service.project_settings_error = strings.clone(
			"This project's .kinemium/native-extensions.json is damaged or unreadable, so no native extensions were loaded.",
		)
		fmt.eprintf("[Project] %s\n", service.project_settings_error)
		return true, ""
	}
	packages := native_extension_project_packages(project_path)
	for id in ids {
		native_extension_track(service, id, native_plugin_json_string(packages[id]))
		native_extension_start(service, project_path, id)
		extension := service.project_extensions[len(service.project_extensions) - 1]
		if extension.state != .Loaded {
			fmt.eprintf(
				"[Project] native extension %s was not loaded: %s\n",
				id,
				extension.message,
			)
		}
	}
	return true, ""
}

Project_Save_Block :: proc(registry: ^Registry) -> string {
	if registry == nil || len(registry.missing_map_classes) == 0 {return ""}
	descriptor := Find_Service(registry, "NativePluginLoader")
	if descriptor == nil || descriptor.object == nil {return ""}
	service := cast(^NativePluginLoader)descriptor.object
	blocked := service.project_settings_error != ""
	for extension in service.project_extensions {
		if native_plugin_loader_find(service, extension.id) < 0 {blocked = true}
	}
	for class_name in registry.missing_map_classes {
		if classes.Find_Class(registry.classes, class_name) != nil {blocked = true}
	}
	if !blocked {return ""}
	return "Saving is paused because this map has objects from a native extension that isn't loaded. Saving now would turn them into Folders."
}

native_extension_active_project :: proc(service: ^NativePluginLoader) -> ^ProjectService {
	descriptor := Find_Service(service.service.data_model.registry, "Project")
	if descriptor == nil || descriptor.object == nil {return nil}
	return cast(^ProjectService)descriptor.object
}

native_extension_restore_objects :: proc(service: ^NativePluginLoader, L: ^vm.State) -> string {
	registry := service.service.data_model.registry
	for class_name in registry.missing_map_classes {
		if classes.Find_Class(registry.classes, class_name) == nil {continue}
		if !project_reload_map(native_extension_active_project(service), L) {
			return "The extension loaded, but the map could not be reloaded. Reopen the project to bring back its objects."
		}
		return ""
	}
	return ""
}

native_extension_approve :: proc(project_path, id, expected: string) -> string {
	package_path, resolved, resolve_error := native_plugin_resolve_installed(id)
	defer delete(resolve_error)
	if !resolved {return "This extension is not installed on this computer."}
	defer delete(package_path)
	manifest, manifest_ok, manifest_error := native_plugin_package_manifest(package_path)
	defer delete(manifest_error)
	if !manifest_ok {return "This extension's extension.json is not valid."}
	defer native_plugin_manifest_destroy(&manifest)
	fingerprint, fingerprint_ok := native_extension_fingerprint(package_path)
	defer delete(fingerprint)
	if !fingerprint_ok {return "The extension's files could not be read."}
	if expected != "" && expected != fingerprint {
		return "The extension's files changed while you were reviewing it. Review it again."
	}
	if !native_extension_set_approval(project_path, manifest, fingerprint) {
		return "Your approval could not be saved."
	}
	return ""
}

native_extension_run :: proc(
	service: ^NativePluginLoader,
	L: ^vm.State,
	project_path, id: string,
) -> string {
	index := native_extension_find(service, id)
	if index < 0 {return "This project doesn't use that extension."}
	native_extension_start(service, project_path, id)
	extension := service.project_extensions[index]
	if extension.state != .Loaded {
		return strings.clone(extension.message, context.temp_allocator)
	}
	return native_extension_restore_objects(service, L)
}

native_extension_set_project_enabled :: proc(
	service: ^NativePluginLoader,
	L: ^vm.State,
	id: string,
	enabled: bool,
	fingerprint: string,
) -> string {
	project_path := native_plugin_active_project_path(service.service.data_model.registry)
	if project_path == "" {return "Open a project before changing its native extensions."}
	defer delete(project_path)
	ids, ids_ok := native_plugin_project_enabled_ids(project_path)
	defer {
		for existing in ids {delete(existing)}
		delete(ids)
	}
	if !ids_ok {return "This project's native extension settings could not be read."}
	present := native_plugin_project_id_contains(ids[:], id)

	if enabled {
		if message := native_extension_approve(project_path, id, fingerprint);
		   message != "" {return message}
		if !present {
			append(&ids, strings.clone(id))
			if !native_plugin_project_save_enabled_ids(project_path, ids[:], id) {
				return "This project's native extension settings could not be saved."
			}
		}
		native_extension_track(
			service,
			id,
			native_plugin_json_string(native_extension_project_packages(project_path)[id]),
		)
		message := native_extension_run(service, L, project_path, id)
		if present || native_plugin_loader_find(service, id) >= 0 || service.safe_mode {
			return "" if service.safe_mode else message
		}
		_ = native_extension_remove_from_project(service, project_path, id)
		return message
	}
	if !present {return ""}
	return native_extension_remove_from_project(service, project_path, id)
}

native_extension_disable :: proc(project_path, id: string) -> string {
	ids, ids_ok := native_plugin_project_enabled_ids(project_path)
	defer {
		for existing in ids {delete(existing)}
		delete(ids)
	}
	if !ids_ok {return "This project's native extension settings could not be read."}
	for existing, index in ids {
		if existing == id {
			delete(existing)
			ordered_remove(&ids, index)
			break
		}
	}
	if !native_plugin_project_save_enabled_ids(project_path, ids[:]) {
		return "This project's native extension settings could not be saved."
	}
	_ = native_extension_forget_approvals(id, project_path)
	return ""
}

native_extension_remove_from_project :: proc(
	service: ^NativePluginLoader,
	project_path, id: string,
) -> string {
	loaded := native_plugin_loader_find(service, id)
	if loaded >= 0 && !native_plugin_loader_unload_at(service, loaded) {
		return "The extension could not be unloaded."
	}
	if message := native_extension_disable(project_path, id); message != "" {return message}
	if index := native_extension_find(service, id); index >= 0 {
		native_extension_destroy(&service.project_extensions[index])
		ordered_remove(&service.project_extensions, index)
	}
	return ""
}

native_extension_installed_paths :: proc(root, id: string) -> [dynamic]string {
	paths := make([dynamic]string, context.temp_allocator)
	entries, read_error := os.read_directory_by_path(root, -1, context.allocator)
	if read_error != nil {return paths}
	defer os.file_info_slice_delete(entries, context.allocator)
	for entry in entries {
		path := fmt.tprintf("%s/%s", root, entry.name)
		if !os.is_directory(path) && !strings.has_suffix(entry.name, ".zip") {continue}
		manifest, valid, manifest_error := native_plugin_package_manifest(path)
		delete(manifest_error)
		if !valid {continue}
		if manifest.id == id {append(&paths, path)}
		native_plugin_manifest_destroy(&manifest)
	}
	return paths
}

native_extension_downloaded_paths :: proc(id: string) -> [dynamic]string {
	paths := make([dynamic]string, context.temp_allocator)
	root, root_ok := packages_downloads_root()
	if !root_ok {return paths}
	defer delete(root)
	namespaces, namespaces_error := os.read_directory_by_path(root, -1, context.temp_allocator)
	if namespaces_error != nil {return paths}
	for namespace in namespaces {
		if namespace.type != .Directory {continue}
		names, names_error := os.read_directory_by_path(
			namespace.fullpath,
			-1,
			context.temp_allocator,
		)
		if names_error != nil {continue}
		for name in names {
			if name.type != .Directory {continue}
			versions, versions_error := os.read_directory_by_path(
				name.fullpath,
				-1,
				context.temp_allocator,
			)
			if versions_error != nil {continue}
			for version in versions {
				if version.type != .Directory {continue}
				archive := fmt.tprintf(
					"%s/%s/%s",
					version.fullpath,
					PACKAGES_METADATA_DIR,
					PACKAGES_ARCHIVE_FILE,
				)
				if !os.is_file(archive) {continue}
				manifest, valid, manifest_error := native_plugin_archive_manifest(archive)
				delete(manifest_error)
				if !valid {continue}
				if manifest.id == id {append(&paths, version.fullpath)}
				native_plugin_manifest_destroy(&manifest)
			}
		}
	}
	return paths
}

native_extension_uninstall :: proc(service: ^NativePluginLoader, id: string) -> string {
	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return "The extensions folder is unavailable."}
	defer delete(root)
	if len(native_extension_installed_paths(root, id)) == 0 {return "This extension is not installed."}

	project_path := native_plugin_active_project_path(service.service.data_model.registry)
	defer delete(project_path)
	if project_path != "" {
		ids, ids_ok := native_plugin_project_enabled_ids(project_path)
		used := ids_ok && native_plugin_project_id_contains(ids[:], id)
		for existing in ids {delete(existing)}
		delete(ids)
		if used {
			if message := native_extension_remove_from_project(service, project_path, id);
			   message != "" {return message}
		}
	}
	if index := native_plugin_loader_find(service, id);
	   index >= 0 && !native_plugin_loader_unload_at(service, index) {
		return "The extension could not be unloaded."
	}
	return native_extension_uninstall_files(id)
}

native_extension_uninstall_files :: proc(id: string) -> string {
	component, component_ok := packages_safe_component(id)
	if !component_ok {return "The extension ID is not valid."}
	defer delete(component)
	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return "The extensions folder is unavailable."}
	defer delete(root)
	installed := native_extension_installed_paths(root, id)
	if len(installed) == 0 {return "This extension is not installed."}
	downloaded := native_extension_downloaded_paths(id)

	staging, staging_error := os.make_directory_temp(root, ".uninstalled-*", context.temp_allocator)
	if staging_error != nil {return "The extension's files could not be removed."}
	sources := make([dynamic]string, context.temp_allocator)
	append(&sources, ..downloaded[:])
	append(&sources, ..installed[:])
	for source, index in sources {
		if os.rename(source, fmt.tprintf("%s/%d", staging, index)) == nil {continue}
		for restored := index - 1; restored >= 0; restored -= 1 {
			_ = os.rename(fmt.tprintf("%s/%d", staging, restored), sources[restored])
		}
		_ = os.remove(staging)
		return "The extension's files could not be removed. Close other editor windows that are using it and try again."
	}
	for _, index in sources {
		path := fmt.tprintf("%s/%d", staging, index)
		if os.remove(path) != nil {_ = os.remove_all(path)}
	}
	_ = os.remove(staging)
	for path in downloaded {
		if separator := strings.last_index_any(path, "/\\"); separator > 0 {
			_ = os.remove(path[:separator])
		}
	}

	if cache, cache_ok := native_plugin_cache_directory(); cache_ok {
		_ = os.remove_all(fmt.tprintf("%s/%s", cache, component))
		delete(cache)
	}
	if settings_path, settings_ok := native_plugin_user_settings_path(); settings_ok {
		settings := native_extension_read_object(settings_path)
		if id in settings {
			delete_key(&settings, id)
			_ = native_extension_write_object(settings_path, settings)
		}
		delete(settings_path)
	}
	if !native_extension_forget_approvals(id) {
		return "The extension was uninstalled, but your saved approvals for it could not be removed."
	}
	return ""
}

native_extension_read_package :: proc(path: string) -> (Native_Plugin_Manifest, string) {
	if len(path) > 4096 || !strings.equal_fold(filepath.ext(path), ".zip") {
		return {}, "Choose an extension ZIP file."
	}
	if !os.is_file(path) {return {}, "The file could not be found."}
	manifest, valid, manifest_error := native_plugin_archive_manifest(path)
	defer delete(manifest_error)
	if !valid {return {}, strings.clone(manifest_error, context.temp_allocator)}
	warning := native_plugin_archive_warning(path, manifest)
	defer delete(warning)
	if warning != "" {
		native_plugin_manifest_destroy(&manifest)
		return {}, strings.clone(warning, context.temp_allocator)
	}
	return manifest, ""
}

native_extension_push_package :: proc(L: ^vm.State, path: string) -> string {
	manifest, message := native_extension_read_package(path)
	if message != "" {return message}
	defer native_plugin_manifest_destroy(&manifest)
	vm.NewTable(L, 0, 4)
	vm.PushString(L, manifest.id)
	vm.SetField(L, -2, "Id")
	vm.PushString(L, manifest.name)
	vm.SetField(L, -2, "Name")
	vm.PushString(L, manifest.version)
	vm.SetField(L, -2, "Version")
	installed_path, installed, resolve_error := native_plugin_resolve_installed(manifest.id)
	delete(resolve_error)
	if installed {
		defer delete(installed_path)
		current, valid, manifest_error := native_plugin_package_manifest(installed_path)
		delete(manifest_error)
		if valid {
			vm.PushString(L, current.version)
			vm.SetField(L, -2, "InstalledVersion")
			native_plugin_manifest_destroy(&current)
		}
	}
	return ""
}

native_extension_other_copy :: proc(id: string) -> string {
	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return "The extensions folder is unavailable."}
	defer delete(root)
	for installed in native_extension_installed_paths(root, id) {
		name := filepath.base(installed)
		if name != id && name != fmt.tprintf("%s.zip", id) {
			return fmt.tprintf(
				"Another copy of this extension is installed as %s. Uninstall it first.",
				name,
			)
		}
	}
	return ""
}

native_extension_import :: proc(
	service: ^NativePluginLoader,
	L: ^vm.State,
	path, expected_id: string,
) -> string {
	manifest, message := native_extension_read_package(path)
	if message != "" {return message}
	defer native_plugin_manifest_destroy(&manifest)
	id := manifest.id
	if id != expected_id {return "The file changed while you were importing it. Import it again."}

	if message = native_extension_other_copy(id); message != "" {return message}

	registry := service.service.data_model.registry
	project_path := native_plugin_active_project_path(registry)
	defer delete(project_path)
	if index := native_plugin_loader_find(service, id); index >= 0 {
		used := make([dynamic]string, context.temp_allocator)
		for class_name in service.plugins[index].classes {
			descriptor := classes.Find_Class(registry.classes, class_name)
			if descriptor != nil && len(descriptor.instances) > 0 {
				append(&used, strings.clone(class_name, context.temp_allocator))
			}
		}
		if len(used) > 0 &&
		   !project_save_to_file_impl(native_extension_active_project(service), L) {
			return "The map has objects from this extension and could not be saved, so nothing was changed."
		}
		if !native_plugin_loader_unload_at(service, index) {
			return "The running version could not be stopped. Restart Kinemium and try again."
		}
		for class_name in used {
			if !slice.contains(registry.missing_map_classes[:], class_name) {
				append(&registry.missing_map_classes, strings.clone(class_name))
			}
		}
	}

	installed, install_error := NativePluginLoader_Install_Archive(path)
	defer delete(install_error)
	if native_extension_find(service, id) >= 0 {
		_ = native_extension_run(service, L, project_path, id)
	}
	if !installed {return strings.clone(install_error, context.temp_allocator)}
	return ""
}

native_extension_push_strings :: proc(L: ^vm.State, values: []string, field: string) {
	vm.NewTable(L, len(values), 0)
	for value, index in values {
		vm.PushString(L, value)
		vm.RawSetIndex(L, -2, index + 1)
	}
	vm.SetField(L, -2, field)
}

native_extension_push_status :: proc(L: ^vm.State, service: ^NativePluginLoader) {
	registry := service.service.data_model.registry
	vm.NewTable(L, 0, 5)
	vm.PushBoolean(L, service.safe_mode)
	vm.SetField(L, -2, "SafeMode")
	vm.PushString(L, service.project_settings_error)
	vm.SetField(L, -2, "SettingsError")
	vm.PushString(L, Project_Save_Block(registry))
	vm.SetField(L, -2, "SaveBlock")
	native_extension_push_strings(L, registry.missing_map_classes[:], "MissingClasses")
	vm.NewTable(L, len(service.project_extensions), 0)
	for extension, index in service.project_extensions {
		state := extension.state
		if native_plugin_loader_find(service, extension.id) >= 0 {
			state = .Loaded
		} else if state == .Loaded {
			state = .Failed
		}
		vm.NewTable(L, 0, 4)
		vm.PushString(L, extension.id)
		vm.SetField(L, -2, "Id")
		vm.PushString(L, native_extension_state_name(state))
		vm.SetField(L, -2, "State")
		vm.PushString(L, extension.message)
		vm.SetField(L, -2, "Message")
		vm.PushString(L, extension.package_reference)
		vm.SetField(L, -2, "Package")
		vm.RawSetIndex(L, -2, index + 1)
	}
	vm.SetField(L, -2, "Extensions")
}

native_extension_push_review :: proc(
	L: ^vm.State,
	service: ^NativePluginLoader,
	id: string,
) -> string {
	package_path, resolved, resolve_error := native_plugin_resolve_installed(id)
	defer delete(resolve_error)
	if !resolved {return "This extension is not installed on this computer."}
	defer delete(package_path)
	manifest, manifest_ok, manifest_error := native_plugin_package_manifest(package_path)
	defer delete(manifest_error)
	if !manifest_ok {return "This extension's extension.json is not valid."}
	defer native_plugin_manifest_destroy(&manifest)
	fingerprint, fingerprint_ok := native_extension_fingerprint(package_path)
	defer delete(fingerprint)
	if !fingerprint_ok {return "The extension's files could not be read."}

	projects := make([dynamic]string, context.temp_allocator)
	if project_service := native_extension_active_project(service); project_service != nil {
		for project in project_service.projects {
			ids, ids_ok := native_plugin_project_enabled_ids(project.path)
			if ids_ok && native_plugin_project_id_contains(ids[:], id) {
				append(&projects, project.name)
			}
			for existing in ids {delete(existing)}
			delete(ids)
		}
	}

	vm.NewTable(L, 0, 10)
	vm.PushString(L, manifest.id)
	vm.SetField(L, -2, "Id")
	vm.PushString(L, manifest.name)
	vm.SetField(L, -2, "Name")
	vm.PushString(L, manifest.version)
	vm.SetField(L, -2, "Version")
	vm.PushString(L, manifest.author)
	vm.SetField(L, -2, "Author")
	vm.PushString(L, manifest.execution)
	vm.SetField(L, -2, "Execution")
	vm.PushString(L, fingerprint)
	vm.SetField(L, -2, "Fingerprint")
	native_extension_push_strings(L, manifest.capabilities[:], "Capabilities")
	native_extension_push_strings(L, manifest.classes[:], "Classes")
	native_extension_push_strings(L, projects[:], "Projects")
	project_path := native_plugin_active_project_path(service.service.data_model.registry)
	defer delete(project_path)
	if approval, approved := native_extension_approval(project_path, id); approved {
		vm.NewTable(L, 0, 4)
		vm.PushString(L, approval.version)
		vm.SetField(L, -2, "Version")
		vm.PushString(L, approval.execution)
		vm.SetField(L, -2, "Execution")
		vm.PushBoolean(L, approval.fingerprint == fingerprint)
		vm.SetField(L, -2, "Current")
		native_extension_push_strings(L, approval.capabilities, "Capabilities")
		vm.SetField(L, -2, "Previous")
	}
	return ""
}
