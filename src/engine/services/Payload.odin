#+build !js

package services

import "core:fmt"
import "core:os"

Payload_Read_Self :: proc() -> (payload: Payload, ok: bool) {
	if len(payload_self_region) > 0 {
		return Payload_Parse_Region(payload_self_region)
	}
	when #config(KINE_ANDROID, false) {

		apk, found := android_own_apk_path(context.temp_allocator)
		if !found {return {}, false}
		region, region_found := zip_file_read_stored(apk, ANDROID_PAYLOAD_ASSET, 1 << 31 - 1)
		if !region_found {return {}, false}
		if !Payload_Set_Region(region) {
			delete(region)
			return {}, false
		}
		fmt.println(ANDROID_APK_PAYLOAD_MARKER)
		return Payload_Parse_Region(payload_self_region)
	}
	path, path_error := os.get_executable_path(context.temp_allocator)
	if path_error != os.ERROR_NONE {
		return {}, false
	}
	handle, open_error := os.open(path)
	if open_error != os.ERROR_NONE {
		return {}, false
	}
	defer os.close(handle)
	size, size_error := os.file_size(handle)
	if size_error != os.ERROR_NONE || size < PAYLOAD_TAIL_SIZE {
		return {}, false
	}
	tail := make([]u8, PAYLOAD_TAIL_SIZE, context.temp_allocator)
	read, read_error := os.read_at(handle, tail, size - PAYLOAD_TAIL_SIZE)
	if read_error != os.ERROR_NONE || int(read) != PAYLOAD_TAIL_SIZE {
		return {}, false
	}
	if string(tail[PAYLOAD_LEN_FIELD:]) != PAYLOAD_MAGIC {
		return {}, false
	}
	total := payload_read_le_u64(tail, 0)
	if total > u64(size - PAYLOAD_TAIL_SIZE) {
		return {}, false
	}
	payload_self_region = make([]u8, int(total))
	read, read_error = os.read_at(
		handle,
		payload_self_region,
		size - PAYLOAD_TAIL_SIZE - i64(total),
	)
	if read_error != os.ERROR_NONE || int(read) != int(total) {
		payload_self_region = nil
		return {}, false
	}
	return Payload_Parse_Region(payload_self_region)
}
