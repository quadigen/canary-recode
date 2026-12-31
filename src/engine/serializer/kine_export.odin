package serializer

import classes "../classes"
import vm "../vm"
import "core:fmt"
import "core:strings"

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
	kept: [dynamic]string
	defer {
		for id in kept {delete(id)}
		delete(kept)
	}
	root, err := Deserialize_From_Data(
		registry,
		L,
		nil,
		data,
		&terrain,
		nil,
		&scenes,
		&start_scene,
		kept_assets = &kept,
	)
	if !Error_Is_None(err) {
		return nil, err
	}
	if root == nil {
		return nil, Error_Make(.Internal, -1, "the stream decoded but produced no root instance")
	}
	defer classes.Destroy_Hierarchy(root)
	// Scripts can build a file name at run time, so a file that no property
	// names is still part of the game.
	carried := Project_File_Ids(data)
	defer {
		for id in carried {delete(id)}
		delete(carried)
	}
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
		carried_assets = carried[:],
		kept_assets = kept[:],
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

	kept: [dynamic]string
	defer {
		for id in kept {delete(id)}
		delete(kept)
	}
	root, err := Deserialize_From_Data(
		registry,
		L,
		nil,
		data,
		&terrain,
		nil,
		&scenes,
		&start_scene,
		kept_assets = &kept,
	)
	if !Error_Is_None(err) {
		return nil, Error_Take(&err)
	}
	if root == nil {
		return nil, Error_Make(.Internal, -1, "the stream decoded but produced no root instance")
	}
	defer classes.Destroy_Hierarchy(root)
	carried := Project_File_Ids(data, client = true)
	defer {
		for id in carried {delete(id)}
		delete(carried)
	}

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
		carried_assets = carried[:],
		kept_assets = kept[:],
	)
}

Data_Mentions :: proc(data: []u8, text: string) -> bool {
	if !is_zstd_frame(data) {return strings.contains(string(data), text)}
	raw, err := decompress_kine(data)
	defer Error_Delete(&err)
	defer delete(raw)
	return strings.contains(string(raw), text)
}

Script_Language_Users :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	data: []u8,
) -> (
	names: [dynamic]string,
	err: Error,
) {
	scenes: [dynamic]Kine_Scene
	defer Kine_Scenes_Destroy(&scenes)
	if !Data_Mentions(data, "Language") {return}
	root: ^classes.Object
	root, err = Deserialize_From_Data(registry, L, nil, data, scenes = &scenes)
	if !Error_Is_None(err) || root == nil {return}
	defer classes.Destroy_Hierarchy(root)
	script_language_users_collect(root, &names)
	for scene in scenes {
		inner, inner_err := Script_Language_Users(registry, L, scene.data)
		if !Error_Is_None(inner_err) {Error_Delete(&inner_err)}
		append(&names, ..inner[:])
		delete(inner)
	}
	return
}

@(private)
script_language_users_collect :: proc(object: ^classes.Object, names: ^[dynamic]string) {
	if common := classes.Script_Common_Of(object); common != nil && common.language != "" {
		append(
			names,
			fmt.aprintf("%s (%s)", classes.Get_Full_Name(object), classes.Script_Language_Name(common)),
		)
	}
	for child in object.children {script_language_users_collect(child, names)}
}
