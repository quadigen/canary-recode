#include "kine_image_internal.h"

#include <mutex>

#ifndef NDEBUG
#define NDEBUG
#endif
#define BASISD_SUPPORT_KTX2 1
#define BASISD_SUPPORT_KTX2_ZSTD 1
#include <basisu/transcoder/basisu_transcoder.cpp>

namespace kine_image {

bool decodeBasis(Bytes source, Image &out) {
	static std::once_flag once;
	std::call_once(once, [] { basist::basisu_transcoder_init(); });
	basist::ktx2_transcoder transcoder;
	if (source.size > UINT32_MAX || !transcoder.init(source.data, uint32_t(source.size)))
		return false;
	const uint32_t width = transcoder.get_width(), height = transcoder.get_height();
	return out.allocate(width, height) && transcoder.start_transcoding() &&
		transcoder.transcode_image_level(
			0, 0, 0, out.pixels, width * height, basist::transcoder_texture_format::cTFRGBA32);
}

}
