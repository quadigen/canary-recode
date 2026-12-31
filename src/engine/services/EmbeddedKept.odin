package services

import assetstore "../assetstore"
import serializer "../serializer"

Embedded_Kept_Elsewhere :: struct {
	scene: string,
	ids:   [dynamic]string,
}

Embedded_Kept_Elsewhere_List :: proc(scenes: ^SceneService) -> [dynamic]Embedded_Kept_Elsewhere {
	result: [dynamic]Embedded_Kept_Elsewhere
	if scenes == nil {return result}
	add :: proc(result: ^[dynamic]Embedded_Kept_Elsewhere, scene: string, data: []u8) {
		if len(data) == 0 {return}
		entry := Embedded_Kept_Elsewhere{scene = scene}
		serializer.Kept_Asset_Ids(data, &entry.ids)
		append(result, entry)
	}
	if scenes.active != "" {add(&result, serializer.KINE_MAIN_SCENE, scenes.main_data)}
	for scene in scenes.scenes {
		if scene.name != scenes.active {add(&result, scene.name, scene.data)}
	}
	return result
}

Embedded_Kept_Elsewhere_Destroy :: proc(list: [dynamic]Embedded_Kept_Elsewhere) {
	for entry in list {
		for id in entry.ids {delete(id)}
		delete(entry.ids)
	}
	delete(list)
}

Embedded_Kept_Scene :: proc(list: []Embedded_Kept_Elsewhere, id: string) -> string {
	for entry in list {
		for saved in entry.ids {if saved == id {return entry.scene}}
	}
	return ""
}

Embedded_Kept_Assets :: proc(scenes: ^SceneService) -> [dynamic]string {
	kept: [dynamic]string
	for index in 0 ..< assetstore.Count() {
		entry, _ := assetstore.At(index)
		if entry.kept {append(&kept, entry.id)}
	}
	if len(kept) == 0 {return kept}
	elsewhere := Embedded_Kept_Elsewhere_List(scenes)
	defer Embedded_Kept_Elsewhere_Destroy(elsewhere)
	#reverse for id, index in kept {
		if Embedded_Kept_Scene(elsewhere[:], id) != "" {ordered_remove(&kept, index)}
	}
	return kept
}
