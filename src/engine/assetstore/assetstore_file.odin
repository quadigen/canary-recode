#+build !js

package assetstore

import json "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

Read_Asset_File :: proc(authored: string) -> ([]u8, bool) {
	if authored == "" {
		return nil, false
	}
	path := strip_file_scheme(authored)
	defer delete(path)


	file, open_err := os.open(path)
	if open_err != nil {return nil, false}
	defer os.close(file)
	status, stat_err := os.fstat(file, context.allocator)
	if stat_err != nil {return nil, false}
	defer os.file_info_delete(status, context.allocator)
	if status.type != .Regular || status.size < 0 || status.size > i64(MAX_ASSET_BYTES) {
		return nil, false
	}

	data := make([]u8, int(status.size))
	read := 0
	for read < len(data) {
		n, read_err := os.read(file, data[read:])
		if read_err != nil || n <= 0 {
			delete(data)
			return nil, false
		}
		read += n
	}

	probe: [1]u8
	n, read_err := os.read(file, probe[:])
	if n != 0 || (read_err != nil && read_err != .EOF) {
		delete(data)
		return nil, false
	}
	return data, true
}

resolve_project_path :: proc(uri: string) -> string {
	path, valid := Project_Asset_Path(uri)
	if project_root == "" || !valid {return ""}
	current := project_root
	pieces := path
	for piece in strings.split_iterator(&pieces, "/") {
		joined, join_err := filepath.join({current, piece}, context.temp_allocator)
		if join_err != nil {return ""}
		info, stat_err := os.lstat(joined, context.temp_allocator)
		if stat_err != nil {return ""}
		link := info.type == .Symlink
		os.file_info_delete(info, context.temp_allocator)
		if link {return ""}
		current = joined
	}
	return strings.clone(current)
}

gltf_dependency_relative_path :: proc(uri: string) -> (string, bool) {
	if uri == "" ||
	   strings.has_prefix(uri, "/") ||
	   strings.has_prefix(uri, "\\") ||
	   strings.contains_any(uri, "\\:\x00?#") ||
	   strings.contains(uri, "://") ||
	   strings.has_prefix(uri, "data:") {
		return "", false
	}
	pieces := uri
	for piece in strings.split_iterator(&pieces, "/") {
		if piece == "" || piece == "." || piece == ".." {return "", false}
	}
	return strings.clone(uri), true
}

Gltf_Sidecar_Key :: proc(id, uri: string) -> string {
	if !Id_Is_Valid(id) {return ""}
	safe_uri, safe := gltf_dependency_relative_path(uri)
	if !safe {return ""}
	defer delete(safe_uri)
	return owned_tprintf("%s%s/%s", GLTF_SIDECAR_SCHEME, id, safe_uri)
}

Gltf_External_Uris :: proc(data: []u8) -> [dynamic]string {
	result: [dynamic]string
	value, parse_err := json.parse_string(string(data), allocator = context.allocator)
	if parse_err != nil {return result}
	defer json.destroy_value(value)
	root, root_ok := value.(json.Object)
	if !root_ok {return result}

	for field in ([]string{"buffers", "images"}) {
		raw, exists := root[field]
		if !exists {continue}
		entries, array_ok := raw.(json.Array)
		if !array_ok {continue}
		for entry in entries {
			object, object_ok := entry.(json.Object)
			if !object_ok {continue}
			raw_uri, has_uri := object["uri"]
			if !has_uri {continue}
			string_uri, string_ok := raw_uri.(json.String)
			if !string_ok {continue}
			uri, safe := gltf_dependency_relative_path(string(string_uri))
			if !safe {continue}
			duplicate := false
			for existing in result {
				if existing == uri {duplicate = true; break}
			}
			if duplicate {
				delete(uri)
			} else {
				append(&result, uri)
			}
		}
	}
	return result
}

model_needs_folder :: proc(entry: ^Asset) -> bool {
	extension := extension_of(entry.path)
	defer delete(extension)
	return extension == "gltf" || len(find_companions(entry)) > 0
}

materialize_model :: proc(
	id: string,
	entry: ^Asset,
	directory, extension: string,
) -> (
	string,
	bool,
) {
	asset_dir, dir_err := filepath.join([]string{directory, id}, context.allocator)
	if dir_err != nil {return "", false}
	defer delete(asset_dir)
	if !make_directories(asset_dir) {return "", false}

	file_name := owned_tprintf("%s.%s", id, extension)
	defer delete(file_name)
	path, path_err := filepath.join([]string{asset_dir, file_name}, context.allocator)
	if path_err != nil {return "", false}
	if !cached_file_matches(path, entry.bytes) &&
	   !write_cache_atomically(asset_dir, path, entry.bytes) {
		delete(path)
		return "", false
	}

	uris: [dynamic]string
	if extension == "gltf" {
		uris = Gltf_External_Uris(entry.bytes)
	} else {
		for name in find_companions(entry) {append(&uris, strings.clone(name))}
	}
	defer {
		for uri in uris {delete(uri)}
		delete(uris)
	}
	if len(uris) > 0 {
		source_path := ""
		source_dir := ""
		if entry.path != "" && !strings.has_prefix(entry.path, KINE_ASSET_SCHEME) {
			// The bundled copy of a project file is this very asset. Resolving it
			// through the store again would never end.
			if strings.has_prefix(entry.path, PROJECT_ASSET_SCHEME) {
				source_path = resolve_project_path(entry.path)
			} else {
				source_path = strip_file_scheme(entry.path)
			}
			if source_path != "" {
				source_dir = filepath.dir(source_path)
			}
		}
		defer delete(source_path)

		for uri in uris {
			destination_sidecar, destination_join_err := filepath.join(
				[]string{asset_dir, uri},
				context.temp_allocator,
			)
			if destination_join_err != nil {continue}
			destination_dir := filepath.dir(destination_sidecar)
			if !make_directories(destination_dir) {continue}

			// Prefer serialized GLTF-relative Path_File assets. They work even
			// when the source path is a kineasset URI or belongs to another host.
			sidecar_key := Gltf_Sidecar_Key(id, uri)
			sidecar_asset, found := Find_Path_File(sidecar_key)
			delete(sidecar_key)
			if !found {
				sidecar_asset, found = Find_Project_Sibling(entry.path, uri)
			}
			if found {
				cached_sidecar, extracted := Materialize(sidecar_asset.id)
				if extracted {
					_ = os.copy_file(destination_sidecar, cached_sidecar)
					delete(cached_sidecar)
				}
				continue
			}

			if source_dir == "" {continue}
			source_sidecar, source_join_err := filepath.join(
				[]string{source_dir, uri},
				context.temp_allocator,
			)
			if source_join_err != nil {continue}
			if source_data, exists := Read_Asset_File(source_sidecar); exists {
				if !cached_file_matches(destination_sidecar, source_data) {
					_ = write_cache_atomically(destination_dir, destination_sidecar, source_data)
				}
				delete(source_data)
				continue
			}

			// Keep compatibility with older path-keyed asset tables.
			sidecar_asset, found = Find_Path_File(source_sidecar)
			if found {
				cached_sidecar, extracted := Materialize(sidecar_asset.id)
				if extracted {
					_ = os.copy_file(destination_sidecar, cached_sidecar)
					delete(cached_sidecar)
				}
			}
		}
	}

	delete(entry.cached)
	entry.cached = strings.clone(path)
	result := strings.clone(path)
	delete(path)
	return result, true
}

Materialize :: proc(id: string) -> (string, bool) {
	entry, found := Find(id)
	if !found {
		return "", false
	}
	asset_extension := extension_of(entry.path)
	defer delete(asset_extension)
	if model_needs_folder(entry) {
		directory := cache_directory()
		if directory == "" || !make_directories(directory) {
			return "", false
		}
		return materialize_model(id, entry, directory, asset_extension)
	}
	if len(entry.cached) > 0 {
		if cached_file_matches(entry.cached, entry.bytes) {
			return strings.clone(entry.cached), true
		}
		delete(entry.cached)
		entry.cached = ""
	}
	if len(entry.bytes) == 0 && entry.kind != .Path_File {
		return "", false
	}

	directory := cache_directory()
	if directory == "" || !make_directories(directory) {
		return "", false
	}

	if !Id_Is_Valid(id) {
		return "", false
	}
	extension := extension_of(entry.path)
	defer delete(extension)

	name: string
	if extension == "" {
		name = strings.clone(id)
	} else {
		name = owned_tprintf("%s.%s", id, extension)
	}
	defer delete(name)
	path, join_err := filepath.join([]string{directory, name}, context.temp_allocator)
	if join_err != nil {
		return "", false
	}

	if !cached_file_matches(path, entry.bytes) {
		if !write_cache_atomically(directory, path, entry.bytes) {
			return "", false
		}
	}

	entry.cached = strings.clone(path)
	return strings.clone(path), true
}


cached_file_matches :: proc(path: string, expected: []u8) -> bool {
	info, stat_err := os.lstat(path, context.temp_allocator)
	if stat_err != nil {return false}
	defer os.file_info_delete(info, context.temp_allocator)
	if info.type != .Regular || info.size != i64(len(expected)) {return false}

	file, open_err := os.open(path)
	if open_err != nil {return false}
	defer os.close(file)
	opened, opened_err := os.fstat(file, context.temp_allocator)
	if opened_err != nil {return false}
	defer os.file_info_delete(opened, context.temp_allocator)
	if opened.type != .Regular || opened.size != i64(len(expected)) {return false}

	if info.inode != 0 &&
	   opened.inode != 0 &&
	   (info.inode != opened.inode || info.device != opened.device) {return false}

	buffer: [64 * 1024]u8
	offset := 0
	for offset < len(expected) {
		chunk := min(len(buffer), len(expected) - offset)
		n, read_err := os.read(file, buffer[:chunk])
		if read_err != nil || n <= 0 || !bytes_equal(buffer[:n], expected[offset:offset + n]) {
			return false
		}
		offset += n
	}

	probe: [1]u8
	n, read_err := os.read(file, probe[:])
	return n == 0 && (read_err == nil || read_err == .EOF)
}


write_cache_atomically :: proc(directory, destination: string, data: []u8) -> bool {
	file, create_err := os.create_temp_file(directory, "asset-*.tmp")
	if create_err != nil {return false}
	temporary := strings.clone(os.name(file))
	defer delete(temporary)
	defer os.remove(temporary)
	_ = os.fchmod(file, os.perm(0o600))

	written := 0
	for written < len(data) {
		n, write_err := os.write(file, data[written:])
		if write_err != nil || n <= 0 {
			os.close(file)
			return false
		}
		written += n
	}
	if os.close(file) != nil {return false}
	if os.rename(temporary, destination) != nil {


		if os.remove(destination) != nil || os.rename(temporary, destination) != nil {
			return false
		}
	}
	return true
}

Purge_Cache :: proc() -> bool {
	directory := cache_directory()
	if directory == "" {
		return true
	}
	if !os.exists(directory) {
		return true
	}
	return os.remove_all(directory) == nil
}

cache_directory :: proc(allocator := context.temp_allocator) -> string {
	root, root_err := os.user_cache_dir(context.allocator)
	if root_err != nil {
		return ""
	}
	defer delete(root)

	directory, join_err := filepath.join([]string{root, ASSET_CACHE_SUBDIR}, allocator)
	if join_err != nil {
		return ""
	}
	return directory
}

make_directories :: proc(path: string) -> bool {
	if path == "" {
		return false
	}
	if os.exists(path) {
		info, stat_err := os.lstat(path, context.temp_allocator)
		if stat_err != nil {return false}
		defer os.file_info_delete(info, context.temp_allocator)
		return info.type == .Directory
	}
	parent := filepath.dir(path)
	if parent != path && parent != "" && !make_directories(parent) {
		return false
	}
	if os.make_directory(path) == nil {
		return true
	}
	info, stat_err := os.lstat(path, context.temp_allocator)
	if stat_err != nil {return false}
	defer os.file_info_delete(info, context.temp_allocator)
	return info.type == .Directory
}
