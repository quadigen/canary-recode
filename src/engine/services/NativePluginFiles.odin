#+build !js
package services

import kineffi "../bindings"
import "core:encoding/json"
import "core:fmt"
import "core:hash/xxhash"
import "core:os"
import "core:path/filepath"
import "core:strings"

import fsutil "../fsutil"

NATIVE_PLUGIN_FILES_SUFFIX :: ".files"
NATIVE_PLUGIN_FILES_MARKER :: ".kinemium-extension-files"
NATIVE_PLUGIN_FILES_LINK :: ".kinemium-extension-files-path"
NATIVE_PLUGIN_MAX_FILE_ENTRIES :: 64

Native_Plugin_File :: struct {
	platform:    string,
	path:        string,
	editor_only: bool,
}

native_plugin_files_destroy :: proc(files: ^[dynamic]Native_Plugin_File) {
	for file in files {
		delete(file.platform)
		delete(file.path)
	}
	delete(files^)
	files^ = nil
}

native_plugin_parse_files :: proc(
	value: json.Value,
	files: ^[dynamic]Native_Plugin_File,
	editor_only: bool,
) -> string {
	platforms, is_object := value.(json.Object)
	if !is_object {return "files must be an object with a list of paths per platform"}
	for platform, paths_value in platforms {
		switch platform {
		case "all",
		     "windows",
		     "windows-x86_64",
		     "windows-arm64",
		     "macos",
		     "macos-x86_64",
		     "macos-arm64",
		     "linux",
		     "linux-x86_64",
		     "linux-arm64":
		case:
			return "files has an unknown platform; use all, windows, macos or linux, optionally followed by -x86_64 or -arm64"
		}
		paths, is_array := paths_value.(json.Array)
		if !is_array {return "every files entry must be a list of paths"}
		for path_value in paths {
			path := strings.trim_suffix(native_plugin_json_string(path_value), "/")
			if !native_plugin_safe_library_path(path, "") || path == NATIVE_PLUGIN_MANIFEST_FILE {
				return "files paths must be safe relative paths inside the package"
			}
			if len(files) >= NATIVE_PLUGIN_MAX_FILE_ENTRIES {
				return "files may contain at most 64 paths"
			}
			append(
				files,
				Native_Plugin_File{strings.clone(platform), strings.clone(path), editor_only},
			)
		}
	}
	return ""
}

native_plugin_file_covers :: proc(file: Native_Plugin_File, name: string) -> bool {
	return(
		name == file.path ||
		(strings.has_prefix(name, file.path) &&
				len(name) > len(file.path) &&
				name[len(file.path)] == '/') \
	)
}

native_plugin_files_include :: proc(
	files: []Native_Plugin_File,
	os_name, arch_name, name: string,
	exporting := false,
) -> bool {
	os_key := os_name == "darwin" ? "macos" : os_name
	for file in files {
		if !native_plugin_file_covers(file, name) || (exporting && file.editor_only) {continue}
		if file.platform == "all" || file.platform == os_key {return true}
		arch := strings.trim_prefix(file.platform, os_key)
		if len(arch) > 1 &&
		   len(arch) < len(file.platform) &&
		   arch[0] == '-' &&
		   Template_Normalize_Arch(arch[1:]) == Template_Normalize_Arch(arch_name) {return true}
	}
	return false
}

native_plugin_files_skip :: proc(name: string, data: rawptr) -> bool {
	files := (cast(^[dynamic]Native_Plugin_File)data)^
	for file in files {if native_plugin_file_covers(file, name) {return true}}
	return false
}

Native_Plugin_Files_Filter :: struct {
	files:     []Native_Plugin_File,
	os_name:   string,
	arch_name: string,
	exporting: bool,
}

native_plugin_files_skip_other :: proc(name: string, data: rawptr) -> bool {
	filter := cast(^Native_Plugin_Files_Filter)data
	return !native_plugin_files_include(
		filter.files,
		filter.os_name,
		filter.arch_name,
		name,
		filter.exporting,
	)
}

native_plugin_files_extract :: proc(
	archive: ^kineffi.Zip_Handle,
	destination: string,
	filter: ^Native_Plugin_Files_Filter,
) -> bool {
	if !kineffi.Zip_Extract_All(
		archive,
		destination,
		false,
		native_plugin_files_skip_other,
		filter,
	) {return false}
	marker, marker_err := filepath.join(
		[]string{destination, NATIVE_PLUGIN_FILES_MARKER},
		context.temp_allocator,
	)
	return marker_err == nil && os.write_entire_file(marker, []u8{}) == nil
}

native_plugin_files_prepare :: proc(
	archive_path: string,
	manifest: Native_Plugin_Manifest,
) -> (
	string,
	string,
) {
	archive, opened := kineffi.Zip_Open(archive_path)
	if !opened {return "", native_plugin_owned_error("could not open extension ZIP archive")}
	defer kineffi.Zip_Close(archive)
	host := Template_Host_Platform()
	filter := Native_Plugin_Files_Filter{manifest.files[:], host.os_name, host.arch_name, false}
	digest: u64 = 0
	found := false
	for index in 0 ..< kineffi.Zip_File_Count(archive) {
		name, crc, size, info_ok := kineffi.Zip_File_Info(archive, index)
		if !info_ok {return "", native_plugin_owned_error("could not read the extension's file list")}
		defer delete(name)
		if native_plugin_files_skip_other(name, &filter) {continue}
		found = true
		line := fmt.tprintf("%s:%d:%d", name, crc, size)
		digest = u64(xxhash.XXH64(transmute([]u8)line, xxhash.XXH64_hash(digest)))
	}
	if !found {
		return "", fmt.aprintf(
			"the extension package has no files for %s %s",
			host.os_name,
			host.arch_name,
		)
	}
	cache_root, cache_ok := native_plugin_cache_directory()
	if !cache_ok {
		return "", native_plugin_owned_error("could not create the native plugin cache directory")
	}
	defer delete(cache_root)
	parent, parent_err := filepath.join(
		[]string{cache_root, manifest.id, manifest.version},
		context.temp_allocator,
	)
	target, target_err := filepath.join(
		[]string{parent, fmt.tprintf("files-%016x", digest)},
		context.allocator,
	)
	if parent_err != nil || target_err != nil {
		return "", native_plugin_owned_error("could not construct the native plugin cache path")
	}
	if os.is_directory(target) {return target, ""}
	if err := fsutil.Make_Directory_All(parent); err != nil && !os.is_directory(parent) {
		delete(target)
		return "", native_plugin_owned_error("could not create the native plugin cache directory")
	}
	staging, staging_err := os.make_directory_temp(parent, "unpacking-*", context.allocator)
	if staging_err != nil {
		delete(target)
		return "", native_plugin_owned_error("could not create the native plugin cache directory")
	}
	defer delete(staging)
	defer if os.is_directory(staging) {_ = os.remove_all(staging)}
	if !native_plugin_files_extract(archive, staging, &filter) {
		delete(target)
		return "", native_plugin_owned_error("could not unpack the extension's files")
	}
	if os.rename(staging, target) != nil && !os.is_directory(target) {
		delete(target)
		return "", native_plugin_owned_error("could not store the extension's files")
	}
	return target, ""
}

native_plugin_files_stage_link :: proc(
	archive_path, package_dir: string,
	manifest: Native_Plugin_Manifest,
) -> bool {
	if len(manifest.files) == 0 {return true}
	files_path, problem := native_plugin_files_prepare(archive_path, manifest)
	if problem != "" {
		fmt.eprintf("[Playtest] %s: %s\n", manifest.id, problem)
		delete(problem)
		return false
	}
	defer delete(files_path)
	link, link_err := filepath.join(
		[]string{package_dir, NATIVE_PLUGIN_FILES_LINK},
		context.temp_allocator,
	)
	return link_err == nil && os.write_entire_file(link, transmute([]u8)files_path) == nil
}

native_plugin_files_locate :: proc(
	package_path: string,
	embedded: bool,
	manifest: Native_Plugin_Manifest,
) -> (
	string,
	string,
) {
	if len(manifest.files) == 0 {return "", ""}
	if embedded {
		exported := false
		for file in manifest.files {if !file.editor_only {exported = true}}
		if !exported {return "", ""}
		path, join_err := filepath.join(
			[]string{
				package_path,
				strings.concatenate(
					{manifest.id, NATIVE_PLUGIN_FILES_SUFFIX},
					context.temp_allocator,
				),
			},
			context.allocator,
		)
		if join_err == nil && os.is_directory(path) {return path, ""}
		message := fmt.aprintf(
			"the game's %s%s folder is missing",
			manifest.id,
			NATIVE_PLUGIN_FILES_SUFFIX,
		)
		delete(path)
		return "", message
	}
	if !os.is_directory(package_path) {return native_plugin_files_prepare(package_path, manifest)}
	link, link_err := filepath.join(
		[]string{package_path, NATIVE_PLUGIN_FILES_LINK},
		context.temp_allocator,
	)
	if link_err == nil && os.is_file(link) {
		bytes, read_err := os.read_entire_file(link, context.allocator)
		if read_err == nil && os.is_directory(string(bytes)) {return string(bytes), ""}
		delete(bytes)
		return "", native_plugin_owned_error("the extension's unpacked files are missing")
	}
	return strings.clone(package_path), ""
}

native_plugin_files_export :: proc(
	archive: ^kineffi.Zip_Handle,
	folder: string,
	platform: Target_Platform,
	manifest: Native_Plugin_Manifest,
) -> string {
	exported := false
	for file in manifest.files {if !file.editor_only {exported = true}}
	if !exported {return ""}
	name := strings.concatenate({manifest.id, NATIVE_PLUGIN_FILES_SUFFIX}, context.temp_allocator)
	destination, destination_err := filepath.join([]string{folder, name}, context.temp_allocator)
	marker, marker_err := filepath.join(
		[]string{destination, NATIVE_PLUGIN_FILES_MARKER},
		context.temp_allocator,
	)
	if destination_err != nil || marker_err != nil {
		return native_plugin_owned_error("could not construct the extension files output path")
	}
	if os.exists(destination) {
		if !os.is_file(marker) {
			return fmt.aprintf(
				"%s already exists and was not made by an export; move it or choose another folder",
				destination,
			)
		}
		if os.remove_all(destination) != nil {
			return fmt.aprintf("could not replace the previous %s", destination)
		}
	}
	filter := Native_Plugin_Files_Filter{manifest.files[:], platform.os_name, platform.arch_name, true}
	found := false
	for index in 0 ..< kineffi.Zip_File_Count(archive) {
		entry, _, _, info_ok := kineffi.Zip_File_Info(archive, index)
		if info_ok && !native_plugin_files_skip_other(entry, &filter) {found = true}
		delete(entry)
	}
	if !found {
		return fmt.aprintf(
			"native extension %s has no files for %s %s",
			manifest.id,
			platform.os_name,
			platform.arch_name,
		)
	}
	if !native_plugin_files_extract(archive, destination, &filter) {
		return fmt.aprintf("could not copy the files of native extension %s", manifest.id)
	}
	return ""
}

NativePluginLoader_Files_Path :: proc(registry: ^Registry, id: string) -> string {
	service := native_plugin_loader_service(registry)
	if service == nil {return ""}
	if service.active_plugin_id == id && service.starting_files_path != "" {
		return service.starting_files_path
	}
	for plugin in service.plugins {if plugin.id == id {return plugin.files_path}}
	return ""
}
