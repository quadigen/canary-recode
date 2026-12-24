#include "kine_image_internal.h"

#include <vector>

namespace kine_image {

bool decodeQoi(Bytes source, Image &out) {
	constexpr size_t HEADER = 14, FOOTER = 8;
	if (source.size < HEADER + FOOTER || !out.allocate(source.big32(4), source.big32(8)))
		return false;
	uint8_t seen[64][4] = {};
	uint8_t pixel[4] = {0, 0, 0, 255};
	size_t cursor = HEADER;
	const size_t end = source.size - FOOTER;
	uint32_t run = 0;
	for (uint64_t index = 0; index < uint64_t(out.width) * out.height; ++index) {
		if (run > 0) {
			--run;
		} else if (cursor < end) {
			const uint8_t tag = source.u8(cursor++);
			if (tag == 0xFE || tag == 0xFF) {
				const size_t count = tag == 0xFF ? 4 : 3;
				for (size_t channel = 0; channel < count; ++channel)
					pixel[channel] = source.u8(cursor++);
			} else if (tag >> 6 == 0) {
				std::memcpy(pixel, seen[tag], 4);
			} else if (tag >> 6 == 1) {
				pixel[0] += (tag >> 4 & 3) - 2;
				pixel[1] += (tag >> 2 & 3) - 2;
				pixel[2] += (tag & 3) - 2;
			} else if (tag >> 6 == 2) {
				const uint8_t next = source.u8(cursor++);
				const int green = (tag & 63) - 32;
				pixel[0] += green - 8 + (next >> 4);
				pixel[1] += green;
				pixel[2] += green - 8 + (next & 15);
			} else {
				run = tag & 63;
			}
			std::memcpy(seen[(pixel[0] * 3 + pixel[1] * 5 + pixel[2] * 7 + pixel[3] * 11) % 64], pixel, 4);
		}
		std::memcpy(out.pixels + index * 4, pixel, 4);
	}
	return true;
}

static Bytes largestIcon(Bytes source) {
	constexpr size_t HEADER = 6, ENTRY = 16;
	Bytes best;
	uint32_t bestScore = 0;
	for (uint32_t index = 0; index < source.u16(4); ++index) {
		const size_t entry = HEADER + index * ENTRY;
		if (!source.has(entry, ENTRY))
			break;
		const uint32_t width = source.u8(entry) == 0 ? 256 : source.u8(entry);
		const uint32_t height = source.u8(entry + 1) == 0 ? 256 : source.u8(entry + 1);
		const uint32_t length = source.u32(entry + 8), offset = source.u32(entry + 12);
		const uint32_t score = width * height * 64 + source.u16(entry + 6);
		if (score > bestScore && length > 0 && source.has(offset, length)) {
			bestScore = score;
			best = {source.data + offset, length};
		}
	}
	return best;
}

static void write32(std::vector<uint8_t> &target, size_t offset, uint32_t value) {
	for (int byte = 0; byte < 4; ++byte)
		target[offset + byte] = uint8_t(value >> (byte * 8));
}

bool decodeIco(Bytes source, Image &out) {
	constexpr size_t FILE_HEADER = 14;
	const Bytes icon = largestIcon(source);
	if (icon.starts("\x89PNG", 4))
		return decodeCommon(icon, out);
	const uint32_t header = icon.u32(0), width = icon.u32(4), height = icon.u32(8) / 2, depth = icon.u16(14);
	if (header < 40 || width == 0 || width > 1024 || height == 0 || height > 1024 || depth > 32)
		return false;
	const uint32_t used = icon.u32(32), colors = depth > 8 ? 0 : used == 0 ? 1u << depth : used;
	const uint64_t pixels = header + uint64_t(colors) * 4;
	const uint64_t mask = pixels + (uint64_t(width) * depth + 31) / 32 * 4 * height;
	if (colors > 256 || !icon.has(pixels, mask - pixels))
		return false;
	std::vector<uint8_t> file(FILE_HEADER);
	file.insert(file.end(), icon.data, icon.data + mask);
	file[0] = 'B';
	file[1] = 'M';
	write32(file, 2, uint32_t(file.size()));
	write32(file, 10, uint32_t(FILE_HEADER + pixels));
	write32(file, FILE_HEADER + 8, height);
	if (!decodeCommon({file.data(), file.size()}, out))
		return false;
	const uint64_t maskStride = (uint64_t(width) + 31) / 32 * 4;
	if (depth < 32 && icon.has(mask, maskStride * height)) {
		for (uint32_t y = 0; y < height; ++y)
			for (uint32_t x = 0; x < width; ++x)
				if (icon.data[mask + (height - 1 - y) * maskStride + x / 8] >> (7 - x % 8) & 1)
					out.at(x, y)[3] = 0;
	}
	return true;
}

}
