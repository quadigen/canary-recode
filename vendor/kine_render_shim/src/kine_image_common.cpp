#include "kine_image_internal.h"

#include <climits>

#define STB_IMAGE_STATIC
#define STB_IMAGE_IMPLEMENTATION
#include <stb_image.h>

namespace kine_image {

bool inflateZlib(Bytes source, uint8_t *target, size_t size) {
	if (source.size > INT_MAX || size > INT_MAX)
		return false;
	return stbi_zlib_decode_buffer(reinterpret_cast<char *>(target), int(size),
			   reinterpret_cast<const char *>(source.data), int(source.size)) == int(size);
}

bool decodeCommon(Bytes source, Image &out) {
	int channels = 0, width = 0, height = 0;
	if (source.size > INT_MAX ||
		!stbi_info_from_memory(source.data, int(source.size), &width, &height, &channels) || width <= 0 || height <= 0 ||
		uint32_t(width) > MAX_SIDE || uint32_t(height) > MAX_SIDE || uint64_t(width) * uint64_t(height) > MAX_PIXELS)
		return false;
	out.width = width;
	out.height = height;
	if (out.measureOnly)
		return false;
	out.pixels = stbi_load_from_memory(source.data, int(source.size), &out.width, &out.height, &channels, 4);
	return out.pixels != nullptr;
}

}
