package serializer

import classes "../classes"
import vm "../vm"

Is_Export_Format :: proc(data: []u8) -> bool {
	raw := data
	decompressed: []u8
	defer delete(decompressed)
	if is_zstd_frame(data) {
		expanded, err := decompress_kine(data)
		defer Error_Delete(&err)
		if !Error_Is_None(err) {return false}
		decompressed = expanded
		raw = expanded
	}
	return len(raw) >= 5 && string(raw[:4]) == KINE_MAGIC && is_export_version(raw[4])
}

Convert_To_Exported :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	data: []u8,
	exclude_child: proc(parent: ^classes.Object, object: ^classes.Object) -> bool = nil,
) -> (
	[]u8,
	Error,
) {
	if Is_Export_Format(data) && exclude_child == nil {
		return Repack_File_Data(data, 0)
	}
	terrain: Kine_Terrain
	defer Kine_Terrain_Destroy(&terrain)
	scenes: [dynamic]Kine_Scene
	defer Kine_Scenes_Destroy(&scenes)
	start_scene: string
	defer delete(start_scene)
	root, err := Deserialize_From_Data(
		registry,
		L,
		nil,
		data,
		&terrain,
		nil,
		&scenes,
		&start_scene,
	)
	if !Error_Is_None(err) {
		return nil, err
	}
	if root == nil {
		return nil, Error_Make(.Internal, -1, "the stream decoded but produced no root instance")
	}
	defer classes.Destroy_Hierarchy(root)
	for &scene in scenes {
		converted, convert_err := Convert_To_Exported(registry, L, scene.data, exclude_child)
		if !Error_Is_None(convert_err) {
			return nil, convert_err
		}
		delete(scene.data)
		scene.data = converted
	}
	return Serialize(
		registry,
		L,
		root,
		exclude_child = exclude_child,
		terrain = &terrain,
		format_version = u8(KINE_EXPORT_VERSION),
		scenes = scenes[:],
		start_scene = start_scene,
	)
}


Client_Export_Exclude_Child :: proc(parent: ^classes.Object, object: ^classes.Object) -> bool {
	if object == nil {
		return false
	}

	class_name := classes.Get_Class_Name(object)
	if class_name == "ServerScriptService" || class_name == "ServerStorage" {
		return true
	}

	kind, is_script := classes.Script_Kind_Of(object)
	return is_script && kind == .Script && !classes.Script_Runs_On_Client(object, kind)
}


Filter_Data :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	data: []u8,
	exclude_child: proc(parent: ^classes.Object, object: ^classes.Object) -> bool,
) -> (
	[]u8,
	Error,
) {
	raw := data
	decompressed: []u8
	defer delete(decompressed)
	if is_zstd_frame(data) {
		expanded, decompress_err := decompress_kine(data)
		defer Error_Delete(&decompress_err)
		if !Error_Is_None(decompress_err) {
			return nil, Error_Take(&decompress_err)
		}
		decompressed = expanded
		raw = expanded
	}
	if len(raw) < 5 || string(raw[:4]) != KINE_MAGIC {
		return nil, Error_Make(.Invalid_Argument, -1, "the stream is not a valid KINE file")
	}
	format_version := raw[4]

	terrain: Kine_Terrain
	defer Kine_Terrain_Destroy(&terrain)
	scenes: [dynamic]Kine_Scene
	defer Kine_Scenes_Destroy(&scenes)
	start_scene: string
	defer delete(start_scene)

	root, err := Deserialize_From_Data(
		registry,
		L,
		nil,
		data,
		&terrain,
		nil,
		&scenes,
		&start_scene,
	)
	if !Error_Is_None(err) {
		return nil, Error_Take(&err)
	}
	if root == nil {
		return nil, Error_Make(.Internal, -1, "the stream decoded but produced no root instance")
	}
	defer classes.Destroy_Hierarchy(root)

	for &scene in scenes {
		filtered_scene, filter_err := Filter_Data(registry, L, scene.data, exclude_child)
		if !Error_Is_None(filter_err) {
			return nil, Error_Take(&filter_err)
		}
		delete(scene.data)
		scene.data = filtered_scene
	}

	return Serialize(
		registry,
		L,
		root,
		exclude_child = exclude_child,
		terrain = &terrain,
		format_version = format_version,
		scenes = scenes[:],
		start_scene = start_scene,
	)
}
