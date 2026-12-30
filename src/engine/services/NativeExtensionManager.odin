#+build !js
package services

import kineffi "../bindings"
import "core:crypto/sha2"
import "core:encoding/hex"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"

NATIVE_EXTENSION_SEARCH_LIMIT :: 100

Native_Extension_Marketplace :: struct {
	base:  string,
	token: string,
}

Native_Extension_Package :: struct {
	path:      string,
	folder:    string,
	digest:    string,
	namespace: string,
	name:      string,
	version:   string,
	manifest:  Native_Plugin_Manifest,
	market:    Native_Extension_Marketplace,
}

Native_Extension_Release :: struct {
	version: string,
	digest:  string,
	yanked:  bool,
}

native_extension_platforms :: proc(manifest: Native_Plugin_Manifest) -> []string {
	platforms := make([dynamic]string, context.temp_allocator)
	if manifest.windows_library != "" {append(&platforms, "windows")}
	if manifest.macos_library != "" {append(&platforms, "macos")}
	if manifest.linux_library != "" {append(&platforms, "linux")}
	return platforms[:]
}

native_extension_digest :: proc(data: []u8) -> string {
	ctx: sha2.Context_256
	sha2.init_256(&ctx)
	sha2.update(&ctx, data)
	digest: [sha2.DIGEST_SIZE_256]u8
	sha2.final(&ctx, digest[:])
	encoded, _ := hex.encode(digest[:], context.temp_allocator)
	return fmt.tprintf("sha256:%s", string(encoded))
}

native_extension_file_digest :: proc(path: string) -> string {
	data, read_error := os.read_entire_file(path, context.allocator)
	if read_error != nil {return ""}
	defer delete(data)
	return native_extension_digest(data)
}

native_extension_installed_digest :: proc(id: string) -> string {
	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return ""}
	defer delete(root)
	digest := ""
	for path in native_extension_installed_paths(root, id) {
		if os.is_directory(path) {continue}
		if digest != "" {return ""}
		digest = native_extension_file_digest(path)
	}
	return digest
}

native_extension_lock_installed :: proc(id: string) -> (json.Object, bool) {
	path, resolved, resolve_error := native_plugin_resolve_installed(id)
	defer delete(resolve_error)
	if !resolved {return nil, false}
	defer delete(path)
	manifest, valid, manifest_error := native_plugin_package_manifest(path)
	defer delete(manifest_error)
	if !valid {return nil, false}
	defer native_plugin_manifest_destroy(&manifest)
	lock := make(json.Object, context.temp_allocator)
	lock["version"] = json.String(strings.clone(manifest.version, context.temp_allocator))
	if digest := native_extension_installed_digest(id); digest != "" {
		lock["sha256"] = json.String(strings.trim_prefix(digest, "sha256:"))
	}
	return lock, true
}

native_extension_project_locks :: proc(project_path: string) -> json.Object {
	path, path_ok := native_plugin_project_settings_path(project_path, false)
	if !path_ok {return nil}
	defer delete(path)
	locks, _ := native_extension_read_object(path)["lock"].(json.Object)
	return locks
}

native_extension_project_lock :: proc(project_path, id: string) -> (version, digest: string) {
	lock, _ := native_extension_project_locks(project_path)[id].(json.Object)
	version = native_plugin_json_string(lock["version"])
	digest = native_plugin_json_string(lock["sha256"])
	if digest != "" {digest = fmt.tprintf("sha256:%s", strings.to_lower(digest, context.temp_allocator))}
	return
}

native_extension_enable :: proc(project_path, id, fingerprint: string) -> string {
	ids, ids_ok := native_plugin_project_enabled_ids(project_path)
	if !ids_ok {return "This project's native extension settings could not be read."}
	if message := native_extension_approve(project_path, id, fingerprint); message != "" {
		return message
	}
	if !native_plugin_project_id_contains(ids[:], id) {append(&ids, strings.clone(id))}
	if !native_plugin_project_save_enabled_ids(project_path, ids[:], id) {
		return "This project's native extension settings could not be saved."
	}
	return ""
}

native_extension_split_reference :: proc(
	reference: string,
) -> (
	namespace, name, version: string,
	ok: bool,
) {
	slash := strings.index_byte(reference, '/')
	if slash <= 0 {return}
	namespace = reference[:slash]
	name = reference[slash + 1:]
	if at := strings.last_index_byte(name, '@'); at >= 0 {
		version = name[at + 1:]
		name = name[:at]
		if version == "" {return}
	}
	for part in ([]string{namespace, name, version}) {
		if part == "" {continue}
		component, valid := packages_safe_component(part)
		delete(component)
		if !valid {return}
	}
	return namespace, name, version, name != ""
}

native_extension_version_parts :: proc(version: string) -> (parts: [4]int) {
	index := 0
	inside := false
	for character in version {
		if character >= '0' && character <= '9' {
			if parts[index] < 100_000_000 {
				parts[index] = parts[index] * 10 + int(character - '0')
			}
			inside = true
		} else if inside {
			inside = false
			index += 1
			if index == len(parts) {return}
		}
	}
	return
}

native_extension_version_newer :: proc(candidate, current: string) -> bool {
	if candidate == current {return false}
	left := native_extension_version_parts(candidate)
	right := native_extension_version_parts(current)
	for value, index in left {
		if value != right[index] {return value > right[index]}
	}
	candidate_early := strings.contains_rune(candidate, '-')
	current_early := strings.contains_rune(current, '-')
	if candidate_early != current_early {return !candidate_early}
	return candidate > current
}

native_extension_marketplace :: proc(server := "") -> (market: Native_Extension_Marketplace) {
	session := matrix_session_load()
	if server != "" {
		market.base = packages_normalize_marketplace_server(server)
	} else if session != nil {
		market.base = strings.clone(strings.trim_right(session.homeserver, "/"))
	} else {
		market.base = strings.clone(MATRIX_DEFAULT_HOMESERVER)
	}
	if session != nil && packages_same_server(session.homeserver, market.base) {
		market.token = strings.clone(session.access_token)
	}
	return
}

native_extension_request :: proc(
	market: Native_Extension_Marketplace,
	path: string,
	query: []string = nil,
) -> (
	json.Value,
	string,
) {
	options := kinemium_options_empty()
	options.query = kinemium_query(query)
	ok, data, body, meta := kinemium_public_call(market.base, market.token, "GET", path, options)
	if ok && data != nil {return data, ""}
	if meta.status == 404 {return nil, "The marketplace has no such package."}
	return nil, packages_failure_message(body, meta, context.temp_allocator)
}

native_extension_search :: proc(
	market: Native_Extension_Marketplace,
	text: string,
) -> (
	found: [dynamic]json.Object,
	message: string,
) {
	data: json.Value
	data, message = native_extension_request(
		market,
		"/marketplace",
		{"q", text, "limit", fmt.tprintf("%d", NATIVE_EXTENSION_SEARCH_LIMIT)},
	)
	if message != "" {return}
	for entry in matrix_json_array(matrix_json_get(matrix_json_object(data), "packages")) {
		object := matrix_json_object(entry)
		if object == nil {continue}
		if packages_json_array_has_native_plugin_tag(object["tags"]) ||
		   packages_json_is_native_plugin_type(object["itemType"]) {append(&found, object)}
	}
	return
}

native_extension_release :: proc(
	market: Native_Extension_Marketplace,
	namespace, name, version: string,
) -> (
	release: Native_Extension_Release,
	message: string,
) {
	data: json.Value
	data, message = native_extension_request(
		market,
		fmt.tprintf("/packages/%s/%s", kinemium_url_encode(namespace), kinemium_url_encode(name)),
	)
	if message != "" {return}
	object := matrix_json_object(data)
	release.version = version
	if release.version == "" {
		release.version = matrix_json_string(matrix_json_get(object, "latestVersion"))
	}
	if release.version == "" {return release, "The marketplace has no released version of it."}
	if component, valid := packages_safe_component(release.version); !valid {
		return release, "The marketplace sent an invalid version."
	} else {
		delete(component)
	}
	for entry in matrix_json_array(matrix_json_get(object, "versions")) {
		candidate := matrix_json_object(entry)
		if matrix_json_string(matrix_json_get(candidate, "version")) != release.version {continue}
		yanked, _ := matrix_json_get(candidate, "yanked").(json.Boolean)
		release.yanked = bool(yanked)
		digest := matrix_json_string(matrix_json_get(candidate, "digest"))
		digest = strings.to_lower(strings.trim_space(digest))
		if len(digest) == 64 {digest = strings.concatenate({"sha256:", digest})}
		if len(digest) == 71 && strings.has_prefix(digest, "sha256:") {release.digest = digest}
	}
	if release.digest == "" {
		release.digest, _ = packages_expected_sha256(
			market.base,
			market.token,
			namespace,
			name,
			release.version,
		)
	}
	return
}

native_extension_package_open :: proc(path: string) -> (opened: Native_Extension_Package, message: string) {
	opened.manifest, message = native_extension_read_package(path)
	if message != "" {return}
	opened.path = path
	opened.digest = native_extension_file_digest(path)
	if opened.digest == "" {message = "The file could not be read."}
	return
}

native_extension_package_close :: proc(opened: Native_Extension_Package) {
	if opened.folder != "" {_ = os.remove_all(opened.folder)}
}

native_extension_download :: proc(
	market: Native_Extension_Marketplace,
	namespace, name, version, expected: string,
	allow_unverified: bool,
) -> (
	opened: Native_Extension_Package,
	message: string,
) {
	release: Native_Extension_Release
	release, message = native_extension_release(market, namespace, name, version)
	if message != "" {return}
	if release.yanked && version == "" {
		return opened, fmt.tprintf("Its latest version, %s, was withdrawn by the publisher.", release.version)
	}
	if release.digest == "" && expected == "" && !allow_unverified {
		return opened, "The marketplace published no hash for it, so the download can't be checked. Add --allow-unverified to install it anyway."
	}
	options := kinemium_options_raw()
	ok, data, body, meta := kinemium_public_call(
		market.base,
		market.token,
		"GET",
		fmt.tprintf(
			"/packages/%s/%s/versions/%s/download",
			kinemium_url_encode(namespace),
			kinemium_url_encode(name),
			kinemium_url_encode(release.version),
		),
		options,
	)
	defer kinemium_call_destroy(data, body, meta)
	if !ok {return opened, packages_failure_message(body, meta, context.temp_allocator)}
	digest := native_extension_digest(transmute([]u8)body)
	if release.digest != "" && release.digest != digest {
		return opened, "The download doesn't match the hash the marketplace published, so it wasn't installed."
	}
	if expected != "" && expected != digest {
		return opened, "The download doesn't match the files this project recorded, so it wasn't installed."
	}
	folder, folder_error := os.make_directory_temp("", "kinemium-extension-*", context.allocator)
	if folder_error != nil {return opened, "Could not create a temporary folder."}
	path := fmt.aprintf("%s/package.zip", folder)
	if os.write_entire_file(path, body) != nil {
		_ = os.remove_all(folder)
		return opened, "Could not save the download."
	}
	opened, message = native_extension_package_open(path)
	opened.folder = folder
	opened.namespace, opened.name, opened.version = namespace, name, release.version
	opened.market = market
	if message != "" {native_extension_package_close(opened)}
	return
}

native_extension_package_install :: proc(opened: Native_Extension_Package) -> string {
	if message := native_extension_other_copy(opened.manifest.id); message != "" {return message}
	if native_extension_file_digest(opened.path) != opened.digest {
		return "The file changed while it was being installed. Try again."
	}
	if opened.namespace == "" {
		installed, message := NativePluginLoader_Install_Archive(opened.path)
		return "" if installed else message
	}
	data, read_error := os.read_entire_file(opened.path, context.allocator)
	if read_error != nil {return "The download could not be read."}
	defer delete(data)
	if !packages_store_downloaded(
		opened.market.base,
		opened.market.token,
		opened.namespace,
		opened.name,
		opened.version,
		string(data),
	) {return "The archive was downloaded but could not be installed."}
	return ""
}

native_extension_find_archive :: proc(folder, id, expected: string) -> (string, bool) {
	entries, read_error := os.read_directory_by_path(folder, -1, context.allocator)
	if read_error != nil {return "", false}
	mismatch := false
	for entry in entries {
		if !strings.has_suffix(entry.name, ".zip") || os.is_directory(entry.fullpath) {continue}
		archive, opened := kineffi.Zip_Open(entry.fullpath)
		if !opened {continue}
		_ = kineffi.Zip_Close(archive)
		manifest, valid, manifest_error := native_plugin_archive_manifest(entry.fullpath)
		delete(manifest_error)
		if !valid {continue}
		matches := manifest.id == id
		native_plugin_manifest_destroy(&manifest)
		if !matches {continue}
		if expected == "" || native_extension_file_digest(entry.fullpath) == expected {
			return entry.fullpath, false
		}
		mismatch = true
	}
	return "", mismatch
}

NativePluginLoader_Project_Problems :: proc(registry: ^Registry) -> []Native_Project_Extension {
	service := cast(^NativePluginLoader)Ensure_Service(registry, "NativePluginLoader")
	problems := make([dynamic]Native_Project_Extension, context.temp_allocator)
	if service == nil {return nil}
	for extension in service.project_extensions {
		if native_plugin_loader_find(service, extension.id) < 0 {append(&problems, extension)}
	}
	return problems[:]
}

NativePluginLoader_Settings_Error :: proc(registry: ^Registry) -> string {
	service := cast(^NativePluginLoader)Ensure_Service(registry, "NativePluginLoader")
	return "" if service == nil else service.project_settings_error
}
