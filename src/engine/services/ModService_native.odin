#+build !js
package services

import "core:fmt"
import "core:os"
import "core:strings"

mod_platform_default_folder :: proc() -> string {
	data_dir, err := os.user_data_dir(context.temp_allocator)
	if err != nil {return ""}
	joined, join_err := os.join_path({data_dir, "Kinemium", "Mods"}, context.allocator)
	if join_err != nil {return ""}
	return joined
}

mod_platform_read :: proc(folder, id: string) -> ([]u8, string) {
	path, join_err := os.join_path({folder, fmt.tprintf("%s.kine", id)}, context.temp_allocator)
	if join_err != nil {return nil, "invalid mod path"}
	info, stat_err := os.stat(path, context.temp_allocator)
	if stat_err != nil {return nil, fmt.tprintf("mod %q wasn't found", id)}
	if info.size > MOD_MAX_FILE_SIZE {return nil, "the mod is larger than 64 MiB"}
	data, read_err := os.read_entire_file(path, context.allocator)
	if read_err != nil {return nil, fmt.tprintf("mod %q couldn't be read", id)}
	return data, ""
}

mod_platform_list :: proc(folder: string) -> [dynamic]string {
	ids: [dynamic]string
	entries, read_err := os.read_directory_by_path(folder, -1, context.allocator)
	if read_err != nil {return ids}
	defer os.file_info_slice_delete(entries, context.allocator)
	for entry in entries {
		if os.is_directory(entry.fullpath) || !strings.has_suffix(entry.name, ".kine") {continue}
		append(&ids, strings.clone(entry.name[:len(entry.name) - 5]))
	}
	return ids
}
