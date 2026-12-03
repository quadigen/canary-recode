#+build js

package assetstore

Gltf_External_Uris :: proc(data: []u8) -> [dynamic]string {
	return {}
}

Gltf_Sidecar_Key :: proc(id, uri: string) -> string {
	return ""
}

Read_Asset_File :: proc(path: string) -> ([]u8, bool) {
	return nil, false
}

Materialize :: proc(id: string) -> (string, bool) {
	return "", false
}

Purge_Cache :: proc() -> bool {
	return true
}

resolve_project_path :: proc(uri: string) -> string {
	return ""
}
