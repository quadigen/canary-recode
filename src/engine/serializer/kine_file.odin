#+build !js

package serializer

import assetstore "../assetstore"
import kineffi "../bindings"
import classes "../classes"
import vm "../vm"
import "core:c"
import "core:os"
import "core:path/filepath"


Serialize_To_File :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	object: ^classes.Object,
	path: string,
	exclude_child: proc(parent: ^classes.Object, object: ^classes.Object) -> bool = nil,
	terrain: ^Kine_Terrain = nil,
) -> Error {
	if path == "" {
		return Error_Make(.Invalid_Argument, -1, "the destination path is empty")
	}

	data, err := Serialize(registry, L, object, exclude_child, terrain)
	defer Error_Delete(&err)
	if !Error_Is_None(err) {
		return Error_Take(&err)
	}
	defer delete(data)
	return Write_File_Data(path, data)
}


Write_File_Data :: proc(path: string, data: []u8) -> Error {
	return Write_File_Data_Progress(path, data, nil)
}

Kine_Write_Progress_Callback :: proc(value: f32, userdata: rawptr)

kine_write_progress :: proc(
	progress: ^f32,
	callback: Kine_Write_Progress_Callback,
	userdata: rawptr,
	value: f32,
) {
	if progress != nil {progress^ = value}
	if callback != nil {callback(value, userdata)}
}

Write_File_Data_Progress :: proc(
	path: string,
	data: []u8,
	progress: ^f32,
	callback: Kine_Write_Progress_Callback = nil,
	userdata: rawptr = nil,
) -> Error {
	if path == "" {return Error_Make(.Invalid_Argument, -1, "the destination path is empty")}
	kine_write_progress(progress, callback, userdata, 0.1)
	zstd_level: c.int = KINE_ZSTD_LEVEL
	if len(data) >= 5 && string(data[:4]) == KINE_MAGIC && is_export_version(data[4]) {
		zstd_level = KINE_EXPORT_ZSTD_LEVEL
	}
	compressed, compress_err := compress_kine(data, zstd_level)
	defer Error_Delete(&compress_err)
	defer delete(compressed)
	payload := data
	if Error_Is_None(compress_err) && len(compressed) < len(data) {payload = compressed}
	kine_write_progress(progress, callback, userdata, 0.55)


	staging, staging_err := os.make_directory_temp(
		filepath.dir(path),
		".kine-write-*",
		context.allocator,
	)
	if staging_err != nil {
		return Error_Make(.File_Write_Failed, -1, "could not stage %s: %v", path, staging_err)
	}
	defer delete(staging)
	defer os.remove_all(staging)
	pending, join_err := filepath.join([]string{staging, "pending.kine"}, context.temp_allocator)
	if join_err != nil {
		return Error_Make(
			.File_Write_Failed,
			-1,
			"could not form staging path for %s: %v",
			path,
			join_err,
		)
	}

	{
		file, open_err := os.create(pending)
		if open_err != nil {
			return Error_Make(
				.File_Write_Failed,
				-1,
				"could not create staging file for %s: %v",
				path,
				open_err,
			)
		}
		defer os.close(file)
		total := len(payload)
		written := 0
		for written < total {
			chunk := min(1 << 20, total - written)
			count, write_err := os.write(file, payload[written:written + chunk])
			if write_err != nil || count <= 0 {
				return Error_Make(
					.File_Write_Failed,
					-1,
					"could not write %d bytes to staging file for %s",
					total,
					path,
				)
			}
			written += count
			kine_write_progress(
				progress,
				callback,
				userdata,
				0.55 + 0.44 * f32(written) / f32(total),
			)
		}


		if sync_err := os.sync(file); sync_err != nil {
			return Error_Make(
				.File_Write_Failed,
				-1,
				"could not sync staging file for %s: %v",
				path,
				sync_err,
			)
		}
	}
	if rename_err := os.rename(pending, path); rename_err != nil {
		return Error_Make(.File_Write_Failed, -1, "could not replace %s: %v", path, rename_err)
	}
	when ODIN_OS == .Linux || ODIN_OS == .Darwin {

		folder := filepath.dir(path)
		if folder == "" {folder = "."}
		directory, open_err := os.open(folder)
		if open_err != nil {
			return Error_Make(
				.File_Write_Failed,
				-1,
				"could not open destination directory for %s: %v",
				path,
				open_err,
			)
		}
		sync_err := os.sync(directory)
		close_err := os.close(directory)
		if sync_err != nil || close_err != nil {
			return Error_Make(
				.File_Write_Failed,
				-1,
				"could not sync destination directory for %s",
				path,
			)
		}
	}
	kine_write_progress(progress, callback, userdata, 1)
	return Error_None
}

Deserialize_From_File :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	parent: ^classes.Object,
	path: string,
	terrain: ^Kine_Terrain = nil,
) -> (
	^classes.Object,
	Error,
) {
	data, err := Read_File_Data(path)
	if !Error_Is_None(err) {return nil, err}
	defer delete(data)
	return Deserialize_From_Data(registry, L, parent, data, terrain)
}

Read_File_Data :: proc(path: string) -> ([]u8, Error) {
	if path == "" {
		return nil, Error_Make(.Invalid_Argument, -1, "the source path is empty")
	}


	file, open_err := os.open(path)
	if open_err != nil {
		return nil, Error_Make(.File_Read_Failed, -1, "could not open %s: %v", path, open_err)
	}
	defer os.close(file)
	info, stat_err := os.fstat(file, context.allocator)
	if stat_err != nil {
		return nil, Error_Make(.File_Read_Failed, -1, "could not inspect %s: %v", path, stat_err)
	}
	defer os.file_info_delete(info, context.allocator)
	if info.type != .Regular {
		return nil, Error_Make(.File_Read_Failed, -1, "%s is not a regular file", path)
	}
	if info.size < 0 || u64(info.size) > u64(KINE_MAX_STREAM_BYTES) {
		return nil, Error_Make(
			.Stream_Too_Large,
			0,
			"file %s exceeds the %d byte stream limit",
			path,
			KINE_MAX_STREAM_BYTES,
		)
	}
	data := make([]u8, int(info.size))
	complete := false
	defer if !complete {delete(data)}
	read := 0
	for read < len(data) {
		count, read_err := os.read(file, data[read:read + min(len(data) - read, 1 << 20)])
		if read_err != nil || count <= 0 {
			return nil, Error_Make(
				.File_Read_Failed,
				-1,
				"file %s was truncated during read",
				path,
			)
		}
		read += count
	}
	probe: [1]u8
	n, probe_err := os.read(file, probe[:])
	if n != 0 || (probe_err != nil && probe_err != .EOF) {
		return nil, Error_Make(.Stream_Too_Large, 0, "file %s grew while it was being read", path)
	}
	complete = true
	return data, Error_None
}
