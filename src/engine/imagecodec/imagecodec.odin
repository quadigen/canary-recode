package imagecodec

import kineffi "../bindings"

RGBA_CHANNELS :: 4

@(init)
register_gui_decoder :: proc "contextless" () {
	kineffi.Kine_Skia_Image_SetDecoder(kineffi.Kine_Image_Decode, kineffi.Kine_Image_Free)
}

load_from_memory :: proc(
	data: [^]u8,
	size: i32,
	width, height, channels: ^i32,
	desired_channels: i32,
) -> [^]u8 {
	assert(desired_channels == RGBA_CHANNELS)
	channels^ = RGBA_CHANNELS
	return kineffi.Kine_Image_Decode(data, uint(max(size, 0)), width, height)
}

load :: proc(
	path: cstring,
	width, height, channels: ^i32,
	desired_channels: i32,
) -> [^]u8 {
	assert(desired_channels == RGBA_CHANNELS)
	channels^ = RGBA_CHANNELS
	return kineffi.Kine_Image_DecodeFile(path, width, height)
}

info_from_memory :: proc(data: [^]u8, size: i32, width, height, channels: ^i32) -> i32 {
	channels^ = RGBA_CHANNELS
	return i32(kineffi.Kine_Image_Info(data, uint(max(size, 0)), width, height))
}

image_free :: proc(pixels: [^]u8) {
	kineffi.Kine_Image_Free(pixels)
}
