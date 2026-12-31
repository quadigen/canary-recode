package serializer

import assetstore "../assetstore"
import "core:strings"

Kine_Asset :: struct {
	id:    string,
	path:  string,
	kind:  assetstore.Asset_Kind,
	bytes: []u8,
}

Kine_Assets :: struct {
	stream:  []u8,
	scenes:  [dynamic]Kine_Scene,
	entries: [dynamic]Kine_Asset,
}

Kine_Assets_Destroy :: proc(assets: ^Kine_Assets) {
	if assets == nil {return}
	delete(assets.entries)
	Kine_Scenes_Destroy(&assets.scenes)
	delete(assets.stream)
	assets^ = {}
}

kine_assets_collect :: proc(r: ^Reader, seen: ^map[string]bool, out: ^[dynamic]Kine_Asset) -> bool {
	count, ok := read_packed_u32(r)
	if !ok {return reader_context(r, "while reading the asset count")}
	if count > u32(assetstore.MAX_ASSET_COUNT) {
		return reader_fail(r, .Asset_Count_Exceeded, "asset count %d is over the limit", count)
	}
	for index in 0 ..< int(count) {
		id, id_ok := read_string_view(r)
		if !id_ok {return reader_context(r, "while reading the id of asset %d", index)}
		path, path_ok := read_string_view(r)
		if !path_ok {return reader_context(r, "while reading the path of asset %d", index)}
		kind, kind_ok := read_u8(r)
		if !kind_ok {return reader_context(r, "while reading the kind of asset %d", index)}
		length, length_ok := read_var_u32(r)
		if !length_ok {return reader_context(r, "while reading the size of asset %d", index)}
		bytes, bytes_ok := read_bytes(r, int(length))
		if !bytes_ok {return reader_context(r, "while reading the bytes of asset %d", index)}
		if id in seen || assetstore.Is_Internal_Path(path) {continue}
		seen[id] = true
		known := kind <= u8(max(assetstore.Asset_Kind))
		append(
			out,
			Kine_Asset {
				id = id,
				path = path,
				kind = assetstore.Asset_Kind(kind) if known else .Unknown,
				bytes = bytes,
			},
		)
	}
	return true
}

Read_Assets :: proc(data: []u8) -> (Kine_Assets, Error) {
	assets: Kine_Assets
	if is_zstd_frame(data) {
		err: Error
		assets.stream, err = decompress_kine(data)
		if !Error_Is_None(err) {return {}, err}
	} else {
		assets.stream = clone_bytes(data)
	}
	seen: map[string]bool
	defer delete(seen)

	reader := Reader {
		data = assets.stream,
	}
	defer Error_Delete(&reader.err)
	read :=
		read_kine_header(&reader) &&
		(reader.version < KINE_ASSET_VERSION ||
				kine_assets_collect(&reader, &seen, &assets.entries)) &&
		(reader.version < KINE_SCENE_VERSION || read_scene_table(&reader, &assets.scenes))
	if !read {
		Kine_Assets_Destroy(&assets)
		return {}, reader_take(&reader)
	}
	for scene in assets.scenes {
		if len(scene.data) == 0 {continue}
		nested := Reader {
			data = scene.data,
		}
		defer Error_Delete(&nested.err)
		if !read_kine_header(&nested) ||
		   (nested.version >= KINE_ASSET_VERSION &&
				   !kine_assets_collect(&nested, &seen, &assets.entries)) {
			Kine_Assets_Destroy(&assets)
			return {}, reader_take(&nested)
		}
	}
	return assets, Error_None
}

Kept_Asset_Ids :: proc(data: []u8, out: ^[dynamic]string) {
	raw := data
	if is_zstd_frame(data) {
		err: Error
		raw, err = decompress_kine(data)
		if !Error_Is_None(err) {Error_Delete(&err); return}
	}
	defer if raw_data(raw) != raw_data(data) {delete(raw)}
	reader := Reader {
		data = raw,
	}
	defer Error_Delete(&reader.err)
	if !read_kine_header(&reader) || reader.version < KINE_ASSET_VERSION {return}
	count, ok := read_packed_u32(&reader)
	if !ok || count > u32(assetstore.MAX_ASSET_COUNT) {return}
	for _ in 0 ..< count {
		_, id_ok := read_string_view(&reader)
		path, path_ok := read_string_view(&reader)
		_, kind_ok := read_u8(&reader)
		length, length_ok := read_var_u32(&reader)
		if !id_ok || !path_ok || !kind_ok || !length_ok {return}
		bytes, bytes_ok := read_bytes(&reader, int(length))
		if !bytes_ok {return}
		if path != assetstore.KEPT_LIST_PATH {continue}
		lines := string(bytes)
		for line in strings.split_iterator(&lines, "\n") {
			if assetstore.Id_Is_Valid(line) {append(out, strings.clone(line))}
		}
	}
}
