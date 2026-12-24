#include "kine_image_internal.h"

#include <algorithm>
#include <cmath>

#define BCDEC_STATIC
#define BCDEC_BC4BC5_PRECISE
#define BCDEC_IMPLEMENTATION
#include <bcdec.h>
#define ETCDEC_STATIC
#define ETCDEC_IMPLEMENTATION
#include <etcdec.h>

namespace kine_image {

static uint8_t quantize(float value) {
	return uint8_t(std::clamp(value, 0.0f, 1.0f) * 255.0f + 0.5f);
}

uint8_t encodeLight(float value) {
	return value > 0.0f ? quantize(std::pow(value, 1.0f / 2.2f)) : uint8_t(0);
}

static float halfToFloat(uint16_t half) {
	const int exponent = half >> 10 & 31;
	const float sign = half & 0x8000 ? -1.0f : 1.0f;
	const float fraction = float(half & 1023);
	if (exponent == 31)
		return fraction != 0.0f ? 0.0f : sign * 65504.0f;
	if (exponent == 0)
		return sign * std::ldexp(fraction, -24);
	return sign * std::ldexp(fraction + 1024.0f, exponent - 25);
}

static float smallFloat(uint32_t value, int mantissaBits) {
	const uint32_t mantissa = value & ((1u << mantissaBits) - 1);
	const int exponent = int(value >> mantissaBits & 31);
	if (exponent == 0)
		return std::ldexp(float(mantissa), -14 - mantissaBits);
	return std::ldexp(float(mantissa + (1u << mantissaBits)), exponent - 15 - mantissaBits);
}

static float readFloat(const uint8_t *source) {
	float value;
	std::memcpy(&value, source, 4);
	return std::isfinite(value) ? value : 0.0f;
}

static uint16_t read16(const uint8_t *source) {
	return uint16_t(source[0] | source[1] << 8);
}

static uint32_t read32(const uint8_t *source) {
	return uint32_t(read16(source)) | uint32_t(read16(source + 2)) << 16;
}

static uint8_t expand(uint32_t value, uint32_t largest) {
	return uint8_t((value * 255 + largest / 2) / largest);
}

static void store(uint8_t *target, uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
	target[0] = r;
	target[1] = g;
	target[2] = b;
	target[3] = a;
}

static void storeNormal(uint8_t *target, float r, float g) {
	const float x = r * 2.0f - 1.0f, y = g * 2.0f - 1.0f;
	const float z = std::sqrt(std::max(1.0f - x * x - y * y, 0.0f));
	store(target, quantize(r), quantize(g), quantize(z * 0.5f + 0.5f), 255);
}

static uint32_t blockBytes(Texel texel) {
	switch (texel) {
		case Texel::Bc1:
		case Texel::Bc4:
		case Texel::Bc4Signed:
		case Texel::Etc1:
		case Texel::Etc2Rgb:
		case Texel::Etc2Punchthrough:
		case Texel::EacR:
			return 8;
		case Texel::Bc2:
		case Texel::Bc3:
		case Texel::Bc5:
		case Texel::Bc5Signed:
		case Texel::Bc6:
		case Texel::Bc6Signed:
		case Texel::Bc7:
		case Texel::Etc2Rgba:
		case Texel::EacRg:
			return 16;
		default:
			return 0;
	}
}

static uint32_t texelBytes(Texel texel) {
	switch (texel) {
		case Texel::R8:
			return 1;
		case Texel::Rg8:
		case Texel::R16:
		case Texel::R16f:
		case Texel::B5g6r5:
		case Texel::B5g5r5a1:
		case Texel::B4g4r4a4:
			return 2;
		case Texel::Rgb8:
		case Texel::Bgr8:
			return 3;
		case Texel::Rgba8:
		case Texel::Bgra8:
		case Texel::Bgrx8:
		case Texel::Rg16:
		case Texel::Rg16f:
		case Texel::R32f:
		case Texel::Rgb10a2:
		case Texel::R11g11b10f:
		case Texel::Rgb9e5:
			return 4;
		case Texel::Rgba16:
		case Texel::Rgba16f:
		case Texel::Rg32f:
			return 8;
		case Texel::Rgb32f:
			return 12;
		case Texel::Rgba32f:
			return 16;
		default:
			return 0;
	}
}

static uint64_t rowBytes(Texel texel, uint32_t width, uint32_t alignment) {
	return (uint64_t(width) * texelBytes(texel) + alignment - 1) / alignment * alignment;
}

uint64_t surfaceBytes(Texel texel, uint32_t width, uint32_t height, uint32_t rowAlignment) {
	if (const uint32_t block = blockBytes(texel))
		return (uint64_t(width) + 3) / 4 * ((uint64_t(height) + 3) / 4) * block;
	return rowBytes(texel, width, rowAlignment) * height;
}

static void decodeBlock(Texel texel, const uint8_t *source, uint8_t *target) {
	float values[4 * 4 * 3] = {};
	const auto channels = [&](int count, bool isSigned) {
		for (int index = 0; index < 16; ++index) {
			float *value = values + index * count;
			for (int channel = 0; channel < count; ++channel)
				value[channel] = isSigned ? value[channel] * 0.5f + 0.5f : value[channel];
			if (count == 2) {
				storeNormal(target + index * 4, value[0], value[1]);
			} else {
				const uint8_t level = quantize(value[0]);
				store(target + index * 4, level, level, level, 255);
			}
		}
	};
	switch (texel) {
		case Texel::Bc1:
			bcdec_bc1(source, target, 16);
			break;
		case Texel::Bc2:
			bcdec_bc2(source, target, 16);
			break;
		case Texel::Bc3:
			bcdec_bc3(source, target, 16);
			break;
		case Texel::Bc7:
			bcdec_bc7(source, target, 16);
			break;
		case Texel::Bc4:
		case Texel::Bc4Signed:
			bcdec_bc4_float(source, values, 4, texel == Texel::Bc4Signed);
			channels(1, texel == Texel::Bc4Signed);
			break;
		case Texel::Bc5:
		case Texel::Bc5Signed:
			bcdec_bc5_float(source, values, 8, texel == Texel::Bc5Signed);
			channels(2, texel == Texel::Bc5Signed);
			break;
		case Texel::Bc6:
		case Texel::Bc6Signed:
			bcdec_bc6h_float(source, values, 12, texel == Texel::Bc6Signed);
			for (int index = 0; index < 16; ++index) {
				const float *value = values + index * 3;
				store(target + index * 4, encodeLight(value[0]), encodeLight(value[1]), encodeLight(value[2]), 255);
			}
			break;
		case Texel::Etc1:
		case Texel::Etc2Rgb:
			etcdec_etc_rgb(source, target, 16);
			break;
		case Texel::Etc2Punchthrough:
			etcdec_etc_rgb_a1(source, target, 16);
			break;
		case Texel::Etc2Rgba:
			etcdec_eac_rgba(source, target, 16);
			break;
		case Texel::EacR:
			etcdec_eac_r11_float(source, values, 16, 0);
			channels(1, false);
			break;
		case Texel::EacRg:
			etcdec_eac_rg11_float(source, values, 32, 0);
			channels(2, false);
			break;
		default:
			break;
	}
}

static void decodeTexel(Texel texel, const uint8_t *s, uint8_t *t) {
	switch (texel) {
		case Texel::R8:
			return store(t, s[0], s[0], s[0], 255);
		case Texel::Rg8:
			return storeNormal(t, s[0] / 255.0f, s[1] / 255.0f);
		case Texel::Rgb8:
			return store(t, s[0], s[1], s[2], 255);
		case Texel::Bgr8:
			return store(t, s[2], s[1], s[0], 255);
		case Texel::Rgba8:
			return store(t, s[0], s[1], s[2], s[3]);
		case Texel::Bgra8:
			return store(t, s[2], s[1], s[0], s[3]);
		case Texel::Bgrx8:
			return store(t, s[2], s[1], s[0], 255);
		case Texel::R16: {
			const uint8_t level = expand(read16(s), 65535);
			return store(t, level, level, level, 255);
		}
		case Texel::Rg16:
			return storeNormal(t, read16(s) / 65535.0f, read16(s + 2) / 65535.0f);
		case Texel::Rgba16:
			return store(t, expand(read16(s), 65535), expand(read16(s + 2), 65535), expand(read16(s + 4), 65535),
				expand(read16(s + 6), 65535));
		case Texel::R16f: {
			const uint8_t level = encodeLight(halfToFloat(read16(s)));
			return store(t, level, level, level, 255);
		}
		case Texel::Rg16f:
			return store(t, encodeLight(halfToFloat(read16(s))), encodeLight(halfToFloat(read16(s + 2))), 0, 255);
		case Texel::Rgba16f:
			return store(t, encodeLight(halfToFloat(read16(s))), encodeLight(halfToFloat(read16(s + 2))),
				encodeLight(halfToFloat(read16(s + 4))), quantize(halfToFloat(read16(s + 6))));
		case Texel::R32f: {
			const uint8_t level = encodeLight(readFloat(s));
			return store(t, level, level, level, 255);
		}
		case Texel::Rg32f:
			return store(t, encodeLight(readFloat(s)), encodeLight(readFloat(s + 4)), 0, 255);
		case Texel::Rgb32f:
			return store(t, encodeLight(readFloat(s)), encodeLight(readFloat(s + 4)), encodeLight(readFloat(s + 8)), 255);
		case Texel::Rgba32f:
			return store(t, encodeLight(readFloat(s)), encodeLight(readFloat(s + 4)), encodeLight(readFloat(s + 8)),
				quantize(readFloat(s + 12)));
		case Texel::Rgb10a2: {
			const uint32_t v = read32(s);
			return store(t, expand(v & 1023, 1023), expand(v >> 10 & 1023, 1023), expand(v >> 20 & 1023, 1023),
				expand(v >> 30, 3));
		}
		case Texel::R11g11b10f: {
			const uint32_t v = read32(s);
			return store(t, encodeLight(smallFloat(v & 2047, 6)), encodeLight(smallFloat(v >> 11 & 2047, 6)),
				encodeLight(smallFloat(v >> 22, 5)), 255);
		}
		case Texel::Rgb9e5: {
			const uint32_t v = read32(s);
			const float scale = std::ldexp(1.0f, int(v >> 27) - 24);
			return store(t, encodeLight(float(v & 511) * scale), encodeLight(float(v >> 9 & 511) * scale),
				encodeLight(float(v >> 18 & 511) * scale), 255);
		}
		case Texel::B5g6r5: {
			const uint32_t v = read16(s);
			return store(t, expand(v >> 11, 31), expand(v >> 5 & 63, 63), expand(v & 31, 31), 255);
		}
		case Texel::B5g5r5a1: {
			const uint32_t v = read16(s);
			return store(t, expand(v >> 10 & 31, 31), expand(v >> 5 & 31, 31), expand(v & 31, 31), v >> 15 ? 255 : 0);
		}
		case Texel::B4g4r4a4: {
			const uint32_t v = read16(s);
			return store(t, expand(v >> 8 & 15, 15), expand(v >> 4 & 15, 15), expand(v & 15, 15), expand(v >> 12, 15));
		}
		default:
			return store(t, 0, 0, 0, 255);
	}
}

bool decodeSurface(Texel texel, Bytes source, uint32_t width, uint32_t height, uint32_t rowAlignment, Image &out) {
	if (texel == Texel::Unknown || width > MAX_SIDE || height > MAX_SIDE ||
		source.size < surfaceBytes(texel, width, height, rowAlignment) || !out.allocate(width, height))
		return false;
	if (const uint32_t block = blockBytes(texel)) {
		const uint8_t *cursor = source.data;
		uint8_t decoded[64];
		for (uint32_t y = 0; y < height; y += 4) {
			for (uint32_t x = 0; x < width; x += 4, cursor += block) {
				decodeBlock(texel, cursor, decoded);
				for (uint32_t row = 0; row < std::min(4u, height - y); ++row)
					std::memcpy(out.at(x, y + row), decoded + row * 16, std::min(4u, width - x) * 4);
			}
		}
		return true;
	}
	const uint64_t stride = rowBytes(texel, width, rowAlignment);
	const uint32_t bytes = texelBytes(texel);
	for (uint32_t y = 0; y < height; ++y)
		for (uint32_t x = 0; x < width; ++x)
			decodeTexel(texel, source.data + y * stride + uint64_t(x) * bytes, out.at(x, y));
	return true;
}

}
