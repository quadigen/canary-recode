#include "kine_image_internal.h"
#include <kine_image_codec.h>
#ifdef __EMSCRIPTEN__
#include "kine_memory_files.h"
#endif

#include <filesystem>
#include <fstream>
#include <iterator>
#include <vector>

namespace kine_image {

static bool decode(Bytes source, Image &out) {
	if (source.starts("DDS ", 4))
		return decodeDds(source, out);
	if (source.starts("\xABKTX 11\xBB\r\n\x1A\n", 12))
		return decodeKtx1(source, out);
	if (source.starts("\xABKTX 20\xBB\r\n\x1A\n", 12))
		return decodeKtx2(source, out);
	if (source.starts("RIFF", 4) && source.starts("WEBP", 4, 8))
		return decodeWebp(source, out);
	if (source.starts("\x76\x2F\x31\x01", 4))
		return decodeExr(source, out);
	if (source.starts("qoif", 4))
		return decodeQoi(source, out);
	if (source.starts("\0\0\1\0", 4) && source.u16(4) > 0 && source.u8(9) == 0)
		return decodeIco(source, out);
	return decodeCommon(source, out);
}

}

extern "C" uint8_t *Kine_Image_Decode(const void *data, size_t size, int32_t *width, int32_t *height) {
	kine_image::Image image;
	if (!data || size == 0 || !width || !height ||
		!kine_image::decode({static_cast<const uint8_t *>(data), size}, image)) {
		image.release();
		return nullptr;
	}
	*width = image.width;
	*height = image.height;
	return image.pixels;
}

extern "C" uint8_t *Kine_Image_DecodeFile(const char *path, int32_t *width, int32_t *height) {
	if (!path || !*path)
		return nullptr;
#ifdef __EMSCRIPTEN__
	if (const auto stored = kine_memory_files::find(path); !stored.empty())
		return Kine_Image_Decode(stored.data(), stored.size(), width, height);
#endif
	std::ifstream file(std::filesystem::path(reinterpret_cast<const char8_t *>(path)), std::ios::binary);
	const std::vector<char> bytes{std::istreambuf_iterator<char>(file), std::istreambuf_iterator<char>()};
	return Kine_Image_Decode(bytes.data(), bytes.size(), width, height);
}

extern "C" bool Kine_Image_Info(const void *data, size_t size, int32_t *width, int32_t *height) {
	kine_image::Image image;
	image.measureOnly = true;
	if (!data || size == 0 || !width || !height)
		return false;
	kine_image::decode({static_cast<const uint8_t *>(data), size}, image);
	image.release();
	*width = image.width;
	*height = image.height;
	return image.width > 0 && image.height > 0;
}

extern "C" void Kine_Image_Free(uint8_t *pixels) {
	std::free(pixels);
}
