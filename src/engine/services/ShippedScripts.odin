package services

import classes "../classes"
import serializer "../serializer"
import vm "../vm"
import "core:crypto/hash"
import "core:strings"

SHIPPED_SCRIPT_MARK :: "\x00kinemium-shipped-script:"
SHIPPED_SCRIPT_MARK_SIZE :: len(SHIPPED_SCRIPT_MARK) + 32

@(private)
shipped_script_hash :: proc(source: string) -> (digest: [32]u8) {
	hash.hash_string_to_buffer(.SHA256, source, digest[:])
	return
}

@(private)
shipped_script_mark :: proc(source: string) -> (mark: [SHIPPED_SCRIPT_MARK_SIZE]u8) {
	digest := shipped_script_hash(source)
	copy(mark[:], SHIPPED_SCRIPT_MARK)
	copy(mark[len(SHIPPED_SCRIPT_MARK):], digest[:])
	return
}

@(private)
shipped_script_receive :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	object: ^classes.Object,
	bytes: []u8,
) -> bool {
	if len(bytes) != SHIPPED_SCRIPT_MARK_SIZE ||
	   !strings.has_prefix(string(bytes), SHIPPED_SCRIPT_MARK) {return false}
	digest: [32]u8
	copy(digest[:], bytes[len(SHIPPED_SCRIPT_MARK):])
	registry := service.data_model.registry
	source, found := registry.classes.shipped_scripts[digest]
	if !found {
		ScriptContext_Report_Language_Error(
			registry,
			object,
			"this script's code didn't come with the game, and only Luau code can be sent by a server",
			0,
			0,
		)
		return true
	}
	classes.Script_Common_Set_Source(L, classes.Script_Common_Of(object), source)
	return true
}

Shipped_Scripts_Collect :: proc(registry: ^classes.Registry, object: ^classes.Object) {
	if object == nil {return}
	if common := classes.Script_Common_Of(object);
	   common != nil && common.language != "" && !common.remote_source {
		digest := shipped_script_hash(common.source)
		if digest not_in registry.shipped_scripts {
			registry.shipped_scripts[digest] = strings.clone(common.source)
		}
	}
	for child in object.children {Shipped_Scripts_Collect(registry, child)}
}

Shipped_Scripts_Collect_Data :: proc(registry: ^classes.Registry, L: ^vm.State, data: []u8) {
	if !serializer.Data_Mentions(data, "Language") {return}
	scenes: [dynamic]serializer.Kine_Scene
	defer serializer.Kine_Scenes_Destroy(&scenes)
	root, err := serializer.Deserialize_From_Data(registry, L, nil, data, scenes = &scenes)
	defer serializer.Error_Delete(&err)
	if root == nil {return}
	Shipped_Scripts_Collect(registry, root)
	classes.Destroy_Hierarchy(root)
	for scene in scenes {Shipped_Scripts_Collect_Data(registry, L, scene.data)}
}
