#include "kine_image_internal.h"

#include <basisu/zstd/zstd.h>

#include <vector>

namespace kine_image {

constexpr size_t KTX1_HEADER_BYTES = 64;
constexpr size_t KTX2_HEADER_BYTES = 80;
constexpr size_t KTX2_LEVEL_BYTES = 24;
constexpr uint64_t MAX_LEVEL_BYTES = 1ull << 30;
constexpr uint32_t SCHEME_NONE = 0;
constexpr uint32_t SCHEME_ZSTD = 2;
constexpr uint32_t SCHEME_ZLIB = 3;

static Texel fromGlInternal(uint32_t format) {
	switch (format) {
		case 0x83F0:
		case 0x83F1:
		case 0x8C4C:
		case 0x8C4D:
			return Texel::Bc1;
		case 0x83F2:
		case 0x8C4E:
			return Texel::Bc2;
		case 0x83F3:
		case 0x8C4F:
			return Texel::Bc3;
		case 0x8DBB:
			return Texel::Bc4;
		case 0x8DBC:
			return Texel::Bc4Signed;
		case 0x8DBD:
			return Texel::Bc5;
		case 0x8DBE:
			return Texel::Bc5Signed;
		case 0x8E8C:
		case 0x8E8D:
			return Texel::Bc7;
		case 0x8E8E:
			return Texel::Bc6Signed;
		case 0x8E8F:
			return Texel::Bc6;
		case 0x8D64:
			return Texel::Etc1;
		case 0x9270:
			return Texel::EacR;
		case 0x9272:
			return Texel::EacRg;
		case 0x9274:
		case 0x9275:
			return Texel::Etc2Rgb;
		case 0x9276:
		case 0x9277:
			return Texel::Etc2Punchthrough;
		case 0x9278:
		case 0x9279:
			return Texel::Etc2Rgba;
		default:
			return Texel::Unknown;
	}
}

static Texel fromGlPixels(uint32_t format, uint32_t type) {
	constexpr uint32_t BYTE = 0x1401, SHORT = 0x1403, FLOAT = 0x1406, HALF = 0x140B, PACKED_565 = 0x8363;
	switch (format) {
		case 0x1903:
		case 0x1909:
			return type == BYTE ? Texel::R8
				: type == SHORT ? Texel::R16
				: type == HALF	? Texel::R16f
				: type == FLOAT ? Texel::R32f
								: Texel::Unknown;
		case 0x8227:
			return type == BYTE ? Texel::Rg8
				: type == SHORT ? Texel::Rg16
				: type == HALF	? Texel::Rg16f
				: type == FLOAT ? Texel::Rg32f
								: Texel::Unknown;
		case 0x1907:
			return type == BYTE		 ? Texel::Rgb8
				: type == FLOAT		 ? Texel::Rgb32f
				: type == PACKED_565 ? Texel::B5g6r5
									 : Texel::Unknown;
		case 0x1908:
			return type == BYTE ? Texel::Rgba8
				: type == SHORT ? Texel::Rgba16
				: type == HALF	? Texel::Rgba16f
				: type == FLOAT ? Texel::Rgba32f
								: Texel::Unknown;
		case 0x80E0:
			return type == BYTE ? Texel::Bgr8 : Texel::Unknown;
		case 0x80E1:
			return type == BYTE ? Texel::Bgra8 : Texel::Unknown;
		default:
			return Texel::Unknown;
	}
}

static Texel fromVulkan(uint32_t format) {
	switch (format) {
		case 4:
			return Texel::B5g6r5;
		case 8:
			return Texel::B5g5r5a1;
		case 9:
		case 15:
			return Texel::R8;
		case 16:
		case 22:
			return Texel::Rg8;
		case 23:
		case 29:
			return Texel::Rgb8;
		case 30:
		case 36:
			return Texel::Bgr8;
		case 37:
		case 43:
		case 51:
		case 57:
			return Texel::Rgba8;
		case 44:
		case 50:
			return Texel::Bgra8;
		case 64:
			return Texel::Rgb10a2;
		case 70:
			return Texel::R16;
		case 76:
			return Texel::R16f;
		case 77:
			return Texel::Rg16;
		case 83:
			return Texel::Rg16f;
		case 91:
			return Texel::Rgba16;
		case 97:
			return Texel::Rgba16f;
		case 100:
			return Texel::R32f;
		case 103:
			return Texel::Rg32f;
		case 106:
			return Texel::Rgb32f;
		case 109:
			return Texel::Rgba32f;
		case 122:
			return Texel::R11g11b10f;
		case 123:
			return Texel::Rgb9e5;
		case 131:
		case 132:
		case 133:
		case 134:
			return Texel::Bc1;
		case 135:
		case 136:
			return Texel::Bc2;
		case 137:
		case 138:
			return Texel::Bc3;
		case 139:
			return Texel::Bc4;
		case 140:
			return Texel::Bc4Signed;
		case 141:
			return Texel::Bc5;
		case 142:
			return Texel::Bc5Signed;
		case 143:
			return Texel::Bc6;
		case 144:
			return Texel::Bc6Signed;
		case 145:
		case 146:
			return Texel::Bc7;
		case 147:
		case 148:
			return Texel::Etc2Rgb;
		case 149:
		case 150:
			return Texel::Etc2Punchthrough;
		case 151:
		case 152:
			return Texel::Etc2Rgba;
		case 153:
			return Texel::EacR;
		case 155:
			return Texel::EacRg;
		default:
			return Texel::Unknown;
	}
}

bool decodeKtx1(Bytes source, Image &out) {
	if (source.size < KTX1_HEADER_BYTES || source.u32(12) != 0x04030201)
		return false;
	const uint32_t type = source.u32(16);
	const Texel texel = type == 0 ? fromGlInternal(source.u32(28)) : fromGlPixels(source.u32(24), type);
	const uint64_t start = KTX1_HEADER_BYTES + uint64_t(source.u32(60)) + 4;
	if (!source.has(start, 1))
		return false;
	const uint32_t height = source.u32(40) == 0 ? 1 : source.u32(40);
	return decodeSurface(texel, {source.data + start, size_t(source.size - start)}, source.u32(36), height, 4, out);
}

static bool inflateLevel(uint32_t scheme, Bytes source, std::vector<uint8_t> &target) {
	if (scheme == SCHEME_ZLIB)
		return inflateZlib(source, target.data(), target.size());
	if (scheme != SCHEME_ZSTD)
		return false;
	const size_t written = ZSTD_decompress(target.data(), target.size(), source.data, source.size);
	return !ZSTD_isError(written) && written == target.size();
}

bool decodeKtx2(Bytes source, Image &out) {
	if (!source.has(0, KTX2_HEADER_BYTES + KTX2_LEVEL_BYTES))
		return false;
	const uint32_t format = source.u32(12), scheme = source.u32(44);
	if (format == 0)
		return decodeBasis(source, out);
	const Texel texel = fromVulkan(format);
	const uint32_t width = source.u32(20), height = source.u32(24) == 0 ? 1 : source.u32(24);
	const uint64_t offset = source.u64(80), length = source.u64(88), inflated = source.u64(96);
	if (texel == Texel::Unknown || width > MAX_SIDE || height > MAX_SIDE || !source.has(offset, length))
		return false;
	const Bytes level{source.data + offset, size_t(length)};
	if (scheme == SCHEME_NONE)
		return decodeSurface(texel, level, width, height, 1, out);
	if (inflated > MAX_LEVEL_BYTES || inflated < surfaceBytes(texel, width, height, 1))
		return false;
	std::vector<uint8_t> data(out.measureOnly ? 0 : size_t(inflated));
	if (out.measureOnly)
		return out.allocate(width, height);
	return inflateLevel(scheme, level, data) && decodeSurface(texel, {data.data(), data.size()}, width, height, 1, out);
}

}
