#+build js
package services

mod_platform_default_folder :: proc() -> string {
	return ""
}

mod_platform_read :: proc(folder, id: string) -> ([]u8, string) {
	return nil, "mods can't be read from files in the web build"
}

mod_platform_list :: proc(folder: string) -> [dynamic]string {
	return nil
}
