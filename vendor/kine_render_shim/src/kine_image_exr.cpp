#include "kine_image_internal.h"

#include <algorithm>
#include <climits>
#include <string>

extern "C" int kine_exr_inflate(char *target, int size, const char *source, int length) {
	return kine_image::inflateZlib({reinterpret_cast<const uint8_t *>(source), size_t(length)},
			   reinterpret_cast<uint8_t *>(target), size_t(size))
		? size
		: -1;
}

extern "C" unsigned char *kine_exr_deflate(unsigned char *, int, int *, int) {
	return nullptr;
}

#define stbi_zlib_decode_buffer kine_exr_inflate
#define stbi_zlib_compress kine_exr_deflate
#define TINYEXR_USE_MINIZ 0
#define TINYEXR_USE_STB_ZLIB 1
#define TINYEXR_IMPLEMENTATION
#include <tinyexr.h>

namespace kine_image {

struct ExrFile {
	EXRHeader header;
	EXRImage image;

	ExrFile() {
		InitEXRHeader(&header);
		InitEXRImage(&image);
	}
	~ExrFile() {
		FreeEXRImage(&image);
		FreeEXRHeader(&header);
	}
	ExrFile(const ExrFile &) = delete;
	ExrFile &operator=(const ExrFile &) = delete;
};

struct ExrChannels {
	int index[4] = {-1, -1, -1, -1};
};

static bool succeeded(int status, const char *reason) {
	if (reason)
		FreeEXRErrorMessage(reason);
	return status == TINYEXR_SUCCESS;
}

static int findChannel(const EXRHeader &header, const std::string &name) {
	for (int index = 0; index < header.num_channels; ++index)
		if (name == header.channels[index].name)
			return index;
	return -1;
}

static ExrChannels chooseChannels(const EXRHeader &header) {
	std::string layer;
	for (int index = 0; index < header.num_channels && findChannel(header, "R") < 0; ++index) {
		const std::string name = header.channels[index].name;
		if (name.size() > 2 && name.compare(name.size() - 2, 2, ".R") == 0 &&
			(layer.empty() || name.find("Combined") != std::string::npos))
			layer = name.substr(0, name.size() - 1);
	}
	ExrChannels channels;
	constexpr const char *NAMES[] = {"R", "G", "B", "A"};
	for (int slot = 0; slot < 4; ++slot)
		channels.index[slot] = findChannel(header, layer + NAMES[slot]);
	if (channels.index[0] < 0) {
		const int luminance = std::max(findChannel(header, "Y"), 0);
		std::fill(channels.index, channels.index + 3, luminance);
	}
	return channels;
}

static void copyPixels(const ExrChannels &channels, unsigned char **planes, uint32_t planeWidth, uint32_t planeHeight,
	uint32_t left, uint32_t top, Image &out) {
	for (uint32_t y = 0; y < planeHeight && top + y < uint32_t(out.height); ++y) {
		for (uint32_t x = 0; x < planeWidth && left + x < uint32_t(out.width); ++x) {
			uint8_t *pixel = out.at(left + x, top + y);
			const size_t position = size_t(y) * planeWidth + x;
			for (int slot = 0; slot < 4; ++slot) {
				const int channel = channels.index[slot];
				const float value = channel < 0 ? float(slot == 3) : reinterpret_cast<float **>(planes)[channel][position];
				pixel[slot] = slot == 3 ? uint8_t(std::clamp(value, 0.0f, 1.0f) * 255.0f + 0.5f) : encodeLight(value);
			}
		}
	}
}

bool decodeExr(Bytes source, Image &out) {
	EXRVersion version;
	const char *reason = nullptr;
	ExrFile file;
	if (ParseEXRVersionFromMemory(&version, source.data, source.size) != TINYEXR_SUCCESS || version.multipart ||
		version.non_image)
		return false;
	if (!succeeded(ParseEXRHeaderFromMemory(&file.header, &version, source.data, source.size, &reason), reason))
		return false;
	const EXRBox2i &window = file.header.data_window;
	const int64_t width = int64_t(window.max_x) - window.min_x + 1, height = int64_t(window.max_y) - window.min_y + 1;
	if (width <= 0 || height <= 0 || file.header.num_channels <= 0 || !out.allocate(uint64_t(width), uint64_t(height)))
		return false;
	for (int index = 0; index < file.header.num_channels; ++index)
		file.header.requested_pixel_types[index] = TINYEXR_PIXELTYPE_FLOAT;
	reason = nullptr;
	if (!succeeded(LoadEXRImageFromMemory(&file.image, &file.header, source.data, source.size, &reason), reason)) {
		InitEXRImage(&file.image);
		return false;
	}
	std::memset(out.pixels, 0, size_t(width * height * 4));
	const ExrChannels channels = chooseChannels(file.header);
	if (file.image.images)
		copyPixels(channels, file.image.images, uint32_t(width), uint32_t(height), 0, 0, out);
	for (int index = 0; file.image.tiles && index < file.image.num_tiles; ++index) {
		const EXRTile &tile = file.image.tiles[index];
		if (tile.images && tile.offset_x >= 0 && tile.offset_y >= 0)
			copyPixels(channels, tile.images, uint32_t(file.header.tile_size_x), uint32_t(file.header.tile_size_y),
				uint32_t(tile.offset_x) * file.header.tile_size_x, uint32_t(tile.offset_y) * file.header.tile_size_y, out);
	}
	return file.image.images || file.image.tiles;
}

}

extern "C" float *Kine_Image_DecodeExrHeights(const void *data, size_t size, int32_t *width, int32_t *height) {
	float *pixels = nullptr;
	const char *reason = nullptr;
	int w = 0, h = 0;
	const int status = LoadEXRFromMemory(&pixels, &w, &h, static_cast<const unsigned char *>(data), size, &reason);
	if (reason)
		FreeEXRErrorMessage(reason);
	if (status != TINYEXR_SUCCESS || !pixels)
		return nullptr;
	for (size_t i = 1, count = size_t(w) * size_t(h); i < count; ++i)
		pixels[i] = pixels[i * 4];
	*width = w;
	*height = h;
	return pixels;
}

extern "C" void Kine_Image_FreeHeights(float *heights) {
	free(heights);
}
