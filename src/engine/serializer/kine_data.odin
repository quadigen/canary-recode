package serializer

import "core:bytes"
import assetstore "../assetstore"
import kineffi "../bindings"
import classes "../classes"
import vm "../vm"
import "core:c"

KINE_ZSTD_LEVEL :: kineffi.ZSTD_CLEVEL_DEFAULT
KINE_EXPORT_ZSTD_LEVEL :: c.int(19)


is_zstd_frame :: proc(data: []u8) -> bool {
	if len(data) < 4 {
		return false
	}
	bytes := transmute([4]u8)u32(kineffi.ZSTD_MAGICNUMBER)
	return data[0] == bytes[0] && data[1] == bytes[1] && data[2] == bytes[2] && data[3] == bytes[3]
}

compress_kine :: proc(data: []u8, level: c.int = KINE_ZSTD_LEVEL) -> ([]u8, Error) {
	bound := kineffi.ZSTD_compressBound(c.size_t(len(data)))
	compressed := make([]u8, int(bound))

	written := kineffi.ZSTD_compress(
		raw_data(compressed),
		bound,
		raw_data(data),
		c.size_t(len(data)),
		level,
	)
	if kineffi.ZSTD_isError(written) != 0 {
		delete(compressed)
		return nil, Error_Make(
			.Compress_Failed,
			-1,
			"zstd could not compress %d bytes: %s",
			len(data),
			string(kineffi.ZSTD_getErrorName(written)),
		)
	}

	return compressed[:int(written)], Error_None
}


decompress_kine :: proc(data: []u8, level: c.int = KINE_ZSTD_LEVEL) -> ([]u8, Error) {
	content_size := kineffi.ZSTD_getFrameContentSize(raw_data(data), c.size_t(len(data)))
	if content_size == ~u64(0) || content_size == ~u64(1) {


		return nil, Error_Make(
			.Stream_Too_Large,
			0,
			"the zstd frame records no decompressed size, so there is nothing to bound the allocation against",
		)
	}
	if content_size > KINE_MAX_STREAM_BYTES {
		return nil, Error_Make(
			.Stream_Too_Large,
			0,
			"the zstd frame claims %d decompressed bytes, over the %d byte limit",
			content_size,
			KINE_MAX_STREAM_BYTES,
		)
	}

	decompressed := make([]u8, int(content_size))
	written := kineffi.ZSTD_decompress(
		raw_data(decompressed),
		c.size_t(len(decompressed)),
		raw_data(data),
		c.size_t(len(data)),
	)
	if kineffi.ZSTD_isError(written) != 0 {
		delete(decompressed)
		return nil, Error_Make(
			.Decompress_Failed,
			0,
			"zstd could not expand the %d byte frame: %s",
			len(data),
			string(kineffi.ZSTD_getErrorName(written)),
		)
	}

	return decompressed[:int(written)], Error_None
}


Has_Path_Assets :: proc(data: []u8) -> bool {
	raw := data
	if is_zstd_frame(data) {
		err: Error
		raw, err = decompress_kine(data)
		defer Error_Delete(&err)
		if !Error_Is_None(err) {return false}
	}
	defer if raw_data(raw) != raw_data(data) {delete(raw)}
	reader := Reader {
		data = raw,
	}
	defer Error_Delete(&reader.err)
	if !read_kine_header(&reader) || reader.version < KINE_ASSET_VERSION {return false}
	count, ok := read_packed_u32(&reader)
	if !ok || count > u32(assetstore.MAX_ASSET_COUNT) {return false}
	for _ in 0 ..< count {
		for _ in 0 ..< 2 {
			length, length_ok := read_var_u32(&reader)
			if !length_ok {return false}
			if _, skipped := read_bytes(&reader, int(length)); !skipped {return false}
		}
		kind, kind_ok := read_u8(&reader)
		if !kind_ok {return false}
		if kind == u8(assetstore.Asset_Kind.Path_File) {return true}
		length, length_ok := read_var_u32(&reader)
		if !length_ok {return false}
		if _, skipped := read_bytes(&reader, int(length)); !skipped {return false}
	}
	if reader.version < KINE_SCENE_VERSION {return false}
	if _, start_ok := read_string_view(&reader); !start_ok {return false}
	scene_count, scene_count_ok := read_packed_u32(&reader)
	if !scene_count_ok || scene_count > KINE_MAX_SCENE_COUNT {return false}
	for _ in 0 ..< scene_count {
		if _, name_ok := read_string_view(&reader); !name_ok {return false}
		length, length_ok := read_var_u32(&reader)
		if !length_ok {return false}
		scene, scene_ok := read_bytes(&reader, int(length))
		if !scene_ok {return false}
		if len(scene) > 0 && Has_Path_Assets(scene) {return true}
	}
	return false
}


Load_Embedded_Assets :: proc(data: []u8) -> Error {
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
	defer reader_references_destroy(&reader)
	if !read_kine_header(&reader) {return Error_Take(&reader.err)}
	if reader.version >= KINE_ASSET_VERSION && !read_asset_table(&reader) {
		return Error_Take(&reader.err)
	}
	if reader.version >= KINE_SCENE_VERSION {
		scenes: [dynamic]Kine_Scene
		defer Kine_Scenes_Destroy(&scenes)
		if !read_scene_table(&reader, &scenes) {return Error_Take(&reader.err)}
		load_scene_path_assets(scenes[:])
	}
	return Error_None
}

File_Data_Equal :: proc(a, b: []u8) -> bool {
	if bytes.equal(a, b) {return true}
	raw_a, err_a := Repack_File_Data(a, 0)
	defer Error_Delete(&err_a)
	defer delete(raw_a)
	if !Error_Is_None(err_a) {return false}
	raw_b, err_b := Repack_File_Data(b, 0)
	defer Error_Delete(&err_b)
	defer delete(raw_b)
	return Error_Is_None(err_b) && bytes.equal(raw_a, raw_b)
}

Repack_File_Data :: proc(data: []u8, level: c.int) -> ([]u8, Error) {
	raw: []u8
	if is_zstd_frame(data) {
		err: Error
		raw, err = decompress_kine(data)
		if !Error_Is_None(err) {
			return nil, err
		}
	} else {
		raw = make([]u8, len(data))
		copy(raw, data)
	}
	if level == 0 {
		return raw, Error_None
	}
	compressed, err := compress_kine(raw, level)
	if Error_Is_None(err) && len(compressed) >= len(raw) {
		delete(compressed)
		return raw, Error_None
	}
	delete(raw)
	return compressed, err
}

Deserialize_From_Data :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	parent: ^classes.Object,
	data: []u8,
	terrain: ^Kine_Terrain = nil,
	service_properties: ^Loaded_Service_Properties = nil,
	scenes: ^[dynamic]Kine_Scene = nil,
	start_scene: ^string = nil,
	missing_classes: ^[dynamic]string = nil,
	kept_assets: ^[dynamic]string = nil,
) -> (
	^classes.Object,
	Error,
) {
	if data == nil {
		return nil, Error_Make(.Invalid_Argument, -1, "the stream is nil")
	}

	if is_zstd_frame(data) {
		decompressed, err := decompress_kine(data)
		defer Error_Delete(&err)
		if !Error_Is_None(err) {
			return nil, Error_Take(&err)
		}
		defer delete(decompressed)

		return Deserialize(
			registry,
			L,
			parent,
			decompressed,
			terrain,
			service_properties,
			false,
			scenes,
			start_scene,
			missing_classes,
			kept_assets = kept_assets,
		)
	}

	return Deserialize(
		registry,
		L,
		parent,
		data,
		terrain,
		service_properties,
		false,
		scenes,
		start_scene,
		missing_classes,
		kept_assets = kept_assets,
	)
}
