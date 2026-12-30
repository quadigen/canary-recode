#+build js

package assetstore

import "core:encoding/base64"
import "core:strings"

foreign import kine_filament "../../../build/web-native/lib/kine_filament_web.o"

@(default_calling_convention = "c")
foreign kine_filament {
	Kine_Memory_File_Put :: proc(path: cstring, data: rawptr, size: uint) ---
}

Gltf_External_Uris :: proc(data: []u8) -> [dynamic]string {
	return {}
}

Gltf_Sidecar_Key :: proc(id, uri: string) -> string {
	return ""
}

model_needs_folder :: proc(entry: ^Asset) -> bool {
	extension := extension_of(entry.path)
	defer delete(extension)
	if extension == "gltf" {return !pack_gltf(entry)}
	return len(find_companions(entry)) > 0
}

// pack_gltf writes the buffers and images of an embedded .gltf into the model
// itself, because there is no folder to load them from. Every loader calls
// Loads_From_Folder before it reads the bytes, so the entry can be changed in
// place.
pack_gltf :: proc(entry: ^Asset) -> bool {
	json := string(entry.bytes)
	out: strings.Builder
	defer strings.builder_destroy(&out)
	copied, cursor := 0, 0
	for {
		key := strings.index(json[cursor:], "\"uri\"")
		if key < 0 {break}
		cursor += key + len("\"uri\"")
		start := cursor
		for start < len(json) && strings.index_byte(" \t\r\n:", json[start]) >= 0 {start += 1}
		if start >= len(json) || json[start] != '"' {continue}
		start += 1
		length := strings.index_byte(json[start:], '"')
		if length < 0 {break}
		uri := json[start:start + length]
		cursor = start + length
		if strings.contains_any(uri, "\\:") ||
		   strings.has_prefix(uri, "/") ||
		   strings.contains(uri, "..") {continue}
		sidecar, found := gltf_sidecar(entry, uri)
		if !found {return false}
		strings.write_string(&out, json[copied:start])
		strings.write_string(&out, "data:application/octet-stream;base64,")
		encoded, encode_err := base64.encode(sidecar.bytes)
		if encode_err != nil {return false}
		strings.write_string(&out, encoded)
		delete(encoded)
		copied = cursor
	}
	if copied == 0 {return true}
	strings.write_string(&out, json[copied:])
	delete(entry.bytes)
	entry.bytes = make([]u8, strings.builder_len(out))
	copy(entry.bytes, out.buf[:])
	return true
}

gltf_sidecar :: proc(entry: ^Asset, uri: string) -> (^Asset, bool) {
	key := owned_tprintf("%s%s/%s", GLTF_SIDECAR_SCHEME, entry.id, uri)
	defer delete(key)
	if sidecar, found := Find_Path_File(key); found {return sidecar, true}
	return Find_Project_Sibling(entry.path, uri)
}

Read_Asset_File :: proc(path: string) -> ([]u8, bool) {
	return nil, false
}

publish_memory_file :: proc(path: string, data: []u8) {
	c_path := strings.clone_to_cstring(path)
	defer delete(c_path)
	Kine_Memory_File_Put(c_path, raw_data(data), len(data))
}

Materialize :: proc(id: string) -> (string, bool) {
	entry, published := Find(id)
	if !published {return "", false}
	names := find_companions(entry)
	if len(names) == 0 {return "", false}
	extension := extension_of(entry.path)
	defer delete(extension)
	for name in names {
		companion, found := Find_Project_Sibling(entry.path, name)
		if !found {continue}
		path := owned_tprintf("%s/%s/%s", ASSET_CACHE_SUBDIR, id, name)
		defer delete(path)
		publish_memory_file(path, companion.bytes)
	}
	path := owned_tprintf("%s/%s/%s.%s", ASSET_CACHE_SUBDIR, id, id, extension)
	publish_memory_file(path, entry.bytes)
	return path, true
}

Purge_Cache :: proc() -> bool {
	return true
}

resolve_project_path :: proc(uri: string) -> string {
	return ""
}
