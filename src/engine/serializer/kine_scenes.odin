package serializer

import assetstore "../assetstore"
import "core:fmt"
import "core:strings"

KINE_SCENE_SCHEME :: "kinescene://"
KINE_MAIN_SCENE :: "main"
KINE_MAX_SCENE_COUNT :: 1024
KINE_MAX_SCENE_NAME_LENGTH :: 64

Kine_Scene :: struct {
	name: string,
	data: []u8,
}

Kine_Scene_Destroy :: proc(scene: ^Kine_Scene) {
	if scene == nil {return}
	delete(scene.name)
	delete(scene.data)
	scene^ = {}
}

Kine_Scenes_Destroy :: proc(scenes: ^[dynamic]Kine_Scene) {
	if scenes == nil {return}
	for &scene in scenes {Kine_Scene_Destroy(&scene)}
	delete(scenes^)
	scenes^ = nil
}

Scene_Name_Is_Valid :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > KINE_MAX_SCENE_NAME_LENGTH {return false}
	if name[0] == '.' || name[0] == '-' {return false}
	for c in transmute([]u8)name {
		switch c {
		case 'a' ..= 'z', 'A' ..= 'Z', '0' ..= '9', '-', '_', '.':
		case:
			return false
		}
	}
	return true
}

Scene_Name_Is_Main :: proc(name: string) -> bool {
	return strings.equal_fold(name, KINE_MAIN_SCENE)
}

Scene_Name_From_Id :: proc(id: string) -> (string, bool) {
	if !strings.has_prefix(id, KINE_SCENE_SCHEME) {return "", false}
	name := strings.trim_right(id[len(KINE_SCENE_SCHEME):], "/")
	if !Scene_Name_Is_Valid(name) {return "", false}
	return name, true
}

Scene_Name_From_Target :: proc(target: string) -> (string, bool) {
	if strings.has_prefix(target, KINE_SCENE_SCHEME) {return Scene_Name_From_Id(target)}
	if !Scene_Name_Is_Valid(target) {return "", false}
	return target, true
}

scene_table_validate :: proc(scenes: []Kine_Scene, start_scene: string) -> Error {
	if start_scene != "" {
		found := false
		for scene in scenes {
			if scene.name == start_scene {found = true}
		}
		if !found {
			return Error_Make(
				.Invalid_Argument,
				-1,
				"the start scene %q is not one of the scenes",
				start_scene,
			)
		}
	}
	if len(scenes) > KINE_MAX_SCENE_COUNT {
		return Error_Make(
			.Invalid_Argument,
			-1,
			"refusing to save %d scenes, over the limit of %d",
			len(scenes),
			KINE_MAX_SCENE_COUNT,
		)
	}
	for scene, index in scenes {
		if !Scene_Name_Is_Valid(scene.name) || Scene_Name_Is_Main(scene.name) {
			return Error_Make(
				.Invalid_Argument,
				-1,
				"scene %d has the invalid name %q",
				index,
				scene.name,
			)
		}
		for other in scenes[:index] {
			if strings.equal_fold(other.name, scene.name) {
				return Error_Make(.Invalid_Argument, -1, "scene name %q is used twice", scene.name)
			}
		}
		if len(scene.data) > KINE_MAX_STREAM_BYTES {
			return Error_Make(
				.Stream_Too_Large,
				-1,
				"scene %q is %d bytes, over the %d byte limit",
				scene.name,
				len(scene.data),
				KINE_MAX_STREAM_BYTES,
			)
		}
	}
	return Error_None
}

write_scene_table :: proc(w: ^Writer, scenes: []Kine_Scene, start_scene: string) {
	write_string(w, start_scene)
	write_packed_u32(w, u32(len(scenes)))
	for scene in scenes {
		write_string(w, scene.name)
		write_var_u32(w, u32(len(scene.data)))
		append(&w.data, ..scene.data)
	}
}

read_scene_table_layout :: proc(
	r: ^Reader,
	out: ^[dynamic]Kine_Scene,
	start_out: ^string,
	legacy: bool,
) -> bool {
	start: string
	if !legacy {
		start_ok: bool
		start, start_ok = read_string_view(r)
		if !start_ok {return reader_context(r, "while reading the start scene")}
		if start != "" && (!Scene_Name_Is_Valid(start) || Scene_Name_Is_Main(start)) {
			return reader_fail(r, .Malformed_Record, "the start scene name %q is invalid", start)
		}
	}
	start_found := start == ""
	count, ok := read_packed_u32(r)
	if !ok {return reader_context(r, "while reading the scene count")}
	if count > KINE_MAX_SCENE_COUNT {
		return reader_fail(
			r,
			.Malformed_Record,
			"scene count %d is over the limit of %d",
			count,
			KINE_MAX_SCENE_COUNT,
		)
	}
	for index in 0 ..< int(count) {
		name, name_ok := read_string_view(r)
		if !name_ok {return reader_context(r, "while reading the name of scene %d", index)}
		if !Scene_Name_Is_Valid(name) || Scene_Name_Is_Main(name) {
			return reader_fail(
				r,
				.Malformed_Record,
				"scene %d has the invalid name %q",
				index,
				name,
			)
		}
		length, length_ok := read_var_u32(r)
		if !length_ok {return reader_context(r, "while reading the size of scene %q", name)}
		data, data_ok := read_bytes(r, int(length))
		if !data_ok {return reader_context(r, "while reading the data of scene %q", name)}
		if len(data) > 0 &&
		   (len(data) < 5 ||
				   data[0] != 'K' ||
				   data[1] != 'I' ||
				   data[2] != 'N' ||
				   data[3] != 'E' ||
				   data[4] < 2 ||
				   data[4] > u8(KINE_MAX_VERSION)) {
			return reader_fail(
				r,
				.Malformed_Record,
				"scene %q does not contain a KINE stream",
				name,
			)
		}
		if name == start {start_found = true}
		if out == nil {continue}
		for existing in out {
			if strings.equal_fold(existing.name, name) {
				return reader_fail(r, .Malformed_Record, "scene name %q is used twice", name)
			}
		}
		append(out, Kine_Scene{name = strings.clone(name), data = clone_bytes(data)})
	}
	if !start_found {
		return reader_fail(
			r,
			.Malformed_Record,
			"the start scene %q is not one of the scenes",
			start,
		)
	}
	if start_out != nil {
		delete(start_out^)
		start_out^ = strings.clone(start)
	}
	return true
}

read_scene_table :: proc(r: ^Reader, out: ^[dynamic]Kine_Scene, start_out: ^string = nil) -> bool {
	start_pos := r.pos
	saved_count := 0
	if out != nil {saved_count = len(out^)}
	if read_scene_table_layout(r, nil, nil, false) {
		r.pos = start_pos
		return read_scene_table_layout(r, out, start_out, false)
	}
	Error_Delete(&r.err)
	r.err = {}
	r.pos = start_pos
	if read_scene_table_layout(r, nil, nil, true) {
		r.pos = start_pos
		if out != nil {resize(out, saved_count)}
		return read_scene_table_layout(r, out, start_out, true)
	}
	legacy_err := r.err
	r.err = {}
	r.pos = start_pos
	_ = read_scene_table_layout(r, nil, nil, false)
	Error_Delete(&legacy_err)
	return false
}

clone_bytes :: proc(data: []u8) -> []u8 {
	result := make([]u8, len(data))
	copy(result, data)
	return result
}

skip_asset_table :: proc(r: ^Reader) -> bool {
	count, ok := read_packed_u32(r)
	if !ok {return reader_context(r, "while reading the asset count")}
	if count > u32(assetstore.MAX_ASSET_COUNT) {
		return reader_fail(r, .Asset_Count_Exceeded, "asset count %d is over the limit", count)
	}
	for _ in 0 ..< count {
		for _ in 0 ..< 2 {
			length, length_ok := read_var_u32(r)
			if !length_ok {return false}
			if _, skipped := read_bytes(r, int(length)); !skipped {return false}
		}
		if _, kind_ok := read_u8(r); !kind_ok {return false}
		length, length_ok := read_var_u32(r)
		if !length_ok {return false}
		if _, skipped := read_bytes(r, int(length)); !skipped {return false}
	}
	return true
}

Read_Scenes :: proc(data: []u8, out: ^[dynamic]Kine_Scene, start_scene: ^string = nil) -> Error {
	raw := data
	if is_zstd_frame(data) {
		err: Error
		raw, err = decompress_kine(data)
		if !Error_Is_None(err) {return err}
	}
	defer if raw_data(raw) != raw_data(data) {delete(raw)}
	reader := Reader {
		data = raw,
	}
	defer Error_Delete(&reader.err)
	if !read_kine_header(&reader) {return Error_Take(&reader.err)}
	if reader.version < KINE_SCENE_VERSION {return Error_None}
	if reader.version >= KINE_ASSET_VERSION && !skip_asset_table(&reader) {
		return reader_take(&reader)
	}
	if !read_scene_table(&reader, out, start_scene) {return reader_take(&reader)}
	return Error_None
}

Replace_Scenes :: proc(data: []u8, scenes: []Kine_Scene, start_scene := "") -> ([]u8, Error) {
	if err := scene_table_validate(scenes, start_scene); !Error_Is_None(err) {return nil, err}
	raw := data
	if is_zstd_frame(data) {
		err: Error
		raw, err = decompress_kine(data)
		if !Error_Is_None(err) {return nil, err}
	}
	defer if raw_data(raw) != raw_data(data) {delete(raw)}
	reader := Reader {
		data = raw,
	}
	defer Error_Delete(&reader.err)
	if !read_kine_header(&reader) {return nil, Error_Take(&reader.err)}
	if reader.version < KINE_SCENE_VERSION {
		return nil, Error_Make(
			.Unsupported_Version,
			4,
			"scenes need KINE version %d; this stream is version %d",
			KINE_SCENE_VERSION,
			reader.version,
		)
	}
	if !skip_asset_table(&reader) {return nil, reader_take(&reader)}
	table_start := reader.pos
	if !read_scene_table(&reader, nil) {return nil, reader_take(&reader)}
	table_end := reader.pos

	table := Writer {
		data    = make([dynamic]u8, 0, 64),
		version = reader.version,
	}
	defer delete(table.data)
	write_scene_table(&table, scenes, start_scene)

	total := table_start + len(table.data) + len(raw) - table_end
	if total > KINE_MAX_STREAM_BYTES {
		return nil, Error_Make(
			.Stream_Too_Large,
			0,
			"the project with its scenes is %d bytes, over the %d byte limit",
			total,
			KINE_MAX_STREAM_BYTES,
		)
	}
	result := make([]u8, total)
	copy(result[:table_start], raw[:table_start])
	copy(result[table_start:], table.data[:])
	copy(result[table_start + len(table.data):], raw[table_end:])
	return result, Error_None
}

// Every scene can use the project's files, whichever scene carries them.
load_scene_path_assets :: proc(scenes: []Kine_Scene) {
	for scene in scenes {
		if len(scene.data) == 0 {continue}
		err := Load_Embedded_Path_Assets(scene.data)
		if !Error_Is_None(err) {
			Error_Print(err, fmt.tprintf("Could not load the project files of scene %s: ", scene.name))
			Error_Delete(&err)
		}
	}
}

// Project_File_Ids lists the project files in a stream's own asset table that a
// finished game may carry. The caller owns the ids.
Project_File_Ids :: proc(data: []u8, client := false) -> [dynamic]string {
	ids: [dynamic]string
	raw := data
	if is_zstd_frame(data) {
		err: Error
		raw, err = decompress_kine(data)
		if !Error_Is_None(err) {
			Error_Delete(&err)
			return ids
		}
	}
	defer if raw_data(raw) != raw_data(data) {delete(raw)}
	reader := Reader {
		data = raw,
	}
	defer Error_Delete(&reader.err)
	if !read_kine_header(&reader) || reader.version < KINE_ASSET_VERSION {return ids}
	count, ok := read_packed_u32(&reader)
	if !ok || count > u32(assetstore.MAX_ASSET_COUNT) {return ids}
	for _ in 0 ..< count {
		id, id_ok := read_string_view(&reader)
		path, path_ok := read_string_view(&reader)
		kind, kind_ok := read_u8(&reader)
		length, length_ok := read_var_u32(&reader)
		if !id_ok || !path_ok || !kind_ok || !length_ok {break}
		if _, bytes_ok := read_bytes(&reader, int(length)); !bytes_ok {break}
		if assetstore.Asset_Kind(kind) == .Path_File &&
		   assetstore.Is_Exported_Project_File(path, client) {
			append(&ids, strings.clone(id))
		}
	}
	return ids
}

Load_Embedded_Path_Assets :: proc(data: []u8) -> Error {
	raw := data
	if is_zstd_frame(data) {
		err: Error
		raw, err = decompress_kine(data)
		if !Error_Is_None(err) {return err}
	}
	defer if raw_data(raw) != raw_data(data) {delete(raw)}
	reader := Reader {
		data = raw,
	}
	defer Error_Delete(&reader.err)
	if !read_kine_header(&reader) {return Error_Take(&reader.err)}
	if reader.version < KINE_ASSET_VERSION {return Error_None}
	count, ok := read_packed_u32(&reader)
	if !ok || count > u32(assetstore.MAX_ASSET_COUNT) {
		return Error_Make(.Asset_Count_Exceeded, reader.pos, "the asset table is malformed")
	}
	for _ in 0 ..< count {
		id, id_ok := read_string_view(&reader)
		path, path_ok := read_string_view(&reader)
		kind, kind_ok := read_u8(&reader)
		length, length_ok := read_var_u32(&reader)
		if !id_ok || !path_ok || !kind_ok || !length_ok {return reader_take(&reader)}
		bytes, bytes_ok := read_bytes(&reader, int(length))
		if !bytes_ok {return reader_take(&reader)}
		if assetstore.Asset_Kind(kind) != .Path_File || assetstore.Is_Internal_Path(path) {continue}
		if !assetstore.Register_As(id, clone_bytes(bytes), path, .Path_File) {
			return Error_Make(
				.Asset_Corrupt,
				reader.pos,
				"project file %q could not be registered",
				path,
			)
		}
	}
	return Error_None
}
