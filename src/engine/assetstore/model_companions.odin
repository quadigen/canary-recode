package assetstore

import "core:strings"

take_mentioned :: proc(data: []u8, paths: ^[dynamic]string) -> [dynamic]string {
	taken: [dynamic]string
	extension_starts: [256]bool
	for path in paths {
		extension_starts[path[strings.last_index_byte(path, '.') + 1]] = true
	}
	for position in 1 ..< len(data) - 1 {
		if data[position] != '.' || !extension_starts[data[position + 1]] {continue}
		for index := len(paths) - 1; index >= 0; index -= 1 {
			name := paths[index][strings.last_index_byte(paths[index], '/') + 1:]
			start := position - strings.last_index_byte(name, '.')
			if start < 0 ||
			   start + len(name) > len(data) ||
			   string(data[start:start + len(name)]) != name {continue}
			append(&taken, paths[index])
			ordered_remove(paths, index)
		}
	}
	return taken
}

find_companions :: proc(entry: ^Asset) -> []string {
	if known, found := model_companions[entry.id]; found {
		if known.files == len(path_files) {return known.names[:]}
		companions_forget(entry.id)
	}
	extension := extension_of(entry.path)
	defer delete(extension)
	if !strings.has_prefix(entry.path, PROJECT_ASSET_SCHEME) ||
	   !Is_Mesh_Extension(extension) ||
	   extension == "gltf" ||
	   extension == "glb" {return nil}
	folder := entry.path[:strings.last_index_byte(entry.path, '/') + 1]
	names: [dynamic]string
	materials: [dynamic]string
	textures: [dynamic]string
	defer delete(materials)
	defer delete(textures)
	for path in path_files {
		if !strings.has_prefix(path, folder) || path == entry.path {continue}
		kind := extension_of(path)
		defer delete(kind)
		if kind == "mtl" {
			append(&materials, path)
		} else if Is_Texture_Extension(kind) {
			append(&textures, path)
		}
	}
	model_materials := take_mentioned(entry.bytes, &materials)
	defer delete(model_materials)
	for path in model_materials {
		used := take_mentioned(assets[path_files[path]].bytes, &textures)
		defer delete(used)
		append(&names, strings.clone(path[len(folder):]))
		for texture in used {append(&names, strings.clone(texture[len(folder):]))}
	}
	model_textures := take_mentioned(entry.bytes, &textures)
	defer delete(model_textures)
	for path in model_textures {append(&names, strings.clone(path[len(folder):]))}
	model_companions[strings.clone(entry.id)] = {names, len(path_files)}
	return names[:]
}
