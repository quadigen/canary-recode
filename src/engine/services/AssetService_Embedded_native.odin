#+build !js
package services

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:slice"
import "core:strings"

import assetstore "../assetstore"
import serializer "../serializer"
import vm "../vm"

Embedded_File :: struct {
	path:     string,
	size:     i64,
	modified: i64,
	assets:   serializer.Kine_Assets,
}

embedded_file: Embedded_File

embedded_file_release :: proc() {
	delete(embedded_file.path)
	serializer.Kine_Assets_Destroy(&embedded_file.assets)
	embedded_file = {}
}

embedded_file_open :: proc(path: string) -> serializer.Error {
	info, stat_err := os.stat(path, context.allocator)
	if stat_err != nil {
		return serializer.Error_Make(.File_Read_Failed, -1, "could not open %s: %v", path, stat_err)
	}
	defer os.file_info_delete(info, context.allocator)
	modified := info.modification_time._nsec
	if embedded_file.path == path &&
	   embedded_file.size == info.size &&
	   embedded_file.modified == modified {return serializer.Error_None}
	embedded_file_release()
	data, read_err := serializer.Read_File_Data(path)
	if !serializer.Error_Is_None(read_err) {return read_err}
	defer delete(data)
	assets, err := serializer.Read_Assets(data)
	if !serializer.Error_Is_None(err) {return err}
	embedded_file = {strings.clone(path), info.size, modified, assets}
	return serializer.Error_None
}

embedded_asset_kind :: proc(kind: assetstore.Asset_Kind, path: string) -> assetstore.Asset_Kind {
	if kind != .Path_File && kind != .Unknown && kind != .Data {return kind}
	extension := assetstore.Format_Hint(path)
	defer delete(extension)
	if assetstore.Is_Mesh_Extension(extension) {return .Mesh}
	if assetstore.Is_Texture_Extension(extension) || extension == "svg" {return .Texture}
	switch extension {
	case "wav", "ogg", "mp3", "flac", "aiff", "aif", "opus", "m4a":
		return .Audio
	}
	return .Data
}

embedded_asset_push :: proc(
	L: ^vm.State,
	index: int,
	id, uri, path: string,
	kind: assetstore.Asset_Kind,
	size: int,
	kept := false,
) {
	vm.NewTable(L, 0, 6)
	vm.PushString(L, id)
	vm.SetField(L, -2, "Id")
	vm.PushString(L, uri)
	vm.SetField(L, -2, "Uri")
	vm.PushString(L, path)
	vm.SetField(L, -2, "Path")
	name := "File"
	#partial switch embedded_asset_kind(kind, path) {
	case .Mesh:
		name = "Mesh"
	case .Texture:
		name = "Image"
	case .Audio:
		name = "Sound"
	case .Animation:
		name = "Animation"
	}
	vm.PushString(L, name)
	vm.SetField(L, -2, "Kind")
	vm.PushNumber(L, f64(size))
	vm.SetField(L, -2, "Size")
	vm.PushBoolean(L, kept)
	vm.SetField(L, -2, "Kept")
	vm.SetArrayValue(L, -2, index)
}

embedded_error :: proc(L: ^vm.State, method: string, err: ^serializer.Error) -> (i32, bool) {
	detail := serializer.Error_String(err^)
	serializer.Error_Delete(err)
	defer delete(detail)
	return vm.RaiseError(L, fmt.tprintf("AssetService:%s failed: %s", method, detail)), true
}

embedded_asset_hidden :: proc(path: string) -> bool {
	return(
		strings.has_prefix(path, assetstore.GLTF_SIDECAR_SCHEME) ||
		assetstore.Is_Internal_Path(path) ||
		strings.has_suffix(path, ".project.json") \
	)
}

embedded_assets_list :: proc(L: ^vm.State) -> (i32, bool) {
	index := 1
	if vm.IsNoneOrNil(L, 2) {
		vm.NewTable(L, assetstore.Count())
		for position in 0 ..< assetstore.Count() {
			entry, _ := assetstore.At(position)
			if embedded_asset_hidden(entry.path) {continue}
			if entry.kind == .Path_File {
				current, found := assetstore.Find_Path_File(entry.path)
				if !found || current != entry {continue}
			}
			uri :=
				strings.clone(entry.path) if entry.kind == .Path_File && strings.has_prefix(entry.path, assetstore.PROJECT_ASSET_SCHEME) else assetstore.Make_Uri(entry.id)
			defer delete(uri)
			embedded_asset_push(L, index, entry.id, uri, entry.path, entry.kind, len(entry.bytes), entry.kept)
			index += 1
		}
		return 1, true
	}
	err := embedded_file_open(vm.ArgString(L, 2))
	if !serializer.Error_Is_None(err) {return embedded_error(L, "GetEmbeddedAssets", &err)}
	vm.NewTable(L, len(embedded_file.assets.entries))
	for entry in embedded_file.assets.entries {
		if embedded_asset_hidden(entry.path) {continue}
		embedded_asset_push(L, index, entry.id, "", entry.path, entry.kind, len(entry.bytes))
		index += 1
	}
	return 1, true
}

embedded_register_sidecars :: proc(source: serializer.Kine_Asset, id: string) {
	uris := assetstore.Gltf_External_Uris(source.bytes)
	defer {
		for uri in uris {delete(uri)}
		delete(uris)
	}
	folder := source.path[:strings.last_index_byte(source.path, '/') + 1]
	for uri in uris {
		key := assetstore.Gltf_Sidecar_Key(id, uri)
		if key == "" {continue}
		defer delete(key)
		if _, known := assetstore.Find_Path_File(key); known {continue}
		saved := assetstore.Gltf_Sidecar_Key(source.id, uri)
		defer delete(saved)
		sibling := fmt.tprintf("%s%s", folder, uri)
		for entry in embedded_file.assets.entries {
			if entry.kind != .Path_File || (entry.path != saved && entry.path != sibling) {continue}
			delete(assetstore.Register(slice.clone(entry.bytes), key, .Path_File))
			break
		}
	}
}

embedded_asset_import :: proc(L: ^vm.State) -> (i32, bool) {
	err := embedded_file_open(vm.ArgString(L, 2))
	if !serializer.Error_Is_None(err) {return embedded_error(L, "ImportEmbeddedAsset", &err)}
	id := vm.ArgString(L, 3)
	for entry in embedded_file.assets.entries {
		if entry.id != id {continue}
		kind := embedded_asset_kind(entry.kind, entry.path)
		name := entry.path
		if strings.contains(name, "://") {name = filepath.base(name)}
		stored := assetstore.Register(slice.clone(entry.bytes), name, kind)
		if stored == "" {
			return vm.RaiseError(L, "AssetService:ImportEmbeddedAsset could not store the asset"),
				true
		}
		defer delete(stored)
		extension := assetstore.Format_Hint(name)
		defer delete(extension)
		if extension == "gltf" {embedded_register_sidecars(entry, stored)}
		uri := assetstore.Make_Uri(stored)
		defer delete(uri)
		vm.PushString(L, uri)
		return 1, true
	}
	return vm.RaiseError(L, "AssetService:ImportEmbeddedAsset found no asset with that id"), true
}

embedded_safe_name :: proc(name: string) -> string {
	result := make([dynamic]u8, 0, len(name))
	defer delete(result)
	for char in transmute([]u8)name {
		if char < 32 || char == 127 || strings.index_byte(`<>:"/\|?*`, char) >= 0 {
			append(&result, '_')
		} else {
			append(&result, char)
		}
	}
	text := strings.trim_right(string(result[:]), ". ")
	stem := text[:strings.index_byte(text, '.')] if strings.index_byte(text, '.') >= 0 else text
	reserved := text == "" || text[0] == '.'
	for word in ([]string{"con", "prn", "aux", "nul"}) {
		reserved = reserved || strings.equal_fold(stem, word)
	}
	if len(stem) == 4 && (strings.equal_fold(stem[:3], "com") || strings.equal_fold(stem[:3], "lpt")) {
		reserved = reserved || (stem[3] >= '0' && stem[3] <= '9')
	}
	return strings.concatenate({"_" if reserved else "", text})
}

embedded_saved_name :: proc(asset: serializer.Kine_Asset) -> string {
	path := asset.path
	if project, valid := assetstore.Project_Asset_Path(path); valid {
		path = strings.trim_prefix(project, "assets/")
		pieces: [dynamic]string
		defer {
			for piece in pieces {delete(piece)}
			delete(pieces)
		}
		for piece in strings.split_iterator(&path, "/") {append(&pieces, embedded_safe_name(piece))}
		return strings.join(pieces[:], "/")
	}
	path = path[strings.last_index_any(path, "/\\") + 1:]
	if path != "" && !strings.has_prefix(path, "asset.") {return embedded_safe_name(path)}
	extension := assetstore.Format_Hint(path)
	defer delete(extension)
	kind := "file"
	#partial switch embedded_asset_kind(asset.kind, path) {
	case .Mesh:
		kind = "mesh"
	case .Texture:
		kind = "image"
	case .Audio:
		kind = "sound"
	case .Animation:
		kind = "animation"
	}
	return strings.clone(
		fmt.tprintf(
			"%s-%s%s%s",
			kind,
			asset.id[:min(8, len(asset.id))],
			"." if extension != "" else "",
			extension,
		),
	)
}

Embedded_Output :: struct {
	path:  string,
	bytes: []u8,
}

embedded_output_state :: proc(root, relative: string, bytes: []u8) -> (free, same: bool) {
	current := root
	pieces := relative
	for piece in strings.split_iterator(&pieces, "/") {
		joined, join_err := filepath.join({current, piece}, context.temp_allocator)
		if join_err != nil {return false, false}
		current = joined
		info, stat_err := os.lstat(current, context.temp_allocator)
		if stat_err != nil {return true, false}
		last := pieces == ""
		if !last && info.type != .Directory {return false, false}
		if last {
			if info.type != .Regular || info.size != i64(len(bytes)) {return false, false}
			existing, found := assetstore.Read_Asset_File(current)
			defer delete(existing)
			return false, found && slice.equal(existing, bytes)
		}
	}
	return false, false
}

embedded_write :: proc(root: string, output: Embedded_Output) -> bool {
	current := root
	pieces := output.path
	for piece in strings.split_iterator(&pieces, "/") {
		joined, join_err := filepath.join({current, piece}, context.temp_allocator)
		if join_err != nil {return false}
		current = joined
		if pieces == "" {break}
		if !os.is_dir(current) && os.make_directory(current) != nil {return false}
	}
	return os.write_entire_file(current, output.bytes) == nil
}

embedded_asset_save :: proc(L: ^vm.State, service: ^Service) -> (i32, bool) {
	fail :: proc(L: ^vm.State, message: string) -> (i32, bool) {
		return vm.RaiseError(L, fmt.tprintf("AssetService:SaveEmbeddedAsset failed: %s", message)), true
	}
	model := service.data_model
	project := cast(^ProjectService)DataModel_Get_Service(model, "Project")
	active := Project_Get_Active(project)
	if active == nil {return fail(L, "open a project first")}
	id := vm.ArgString(L, 3)
	folder := strings.trim_right(vm.ArgString(L, 4), "/")
	uri := strings.concatenate({assetstore.PROJECT_ASSET_SCHEME, folder})
	defer delete(uri)
	if _, valid := assetstore.Project_Asset_Path(uri); !valid || folder[0] == '.' {
		return fail(L, "choose a folder inside the project")
	}

	stored: [dynamic]serializer.Kine_Asset
	defer delete(stored)
	all: []serializer.Kine_Asset
	if vm.IsNoneOrNil(L, 2) {
		for index in 0 ..< assetstore.Count() {
			entry, _ := assetstore.At(index)
			append(&stored, serializer.Kine_Asset{entry.id, entry.path, entry.kind, entry.bytes})
		}
		all = stored[:]
	} else {
		err := embedded_file_open(vm.ArgString(L, 2))
		if !serializer.Error_Is_None(err) {return embedded_error(L, "SaveEmbeddedAsset", &err)}
		all = embedded_file.assets.entries[:]
	}
	source: ^serializer.Kine_Asset
	for &entry in all {if entry.id == id {source = &entry; break}}
	if source == nil {return fail(L, "there is no asset with that id")}

	name := embedded_saved_name(source^)
	defer delete(name)
	extension := assetstore.Format_Hint(name)
	defer delete(extension)
	slash := strings.last_index_byte(name, '/') + 1
	stem := name[slash:len(name) - len(extension) - (1 if extension != "" else 0)]

	sidecars: [dynamic]Embedded_Output
	defer delete(sidecars)
	uris: [dynamic]string
	defer {
		for entry in uris {delete(entry)}
		delete(uris)
	}
	if extension == "gltf" {
		uris = assetstore.Gltf_External_Uris(source.bytes)
		base := source.path[:strings.last_index_byte(source.path, '/') + 1]
		for entry in uris {
			key := assetstore.Gltf_Sidecar_Key(source.id, entry)
			if key == "" {continue}
			defer delete(key)
			sibling := fmt.tprintf("%s%s", base, entry)
			for other in all {
				if other.kind == .Path_File && (other.path == key || other.path == sibling) {
					append(&sidecars, Embedded_Output{entry, other.bytes})
					break
				}
			}
		}
	}

	for attempt in 1 ..= 999 {
		suffix := fmt.tprintf("-%d", attempt) if attempt > 1 else ""
		outputs: [dynamic]Embedded_Output
		defer {
			for output in outputs {delete(output.path)}
			delete(outputs)
		}
		if len(sidecars) > 0 {
			directory := fmt.tprintf("%s/%s%s%s", folder, name[:slash], stem, suffix)
			append(
				&outputs,
				Embedded_Output{strings.concatenate({directory, "/", name[slash:]}), source.bytes},
			)
			for sidecar in sidecars {
				append(
					&outputs,
					Embedded_Output{strings.concatenate({directory, "/", sidecar.path}), sidecar.bytes},
				)
			}
		} else {
			append(
				&outputs,
				Embedded_Output {
					strings.concatenate(
						{folder, "/", name[:slash], stem, suffix, "." if extension != "" else "", name[len(name) - len(extension):]},
					),
					source.bytes,
				},
			)
		}
		usable, written := true, false
		for output in outputs {
			free, same := embedded_output_state(active.path, output.path, output.bytes)
			usable = usable && (free || same)
		}
		if !usable {continue}
		for output in outputs {
			if _, same := embedded_output_state(active.path, output.path, output.bytes); same {continue}
			if !embedded_write(active.path, output) {
				return fail(L, fmt.tprintf("could not write %s", output.path))
			}
			written = true
		}
		saved := strings.concatenate({assetstore.PROJECT_ASSET_SCHEME, outputs[0].path})
		defer delete(saved)
		vm.PushString(L, saved)
		vm.PushBoolean(L, written)
		return 2, true
	}
	return fail(L, "too many files share this name")
}

embedded_asset_upload :: proc(L: ^vm.State) -> (i32, bool) {
	path := vm.ArgString(L, 2)
	if !assetstore.Is_Ugc_File_Path(path) {
		return vm.RaiseError(L, "AssetService:UploadEmbeddedAsset failed: this file type can't be embedded"),
			true
	}
	data, found := assetstore.Read_Asset_File(path)
	if !found || len(data) == 0 {
		delete(data)
		return vm.RaiseError(L, "AssetService:UploadEmbeddedAsset failed: the file is empty, too large or can't be read"),
			true
	}
	name := filepath.base(path)
	id := assetstore.Register(data, name, embedded_asset_kind(.Data, name))
	if id == "" {
		return vm.RaiseError(L, "AssetService:UploadEmbeddedAsset failed: the asset could not be stored"),
			true
	}
	defer delete(id)
	entry, _ := assetstore.Find(id)
	extension := assetstore.Format_Hint(name)
	defer delete(extension)
	if extension == "gltf" {
		uris := assetstore.Gltf_External_Uris(entry.bytes)
		defer {
			for uri in uris {delete(uri)}
			delete(uris)
		}
		for uri in uris {
			key := assetstore.Gltf_Sidecar_Key(id, uri)
			if key == "" {continue}
			defer delete(key)
			if _, known := assetstore.Find_Path_File(key); known {continue}
			sibling, join_err := filepath.join({filepath.dir(path), uri}, context.temp_allocator)
			if join_err != nil {continue}
			bytes, read := assetstore.Read_Asset_File(sibling)
			if !read {
				return vm.RaiseError(
						L,
						fmt.tprintf("AssetService:UploadEmbeddedAsset failed: %s needs %s next to it", name, uri),
					),
					true
			}
			delete(assetstore.Register(bytes, key, .Path_File))
		}
	}
	_ = assetstore.Set_Kept(id, true)
	uri := assetstore.Make_Uri(id)
	defer delete(uri)
	vm.PushString(L, uri)
	return 1, true
}

embedded_asset_keep :: proc(L: ^vm.State, service: ^Service) -> (i32, bool) {
	id := strings.trim_prefix(vm.ArgString(L, 2), assetstore.KINE_ASSET_SCHEME)
	kept := vm.ArgBoolean(L, 3)
	if !kept {
		scenes := Embedded_Kept_Elsewhere_List(Scene_Service_Of(service.data_model.registry))
		defer Embedded_Kept_Elsewhere_Destroy(scenes)
		if scene := Embedded_Kept_Scene(scenes[:], id); scene != "" {
			return vm.RaiseError(
					L,
					fmt.tprintf("AssetService:SetEmbeddedAssetKept failed: open the scene %q to remove it", scene),
				),
				true
		}
	}
	vm.PushBoolean(L, assetstore.Set_Kept(id, kept))
	return 1, true
}

asset_service_embedded :: proc(L: ^vm.State, service: ^Service, method: string) -> (i32, bool) {
	switch method {
	case "GetEmbeddedAssets":
		return embedded_assets_list(L)
	case "ImportEmbeddedAsset":
		return embedded_asset_import(L)
	case "SaveEmbeddedAsset":
		return embedded_asset_save(L, service)
	case "UploadEmbeddedAsset":
		return embedded_asset_upload(L)
	case "SetEmbeddedAssetKept":
		return embedded_asset_keep(L, service)
	}
	embedded_file_release()
	return 0, true
}
