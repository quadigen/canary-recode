#+build !js
package services

import "core:fmt"
import "core:path/filepath"
import "core:strings"

import assetstore "../assetstore"
import classes "../classes"
import platform "../platform"
import vm "../vm"

AssetService_Import_Native :: proc(path: string) -> (string, assetstore.Asset_Kind, string) {
	extension := strings.to_lower(filepath.ext(path))
	kind: assetstore.Asset_Kind
	switch extension {
	case ".wav", ".ogg", ".mp3", ".flac", ".aiff", ".opus":
		kind = .Audio
	case:
		if assetstore.Is_Texture_Extension(strings.trim_prefix(extension, ".")) {
			kind = .Texture
			break
		}
		return "", .Unknown, strings.clone(fmt.tprintf("unsupported asset type %q", extension))
	}

	data, found := assetstore.Read_Asset_File(path)
	if !found || len(data) == 0 {
		if data != nil {delete(data)}
		return "", .Unknown, strings.clone(
			"file could not be read or exceeds the asset size limit",
		)
	}

	id := assetstore.Register(data, path, kind)
	if id == "" {return "", .Unknown, strings.clone("asset could not be registered")}
	defer delete(id)
	return assetstore.Make_Uri(id), kind, ""
}

AssetService_Assign_Imported_File :: proc(
	registry: ^Registry,
	L: ^vm.State,
	uri: string,
	kind: assetstore.Asset_Kind,
) -> int {
	if registry == nil || L == nil {return 0}
	descriptor := Find_Service(registry, "Selection")
	if descriptor == nil || descriptor.object == nil {return 0}
	selection := cast(^Selection)descriptor.object
	assigned := 0
	for object in selection.selected {
		if object == nil || object.destroyed {continue}
		property := ""
		if kind == .Texture {
			if classes.Is_A(object, "ImageLabel") || classes.Is_A(object, "ImageButton") {
				property = "Image"
			} else if classes.Is_A(object, "Decal") || classes.Is_A(object, "Texture") {
				property = "Texture"
			}
		} else if kind == .Audio && classes.Is_A(object, "Sound") {
			property = "SoundId"
		}
		if property == "" {continue}
		stack_top := vm.StackTop(L)
		classes.Push_Object(L, object)
		vm.PushString(L, uri)
		vm.SetField(L, -2, property)
		vm.SetStackTop(L, stack_top)
		assigned += 1
	}
	return assigned
}

AssetService_Handle_Drop :: proc(registry: ^Registry, L: ^vm.State, event: platform.Event) {
	if registry == nil || L == nil || event.type != .DROP_FILE || event.drop.data == nil {return}
	path := string(event.drop.data)
	uri, kind, message := AssetService_Import_Native(path)
	if message != "" {
		fmt.eprintf("[AssetService] import failed: %s (%s)\n", path, message)
		delete(message)
		return
	}
	defer delete(uri)
	assigned := AssetService_Assign_Imported_File(registry, L, uri, kind)
	if assigned == 0 {
		fmt.eprintf(
			"[AssetService] imported %s; select an ImageLabel, Decal, Texture or Sound to assign dropped assets\n",
			uri,
		)
	} else {
		fmt.eprintf(
			"[AssetService] imported %s and assigned it to %d selected instance(s)\n",
			uri,
			assigned,
		)
	}
}
