#include "kine_image_internal.h"

#include <algorithm>
#include <vector>

#define SIMPLEWEBP_DISABLE_STDIO
#define SIMPLEWEBP_IMPLEMENTATION
#include <simplewebp.h>

namespace kine_image {

constexpr size_t RIFF_HEADER_BYTES = 12;
constexpr size_t CHUNK_HEADER_BYTES = 8;
constexpr size_t FRAME_HEADER_BYTES = 16;

static uint32_t u24(Bytes source, size_t offset) {
	return source.u16(offset) | uint32_t(source.u8(offset + 2)) << 16;
}

static bool decodeStill(Bytes source, Image &out) {
	simplewebp *handle = nullptr;
	if (simplewebp_load_from_memory(const_cast<uint8_t *>(source.data), source.size, nullptr, &handle) != SIMPLEWEBP_NO_ERROR)
		return false;
	size_t width = 0, height = 0;
	simplewebp_get_dimensions(handle, &width, &height);
	const bool decoded =
		out.allocate(width, height) && simplewebp_decode(handle, out.pixels, nullptr) == SIMPLEWEBP_NO_ERROR;
	simplewebp_unload(handle);
	return decoded;
}

static Bytes findChunk(Bytes source, size_t offset, const char *name) {
	while (source.has(offset, CHUNK_HEADER_BYTES)) {
		const uint64_t length = source.u32(offset + 4);
		if (!source.has(offset + CHUNK_HEADER_BYTES, length))
			break;
		if (source.starts(name, 4, offset))
			return {source.data + offset + CHUNK_HEADER_BYTES, size_t(length)};
		offset += CHUNK_HEADER_BYTES + size_t(length + (length & 1));
	}
	return {};
}

static void append32(std::vector<uint8_t> &target, uint32_t value) {
	for (int shift = 0; shift < 32; shift += 8)
		target.push_back(uint8_t(value >> shift));
}

static void appendText(std::vector<uint8_t> &target, const char *text) {
	target.insert(target.end(), text, text + 4);
}

static std::vector<uint8_t> wrapFrame(Bytes frame) {
	std::vector<uint8_t> file;
	appendText(file, "RIFF");
	append32(file, uint32_t(4 + CHUNK_HEADER_BYTES + 10 + frame.size - FRAME_HEADER_BYTES));
	appendText(file, "WEBP");
	appendText(file, "VP8X");
	append32(file, 10);
	const bool alpha = findChunk(frame, FRAME_HEADER_BYTES, "ALPH").data != nullptr;
	append32(file, alpha ? 0x10 : 0);
	file.insert(file.end(), frame.data + 6, frame.data + 12);
	file.insert(file.end(), frame.data + FRAME_HEADER_BYTES, frame.data + frame.size);
	return file;
}

static bool decodeFirstFrame(Bytes source, Bytes canvas, Image &out) {
	const Bytes frame = findChunk(source, RIFF_HEADER_BYTES, "ANMF");
	if (canvas.size < 10 || frame.size <= FRAME_HEADER_BYTES || !out.allocate(u24(canvas, 4) + 1, u24(canvas, 7) + 1))
		return false;
	std::memset(out.pixels, 0, size_t(out.width) * out.height * 4);
	const std::vector<uint8_t> file = wrapFrame(frame);
	Image still;
	if (!decodeStill({file.data(), file.size()}, still)) {
		still.release();
		return false;
	}
	const uint32_t left = u24(frame, 0) * 2, top = u24(frame, 3) * 2;
	const uint32_t width = left < uint32_t(out.width) ? std::min(uint32_t(still.width), out.width - left) : 0;
	for (uint32_t y = 0; width > 0 && y < uint32_t(still.height) && top + y < uint32_t(out.height); ++y)
		std::memcpy(out.at(left, top + y), still.at(0, y), size_t(width) * 4);
	still.release();
	return true;
}

bool decodeWebp(Bytes source, Image &out) {
	constexpr uint8_t ANIMATED = 0x2;
	const Bytes extended = findChunk(source, RIFF_HEADER_BYTES, "VP8X");
	if (extended.size >= 10 && extended.u8(0) & ANIMATED)
		return decodeFirstFrame(source, extended, out);
	return decodeStill(source, out);
}

}
