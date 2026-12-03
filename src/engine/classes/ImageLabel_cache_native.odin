#+build !js
package classes

import "core:fmt"
import "core:os"
import "core:path/filepath"
import strings "core:strings"

ImageLabel_Resolve_Cached_Roblox_Image :: proc(uri: string) -> ([]u8, bool) {
	prefix := "rbxassetid://"
	if !strings.has_prefix(uri, prefix) {return nil, false}
	id := uri[len(prefix):]
	if len(id) == 0 || len(id) > 20 {return nil, false}
	for ch in id {
		if ch < '0' || ch > '9' {return nil, false}
	}
	data_dir, err := os.user_data_dir(context.allocator)
	if err != nil {return nil, false}
	defer delete(data_dir)
	name := fmt.tprintf("%s.bin", id)
	path, join_error := filepath.join(
		[]string{data_dir, "Kinemium", "roblox-image-cache", name},
		context.allocator,
	)
	if join_error != nil {return nil, false}
	defer delete(path)
	data, read_error := os.read_entire_file(path, context.allocator)
	if read_error != nil {return nil, false}
	if len(data) == 0 || len(data) > 8 * 1024 * 1024 {
		delete(data)
		return nil, false
	}
	return data, true
}
