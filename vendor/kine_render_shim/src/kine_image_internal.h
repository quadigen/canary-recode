#pragma once

#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <cstring>

namespace kine_image {

constexpr uint32_t MAX_SIDE = 16384;
constexpr uint64_t MAX_PIXELS = 1ull << 28;

struct Bytes {
	const uint8_t *data = nullptr;
	size_t size = 0;

	bool has(uint64_t offset, uint64_t length) const {
		return offset <= size && length <= size - offset;
	}
	uint8_t u8(size_t offset) const {
		return offset < size ? data[offset] : uint8_t(0);
	}
	uint16_t u16(size_t offset) const {
		return has(offset, 2) ? uint16_t(data[offset] | data[offset + 1] << 8) : uint16_t(0);
	}
	uint32_t u32(size_t offset) const {
		return has(offset, 4) ? uint32_t(u16(offset)) | uint32_t(u16(offset + 2)) << 16 : 0u;
	}
	uint64_t u64(size_t offset) const {
		return uint64_t(u32(offset)) | uint64_t(u32(offset + 4)) << 32;
	}
	uint32_t big32(size_t offset) const {
		return uint32_t(u8(offset)) << 24 | uint32_t(u8(offset + 1)) << 16 | uint32_t(u8(offset + 2)) << 8 | u8(offset + 3);
	}
	bool starts(const void *magic, size_t length, size_t offset = 0) const {
		return has(offset, length) && std::memcmp(data + offset, magic, length) == 0;
	}
};

struct Image {
	uint8_t *pixels = nullptr;
	int32_t width = 0;
	int32_t height = 0;
	bool measureOnly = false;

	bool allocate(uint64_t w, uint64_t h) {
		if (w == 0 || h == 0 || w > MAX_SIDE || h > MAX_SIDE || w * h > MAX_PIXELS)
			return false;
		width = int32_t(w);
		height = int32_t(h);
		if (measureOnly)
			return false;
		pixels = static_cast<uint8_t *>(std::malloc(size_t(w * h * 4)));
		return pixels != nullptr;
	}
	void release() {
		std::free(pixels);
		pixels = nullptr;
	}
	uint8_t *at(uint32_t x, uint32_t y) {
		return pixels + (size_t(y) * size_t(width) + x) * 4;
	}
};

enum class Texel {
	Unknown,
	Bc1,
	Bc2,
	Bc3,
	Bc4,
	Bc4Signed,
	Bc5,
	Bc5Signed,
	Bc6,
	Bc6Signed,
	Bc7,
	Etc1,
	Etc2Rgb,
	Etc2Punchthrough,
	Etc2Rgba,
	EacR,
	EacRg,
	R8,
	Rg8,
	Rgb8,
	Bgr8,
	Rgba8,
	Bgra8,
	Bgrx8,
	R16,
	Rg16,
	Rgba16,
	R16f,
	Rg16f,
	Rgba16f,
	R32f,
	Rg32f,
	Rgb32f,
	Rgba32f,
	Rgb10a2,
	R11g11b10f,
	Rgb9e5,
	B5g6r5,
	B5g5r5a1,
	B4g4r4a4,
};

uint8_t encodeLight(float value);
uint64_t surfaceBytes(Texel texel, uint32_t width, uint32_t height, uint32_t rowAlignment);
bool decodeSurface(Texel texel, Bytes source, uint32_t width, uint32_t height, uint32_t rowAlignment, Image &out);

bool decodeDds(Bytes source, Image &out);
bool decodeKtx1(Bytes source, Image &out);
bool decodeKtx2(Bytes source, Image &out);
bool decodeBasis(Bytes source, Image &out);
bool decodeWebp(Bytes source, Image &out);
bool decodeExr(Bytes source, Image &out);
bool decodeQoi(Bytes source, Image &out);
bool decodeIco(Bytes source, Image &out);
bool decodeCommon(Bytes source, Image &out);
bool inflateZlib(Bytes source, uint8_t *target, size_t size);

}
