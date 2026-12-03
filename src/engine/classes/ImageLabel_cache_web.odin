#+build js
package classes

// Browser builds do not have access to the native per-user image cache.
// Browser-owned assets are resolved through the asset store instead.
ImageLabel_Resolve_Cached_Roblox_Image :: proc(uri: string) -> ([]u8, bool) {
	return nil, false
}
