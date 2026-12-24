#include "kine_image_internal.h"

namespace kine_image {

constexpr uint32_t PIXEL_ALPHA = 0x1;
constexpr uint32_t PIXEL_ALPHA_ONLY = 0x2;
constexpr uint32_t PIXEL_FOURCC = 0x4;
constexpr uint32_t PIXEL_RGB = 0x40;
constexpr uint32_t PIXEL_LUMINANCE = 0x20000;
constexpr size_t HEADER_BYTES = 128;
constexpr size_t EXTENDED_HEADER_BYTES = 148;

static constexpr uint32_t code(const char (&text)[5]) {
	return uint32_t(uint8_t(text[0])) | uint32_t(uint8_t(text[1])) << 8 | uint32_t(uint8_t(text[2])) << 16 |
		uint32_t(uint8_t(text[3])) << 24;
}

static Texel fromFourCC(uint32_t value) {
	switch (value) {
		case code("DXT1"):
			return Texel::Bc1;
		case code("DXT2"):
		case code("DXT3"):
			return Texel::Bc2;
		case code("DXT4"):
		case code("DXT5"):
		case code("RXGB"):
			return Texel::Bc3;
		case code("ATI1"):
		case code("BC4U"):
			return Texel::Bc4;
		case code("BC4S"):
			return Texel::Bc4Signed;
		case code("ATI2"):
		case code("BC5U"):
			return Texel::Bc5;
		case code("BC5S"):
			return Texel::Bc5Signed;
		case 36:
			return Texel::Rgba16;
		case 111:
			return Texel::R16f;
		case 112:
			return Texel::Rg16f;
		case 113:
			return Texel::Rgba16f;
		case 114:
			return Texel::R32f;
		case 115:
			return Texel::Rg32f;
		case 116:
			return Texel::Rgba32f;
		default:
			return Texel::Unknown;
	}
}

static Texel fromDxgi(uint32_t format) {
	switch (format) {
		case 2:
			return Texel::Rgba32f;
		case 6:
			return Texel::Rgb32f;
		case 10:
			return Texel::Rgba16f;
		case 11:
			return Texel::Rgba16;
		case 16:
			return Texel::Rg32f;
		case 24:
			return Texel::Rgb10a2;
		case 26:
			return Texel::R11g11b10f;
		case 27:
		case 28:
		case 29:
			return Texel::Rgba8;
		case 34:
			return Texel::Rg16f;
		case 35:
			return Texel::Rg16;
		case 41:
			return Texel::R32f;
		case 49:
			return Texel::Rg8;
		case 54:
			return Texel::R16f;
		case 56:
			return Texel::R16;
		case 61:
			return Texel::R8;
		case 67:
			return Texel::Rgb9e5;
		case 70:
		case 71:
		case 72:
			return Texel::Bc1;
		case 73:
		case 74:
		case 75:
			return Texel::Bc2;
		case 76:
		case 77:
		case 78:
			return Texel::Bc3;
		case 79:
		case 80:
			return Texel::Bc4;
		case 81:
			return Texel::Bc4Signed;
		case 82:
		case 83:
			return Texel::Bc5;
		case 84:
			return Texel::Bc5Signed;
		case 85:
			return Texel::B5g6r5;
		case 86:
			return Texel::B5g5r5a1;
		case 87:
		case 90:
		case 91:
			return Texel::Bgra8;
		case 88:
		case 92:
		case 93:
			return Texel::Bgrx8;
		case 94:
		case 95:
			return Texel::Bc6;
		case 96:
			return Texel::Bc6Signed;
		case 97:
		case 98:
		case 99:
			return Texel::Bc7;
		case 115:
			return Texel::B4g4r4a4;
		default:
			return Texel::Unknown;
	}
}

static uint8_t masked(uint32_t value, uint32_t mask, uint8_t fallback) {
	if (mask == 0)
		return fallback;
	int shift = 0;
	while ((mask >> shift & 1) == 0)
		++shift;
	const uint64_t largest = mask >> shift;
	return uint8_t((uint64_t((value & mask) >> shift) * 255 + largest / 2) / largest);
}

static bool decodeMasked(Bytes source, uint32_t flags, uint32_t width, uint32_t height, Bytes header, Image &out) {
	const uint32_t bits = header.u32(88), bytes = bits / 8;
	if (bits % 8 != 0 || bytes < 1 || bytes > 4 || !source.has(0, uint64_t(width) * height * bytes) ||
		!out.allocate(width, height))
		return false;
	const uint32_t red = header.u32(92), green = header.u32(96), blue = header.u32(100);
	const uint32_t alpha = flags & (PIXEL_ALPHA | PIXEL_ALPHA_ONLY) ? header.u32(104) : 0;
	const uint8_t *cursor = source.data;
	uint8_t *target = out.pixels;
	for (uint64_t index = 0; index < uint64_t(width) * height; ++index, cursor += bytes, target += 4) {
		uint32_t value = 0;
		for (uint32_t byte = 0; byte < bytes; ++byte)
			value |= uint32_t(cursor[byte]) << (byte * 8);
		const uint8_t missing = flags & PIXEL_ALPHA_ONLY ? 255 : 0;
		target[0] = masked(value, red, missing);
		target[1] = flags & PIXEL_LUMINANCE ? target[0] : masked(value, green, missing);
		target[2] = flags & PIXEL_LUMINANCE ? target[0] : masked(value, blue, missing);
		target[3] = masked(value, alpha, 255);
	}
	return true;
}

bool decodeDds(Bytes source, Image &out) {
	if (source.size < HEADER_BYTES || source.u32(4) != 124)
		return false;
	const uint32_t height = source.u32(12), width = source.u32(16);
	const uint32_t flags = source.u32(80), fourCC = source.u32(84);
	size_t offset = HEADER_BYTES;
	Texel texel = Texel::Unknown;
	if (flags & PIXEL_FOURCC) {
		if (fourCC == code("DX10")) {
			if (source.size < EXTENDED_HEADER_BYTES)
				return false;
			offset = EXTENDED_HEADER_BYTES;
			texel = fromDxgi(source.u32(128));
		} else {
			texel = fromFourCC(fourCC);
		}
	}
	const Bytes surface{source.data + offset, source.size - offset};
	if (texel == Texel::Unknown) {
		const bool plain = flags & (PIXEL_RGB | PIXEL_LUMINANCE | PIXEL_ALPHA_ONLY) && !(flags & PIXEL_FOURCC);
		return plain && width <= MAX_SIDE && height <= MAX_SIDE && decodeMasked(surface, flags, width, height, source, out);
	}
	if (!decodeSurface(texel, surface, width, height, 1, out))
		return false;
	if (fourCC == code("RXGB")) {
		for (uint64_t index = 0; index < uint64_t(width) * height; ++index) {
			uint8_t *pixel = out.pixels + index * 4;
			pixel[0] = pixel[3];
			pixel[3] = 255;
		}
	}
	return true;
}

}
