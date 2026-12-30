#+build !js

package serializer

import assetstore "../assetstore"
import "core:path/filepath"
import "core:slice"
import "core:strings"

serializer_note_gltf_sidecars :: proc(w: ^Writer, gltf_id, authored: string, data: []u8) {
	hint := assetstore.Format_Hint(authored)
	defer delete(hint)
	if hint != "gltf" {return}

	source_path := authored
	resolved: string
	defer delete(resolved)
	if strings.has_prefix(authored, assetstore.PROJECT_ASSET_SCHEME) ||
	   strings.has_prefix(authored, "file://") {
		resolved = assetstore.Resolve_Path(authored)
		source_path = resolved
	}
	if source_path == "" {return}
	source_dir := filepath.dir(source_path)
	uris := assetstore.Gltf_External_Uris(data)
	defer {
		for uri in uris {delete(uri)}
		delete(uris)
	}
	for uri in uris {
		if sibling, found := assetstore.Find_Project_Sibling(authored, uri); found {
			note_asset(w, sibling.id)
			continue
		}
		path, path_err := filepath.join([]string{source_dir, uri}, context.temp_allocator)
		if path_err != nil {continue}
		sidecar_key := assetstore.Gltf_Sidecar_Key(gltf_id, uri)
		if sidecar_key == "" {continue}
		if existing, found := assetstore.Find_Path_File(sidecar_key); found {
			note_asset(w, existing.id)
			delete(sidecar_key)
			continue
		}
		if source_asset, found := assetstore.Find_Path_File(path); found {
			_ = note_path_asset(w, sidecar_key, slice.clone(source_asset.bytes))
			delete(sidecar_key)
			continue
		}
		if sidecar_data, found := assetstore.Read_Asset_File(path); found {
			_ = note_path_asset(w, sidecar_key, sidecar_data)
		}
		delete(sidecar_key)
	}
}
