#include "kine_skia.h"

#include "include/core/SkBlendMode.h"
#include "include/core/SkBitmap.h"
#include "include/core/SkBlurTypes.h"
#include "include/core/SkCanvas.h"
#include "include/core/SkColor.h"
#include "include/core/SkColorFilter.h"
#include "include/core/SkColorSpace.h"
#include "include/core/SkData.h"
#include "include/core/SkFont.h"
#include "include/core/SkFontMetrics.h"
#include "include/core/SkFontMgr.h"
#include "include/core/SkSurfaceProps.h"
#include "include/core/SkFontScanner.h"
#include "include/core/SkImage.h"
#include "include/core/SkImageInfo.h"
#include "include/core/SkMaskFilter.h"
#include "include/core/SkMatrix.h"
#include "include/core/SkPaint.h"
#include "include/core/SkPath.h"
#include "include/core/SkPathBuilder.h"
#include "include/core/SkPicture.h"
#include "include/core/SkPictureRecorder.h"
#include "include/core/SkBBHFactory.h"
#include "include/core/SkPathUtils.h"
#include "include/core/SkPixmap.h"
#include "include/core/SkRRect.h"
#include "include/core/SkRect.h"
#include "include/core/SkShader.h"
#include "include/core/SkSurface.h"
#include "include/core/SkTextBlob.h"
#include "include/core/SkTileMode.h"
#include "include/core/SkTypeface.h"
#include "include/core/SkVertices.h"
#include "include/core/SkFontArguments.h"
#include "include/effects/SkColorMatrix.h"
#if __has_include("include/effects/SkGradient.h")
#include "include/effects/SkGradient.h"
#else
#include "include/effects/SkGradientShader.h"
#endif
#include "include/effects/SkImageFilters.h"
#include "include/effects/SkRuntimeEffect.h"
#include "include/android/SkAnimatedImage.h"
#include "include/codec/SkAndroidCodec.h"
#include <algorithm>
#include <atomic>
#include <array>
#include <bit>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <vector>
#include <tuple>
#include <map>
#include <memory>
#include <mutex>
#include <string_view>
#include <type_traits>
#include <unordered_map>
#include <optional>

#if defined(_WIN32)
#include "include/ports/SkTypeface_win.h"
#elif defined(__ANDROID__)
#include "include/ports/SkFontMgr_android_ndk.h"
#include "include/ports/SkFontScanner_FreeType.h"
#elif defined(__APPLE__)
#include "include/ports/SkFontMgr_mac_ct.h"
#else
#include "include/ports/SkFontMgr_fontconfig.h"
#include "include/ports/SkFontScanner_FreeType.h"
#endif
#include "include/core/SkStream.h"
#include "modules/skshaper/include/SkShaper.h"
#include "modules/skshaper/include/SkShaper_harfbuzz.h"
#include "modules/skshaper/include/SkShaper_skunicode.h"
#include "modules/skunicode/include/SkUnicode_icu.h"
#include <limits>
#include <mutex>
#include "modules/svg/include/SkSVGDOM.h"


#ifndef KINE_SKIA_BUILD_VULKAN
#define KINE_SKIA_BUILD_VULKAN 0
#endif

#ifndef KINE_SKIA_BUILD_GL
#define KINE_SKIA_BUILD_GL 0
#endif

#if KINE_SKIA_BUILD_VULKAN || KINE_SKIA_BUILD_GL
#include "include/gpu/ganesh/SkImageGanesh.h"
#endif
#if KINE_SKIA_BUILD_VULKAN
#include "include/gpu/ganesh/GrBackendSurface.h"
#include "include/gpu/ganesh/GrDirectContext.h"
#include "include/gpu/ganesh/SkSurfaceGanesh.h"
#include "include/gpu/ganesh/vk/GrVkBackendSurface.h"
#include "include/gpu/ganesh/vk/GrVkBackendSemaphore.h"
#include "include/gpu/ganesh/vk/GrVkDirectContext.h"
#include "include/gpu/ganesh/vk/GrVkTypes.h"
#include "include/gpu/vk/VulkanBackendContext.h"
#include "include/gpu/vk/VulkanTypes.h"
#include "include/gpu/vk/VulkanMutableTextureState.h"
#include "include/private/gpu/vk/SkiaVulkan.h"
#include "src/gpu/GpuTypesPriv.h"
#include "kine_skia_vk_allocator.h"
#endif

#if KINE_SKIA_BUILD_GL
#include "include/gpu/ganesh/GrBackendSurface.h"
#include "include/gpu/ganesh/GrDirectContext.h"
#include "include/gpu/ganesh/SkSurfaceGanesh.h"
#include "include/gpu/ganesh/gl/GrGLAssembleInterface.h"
#include "include/gpu/ganesh/gl/GrGLBackendSurface.h"
#include "include/gpu/ganesh/gl/GrGLDirectContext.h"
#include "include/gpu/ganesh/gl/GrGLInterface.h"
#include "include/gpu/ganesh/gl/GrGLTypes.h"
#endif

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>


struct KineSkiaSurface;

struct KineSkiaUIShaderCapture {
    std::unique_ptr<SkPictureRecorder> recorder;
    SkCanvas *recordingCanvas = nullptr;
    SkMatrix parentMatrix;
    SkRect deviceBounds;
    float resolutionScale = 1.0f;
    int initialSaveCount = 1;
};


static SkCanvas *kine_skia_canvas(KineSkiaSurface *surface);
static void kine_skia_flush_sprites(KineSkiaSurface *surface);
extern "C" {
static void kine_skia_image_advance_animation(KineSkiaImage *image);
}

struct KineSkiaSpriteBatch {
	std::vector<SkCanvas::ImageSetEntry> entries;
	std::vector<SkMatrix> matrices;
	std::vector<SkPoint> positions;
	std::vector<SkPoint> coordinates;
	std::vector<SkColor> colors;
	std::vector<uint16_t> indices;
	sk_sp<SkImage> image;
	SkSamplingOptions sampling;
	int cleanDepth = -1;

	bool empty() const { return entries.empty() && positions.empty(); }
};

struct KineSkiaSurface {
	KineSkiaSpriteBatch sprites;
	sk_sp<SkSurface> surface;
	sk_sp<SkImage> backdrop;
	sk_sp<SkImage> viewportBackdrop;

	sk_sp<SkSurface> gpuBackdropScratch;
	sk_sp<SkSurface> postProcessTarget;
	SkIRect postProcessBounds = SkIRect::MakeEmpty();
	sk_sp<SkSurface> shaderPassTarget;
	SkIRect shaderPassBounds = SkIRect::MakeEmpty();
	std::vector<sk_sp<SkImage>> shaderPassImages;
	bool shaderPassesDrawn = false;

	std::unique_ptr<SkPictureRecorder> recorder;
	bool recorderReadsTarget = false;


    std::vector<KineSkiaUIShaderCapture> uiShaderCaptures;


	sk_sp<SkImage> displacementMap;
	int displacementMapW = 0;
	int displacementMapH = 0;
	float displacementMapRadius = -1.0f;


	int motionBlurSaves = 0;
	bool pixelSnap = true;
	SkMatrix recorderMatrix = SkMatrix::I();
#if KINE_SKIA_BUILD_VULKAN
	sk_sp<GrDirectContext> vulkanContext;
	GrBackendRenderTarget vulkanRenderTarget;
#endif
#if KINE_SKIA_BUILD_GL
	sk_sp<GrDirectContext> glContext;
	GrBackendRenderTarget glRenderTarget;
#endif
};

struct KineSkiaPicture {
	sk_sp<SkPicture> picture;
	bool readsTarget = false;
	int stableDraws = 0;
	SkMatrix matrix;
	SkIRect bounds = SkIRect::MakeEmpty();
	sk_sp<SkImage> raster;
	size_t rasterBytes = 0;
	uint64_t lastFrame = 0;
};

struct KineSkiaSharedImage {
	sk_sp<SkData> data;
	sk_sp<SkImage> image;
	sk_sp<SkPicture> svg;
	float width = 0.0f;
	float height = 0.0f;
};

struct KineSkiaImage {
    bool strictSourceRect = false;
	std::shared_ptr<KineSkiaSharedImage> shared;
	sk_sp<SkImage> image;
	sk_sp<SkPicture> svg;
	sk_sp<SkAnimatedImage> animated;

	float width = 0.0f;
	float height = 0.0f;

	bool animationStarted = false;
	bool animationFinished = false;
	int animationFrameDurationMs = 0;
	std::chrono::steady_clock::time_point animationStartedAt;
};

struct KineSkiaVulkanContext {
#if KINE_SKIA_BUILD_VULKAN
	sk_sp<GrDirectContext> context;
	KineSkiaVulkanBackend backend;
#endif
};

struct KineSkiaGLContext {
#if KINE_SKIA_BUILD_GL
	sk_sp<GrDirectContext> context;
#endif
};

struct KineSkiaTypeface {
	sk_sp<SkTypeface> typeface;
};

struct KineSkiaRuntimeShader {
	sk_sp<SkRuntimeEffect> effect;
	std::unique_ptr<SkRuntimeShaderBuilder> builder;
	sk_sp<SkImage> vectorImage;
	uint32_t vectorId = 0;
};

static thread_local std::string kine_skia_shader_error;
static thread_local std::string kine_skia_shader_input_name;


static SkFont kine_skia_font(const sk_sp<SkTypeface> &typeface, float size) {
	SkFont font(typeface, size);
	font.setEdging(SkFont::Edging::kAntiAlias);
	font.setSubpixel(true);
	font.setLinearMetrics(true);
	font.setBaselineSnap(true);
	font.setHinting(SkFontHinting::kSlight);
	return font;
}

static SkSurfaceProps kine_skia_surface_props() {
#if defined(_WIN32) || defined(__APPLE__) || defined(__ANDROID__)
	return SkSurfaceProps(0, kUnknown_SkPixelGeometry);
#else
	return SkSurfaceProps(0, kUnknown_SkPixelGeometry, 0.2f, 1.2f);
#endif
}

static SkMatrix kine_skia_total_matrix(KineSkiaSurface *surface) {
	SkMatrix matrix = kine_skia_canvas(surface)->getTotalMatrix();
	if (surface->recorder) return SkMatrix::Concat(surface->recorderMatrix, matrix);
	if (!surface->uiShaderCaptures.empty()) {
		return SkMatrix::Concat(surface->uiShaderCaptures.back().parentMatrix, matrix);
	}
	return matrix;
}

static bool kine_skia_snap_scale(KineSkiaSurface *surface, SkMatrix *matrix) {
	SkCanvas *canvas = surface->pixelSnap ? kine_skia_canvas(surface) : nullptr;
	if (!canvas) return false;
	*matrix = kine_skia_total_matrix(surface);
	return matrix->isScaleTranslate() && matrix->getScaleX() > 0.0f && matrix->getScaleY() > 0.0f;
}

static void kine_skia_snap_axis(float &position, float &size, float scale, float translate) {
	const float start = position * scale + translate;
	const float end = (position + size) * scale + translate;
	if (!std::isfinite(start) || !std::isfinite(end)) return;
	const float snappedStart = std::floor(start + 0.5f);
	float snappedEnd = std::floor(end + 0.5f);
	if (snappedEnd <= snappedStart) {
		if (end - start < 0.5f) return;
		snappedEnd = snappedStart + 1.0f;
	}
	position = (snappedStart - translate) / scale;
	size = (snappedEnd - snappedStart) / scale;
}

static void kine_skia_snap_rect(
	KineSkiaSurface *surface, float &x, float &y, float &width, float &height) {
	SkMatrix matrix;
	if (!kine_skia_snap_scale(surface, &matrix)) return;
	kine_skia_snap_axis(x, width, matrix.getScaleX(), matrix.getTranslateX());
	kine_skia_snap_axis(y, height, matrix.getScaleY(), matrix.getTranslateY());
}

static float kine_skia_snap_box(
	KineSkiaSurface *surface, float &x, float &y, float &width, float &height, float &strokeWidth) {
	kine_skia_snap_rect(surface, x, y, width, height);
	SkMatrix matrix;
	if (strokeWidth <= 0.0f || !kine_skia_snap_scale(surface, &matrix) ||
		std::abs(matrix.getScaleX() - matrix.getScaleY()) > 0.0001f) {
		return 0.0f;
	}
	const float scale = matrix.getScaleX();
	const float pixels = std::max(1.0f, std::floor(strokeWidth * scale + 0.001f));
	strokeWidth = pixels / scale;
	const float inset = 0.5f / scale;
	if (std::fmod(pixels, 2.0f) < 0.5f || width <= inset * 2.0f || height <= inset * 2.0f) {
		return 0.0f;
	}
	x += inset;
	y += inset;
	width -= inset * 2.0f;
	height -= inset * 2.0f;
	return inset;
}

static void kine_skia_snap_line_axis(float &center, float &strokeWidth, float scale, float translate) {
	const float pixels = std::max(1.0f, std::floor(strokeWidth * scale + 0.001f));
	const float start = std::floor(center * scale + translate - pixels * 0.5f + 0.5f);
	center = (start + pixels * 0.5f - translate) / scale;
	strokeWidth = pixels / scale;
}

static void kine_skia_snap_line(
	KineSkiaSurface *surface, float &x0, float &y0, float &x1, float &y1, float &strokeWidth) {
	SkMatrix matrix;
	if (!kine_skia_snap_scale(surface, &matrix)) return;
	if (x0 == x1 && y0 != y1) {
		kine_skia_snap_line_axis(x0, strokeWidth, matrix.getScaleX(), matrix.getTranslateX());
		x1 = x0;
	} else if (y0 == y1 && x0 != x1) {
		kine_skia_snap_line_axis(y0, strokeWidth, matrix.getScaleY(), matrix.getTranslateY());
		y1 = y0;
	}
}

static SkSamplingOptions kine_skia_image_sampling(const KineSkiaImage *image) {
	const bool mipmaps = !image->animated && image->image && !image->image->isTextureBacked();
	return SkSamplingOptions(SkFilterMode::kLinear, mipmaps ? SkMipmapMode::kNearest : SkMipmapMode::kNone);
}

static SkPaint kine_skia_paint(uint8_t r, uint8_t g, uint8_t b, uint8_t a, float strokeWidth) {
	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setColor(SkColorSetARGB(a, r, g, b));
	if (strokeWidth > 0.0f) {
		paint.setStyle(SkPaint::kStroke_Style);
		paint.setStrokeWidth(strokeWidth);
	} else {
		paint.setStyle(SkPaint::kFill_Style);
	}
	return paint;
}

KINE_SKIA_API KineSkiaRuntimeShader *Kine_Skia_RuntimeShader_Create(const char *sksl) {
	kine_skia_shader_error.clear();
	if (!sksl || !*sksl) {
		kine_skia_shader_error = "SkSL source is empty";
		return nullptr;
	}
	auto result = SkRuntimeEffect::MakeForShader(SkString(sksl));
	if (!result.effect) {
		kine_skia_shader_error = result.errorText.c_str();
		return nullptr;
	}
	auto *shader = new KineSkiaRuntimeShader();
	shader->effect = std::move(result.effect);
	shader->builder = std::make_unique<SkRuntimeShaderBuilder>(shader->effect);
	return shader;
}

KINE_SKIA_API void Kine_Skia_RuntimeShader_Destroy(KineSkiaRuntimeShader *shader) {
	delete shader;
}

KINE_SKIA_API bool Kine_Skia_RuntimeShader_SetUniform(
	KineSkiaRuntimeShader *shader, const char *name, const float *values, int valueCount) {
	if (!shader || !shader->effect || !shader->builder || !name || !values || valueCount <= 0) {
		return false;
	}
	const SkRuntimeEffect::Uniform *uniform = shader->effect->findUniform(name);
	if (!uniform || uniform->sizeInBytes() != sizeof(float) * static_cast<size_t>(valueCount)) {
		return false;
	}

	using UniformType = SkRuntimeEffect::Uniform::Type;
	switch (uniform->type) {
	case UniformType::kInt:
	case UniformType::kInt2:
	case UniformType::kInt3:
	case UniformType::kInt4: {
		if (valueCount > 4) {
			return false;
		}
		int32_t integerValues[4] = {};
		for (int index = 0; index < valueCount; ++index) {
			const double value = values[index];
			if (!(value >= INT32_MIN && value <= INT32_MAX)) {
				return false;
			}
			integerValues[index] = static_cast<int32_t>(values[index]);
		}
		return shader->builder->uniform(name).set(integerValues, valueCount);
	}
	default:
		return shader->builder->uniform(name).set(values, valueCount);
	}
}

KINE_SKIA_API void Kine_Skia_Surface_DrawRuntimeShaderRect(
	KineSkiaSurface *surface, KineSkiaRuntimeShader *shader,
	float x, float y, float width, float height) {
	if (!surface || !surface->surface || !shader || !shader->builder || width <= 0 || height <= 0) {
		return;
	}
	kine_skia_snap_rect(surface, x, y, width, height);
	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setShader(shader->builder->makeShader());
	kine_skia_canvas(surface)->drawRect(SkRect::MakeXYWH(x, y, width, height), paint);
}

KINE_SKIA_API const char *Kine_Skia_RuntimeShader_GetLastError(void) {
	return kine_skia_shader_error.c_str();
}

KINE_SKIA_API bool Kine_Skia_Surface_DrawImageShader(
	KineSkiaSurface *surface, KineSkiaRuntimeShader *shader,
	KineSkiaImage *const *images, int imageCount, int resample,
	float x, float y, float width, float height, float extentWidth, float extentHeight) {
	if (!surface || !surface->surface || !shader || !shader->effect || !images ||
		!(width > 0.0f && height > 0.0f && extentWidth > 0.0f && extentHeight > 0.0f)) {
		return false;
	}
	const auto children = shader->effect->children();
	if (children.size() != static_cast<size_t>(imageCount)) {
		return false;
	}
	for (int index = 0; index < imageCount; ++index) {
		if (!images[index]) continue;
		kine_skia_image_advance_animation(images[index]);
		if (images[index]->svg || !images[index]->image) return false;
	}
	const auto clearChildren = [&]() {
		for (const auto &child : children) shader->builder->child(child.name) = sk_sp<SkShader>();
	};
	for (int index = 0; index < imageCount; ++index) {
		sk_sp<SkShader> child;
		if (KineSkiaImage *entry = images[index]) {
			const SkMatrix toLocal = SkMatrix::Scale(
				extentWidth / entry->image->width(), extentHeight / entry->image->height());
			child = entry->image->makeShader(SkTileMode::kClamp, SkTileMode::kClamp,
				resample == 2 ? SkSamplingOptions(SkFilterMode::kNearest) : kine_skia_image_sampling(entry),
				toLocal);
		} else {
			child = SkShaders::Color(SK_ColorTRANSPARENT);
		}
		if (!child) {
			clearChildren();
			return false;
		}
		shader->builder->child(children[index].name) = std::move(child);
	}
	auto fill = shader->builder->makeShader();
	clearChildren();
	if (!fill) return false;
	SkCanvas *canvas = kine_skia_canvas(surface);
	SkAutoCanvasRestore restore(canvas, true);
	canvas->translate(x, y);
	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setShader(std::move(fill));
	canvas->drawRect(SkRect::MakeWH(width, height), paint);
	return true;
}

static const char *kine_skia_bloom_source = R"(
uniform shader image;
uniform float2 levels;
half4 main(float2 p) {
	half4 c = image.eval(p);
	half3 glow = saturate((c.rgb - half(levels.x) * c.a) * half(levels.y));
	return half4(glow, max(glow.r, max(glow.g, glow.b)));
}
)";

static const char *kine_skia_vignette_source = R"(
uniform float4 bounds;
uniform float4 shape;
uniform float4 color;
half4 main(float2 p) {
	float2 d = abs((p - bounds.xy) / bounds.zw - 0.5) * shape.x;
	d.x *= shape.z;
	d = pow(saturate(d), float2(shape.y));
	float amount = 1.0 - pow(saturate(1.0 - dot(d, d)), shape.w);
	float alpha = amount * color.a;
	return half4(half3(color.rgb * alpha), half(alpha));
}
)";

static sk_sp<SkRuntimeEffect> kine_skia_make_effect(const char *source) {
	auto result = SkRuntimeEffect::MakeForShader(SkString(source));
	if (!result.effect) std::fprintf(stderr, "kine_skia: %s\n", result.errorText.c_str());
	return result.effect;
}

static bool kine_skia_begin_offscreen(
	KineSkiaSurface *surface, sk_sp<SkSurface> *previous, SkIRect *area) {
	if (!surface || !surface->surface || surface->recorder ||
		!surface->uiShaderCaptures.empty() || *previous) {
		return false;
	}
	kine_skia_flush_sprites(surface);
	SkCanvas *canvas = surface->surface->getCanvas();
	SkIRect bounds;
	if (!canvas->getDeviceClipBounds(&bounds) || bounds.isEmpty()) return false;
	auto offscreen = surface->surface->makeSurface(SkImageInfo::MakeN32Premul(
		surface->surface->width(), surface->surface->height(), surface->surface->imageInfo().refColorSpace()));
	if (!offscreen) return false;
	SkCanvas *target = offscreen->getCanvas();
	target->clear(SK_ColorTRANSPARENT);
	target->clipIRect(bounds);
	target->setMatrix(canvas->getTotalMatrix());
	*area = bounds;
	*previous = std::move(surface->surface);
	surface->surface = std::move(offscreen);
	return true;
}

KINE_SKIA_API bool Kine_Skia_Surface_BeginPostProcess2D(KineSkiaSurface *surface) {
	return surface && kine_skia_begin_offscreen(
		surface, &surface->postProcessTarget, &surface->postProcessBounds);
}

KINE_SKIA_API bool Kine_Skia_Surface_BeginShaderPasses2D(KineSkiaSurface *surface) {
	if (!surface || !kine_skia_begin_offscreen(
			surface, &surface->shaderPassTarget, &surface->shaderPassBounds)) {
		return false;
	}
	surface->shaderPassImages.clear();
	surface->shaderPassesDrawn = false;
	return true;
}

static bool kine_skia_capture_shader_pass_scene(KineSkiaSurface *surface) {
	kine_skia_flush_sprites(surface);
	if (surface->shaderPassImages.empty()) {
		auto image = surface->surface->makeImageSnapshot(surface->shaderPassBounds);
		if (!image) return false;
		surface->shaderPassImages.push_back(std::move(image));
	}
	return true;
}

KINE_SKIA_API bool Kine_Skia_Surface_DrawShaderPass2D(
	KineSkiaSurface *surface, KineSkiaRuntimeShader *shader,
	const int *inputs, KineSkiaImage *const *images, int inputCount,
	float x, float y, bool last) {
	if (!surface || !surface->shaderPassTarget || surface->shaderPassesDrawn || !shader ||
		!shader->effect || !shader->builder || !kine_skia_capture_shader_pass_scene(surface)) {
		return false;
	}
	const auto children = shader->effect->children();
	if (inputCount < 0 || children.size() != static_cast<size_t>(inputCount) ||
		(inputCount > 0 && (!inputs || !images))) {
		return false;
	}
	const SkIRect bounds = surface->shaderPassBounds;
	SkMatrix view = surface->shaderPassTarget->getCanvas()->getTotalMatrix();
	view.preTranslate(x, y);
	SkMatrix toView;
	if (!view.invert(&toView)) return false;
	toView.preTranslate(static_cast<float>(bounds.left()), static_cast<float>(bounds.top()));

	for (int index = 0; index < inputCount; ++index) {
		sk_sp<SkShader> child;
		if (inputs[index] >= 0 && static_cast<size_t>(inputs[index]) < surface->shaderPassImages.size()) {
			child = surface->shaderPassImages[inputs[index]]->makeShader(
				SkTileMode::kClamp, SkTileMode::kClamp, SkSamplingOptions(SkFilterMode::kLinear), toView);
		} else if (images[index] && images[index]->image) {
			child = images[index]->image->makeShader(
				SkTileMode::kRepeat, SkTileMode::kRepeat, SkSamplingOptions(SkFilterMode::kLinear));
		}
		shader->builder->child(children[index].name) =
			child ? std::move(child) : SkShaders::Color(SK_ColorTRANSPARENT);
	}
	auto fill = shader->builder->makeShader();
	for (const auto &child : children) shader->builder->child(child.name) = sk_sp<SkShader>();
	if (!fill) return false;

	SkPaint paint;
	paint.setShader(std::move(fill));
	if (last) {
		SkCanvas *canvas = surface->shaderPassTarget->getCanvas();
		SkAutoCanvasRestore restore(canvas, true);
		canvas->resetMatrix();
		canvas->clipIRect(bounds);
		canvas->setMatrix(view);
		canvas->drawPaint(paint);
		surface->shaderPassesDrawn = true;
		return true;
	}
	auto offscreen = surface->shaderPassTarget->makeSurface(SkImageInfo::MakeN32Premul(
		bounds.width(), bounds.height(), surface->shaderPassTarget->imageInfo().refColorSpace()));
	if (!offscreen) return false;
	SkCanvas *canvas = offscreen->getCanvas();
	canvas->translate(-static_cast<float>(bounds.left()), -static_cast<float>(bounds.top()));
	canvas->concat(view);
	paint.setBlendMode(SkBlendMode::kSrc);
	canvas->drawPaint(paint);
	auto image = offscreen->makeImageSnapshot();
	if (!image) return false;
	surface->shaderPassImages.push_back(std::move(image));
	return true;
}

KINE_SKIA_API void Kine_Skia_Surface_EndShaderPasses2D(KineSkiaSurface *surface) {
	if (!surface || !surface->shaderPassTarget) return;
	const bool captured = kine_skia_capture_shader_pass_scene(surface);
	surface->surface = std::move(surface->shaderPassTarget);
	surface->shaderPassTarget = nullptr;
	if (captured && !surface->shaderPassesDrawn) {
		SkCanvas *canvas = surface->surface->getCanvas();
		SkAutoCanvasRestore restore(canvas, true);
		canvas->resetMatrix();
		canvas->drawImage(surface->shaderPassImages.back(),
			surface->shaderPassBounds.left(), surface->shaderPassBounds.top());
	}
	surface->shaderPassImages.clear();
}

KINE_SKIA_API KineSkiaRuntimeShader *Kine_Skia_ShaderPass_Create(const char *sksl) {
	std::unique_ptr<KineSkiaRuntimeShader> shader(Kine_Skia_RuntimeShader_Create(sksl));
	if (!shader) return nullptr;
	for (const auto &child : shader->effect->children()) {
		if (child.type != SkRuntimeEffect::ChildType::kShader) {
			kine_skia_shader_error = "PostProcess2D supports only shader inputs, such as 'uniform shader inputTexture;'";
			return nullptr;
		}
	}
	return shader.release();
}

KINE_SKIA_API const char *Kine_Skia_ShaderPass_GetInputName(KineSkiaRuntimeShader *shader, int index) {
	if (!shader || !shader->effect || index < 0) return nullptr;
	const auto children = shader->effect->children();
	if (static_cast<size_t>(index) >= children.size()) return nullptr;
	kine_skia_shader_input_name = std::string(children[index].name);
	return kine_skia_shader_input_name.c_str();
}

KINE_SKIA_API KineSkiaImage *Kine_Skia_Image_CreateFromPixels(const uint8_t *pixels, int width, int height) {
	if (!pixels || width <= 0 || height <= 0) return nullptr;
	const SkImageInfo info = SkImageInfo::Make(
		width, height, kRGBA_8888_SkColorType, kUnpremul_SkAlphaType);
	auto image = SkImages::RasterFromPixmapCopy(SkPixmap(info, pixels, static_cast<size_t>(width) * 4));
	if (!image) return nullptr;
	auto *entry = new KineSkiaImage();
	entry->image = std::move(image);
	entry->width = static_cast<float>(width);
	entry->height = static_cast<float>(height);
	return entry;
}

KINE_SKIA_API void Kine_Skia_Surface_EndPostProcess2D(
	KineSkiaSurface *surface, const float *values, int valueCount) {
	if (!surface || !surface->postProcessTarget) return;
	kine_skia_flush_sprites(surface);
	const SkIRect bounds = surface->postProcessBounds;
	auto image = surface->surface->makeImageSnapshot(bounds);
	surface->surface = std::move(surface->postProcessTarget);
	surface->postProcessTarget = nullptr;
	if (!image) return;

	SkCanvas *canvas = surface->surface->getCanvas();
	const SkMatrix matrix = canvas->getTotalMatrix();
	const float scale = std::sqrt(std::abs(
		matrix.getScaleX() * matrix.getScaleY() - matrix.getSkewX() * matrix.getSkewY()));
	const SkRect area = SkRect::Make(bounds);
	SkAutoCanvasRestore restore(canvas, true);
	canvas->resetMatrix();
	canvas->clipIRect(bounds);
	if (!values || valueCount < 33) {
		canvas->drawImage(image, area.left(), area.top());
		return;
	}
	const auto source = image->makeShader(SkTileMode::kClamp, SkTileMode::kClamp,
		SkSamplingOptions(), SkMatrix::Translate(area.left(), area.top()));
	const auto drawBlurred = [&](sk_sp<SkShader> fill, float sigma, SkBlendMode mode) {
		SkPaint paint;
		paint.setShader(std::move(fill));
		paint.setBlendMode(mode);
		SkRect target = area;
		if (sigma > 0.05f) {
			paint.setImageFilter(SkImageFilters::Blur(sigma, sigma, nullptr));
			target.outset(std::ceil(sigma * 3.0f), std::ceil(sigma * 3.0f));
		}
		canvas->drawRect(target, paint);
	};

	SkPaint grade;
	if (values[12] > 0.0f) grade.setColorFilter(SkColorFilters::Matrix(values + 13));
	canvas->saveLayer(&area, &grade);
	drawBlurred(source, values[0] * scale, SkBlendMode::kSrcOver);
	if (values[1] > 0.0f) {
		static const sk_sp<SkRuntimeEffect> effect = kine_skia_make_effect(kine_skia_bloom_source);
		if (effect) {
			SkRuntimeShaderBuilder builder(effect);
			builder.child("image") = source;
			const float threshold = std::clamp(values[3], 0.0f, 0.95f);
			builder.uniform("levels") = SkV2{threshold, values[1] / (1.0f - threshold)};
			drawBlurred(builder.makeShader(), values[2] * scale, SkBlendMode::kPlus);
		}
	}
	canvas->restore();

	if (values[11] > 0.0f) {
		static const sk_sp<SkRuntimeEffect> effect = kine_skia_make_effect(kine_skia_vignette_source);
		if (effect) {
			SkRuntimeShaderBuilder builder(effect);
			builder.uniform("bounds") = SkV4{area.left(), area.top(), area.width(), area.height()};
			builder.uniform("shape").set(values + 4, 4);
			builder.uniform("color").set(values + 8, 4);
			SkPaint paint;
			paint.setShader(builder.makeShader());
			canvas->drawRect(area, paint);
		}
	}
}

KINE_SKIA_API KineSkiaRuntimeShader *Kine_Skia_UIShader_Create(
	const char *sksl, bool *samplesContent, bool *samplesBackdrop) {
	if (samplesContent) *samplesContent = false;
	if (samplesBackdrop) *samplesBackdrop = false;
	if (!samplesContent || !samplesBackdrop) {
		kine_skia_shader_error = "UIShader output flags must not be null";
		return nullptr;
	}
	std::unique_ptr<KineSkiaRuntimeShader> shader(Kine_Skia_RuntimeShader_Create(sksl));
	if (!shader) {
		return nullptr;
	}
	for (const auto& child : shader->effect->children()) {
		if (child.type != SkRuntimeEffect::ChildType::kShader ||
			(child.name != "content" && child.name != "backdrop")) {
			kine_skia_shader_error = "UIShader supports only the content and backdrop shader inputs";
			return nullptr;
		}
	}
	using UniformType = SkRuntimeEffect::Uniform::Type;
	const auto* size = shader->effect->findUniform("size");
	const auto* color = shader->effect->findUniform("backgroundColor");
	if ((size && (size->type != UniformType::kFloat2 || size->isArray())) ||
		(color && (color->type != UniformType::kFloat4 || color->isArray()))) {
		kine_skia_shader_error = "UIShader expects float2 size and float4 backgroundColor";
		return nullptr;
	}
	*samplesContent = shader->effect->findChild("content") != nullptr;
	*samplesBackdrop = shader->effect->findChild("backdrop") != nullptr;
	return shader.release();
}


static void kine_skia_bind_ui_shader(
    KineSkiaSurface *surface, KineSkiaRuntimeShader *shader,
    float width, float height, const float *backgroundColor) {
	if (surface) surface->recorderReadsTarget = true;
    const float size[] = {width, height};
    Kine_Skia_RuntimeShader_SetUniform(shader, "size", size, 2);
    Kine_Skia_RuntimeShader_SetUniform(shader, "backgroundColor", backgroundColor, 4);
    if (shader->effect->findChild("backdrop")) {
        kine_skia_flush_sprites(surface);
        auto image = surface->backdrop ? surface->backdrop : surface->surface->makeImageSnapshot();
        sk_sp<SkShader> backdrop;
        const SkMatrix worldMatrix = kine_skia_total_matrix(surface);
        SkMatrix deviceToLocal;
        if (image && worldMatrix.invert(&deviceToLocal)) {
            backdrop = image->makeShader(SkSamplingOptions(SkFilterMode::kLinear), deviceToLocal);
        }
        shader->builder->child("backdrop") =
            backdrop ? std::move(backdrop) : SkShaders::Color(SK_ColorTRANSPARENT);
    }
}

KINE_SKIA_API bool Kine_Skia_Surface_DrawUIShader(
	KineSkiaSurface *surface, KineSkiaRuntimeShader *shader,
	float x, float y, float width, float height, const float *backgroundColor) {
	if (!surface || !surface->surface || !shader || !(width > 0 && height > 0)) {
		return false;
	}
	SkCanvas *canvas = kine_skia_canvas(surface);
	SkAutoCanvasRestore restore(canvas, true);
	canvas->translate(x, y);
	kine_skia_bind_ui_shader(surface, shader, width, height, backgroundColor);
	auto paintShader = shader->builder->makeShader();
	if (shader->effect->findChild("backdrop")) {
		shader->builder->child("backdrop") = sk_sp<SkShader>();
	}
	if (!paintShader) {
		return false;
	}
	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setShader(std::move(paintShader));
	canvas->drawRect(SkRect::MakeWH(width, height), paint);
	return true;
}

static float kine_skia_ui_shader_margin(float sampleRadius) {
	if (!std::isfinite(sampleRadius) || sampleRadius <= 0.0f) {
		return 0.0f;
	}
	return std::min(sampleRadius, 4096.0f);
}

KINE_SKIA_API bool Kine_Skia_Surface_BeginUIShader(
	KineSkiaSurface *surface, KineSkiaRuntimeShader *shader,
	float x, float y, float width, float height, const float *backgroundColor,
	float sampleRadius) {
	if (!surface || !surface->surface || !shader || !(width > 0 && height > 0)) {
		return false;
	}
	SkCanvas *canvas = kine_skia_canvas(surface);
	canvas->save();
	canvas->translate(x, y);
	kine_skia_bind_ui_shader(surface, shader, width, height, backgroundColor);
	const float margin = kine_skia_ui_shader_margin(sampleRadius);
	auto filter = SkImageFilters::RuntimeShader(*shader->builder, margin, "content", nullptr);
	if (shader->effect->findChild("backdrop")) {
		shader->builder->child("backdrop") = sk_sp<SkShader>();
	}
	if (!filter) {
		canvas->restore();
		return false;
	}
	const SkRect bounds = SkRect::MakeLTRB(-margin, -margin, width + margin, height + margin);
	canvas->clipRect(bounds);
	SkPaint paint;
	paint.setImageFilter(std::move(filter));
	canvas->saveLayer(&bounds, &paint);
	canvas->translate(-x, -y);
	return true;
}


static bool kine_skia_can_supersample_ui_shader(
    KineSkiaSurface *surface, float x, float y, float width, float height,
    float requestedScale, KineSkiaUIShaderCapture *out) {
    if (!surface || !surface->surface || !out || surface->recorder ||
        !surface->uiShaderCaptures.empty() || !std::isfinite(requestedScale) ||
        requestedScale <= 1.0f || !std::isfinite(x) || !std::isfinite(y) ||
        !(width > 0.0f && height > 0.0f)) {
        return false;
    }
    SkCanvas *parent = kine_skia_canvas(surface);
    out->parentMatrix = parent->getTotalMatrix();
    SkRect bounds;
    out->parentMatrix.mapRect(&bounds, SkRect::MakeXYWH(x, y, width, height));
    SkIRect deviceClip;
    if (!parent->getDeviceClipBounds(&deviceClip) ||
        !bounds.intersect(SkRect::Make(deviceClip))) {
        return false;
    }
    if (!std::isfinite(bounds.left()) || !std::isfinite(bounds.top()) ||
        !std::isfinite(bounds.right()) || !std::isfinite(bounds.bottom())) {
        return false;
    }


    bounds = SkRect::MakeLTRB(std::floor(bounds.left()), std::floor(bounds.top()),
                              std::ceil(bounds.right()), std::ceil(bounds.bottom()));
    const float scale = std::clamp(requestedScale, 1.0f, 4.0f);
    const double pixelWidth = std::ceil(static_cast<double>(bounds.width()) * scale);
    const double pixelHeight = std::ceil(static_cast<double>(bounds.height()) * scale);

    if (pixelWidth < 1 || pixelHeight < 1 ||
        pixelWidth > 8192 || pixelHeight > 8192 ||
        pixelWidth * pixelHeight > 32000000.0) {
        return false;
    }
    out->deviceBounds = bounds;
    out->resolutionScale = scale;
    return true;
}

static bool kine_skia_begin_ui_shader_capture(
    KineSkiaSurface *surface, KineSkiaUIShaderCapture capture) {
    kine_skia_flush_sprites(surface);
    capture.recorder = std::make_unique<SkPictureRecorder>();
    constexpr SkScalar limit = 100000000;
    capture.recordingCanvas = capture.recorder->beginRecording(
        SkRect::MakeLTRB(-limit, -limit, limit, limit));
    if (!capture.recordingCanvas) return false;
    capture.initialSaveCount = capture.recordingCanvas->getSaveCount();
    surface->uiShaderCaptures.push_back(std::move(capture));
    return true;
}


static void kine_skia_finish_ui_shader_capture(KineSkiaSurface *surface) {
    if (!surface || surface->uiShaderCaptures.empty()) return;
    kine_skia_flush_sprites(surface);
    KineSkiaUIShaderCapture capture = std::move(surface->uiShaderCaptures.back());
    surface->uiShaderCaptures.pop_back();
    auto picture = capture.recorder->finishRecordingAsPicture();
    if (!picture) return;


    SkCanvas *parent = kine_skia_canvas(surface);
    if (!parent) return;
    const auto fallback = [&]() { parent->drawPicture(picture); };
    const int targetWidth = static_cast<int>(std::ceil(
        static_cast<double>(capture.deviceBounds.width()) * capture.resolutionScale));
    const int targetHeight = static_cast<int>(std::ceil(
        static_cast<double>(capture.deviceBounds.height()) * capture.resolutionScale));
    const SkImageInfo info = SkImageInfo::MakeN32Premul(targetWidth, targetHeight);

    auto offscreen = surface->surface->makeSurface(info);
    if (!offscreen) {
        fallback();
        return;
    }
    SkCanvas *target = offscreen->getCanvas();
    target->clear(SK_ColorTRANSPARENT);
    target->save();
    target->scale(capture.resolutionScale, capture.resolutionScale);
    target->translate(-capture.deviceBounds.left(), -capture.deviceBounds.top());
    target->concat(capture.parentMatrix);


    target->drawPicture(picture);
    target->restore();
    auto image = offscreen->makeImageSnapshot();
    if (!image) {
        fallback();
        return;
    }


    SkAutoCanvasRestore restore(parent, true);
    parent->resetMatrix();
    parent->drawImageRect(image,
        SkRect::MakeWH(static_cast<float>(targetWidth), static_cast<float>(targetHeight)),
        capture.deviceBounds,
        SkSamplingOptions(SkFilterMode::kLinear), nullptr,
        SkCanvas::kStrict_SrcRectConstraint);
}


KINE_SKIA_API bool Kine_Skia_Surface_BeginUIShaderScaled(
    KineSkiaSurface *surface, KineSkiaRuntimeShader *shader,
    float x, float y, float width, float height, const float *backgroundColor,
    float sampleRadius, float resolutionScale) {
    KineSkiaUIShaderCapture capture;
    const float margin = kine_skia_ui_shader_margin(sampleRadius);
    if (!kine_skia_can_supersample_ui_shader(
            surface, x - margin, y - margin, width + margin * 2.0f, height + margin * 2.0f,
            resolutionScale, &capture) ||
        !kine_skia_begin_ui_shader_capture(surface, std::move(capture))) {
        return Kine_Skia_Surface_BeginUIShader(surface, shader,
            x, y, width, height, backgroundColor, sampleRadius);
    }
    if (!Kine_Skia_Surface_BeginUIShader(surface, shader,
            x, y, width, height, backgroundColor, sampleRadius)) {

        surface->uiShaderCaptures.pop_back();
        return false;
    }
    return true;
}

KINE_SKIA_API bool Kine_Skia_Surface_DrawUIShaderScaled(
    KineSkiaSurface *surface, KineSkiaRuntimeShader *shader,
    float x, float y, float width, float height, const float *backgroundColor,
    float resolutionScale) {
    KineSkiaUIShaderCapture capture;
    if (!kine_skia_can_supersample_ui_shader(
            surface, x, y, width, height, resolutionScale, &capture) ||
        !kine_skia_begin_ui_shader_capture(surface, std::move(capture))) {
        return Kine_Skia_Surface_DrawUIShader(surface, shader,
            x, y, width, height, backgroundColor);
    }
    if (!Kine_Skia_Surface_DrawUIShader(surface, shader,
            x, y, width, height, backgroundColor)) {
        surface->uiShaderCaptures.pop_back();
        return false;
    }
    kine_skia_finish_ui_shader_capture(surface);
    return true;
}

static SkPath kine_skia_squircle_path_corners(
	float x, float y, float width, float height,
	float radiusTL, float radiusTR, float radiusBR, float radiusBL, float exponent) {
	const float w = std::max(0.0f, width);
	const float h = std::max(0.0f, height);
	const float cap = std::min(w, h) * 0.5f;
	const float tl = std::clamp(radiusTL, 0.0f, cap);
	const float tr = std::clamp(radiusTR, 0.0f, cap);
	const float br = std::clamp(radiusBR, 0.0f, cap);
	const float bl = std::clamp(radiusBL, 0.0f, cap);

	const float n = exponent > 0.0f ? std::max(2.0f, exponent) : 4.0f;
	using SquircleKey = std::array<float, 9>;
	struct CachedSquircle {
		SquircleKey key{};
		SkPath path;
		bool valid = false;
	};


	static thread_local std::array<CachedSquircle, 512> cache;
	const SquircleKey key{x, y, w, h, tl, tr, br, bl, n};
	uint32_t hash = 0;
	for (float value : key) {
		hash ^= std::bit_cast<uint32_t>(value) + 0x9e3779b9u + (hash << 6) + (hash >> 2);
	}
	auto &cached = cache[hash % cache.size()];
	if (cached.valid && cached.key == key) {
		return cached.path;
	}

	if (tl <= 0.0f && tr <= 0.0f && br <= 0.0f && bl <= 0.0f) {
		SkPathBuilder rectBuilder;
		rectBuilder.moveTo(x, y);
		rectBuilder.lineTo(x + w, y);
		rectBuilder.lineTo(x + w, y + h);
		rectBuilder.lineTo(x, y + h);
		rectBuilder.close();
		cached = {key, rectBuilder.detach(), true};
		return cached.path;
	}

	const float power = 2.0f / n;

	SkPathBuilder builder;
	constexpr int kCornerSegments = 24;
	constexpr float kHalfPi = 1.57079632679f;

	auto cornerTo = [&](float cx, float cy, float r, float start, float end) {
		if (r <= 0.0f) {
			return;
		}
		for (int i = 1; i <= kCornerSegments; ++i) {
			const float t = start + (end - start) * (static_cast<float>(i) / kCornerSegments);
			const float c = std::cos(t);
			const float s = std::sin(t);
			const float px = cx + std::copysign(std::pow(std::abs(c), power) * r, c);
			const float py = cy + std::copysign(std::pow(std::abs(s), power) * r, s);
			builder.lineTo(px, py);
		}
	};

	builder.moveTo(x + tl, y);
	builder.lineTo(x + w - tr, y);
	cornerTo(x + w - tr, y + tr, tr, -kHalfPi, 0.0f);
	builder.lineTo(x + w, y + h - br);
	cornerTo(x + w - br, y + h - br, br, 0.0f, kHalfPi);
	builder.lineTo(x + bl, y + h);
	cornerTo(x + bl, y + h - bl, bl, kHalfPi, 2.0f * kHalfPi);
	builder.lineTo(x, y + tl);
	cornerTo(x + tl, y + tl, tl, 2.0f * kHalfPi, 3.0f * kHalfPi);
	builder.close();
	cached = {key, builder.detach(), true};
	return cached.path;
}

static SkPath kine_skia_squircle_path(
	float x, float y, float width, float height, float radius, float exponent) {
	return kine_skia_squircle_path_corners(
		x, y, width, height, radius, radius, radius, radius, exponent);
}


static std::unordered_map<std::string, sk_sp<SkTypeface>> &kine_skia_typeface_cache() {
	static std::unordered_map<std::string, sk_sp<SkTypeface>> cache;
	return cache;
}


struct KineSkiaMemoryTypefaceEntry {
	std::vector<uint8_t> bytes;
	sk_sp<SkTypeface> typeface;
};

static std::unordered_map<size_t, KineSkiaMemoryTypefaceEntry> &kine_skia_memory_typeface_cache() {
	static std::unordered_map<size_t, KineSkiaMemoryTypefaceEntry> cache;
	return cache;
}

static size_t kine_skia_font_hash(const uint8_t *data, size_t size) {
	size_t hash = size * 31 + 1469598103934665603ull;
	for (size_t i = 0; i < size; i++) {
		hash = (hash ^ data[i]) * 1099511628211ull;
	}
	return hash;
}

static sk_sp<SkFontMgr> kine_skia_font_manager() {
#if defined(_WIN32)
	static sk_sp<SkFontMgr> mgr = SkFontMgr_New_DirectWrite();
#elif defined(__ANDROID__)
	static sk_sp<SkFontMgr> mgr = SkFontMgr_New_AndroidNDK(false, SkFontScanner_Make_FreeType());
#elif defined(__APPLE__)
	static sk_sp<SkFontMgr> mgr = SkFontMgr_New_CoreText(nullptr);
#else
	static sk_sp<SkFontMgr> mgr = SkFontMgr_New_FontConfig(nullptr, SkFontScanner_Make_FreeType());
#endif
	return mgr;
}

static sk_sp<SkTypeface> kine_skia_get_typeface(const char *fontPath) {
	std::string key = (fontPath && fontPath[0] != '\0') ? fontPath : "__default__";

	auto &cache = kine_skia_typeface_cache();
	auto it = cache.find(key);
	if (it != cache.end()) {
		return it->second;
	}

	auto mgr = kine_skia_font_manager();
	sk_sp<SkTypeface> tf;

	if (fontPath && fontPath[0] != '\0') {
		tf = mgr->makeFromFile(fontPath, 0);
		if (!tf) {
			fprintf(stderr, "kine_skia: failed to load font '%s', falling back to default\n", fontPath);
		}
	}

	if (!tf) {
		tf = mgr->legacyMakeTypeface(nullptr, SkFontStyle());
	}

	cache[key] = tf;
	return tf;
}

static sk_sp<SkPicture> kine_skia_decode_svg(
	const sk_sp<SkData> &data,
	float *outWidth,
	float *outHeight) {
	if (!data || data->isEmpty()) {
		return nullptr;
	}

	SkMemoryStream stream(data);

	sk_sp<SkSVGDOM> svg = SkSVGDOM::MakeFromStream(stream);
	if (!svg) {
		return nullptr;
	}

	const SkSize size = svg->containerSize();

	float width = size.width();
	float height = size.height();

	if (width <= 0.0f && height <= 0.0f) {
		width = 100.0f;
		height = 100.0f;
	} else if (width <= 0.0f) {
		width = height;
	} else if (height <= 0.0f) {
		height = width;
	}

	if (outWidth) {
		*outWidth = width;
	}

	if (outHeight) {
		*outHeight = height;
	}


	svg->setContainerSize(SkSize::Make(width, height));
	SkPictureRecorder recorder;
	svg->render(recorder.beginRecording(SkRect::MakeWH(width, height)));
	return recorder.finishRecordingAsPicture();
}

static void kine_skia_draw_svg(
	SkCanvas *canvas,
	KineSkiaImage *image,
	float x,
	float y,
	float width,
	float height,
	uint8_t alpha) {
	if (!canvas || !image || !image->svg ||
		width <= 0.0f || height <= 0.0f) {
		return;
	}

	const float sourceWidth =
		image->width > 0.0f ? image->width : width;

	const float sourceHeight =
		image->height > 0.0f ? image->height : height;

	const float scaleX = width / sourceWidth;
	const float scaleY = height / sourceHeight;

	SkAutoCanvasRestore restore(canvas, true);

	canvas->translate(x, y);


	canvas->clipRect(
		SkRect::MakeWH(width, height),
		SkClipOp::kIntersect,
		true);


	canvas->scale(scaleX, scaleY);

	if (alpha < 255) {
		SkPaint alphaPaint;
		alphaPaint.setAlphaf(alpha / 255.0f);

		const SkRect bounds =
			SkRect::MakeWH(sourceWidth, sourceHeight);

		canvas->saveLayer(&bounds, &alphaPaint);
		canvas->drawPicture(image->svg);
		canvas->restore();
	} else {
		canvas->drawPicture(image->svg);
	}
}

extern "C" {


KINE_SKIA_API const char *Kine_Skia_GetVersion(void) {
	return "kine_skia 0.2.0";
}


KINE_SKIA_API KineSkiaVulkanContext *Kine_Skia_Vulkan_CreateContext(
	const KineSkiaVulkanBackend *backend) {
	if (!backend || !backend->instance || !backend->physicalDevice || !backend->device ||
		!backend->queue || !backend->getInstanceProcAddr) {
		return nullptr;
	}

#if KINE_SKIA_BUILD_VULKAN
	auto *wrapper = new KineSkiaVulkanContext();
	wrapper->backend = *backend;

	auto getInstanceProc = reinterpret_cast<PFN_vkGetInstanceProcAddr>(backend->getInstanceProcAddr);
	auto explicitGetDeviceProc = reinterpret_cast<PFN_vkGetDeviceProcAddr>(backend->getDeviceProcAddr);
	VkInstance backendInstance = reinterpret_cast<VkInstance>(backend->instance);

	skgpu::VulkanBackendContext vkContext;
	vkContext.fInstance = reinterpret_cast<VkInstance>(backend->instance);
	vkContext.fPhysicalDevice = reinterpret_cast<VkPhysicalDevice>(backend->physicalDevice);
	vkContext.fDevice = reinterpret_cast<VkDevice>(backend->device);
	vkContext.fQueue = reinterpret_cast<VkQueue>(backend->queue);
	vkContext.fGraphicsQueueIndex = backend->graphicsQueueFamilyIndex;
	vkContext.fMaxAPIVersion = backend->maxApiVersion;
	vkContext.fGetProc = [getInstanceProc, explicitGetDeviceProc, backendInstance](
							 const char *procName,
							 VkInstance instance,
							 VkDevice device) -> PFN_vkVoidFunction {
		if (!procName || !getInstanceProc) {
			return nullptr;
		}
		if (device != VK_NULL_HANDLE) {
			PFN_vkGetDeviceProcAddr getDeviceProc = explicitGetDeviceProc;
			if (!getDeviceProc) {
				getDeviceProc = reinterpret_cast<PFN_vkGetDeviceProcAddr>(
					getInstanceProc(backendInstance, "vkGetDeviceProcAddr"));
			}
			if (getDeviceProc) {
				if (PFN_vkVoidFunction proc = getDeviceProc(device, procName)) {
					return proc;
				}
			}
		}

		VkInstance lookupInstance = instance != VK_NULL_HANDLE ? instance : backendInstance;
		PFN_vkVoidFunction proc = getInstanceProc(lookupInstance, procName);
		if (!proc) {
			fprintf(stderr, "kine_skia: Vulkan procedure unavailable: %s\n", procName);
		}
		return proc;
	};


	vkContext.fMemoryAllocator = kine_skia_vk::Allocator::Make(
		vkContext.fInstance, vkContext.fPhysicalDevice, vkContext.fDevice, vkContext.fGetProc);
	if (!vkContext.fMemoryAllocator) {
		fprintf(stderr, "kine_skia: failed to create Skia Vulkan memory allocator\n");
		delete wrapper;
		return nullptr;
	}

	wrapper->context = GrDirectContexts::MakeVulkan(vkContext);
	if (!wrapper->context) {
		fprintf(stderr, "kine_skia: GrDirectContexts::MakeVulkan failed\n");
		delete wrapper;
		return nullptr;
	}

	return wrapper;
#else
	(void)backend;
	return nullptr;
#endif
}

KINE_SKIA_API void Kine_Skia_Vulkan_DestroyContext(KineSkiaVulkanContext *context) {
	if (!context) {
		return;
	}
#if KINE_SKIA_BUILD_VULKAN
	if (context->context) {
		context->context->flushAndSubmit();
		context->context->releaseResourcesAndAbandonContext();
		context->context.reset();
	}
#endif
	delete context;
}

KINE_SKIA_API void Kine_Skia_Vulkan_PurgeResources(KineSkiaVulkanContext *context) {
#if KINE_SKIA_BUILD_VULKAN
	if (context && context->context) {
		context->context->checkAsyncWorkCompletion();
		context->context->freeGpuResources();
	}
#else
	(void)context;
#endif
}


KINE_SKIA_API KineSkiaGLContext *Kine_Skia_GL_CreateContext(
	const KineSkiaGLBackend *backend) {
#if KINE_SKIA_BUILD_GL
	auto *wrapper = new KineSkiaGLContext();

	sk_sp<const GrGLInterface> glInterface;
	if (backend && backend->getProcAddr) {
		auto getProc = reinterpret_cast<GrGLGetProc>(backend->getProcAddr);

#if defined(__ANDROID__) || defined(__EMSCRIPTEN__)
		// EGL platforms: the assembled interface queries the current
		// EGL display for extensions, which is valid there.
		glInterface = GrGLMakeAssembledInterface(backend->getProcContext, getProc);
#else
		// Desktop GL (GLX/WGL/CGL): the assembled interface's EGL
		// extension query dereferences a bogus display on GLX. The
		// native interface loads through the platform entry points
		// and matches the caller's current context.
		(void)getProc;
		glInterface = GrGLMakeNativeInterface();
#endif
	} else {
		glInterface = GrGLMakeNativeInterface();
	}

	if (!glInterface) {
		fprintf(stderr, "kine_skia: failed to assemble GrGLInterface\n");
		delete wrapper;
		return nullptr;
	}

	wrapper->context = GrDirectContexts::MakeGL(std::move(glInterface));
	if (!wrapper->context) {
		fprintf(stderr, "kine_skia: GrDirectContexts::MakeGL failed\n");
		delete wrapper;
		return nullptr;
	}

	return wrapper;
#else
	(void)backend;
	return nullptr;
#endif
}

KINE_SKIA_API void Kine_Skia_GL_DestroyContext(KineSkiaGLContext *context) {
	if (!context) {
		return;
	}
#if KINE_SKIA_BUILD_GL
	if (context->context) {
		context->context->flushAndSubmit();
		context->context->releaseResourcesAndAbandonContext();
		context->context.reset();
	}
#endif
	delete context;
}

KINE_SKIA_API void Kine_Skia_GL_ResetContext(KineSkiaGLContext *context) {
	if (!context) {
		return;
	}
#if KINE_SKIA_BUILD_GL
	if (context->context) {
		context->context->resetContext();
	}
#endif
}


extern "C++" {
static SkCanvas *kine_skia_raw_canvas(KineSkiaSurface *surface) {
	if (!surface) {
		return nullptr;
	}


	if (surface->recorder) {
		return surface->recorder->getRecordingCanvas();
	}
    if (!surface->uiShaderCaptures.empty()) {
        return surface->uiShaderCaptures.back().recordingCanvas;
    }
	return surface->surface ? surface->surface->getCanvas() : nullptr;
}

static SkCanvas *kine_skia_canvas(KineSkiaSurface *surface) {
	kine_skia_flush_sprites(surface);
	return kine_skia_raw_canvas(surface);
}

static SkCanvas *kine_skia_state_canvas(KineSkiaSurface *surface) {
	SkCanvas *canvas = kine_skia_raw_canvas(surface);
	if (canvas && surface->sprites.cleanDepth < 0) surface->sprites.cleanDepth = canvas->getSaveCount();
	return canvas;
}

static void kine_skia_flush_sprites(KineSkiaSurface *surface) {
	if (!surface) return;
	KineSkiaSpriteBatch &batch = surface->sprites;
	batch.cleanDepth = -1;
	if (batch.empty()) return;
	SkCanvas *canvas = kine_skia_raw_canvas(surface);
	if (canvas) {
		SkPaint paint;
		paint.setAntiAlias(true);
		canvas->save();
		canvas->resetMatrix();
		if (!batch.entries.empty()) {
			canvas->experimental_DrawEdgeAAImageSet(
				batch.entries.data(), static_cast<int>(batch.entries.size()), nullptr,
				batch.matrices.data(), batch.sampling, &paint, SkCanvas::kFast_SrcRectConstraint);
		} else {
			paint.setShader(batch.image->makeShader(SkTileMode::kClamp, SkTileMode::kClamp, batch.sampling));
			canvas->drawVertices(
				SkVertices::MakeCopy(
					SkVertices::kTriangles_VertexMode, static_cast<int>(batch.positions.size()),
					batch.positions.data(), batch.coordinates.data(), batch.colors.data(),
					static_cast<int>(batch.indices.size()), batch.indices.data()),
				SkBlendMode::kModulate, paint);
		}
		canvas->restore();
	}
	batch.entries.clear();
	batch.matrices.clear();
	batch.positions.clear();
	batch.coordinates.clear();
	batch.colors.clear();
	batch.indices.clear();
	batch.image.reset();
}
}

static constexpr int kPictureRasterStableDraws = 4;
static constexpr int kPictureRasterMinOps = 12;
static constexpr int kPictureRasterPerFrame = 2;
static constexpr uint64_t kPictureRasterIdleFrames = 90;

struct KineSkiaPictureRasters {
	std::vector<KineSkiaPicture *> pictures;
	size_t bytes = 0;
	uint64_t frame = 0;
	int created = 0;
	int mode = -1;
};

static KineSkiaPictureRasters &kine_skia_picture_rasters() {
	static thread_local KineSkiaPictureRasters rasters;
	return rasters;
}

static void kine_skia_release_picture_raster(KineSkiaPicture *picture) {
	if (!picture->raster) {
		return;
	}
	auto &rasters = kine_skia_picture_rasters();
	std::erase(rasters.pictures, picture);
	rasters.bytes -= std::min(rasters.bytes, picture->rasterBytes);
	picture->raster.reset();
	picture->rasterBytes = 0;
}

static void kine_skia_advance_picture_rasters() {
	auto &rasters = kine_skia_picture_rasters();
	++rasters.frame;
	rasters.created = 0;
	for (size_t i = rasters.pictures.size(); i-- > 0;) {
		KineSkiaPicture *picture = rasters.pictures[i];
		if (picture->lastFrame + kPictureRasterIdleFrames < rasters.frame) {
			kine_skia_release_picture_raster(picture);
			picture->stableDraws = 0;
		}
	}
}

static bool kine_skia_draw_picture_raster(
	KineSkiaSurface *surface, SkCanvas *canvas, KineSkiaPicture *picture) {
	auto &rasters = kine_skia_picture_rasters();
	bool enabled = rasters.mode > 0;
#if KINE_SKIA_BUILD_GL
	enabled = enabled || (rasters.mode < 0 && surface->glContext);
#endif
	if (!enabled || picture->readsTarget || surface->recorder ||
		!surface->uiShaderCaptures.empty()) {
		return false;
	}
	const SkMatrix matrix = canvas->getTotalMatrix();
	SkIRect bounds = canvas->getDeviceClipBounds();
	if (!matrix.isScaleTranslate() ||
		!bounds.intersect(matrix.mapRect(picture->picture->cullRect()).roundOut().makeOutset(1, 1))) {
		return false;
	}
	picture->lastFrame = rasters.frame;
	if (picture->matrix != matrix || picture->bounds != bounds) {
		kine_skia_release_picture_raster(picture);
		picture->matrix = matrix;
		picture->bounds = bounds;
		picture->stableDraws = 0;
		return false;
	}
	if (!picture->raster) {
		if (++picture->stableDraws < kPictureRasterStableDraws ||
			rasters.created >= kPictureRasterPerFrame) {
			return false;
		}
		const size_t bytes = static_cast<size_t>(bounds.width()) * bounds.height() * 4;
		const size_t budget = static_cast<size_t>(surface->surface->width()) *
			surface->surface->height() * 4 * 2;
		if (rasters.bytes + bytes > budget ||
			picture->picture->approximateOpCount(true) < kPictureRasterMinOps) {
			return false;
		}
		auto target = surface->surface->makeSurface(
			surface->surface->imageInfo().makeWH(bounds.width(), bounds.height())
				.makeAlphaType(kPremul_SkAlphaType));
		if (!target) {
			return false;
		}
		SkCanvas *targetCanvas = target->getCanvas();
		targetCanvas->clear(SK_ColorTRANSPARENT);
		targetCanvas->translate(-static_cast<float>(bounds.left()), -static_cast<float>(bounds.top()));
		targetCanvas->concat(matrix);
		targetCanvas->drawPicture(picture->picture);
		picture->raster = target->makeImageSnapshot();
		if (!picture->raster) {
			return false;
		}
		picture->rasterBytes = bytes;
		rasters.bytes += bytes;
		rasters.pictures.push_back(picture);
		++rasters.created;
	}
	SkAutoCanvasRestore restore(canvas, true);
	canvas->resetMatrix();
	canvas->drawImage(picture->raster, static_cast<float>(bounds.left()), static_cast<float>(bounds.top()));
	return true;
}

KINE_SKIA_API void Kine_Skia_SetPictureRasterCache(int mode) {
	kine_skia_picture_rasters().mode = mode;
}

KINE_SKIA_API int Kine_Skia_GetPictureRasterCount(void) {
	return static_cast<int>(kine_skia_picture_rasters().pictures.size());
}

KINE_SKIA_API int Kine_Skia_Surface_BeginPicture(KineSkiaSurface *surface) {
	if (!surface || !surface->surface || surface->recorder) {
		return 0;
	}
	surface->recorderMatrix = kine_skia_total_matrix(surface);
	surface->recorder = std::make_unique<SkPictureRecorder>();
	surface->recorderReadsTarget = false;


	constexpr SkScalar limit = 100000000;
	SkRTreeFactory boundsFactory;
	surface->recorder->beginRecording(SkRect::MakeLTRB(-limit, -limit, limit, limit), &boundsFactory);
	return 1;
}

KINE_SKIA_API KineSkiaPicture *Kine_Skia_Surface_EndPicture(KineSkiaSurface *surface) {
	if (!surface || !surface->recorder) {
		return nullptr;
	}
	kine_skia_flush_sprites(surface);
	sk_sp<SkPicture> picture = surface->recorder->finishRecordingAsPicture();
	surface->recorder.reset();
	if (!picture) {
		return nullptr;
	}
	auto *wrapper = new KineSkiaPicture();
	wrapper->picture = std::move(picture);
	wrapper->readsTarget = surface->recorderReadsTarget;
	return wrapper;
}

KINE_SKIA_API void Kine_Skia_Picture_Destroy(KineSkiaPicture *picture) {
	if (picture) {
		kine_skia_release_picture_raster(picture);
	}
	delete picture;
}

KINE_SKIA_API void Kine_Skia_Surface_DrawPicture(
	KineSkiaSurface *surface,
	KineSkiaPicture *picture) {
	if (!surface || !surface->surface || !picture || !picture->picture) {
		return;
	}
	SkCanvas *canvas = kine_skia_canvas(surface);
	if (canvas && !kine_skia_draw_picture_raster(surface, canvas, picture)) {
		canvas->drawPicture(picture->picture);
	}
}

KINE_SKIA_API KineSkiaSurface *Kine_Skia_Surface_Create(int width, int height) {
	if (width <= 0 || height <= 0) {
		return nullptr;
	}

	SkImageInfo info = SkImageInfo::Make(
		width, height,
		kRGBA_8888_SkColorType,
		kPremul_SkAlphaType);

	const SkSurfaceProps props = kine_skia_surface_props();
	sk_sp<SkSurface> surface = SkSurfaces::Raster(info, &props);
	if (!surface) {
		return nullptr;
	}

	KineSkiaSurface *wrapper = new KineSkiaSurface();
	wrapper->surface = std::move(surface);
	wrapper->surface->getCanvas()->clear(SK_ColorTRANSPARENT);

	return wrapper;
}

KINE_SKIA_API KineSkiaSurface *Kine_Skia_Surface_CreateVulkanRenderTarget(
	KineSkiaVulkanContext *context,
	int width,
	int height,
	const KineSkiaVulkanImageInfo *imageInfo) {
	if (width <= 0 || height <= 0 || !context || !imageInfo || !imageInfo->image) {
		return nullptr;
	}

#if KINE_SKIA_BUILD_VULKAN
	if (!context->context) {
		return nullptr;
	}

	GrVkImageInfo vkImageInfo;
	vkImageInfo.fImage = reinterpret_cast<VkImage>(imageInfo->image);
	vkImageInfo.fImageTiling = imageInfo->imageTiling
								   ? static_cast<VkImageTiling>(imageInfo->imageTiling)
								   : VK_IMAGE_TILING_OPTIMAL;
	vkImageInfo.fImageLayout = static_cast<VkImageLayout>(imageInfo->imageLayout);
	vkImageInfo.fFormat = static_cast<VkFormat>(imageInfo->format);
	vkImageInfo.fImageUsageFlags = static_cast<VkImageUsageFlags>(imageInfo->imageUsageFlags);
	vkImageInfo.fSampleCount = imageInfo->sampleCount ? imageInfo->sampleCount : 1;
	vkImageInfo.fLevelCount = imageInfo->levelCount ? imageInfo->levelCount : 1;
	vkImageInfo.fCurrentQueueFamily = imageInfo->currentQueueFamily;

	SkColorType colorType;
	switch (vkImageInfo.fFormat) {
	case VK_FORMAT_B8G8R8A8_UNORM:
		colorType = kBGRA_8888_SkColorType;
		break;
	case VK_FORMAT_R8G8B8A8_UNORM:
		colorType = kRGBA_8888_SkColorType;
		break;
	case VK_FORMAT_R8G8B8A8_SRGB:
		colorType = kSRGBA_8888_SkColorType;
		break;
	default:
		fprintf(stderr, "kine_skia: unsupported Vulkan render target format=%u\n",
				static_cast<unsigned>(vkImageInfo.fFormat));
		return nullptr;
	}

	auto logImageInfo = [&]() {
		fprintf(stderr,
				"kine_skia: Vulkan target image=%p format=%u layout=%u usage=0x%x "
				"samples=%u levels=%u queueFamily=%u size=%dx%d\n",
				reinterpret_cast<void *>(vkImageInfo.fImage),
				static_cast<unsigned>(vkImageInfo.fFormat),
				static_cast<unsigned>(vkImageInfo.fImageLayout),
				static_cast<unsigned>(vkImageInfo.fImageUsageFlags),
				vkImageInfo.fSampleCount,
				vkImageInfo.fLevelCount,
				vkImageInfo.fCurrentQueueFamily,
				width, height);
	};

	GrBackendRenderTarget renderTarget = GrBackendRenderTargets::MakeVk(width, height, vkImageInfo);
	if (!renderTarget.isValid()) {
		fprintf(stderr, "kine_skia: Vulkan backend render target is invalid\n");
		logImageInfo();
		return nullptr;
	}

	const SkSurfaceProps props = kine_skia_surface_props();
	sk_sp<SkSurface> surface = SkSurfaces::WrapBackendRenderTarget(
		context->context.get(),
		renderTarget,
		kTopLeft_GrSurfaceOrigin,
		colorType,
		nullptr,
		&props);

	if (!surface) {
		fprintf(stderr, "kine_skia: WrapBackendRenderTarget rejected format=%u colorType=%d\n",
				static_cast<unsigned>(vkImageInfo.fFormat), static_cast<int>(colorType));
		logImageInfo();
		return nullptr;
	}

	KineSkiaSurface *wrapper = new KineSkiaSurface();
	wrapper->surface = std::move(surface);
	wrapper->vulkanContext = context->context;
	wrapper->vulkanRenderTarget = renderTarget;
	return wrapper;
#else
	(void)context;
	(void)imageInfo;
	return nullptr;
#endif
}

KINE_SKIA_API KineSkiaSurface *Kine_Skia_Surface_CreateGLRenderTarget(
	KineSkiaGLContext *context,
	int width,
	int height,
	const KineSkiaGLImageInfo *imageInfo) {
	if (width <= 0 || height <= 0 || !context || !imageInfo) {
		return nullptr;
	}

#if KINE_SKIA_BUILD_GL
	if (!context->context) {
		return nullptr;
	}

	GrGLenum glFormat = imageInfo->format ? imageInfo->format : 0x8058  ;

	SkColorType colorType;
	switch (glFormat) {
	case 0x8058  :
		colorType = kRGBA_8888_SkColorType;
		break;
	case 0x93A1  :
		colorType = kBGRA_8888_SkColorType;
		break;
	case 0x8C43  :
		colorType = kSRGBA_8888_SkColorType;
		break;
	default:
		fprintf(stderr, "kine_skia: unsupported GL render target format=0x%x\n",
				static_cast<unsigned>(glFormat));
		return nullptr;
	}

	GrGLFramebufferInfo glInfo;
	glInfo.fFBOID = static_cast<GrGLuint>(imageInfo->framebufferId);
	glInfo.fFormat = glFormat;
	glInfo.fProtected = skgpu::Protected::kNo;

	const int sampleCount = imageInfo->sampleCount ? static_cast<int>(imageInfo->sampleCount) : 1;
	const int stencilBits = static_cast<int>(imageInfo->stencilBits);

	GrBackendRenderTarget renderTarget =
		GrBackendRenderTargets::MakeGL(width, height, sampleCount, stencilBits, glInfo);
	if (!renderTarget.isValid()) {
		fprintf(stderr,
				"kine_skia: GL backend render target is invalid fbo=%u format=0x%x "
				"samples=%d stencil=%d size=%dx%d\n",
				static_cast<unsigned>(glInfo.fFBOID),
				static_cast<unsigned>(glInfo.fFormat),
				sampleCount, stencilBits, width, height);
		return nullptr;
	}

	GrSurfaceOrigin origin = imageInfo->origin ? kTopLeft_GrSurfaceOrigin
											   : kBottomLeft_GrSurfaceOrigin;

	const SkSurfaceProps props = kine_skia_surface_props();
	sk_sp<SkSurface> surface = SkSurfaces::WrapBackendRenderTarget(
		context->context.get(),
		renderTarget,
		origin,
		colorType,
		nullptr,
		&props);

	if (!surface) {
		fprintf(stderr,
				"kine_skia: WrapBackendRenderTarget rejected GL format=0x%x colorType=%d "
				"fbo=%u samples=%d stencil=%d\n",
				static_cast<unsigned>(glFormat), static_cast<int>(colorType),
				static_cast<unsigned>(glInfo.fFBOID), sampleCount, stencilBits);
		return nullptr;
	}

	KineSkiaSurface *wrapper = new KineSkiaSurface();
	wrapper->surface = std::move(surface);
	wrapper->glContext = context->context;
	wrapper->glRenderTarget = renderTarget;
	return wrapper;
#else
	(void)context;
	(void)imageInfo;
	return nullptr;
#endif
}

KINE_SKIA_API void Kine_Skia_Surface_Destroy(KineSkiaSurface *surface) {
	delete surface;
}

KINE_SKIA_API int Kine_Skia_Surface_GetWidth(const KineSkiaSurface *surface) {
	return surface && surface->surface ? surface->surface->width() : 0;
}

KINE_SKIA_API int Kine_Skia_Surface_GetHeight(const KineSkiaSurface *surface) {
	return surface && surface->surface ? surface->surface->height() : 0;
}

KINE_SKIA_API uint32_t Kine_Skia_Surface_GetRowBytes(const KineSkiaSurface *surface) {
	if (!surface || !surface->surface) {
		return 0;
	}

	SkPixmap pixmap;
	if (!surface->surface->peekPixels(&pixmap)) {
		return 0;
	}

	return static_cast<uint32_t>(pixmap.rowBytes());
}

KINE_SKIA_API void *Kine_Skia_Surface_GetPixels(KineSkiaSurface *surface) {
	kine_skia_flush_sprites(surface);
	if (!surface || !surface->surface) {
		return nullptr;
	}

	SkPixmap pixmap;
	if (!surface->surface->peekPixels(&pixmap)) {
		return nullptr;
	}

	return pixmap.writable_addr();
}

KINE_SKIA_API void Kine_Skia_Surface_Flush(KineSkiaSurface *surface) {
	kine_skia_flush_sprites(surface);
	if (!surface || !surface->surface || surface->recorder) {
		return;
	}
#if KINE_SKIA_BUILD_VULKAN
	if (surface->vulkanContext) {


		skgpu::ganesh::FlushAndSubmit(surface->surface.get());
	}
#endif
#if KINE_SKIA_BUILD_GL
	if (surface->glContext) {
		kine_skia_advance_picture_rasters();
		skgpu::ganesh::FlushAndSubmit(surface->surface.get());
		surface->glContext->flushAndSubmit();
	}
#endif

}

KINE_SKIA_API int Kine_Skia_Surface_WaitVulkanSemaphore(KineSkiaSurface *surface, void *semaphore) {
#if KINE_SKIA_BUILD_VULKAN
    if (!surface || !surface->vulkanContext || !semaphore) return 0;
    const auto backend = GrBackendSemaphores::MakeVk(reinterpret_cast<VkSemaphore>(semaphore));
    return surface->vulkanContext->wait(1,&backend,false) ? 1 : 0;
#else
    (void)surface; (void)semaphore;
    return 0;
#endif
}

KINE_SKIA_API int Kine_Skia_Surface_ReadPixels(
	KineSkiaSurface *surface,
	int x, int y, int width, int height,
	void *destination, uint32_t rowBytes) {
	kine_skia_flush_sprites(surface);
	if (!surface || !surface->surface || !destination || width <= 0 || height <= 0 ||
		rowBytes < uint32_t(width) * 4u) {
		return 0;
	}
	SkImageInfo info = SkImageInfo::Make(width, height, kRGBA_8888_SkColorType, kPremul_SkAlphaType);
	return surface->surface->readPixels(info, destination, rowBytes, x, y) ? 1 : 0;
}

KINE_SKIA_API int Kine_Skia_Surface_FlushVulkanLayout(KineSkiaSurface *surface, uint32_t layout) {
	kine_skia_flush_sprites(surface);
#if KINE_SKIA_BUILD_VULKAN
    if (!surface || !surface->surface || !surface->vulkanContext) return 0;
    const auto state = skgpu::MutableTextureStates::MakeVulkan(
        static_cast<VkImageLayout>(layout), VK_QUEUE_FAMILY_IGNORED);
    surface->vulkanContext->flush(surface->surface.get(),GrFlushInfo{},&state);
    return surface->vulkanContext->submit() ? 1 : 0;
#else
    (void)surface; (void)layout;
    return 0;
#endif
}

KINE_SKIA_API int Kine_Skia_Surface_GetVulkanLayout(KineSkiaSurface *surface, uint32_t *layout) {
#if KINE_SKIA_BUILD_VULKAN
    if (!surface || !surface->vulkanContext || !layout) return 0;
    Kine_Skia_Surface_Flush(surface);
    GrVkImageInfo info{};
    if (!GrBackendRenderTargets::GetVkImageInfo(surface->vulkanRenderTarget, &info)) return 0;
    *layout = static_cast<uint32_t>(info.fImageLayout);
    return 1;
#else
    (void)surface; (void)layout;
    return 0;
#endif
}

KINE_SKIA_API void Kine_Skia_Surface_SetBackdropFromSurface(
	KineSkiaSurface *surface,
	KineSkiaSurface *backdrop) {
	if (!surface) {
		return;
	}

	surface->backdrop.reset();
	if (surface == backdrop) {
		surface->viewportBackdrop.reset();
	}
	if (!backdrop || !backdrop->surface) {
		return;
	}

	Kine_Skia_Surface_Flush(backdrop);
#if KINE_SKIA_BUILD_VULKAN
	if (surface == backdrop && backdrop->vulkanContext) {


		const SkImageInfo info = backdrop->surface->imageInfo();
		if (!surface->gpuBackdropScratch ||
		    surface->gpuBackdropScratch->width() != info.width() ||
		    surface->gpuBackdropScratch->height() != info.height()) {
			surface->gpuBackdropScratch = backdrop->surface->makeSurface(info);
		}
		if (surface->gpuBackdropScratch) {
			auto source = backdrop->surface->makeTemporaryImage();
			if (source) {
				SkCanvas* canvas = surface->gpuBackdropScratch->getCanvas();
				canvas->clear(SK_ColorTRANSPARENT);
				canvas->drawImage(source, 0, 0);
				source.reset();
				surface->backdrop = surface->gpuBackdropScratch->makeImageSnapshot();
				if (surface->backdrop) {
					surface->viewportBackdrop = surface->backdrop;
					return;
				}
			}
		}

		SkBitmap pixels;
		if (!pixels.tryAllocPixels(info) ||
		    !backdrop->surface->readPixels(pixels.pixmap(), 0, 0)) {
			return;
		}
		surface->backdrop = SkImages::RasterFromPixmapCopy(pixels.pixmap());
		surface->viewportBackdrop = surface->backdrop;
		return;
	}
#endif
	surface->backdrop = backdrop->surface->makeImageSnapshot();
	if (surface == backdrop) {
		surface->viewportBackdrop = surface->backdrop;
	}
}

KINE_SKIA_API void Kine_Skia_Surface_SetBackdropFromViewportSnapshot(
	KineSkiaSurface *surface,
	KineSkiaSurface *source) {
	if (!surface) {
		return;
	}
	surface->backdrop = source ? source->viewportBackdrop : nullptr;
}

KINE_SKIA_API void Kine_Skia_Surface_ClearBackdrop(KineSkiaSurface *surface) {
	if (!surface) {
		return;
	}
	surface->backdrop.reset();
}

KINE_SKIA_API void Kine_Skia_Surface_GetPixel(
	KineSkiaSurface *surface,
	int x, int y,
	uint8_t *outR, uint8_t *outG, uint8_t *outB, uint8_t *outA) {
	kine_skia_flush_sprites(surface);
	if (outR)
		*outR = 0;
	if (outG)
		*outG = 0;
	if (outB)
		*outB = 0;
	if (outA)
		*outA = 0;

	if (!surface || !surface->surface) {
		return;
	}

	if (x < 0 || y < 0 || x >= surface->surface->width() || y >= surface->surface->height()) {
		return;
	}

	SkPixmap pixmap;
	SkColor c;
	if (surface->surface->peekPixels(&pixmap)) {
		c = pixmap.getColor(x, y);
	} else {


		uint8_t rgba[4];
		const auto info = SkImageInfo::Make(1, 1, kRGBA_8888_SkColorType, kUnpremul_SkAlphaType);
		if (!surface->surface->readPixels(info, rgba, sizeof(rgba), x, y))
			return;
		c = SkColorSetARGB(rgba[3], rgba[0], rgba[1], rgba[2]);
	}
	if (outR)
		*outR = SkColorGetR(c);
	if (outG)
		*outG = SkColorGetG(c);
	if (outB)
		*outB = SkColorGetB(c);
	if (outA)
		*outA = SkColorGetA(c);
}


KINE_SKIA_API void Kine_Skia_Surface_Clear(
	KineSkiaSurface *surface,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
	if (!surface || !surface->surface) {
		return;
	}
	kine_skia_canvas(surface)->clear(SkColorSetARGB(a, r, g, b));
}


KINE_SKIA_API void Kine_Skia_Surface_DrawRect(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	float strokeWidth) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f) {
		return;
	}

	kine_skia_snap_box(surface, x, y, width, height, strokeWidth);
	SkPaint paint = kine_skia_paint(r, g, b, a, strokeWidth);
	kine_skia_canvas(surface)->drawRect(SkRect::MakeXYWH(x, y, width, height), paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawRotatedRect(
	KineSkiaSurface *surface,
	float centerX, float centerY, float width, float height, float rotationDegrees,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	float strokeWidth) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f) {
		return;
	}

	SkCanvas *canvas = kine_skia_canvas(surface);
	SkAutoCanvasRestore restore(canvas, true);
	canvas->rotate(rotationDegrees, centerX, centerY);
	canvas->drawRect(
		SkRect::MakeXYWH(centerX - width * 0.5f, centerY - height * 0.5f, width, height),
		kine_skia_paint(r, g, b, a, strokeWidth));
}

KINE_SKIA_API void Kine_Skia_Surface_BeginEdgeFade(
	KineSkiaSurface *surface,
	float x, float y, float width, float height) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f)
		return;

	SkCanvas *canvas = kine_skia_canvas(surface);
	const SkRect bounds = SkRect::MakeXYWH(x, y, width, height);

	canvas->save();
	canvas->clipRect(bounds, SkClipOp::kIntersect, true);
	canvas->saveLayer(&bounds, nullptr);
}

KINE_SKIA_API void Kine_Skia_Surface_EndEdgeFade(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float fadeTop, float fadeBottom, float fadeLeft, float fadeRight) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f)
		return;

	SkCanvas *canvas = kine_skia_canvas(surface);

	auto applyMask = [&](SkRect rect, SkPoint p0, SkPoint p1, SkColor from, SkColor to) {
		const SkPoint pts[2] = {p0, p1};
		const SkColor4f colors[2] = {SkColor4f::FromColor(from),
									  SkColor4f::FromColor(to)};

		SkPaint paint;
		paint.setBlendMode(SkBlendMode::kDstIn);
#if __has_include("include/effects/SkGradient.h")
		const SkGradient grad(
			SkGradient::Colors(SkSpan<const SkColor4f>(colors, 2),
							   SkSpan<const float>(), SkTileMode::kClamp),
			SkGradient::Interpolation{});

		paint.setShader(SkShaders::LinearGradient(pts, grad, nullptr));
#else
		paint.setShader(SkGradientShader::MakeLinear(
			pts, colors, nullptr, nullptr, 2, SkTileMode::kClamp));
#endif
		canvas->drawRect(rect, paint);
	};

	const SkColor kClear = SkColorSetARGB(0, 0, 0, 0);
	const SkColor kSolid = SkColorSetARGB(255, 0, 0, 0);

	if (fadeTop > 0.0f) {
		const float h = std::min(fadeTop, height);
		applyMask(SkRect::MakeXYWH(x, y, width, h),
				  {x, y}, {x, y + h}, kClear, kSolid);
	}
	if (fadeBottom > 0.0f) {
		const float h = std::min(fadeBottom, height);
		applyMask(SkRect::MakeXYWH(x, y + height - h, width, h),
				  {x, y + height - h}, {x, y + height}, kSolid, kClear);
	}
	if (fadeLeft > 0.0f) {
		const float w = std::min(fadeLeft, width);
		applyMask(SkRect::MakeXYWH(x, y, w, height),
				  {x, y}, {x + w, y}, kClear, kSolid);
	}
	if (fadeRight > 0.0f) {
		const float w = std::min(fadeRight, width);
		applyMask(SkRect::MakeXYWH(x + width - w, y, w, height),
				  {x + width - w, y}, {x + width, y}, kSolid, kClear);
	}

	canvas->restore();
	canvas->restore();
}

KINE_SKIA_API void Kine_Skia_Surface_DrawRoundRect(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusX, float radiusY,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	float strokeWidth) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f) {
		return;
	}

	const float inset = kine_skia_snap_box(surface, x, y, width, height, strokeWidth);
	radiusX = std::max(0.0f, radiusX - inset);
	radiusY = std::max(0.0f, radiusY - inset);
	SkPaint paint = kine_skia_paint(r, g, b, a, strokeWidth);
	kine_skia_canvas(surface)->drawRRect(
		SkRRect::MakeRectXY(SkRect::MakeXYWH(x, y, width, height), radiusX, radiusY),
		paint);
}

static const char *kine_skia_squircle_clip_source = R"(
uniform float4 bounds;
uniform float4 radii;
uniform float exponent;
uniform float scale;
uniform float halfStroke;
half4 main(float2 p) {
	float2 center = (bounds.xy + bounds.zw) * 0.5;
	float2 edge = min(p - bounds.xy, bounds.zw - p);
	float radius = p.y < center.y
		? (p.x < center.x ? radii.x : radii.y)
		: (p.x < center.x ? radii.w : radii.z);
	float inside = min(edge.x, edge.y);
	float2 corner = float2(radius) - edge;
	if (radius > 0.0 && corner.x > 0.0 && corner.y > 0.0) {
		float2 unit = corner / radius;
		float2 slope = pow(unit, float2(exponent - 1.0));
		float sum = dot(unit, slope);
		if (sum > 0.0001) {
			float level = pow(sum, 1.0 / exponent);
			inside = radius * (1.0 - level) * sum / (length(slope) * level);
		}
	}
	if (halfStroke > 0.0) inside = halfStroke - abs(inside);
	return half4(half(clamp(inside * scale + 0.5, 0.0, 1.0)));
}
)";

static sk_sp<SkShader> kine_skia_squircle_shader(
	float x, float y, float width, float height,
	float radiusTL, float radiusTR, float radiusBR, float radiusBL,
	float exponent, float scale, float strokeWidth) {
	static const sk_sp<SkRuntimeEffect> effect =
		kine_skia_make_effect(kine_skia_squircle_clip_source);
	if (!effect) return nullptr;

	const float cap = std::min(width, height) * 0.5f;
	SkRuntimeShaderBuilder builder(effect);
	builder.uniform("bounds") = SkV4{x, y, x + width, y + height};
	builder.uniform("radii") = SkV4{
		std::clamp(radiusTL, 0.0f, cap), std::clamp(radiusTR, 0.0f, cap),
		std::clamp(radiusBR, 0.0f, cap), std::clamp(radiusBL, 0.0f, cap)};
	builder.uniform("exponent") = exponent > 0.0f ? std::max(2.0f, exponent) : 4.0f;
	builder.uniform("scale") = scale;
	builder.uniform("halfStroke") = strokeWidth * 0.5f;
	return builder.makeShader();
}

static constexpr float kSquirclePathMaxPixels = 128.0f * 128.0f;

static bool kine_skia_draw_large_squircle(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusTL, float radiusTR, float radiusBR, float radiusBL,
	float exponent, const SkPaint &source) {
	const SkMatrix matrix = kine_skia_total_matrix(surface);
	const float scale = matrix.getScaleX();
	if (!matrix.isScaleTranslate() || scale <= 0.0f ||
		std::abs(scale - matrix.getScaleY()) > 0.0001f ||
		width * height * scale * scale <= kSquirclePathMaxPixels) {
		return false;
	}
	const bool stroked = source.getStyle() == SkPaint::kStroke_Style;
	const float stroke = stroked ? source.getStrokeWidth() : 0.0f;
	if (stroked && stroke * scale < 1.0f) {
		return false;
	}
	sk_sp<SkShader> shader = kine_skia_squircle_shader(x, y, width, height,
		radiusTL, radiusTR, radiusBR, radiusBL, exponent, scale, stroke);
	if (!shader) return false;

	SkPaint paint;
	paint.setShader(std::move(shader));
	paint.setColorFilter(SkColorFilters::Blend(source.getColor(), SkBlendMode::kSrcIn));
	SkCanvas *canvas = kine_skia_canvas(surface);
	const float margin = stroke * 0.5f + 1.0f / scale;
	const SkRect outer = SkRect::MakeXYWH(x, y, width, height).makeOutset(margin, margin);
	const float inset = margin * 2.0f +
		std::max({radiusTL, radiusTR, radiusBR, radiusBL, 0.0f});
	if (!stroked || inset * 2.0f >= std::min(outer.width(), outer.height())) {
		canvas->drawRect(outer, paint);
		return true;
	}
	const float top = outer.top() + inset, bottom = outer.bottom() - inset;
	canvas->drawRect(SkRect::MakeLTRB(outer.left(), outer.top(), outer.right(), top), paint);
	canvas->drawRect(SkRect::MakeLTRB(outer.left(), bottom, outer.right(), outer.bottom()), paint);
	canvas->drawRect(SkRect::MakeLTRB(outer.left(), top, outer.left() + margin * 2.0f, bottom), paint);
	canvas->drawRect(SkRect::MakeLTRB(outer.right() - margin * 2.0f, top, outer.right(), bottom), paint);
	return true;
}

static SkPath kine_skia_squircle_outline(
	const SkPath &shape, const SkPaint &paint, const std::array<float, 9> &key) {
	struct CachedOutline {
		std::array<float, 9> key{};
		SkPath path;
		bool valid = false;
	};
	static thread_local std::array<CachedOutline, 256> cache;
	uint32_t hash = 0;
	for (float value : key) {
		hash ^= std::bit_cast<uint32_t>(value) + 0x9e3779b9u + (hash << 6) + (hash >> 2);
	}
	auto &cached = cache[hash % cache.size()];
	if (!cached.valid || cached.key != key) {
		SkPathBuilder outline;
		skpathutils::FillPathWithPaint(
			shape, paint, &outline, nullptr, SkMatrix::Scale(key[8], key[8]));
		cached = {key, outline.detach(), true};
	}
	return cached.path;
}

static void kine_skia_draw_squircle(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusTL, float radiusTR, float radiusBR, float radiusBL,
	float exponent, SkPaint paint) {
	if (kine_skia_draw_large_squircle(surface, x, y, width, height,
			radiusTL, radiusTR, radiusBR, radiusBL, exponent, paint)) {
		return;
	}
	SkCanvas *canvas = kine_skia_canvas(surface);
	SkPath path = kine_skia_squircle_path_corners(
		0.0f, 0.0f, width, height, radiusTL, radiusTR, radiusBR, radiusBL, exponent);
	if (paint.getStyle() == SkPaint::kStroke_Style && paint.getStrokeWidth() > 0.0f) {
		const float scale = kine_skia_total_matrix(surface).getMaxScale();
		path = kine_skia_squircle_outline(path, paint, {width, height, radiusTL, radiusTR,
			radiusBR, radiusBL, exponent, paint.getStrokeWidth(), scale > 0.0f ? scale : 1.0f});
		paint.setStyle(SkPaint::kFill_Style);
	}
	SkAutoCanvasRestore restore(canvas, true);
	canvas->translate(x, y);
	canvas->drawPath(path, paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawSquircle(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radius, float exponent,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	float strokeWidth) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f) {
		return;
	}

	radius = std::max(0.0f, radius - kine_skia_snap_box(surface, x, y, width, height, strokeWidth));
	SkPaint paint = kine_skia_paint(r, g, b, a, strokeWidth);
	kine_skia_draw_squircle(
		surface, x, y, width, height, radius, radius, radius, radius, exponent, paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawSquircleCorners(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusTL, float radiusTR, float radiusBR, float radiusBL,
	float exponent,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	float strokeWidth) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f) {
		return;
	}

	const float inset = kine_skia_snap_box(surface, x, y, width, height, strokeWidth);
	radiusTL = std::max(0.0f, radiusTL - inset);
	radiusTR = std::max(0.0f, radiusTR - inset);
	radiusBR = std::max(0.0f, radiusBR - inset);
	radiusBL = std::max(0.0f, radiusBL - inset);
	SkPaint paint = kine_skia_paint(r, g, b, a, strokeWidth);
	kine_skia_draw_squircle(surface, x, y, width, height,
		radiusTL, radiusTR, radiusBR, radiusBL, exponent, paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawUIShadow(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radius, float exponent,
	float offsetX, float offsetY,
	float blurSigma, float spread,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f || a == 0) {
		return;
	}

	kine_skia_snap_rect(surface, x, y, width, height);
	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setStyle(SkPaint::kFill_Style);
	paint.setColor(SkColorSetARGB(a, r, g, b));
	if (blurSigma > 0.0f) {
		paint.setMaskFilter(SkMaskFilter::MakeBlur(kNormal_SkBlurStyle, blurSigma));
	}

	const float sx = x + offsetX - spread;
	const float sy = y + offsetY - spread;
	const float sw = width + spread * 2.0f;
	const float sh = height + spread * 2.0f;
	const float sr = std::max(0.0f, radius + spread);
	if (exponent > 2.0f && sr > 0.0f) {
		kine_skia_canvas(surface)->drawPath(
			kine_skia_squircle_path(sx, sy, sw, sh, sr, exponent),
			paint);
	} else if (sr > 0.0f) {
		kine_skia_canvas(surface)->drawRRect(
			SkRRect::MakeRectXY(SkRect::MakeXYWH(sx, sy, sw, sh), sr, sr),
			paint);
	} else {
		kine_skia_canvas(surface)->drawRect(SkRect::MakeXYWH(sx, sy, sw, sh), paint);
	}
}

extern "C++" {

static SkColorMatrix kine_skia_color_matrix(
	float brightness,
	float contrast,
	float saturation,
	float hueDegrees) {
	SkColorMatrix matrix;
	matrix.setSaturation(std::max(0.0f, saturation));

	if (hueDegrees != 0.0f) {
		const float radians = hueDegrees *
			static_cast<float>(3.14159265358979323846) / 180.0f;
		const float c = std::cos(radians);
		const float s = std::sin(radians);

		SkColorMatrix hue(
			0.213f + c * 0.787f - s * 0.213f,
			0.715f - c * 0.715f - s * 0.715f,
			0.072f - c * 0.072f + s * 0.928f,
			0.0f, 0.0f,

			0.213f - c * 0.213f + s * 0.143f,
			0.715f + c * 0.285f + s * 0.140f,
			0.072f - c * 0.072f - s * 0.283f,
			0.0f, 0.0f,

			0.213f - c * 0.213f - s * 0.787f,
			0.715f - c * 0.715f + s * 0.715f,
			0.072f + c * 0.928f + s * 0.072f,
			0.0f, 0.0f,

			0.0f, 0.0f, 0.0f, 1.0f, 0.0f);

		matrix.postConcat(hue);
	}

	if (contrast != 1.0f) {
		SkColorMatrix contrastMatrix;
		contrastMatrix.setScale(contrast, contrast, contrast, 1.0f);
		const float t = 0.5f * (1.0f - contrast);
		contrastMatrix.postTranslate(t, t, t, 0.0f);
		matrix.postConcat(contrastMatrix);
	}

	if (brightness != 0.0f) {
		matrix.postTranslate(brightness, brightness, brightness, 0.0f);
	}

	return matrix;
}

static sk_sp<SkImage> kine_skia_make_lens_displacement_map(
	int width,
	int height) {
	if (width <= 0 || height <= 0) {
		return nullptr;
	}

	SkImageInfo info = SkImageInfo::MakeN32Premul(width, height);
	SkBitmap bitmap;
	if (!bitmap.tryAllocPixels(info)) {
		return nullptr;
	}

	const float cx = width * 0.5f;
	const float cy = height * 0.5f;
	const float invX = 1.0f / cx;
	const float invY = 1.0f / cy;

	for (int y = 0; y < height; ++y) {
		uint32_t *row = bitmap.getAddr32(0, y);
		const float v = (y + 0.5f - cy) * invY;
		const float av = std::min(1.0f, std::fabs(v));
		const float pv = std::pow(av, 3.0f);

		for (int x = 0; x < width; ++x) {
			const float u = (x + 0.5f - cx) * invX;
			const float au = std::min(1.0f, std::fabs(u));
			const float pu = std::pow(au, 3.0f);

			const float nx = (u < 0.0f ? -pu : pu) * (1.0f - pv * 0.5f);
			const float ny = (v < 0.0f ? -pv : pv) * (1.0f - pu * 0.5f);

			const uint8_t red = static_cast<uint8_t>(std::clamp(
				128.0f + nx * 127.0f, 0.0f, 255.0f));
			const uint8_t green = static_cast<uint8_t>(std::clamp(
				128.0f + ny * 127.0f, 0.0f, 255.0f));

			row[x] = SkColorSetARGB(255, red, green, 128);
		}
	}

	return bitmap.asImage();
}

static sk_sp<SkImage> kine_skia_surface_displacement_map(
	KineSkiaSurface *surface,
	float width,
	float height) {
	const float maxDim = 128.0f;
	const float scale = maxDim / std::max(width, height);

	int mapWidth = std::max(8, static_cast<int>(std::lround(width * scale)));
	int mapHeight = std::max(8, static_cast<int>(std::lround(height * scale)));

	if (surface->displacementMap &&
		surface->displacementMapW == mapWidth &&
		surface->displacementMapH == mapHeight) {
		return surface->displacementMap;
	}

	surface->displacementMap = kine_skia_make_lens_displacement_map(mapWidth, mapHeight);
	surface->displacementMapW = mapWidth;
	surface->displacementMapH = mapHeight;

	return surface->displacementMap;
}

static void kine_skia_draw_liquid_glass(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusX, float radiusY, float exponent,
	bool squircle,
	float blurSigma,
	float brightness, float contrast, float saturation, float hueShift,
	float distortion,
	uint8_t alpha,
	uint8_t tintR, uint8_t tintG, uint8_t tintB, uint8_t tintA,
	const SkRect &sourceRect);

}

KINE_SKIA_API void Kine_Skia_Surface_DrawBackdropRect(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusX, float radiusY,
	float exponent,
	float offsetX, float offsetY,
	float blurSigma,
	float brightness, float contrast, float saturation, float hueShift,
	float morphology,
	float displacement,
	float pixelate,
	float zoom,
	uint8_t alpha,
	uint8_t tintR, uint8_t tintG, uint8_t tintB, uint8_t tintA,
	float viewportX, float viewportY, float viewportWidth, float viewportHeight) {
	if (surface) surface->recorderReadsTarget = true;
	if (!surface || !surface->surface ||
		width <= 0.0f || height <= 0.0f || (alpha == 0 && tintA == 0)) {
		return;
	}

	kine_skia_snap_rect(surface, x, y, width, height);
	const bool sampleViewport = viewportWidth > 0.0f && viewportHeight > 0.0f;
	const bool unmagnified = zoom <= 0.0f || std::fabs(zoom - 1.0f) < 1e-4f;

	SkCanvas *canvas = kine_skia_canvas(surface);
	const SkRect rect = SkRect::MakeXYWH(x, y, width, height);
	SkRect src = rect;
	src.offset(offsetX, offsetY);
	if (zoom > 0.0f && std::fabs(zoom - 1.0f) > 1e-4f) {
		const float nw = rect.width() / zoom;
		const float nh = rect.height() / zoom;
		const float centerX = src.centerX();
		const float centerY = src.centerY();
		src = SkRect::MakeLTRB(
			centerX - nw * 0.5f, centerY - nh * 0.5f,
			centerX + nw * 0.5f, centerY + nh * 0.5f);
	}

	SkRect sourceRect = src;
	bool hasSourceRect = true;
	if (sampleViewport) {
		SkRect requested = src;
		kine_skia_total_matrix(surface).mapRect(&requested, src);
		SkRect viewport = SkRect::MakeXYWH(
			viewportX, viewportY, viewportWidth, viewportHeight);
		if (!surface->backdrop) {
			hasSourceRect = false;
		} else if (!viewport.intersect(SkRect::Make(surface->backdrop->bounds())) ||
			!std::isfinite(requested.left()) || !std::isfinite(requested.top()) ||
			!std::isfinite(requested.right()) || !std::isfinite(requested.bottom()) ||
			requested.width() <= 0.0f || requested.height() <= 0.0f) {
			hasSourceRect = false;
		} else {
			const float sampleWidth = std::min(requested.width(), viewport.width());
			const float sampleHeight = std::min(requested.height(), viewport.height());
			const float sampleX = std::clamp(
				requested.left(), viewport.left(), viewport.right() - sampleWidth);
			const float sampleY = std::clamp(
				requested.top(), viewport.top(), viewport.bottom() - sampleHeight);
			sourceRect = SkRect::MakeXYWH(sampleX, sampleY, sampleWidth, sampleHeight);
		}
	}

	if (hasSourceRect && blurSigma > 0.0f && pixelate <= 0.0f && morphology == 0.0f &&
		offsetX == 0.0f && offsetY == 0.0f && unmagnified) {
		kine_skia_draw_liquid_glass(
			surface, x, y, width, height, radiusX, radiusY,
			exponent, exponent > 2.0f, blurSigma,
			brightness, contrast, saturation, hueShift, displacement,
			alpha, tintR, tintG, tintB, tintA, sourceRect);
		return;
	}

	canvas->save();
	if (exponent > 2.0f) {
		canvas->clipPath(
			kine_skia_squircle_path(
				x, y, width, height, std::max(radiusX, radiusY), exponent),
			true);
	} else if (radiusX > 0.0f || radiusY > 0.0f) {
		canvas->clipRRect(SkRRect::MakeRectXY(rect, radiusX, radiusY), true);
	} else {
		canvas->clipRect(rect, SkClipOp::kIntersect, true);
	}

	const bool graded =
		brightness != 0.0f || contrast != 1.0f ||
		saturation != 1.0f || hueShift != 0.0f;

	sk_sp<SkColorFilter> colorFilter;
	if (graded) {
		colorFilter = SkColorFilters::Matrix(
			kine_skia_color_matrix(brightness, contrast, saturation, hueShift));
	}

	if (alpha > 0 && surface->backdrop && hasSourceRect && pixelate > 0.0f) {
		const int pw = std::max(1, static_cast<int>(std::ceil(width / pixelate)));
		const int ph = std::max(1, static_cast<int>(std::ceil(height / pixelate)));

		sk_sp<SkSurface> small =
			surface->surface->makeSurface(SkImageInfo::MakeN32Premul(pw, ph));

		if (small) {
			const SkRect smallRect = SkRect::MakeWH(
				static_cast<float>(pw), static_cast<float>(ph));

			SkPaint downPaint;
			downPaint.setAntiAlias(true);
			if (colorFilter) {
				downPaint.setColorFilter(colorFilter);
			}

			small->getCanvas()->drawImageRect(
				surface->backdrop,
				sourceRect,
				smallRect,
				SkSamplingOptions(SkFilterMode::kLinear),
				&downPaint,
				SkCanvas::kFast_SrcRectConstraint);

			SkPaint upPaint;
			upPaint.setAntiAlias(true);
			upPaint.setAlphaf(alpha / 255.0f);

			canvas->drawImageRect(
				small->makeImageSnapshot(),
				smallRect,
				rect,
				SkSamplingOptions(SkFilterMode::kNearest),
				&upPaint,
				SkCanvas::kFast_SrcRectConstraint);
		}
	} else if (alpha > 0 && surface->backdrop && hasSourceRect) {
		sk_sp<SkImageFilter> filter;

		if (morphology > 0.0f) {
			filter = SkImageFilters::Dilate(morphology, morphology, std::move(filter));
		} else if (morphology < 0.0f) {
			filter = SkImageFilters::Erode(-morphology, -morphology, std::move(filter));
		}

		if (blurSigma > 0.0f) {
			filter = SkImageFilters::Blur(
				blurSigma, blurSigma, SkTileMode::kClamp, std::move(filter));
		}

		if (displacement > 0.0f) {
			sk_sp<SkImage> map =
				kine_skia_surface_displacement_map(surface, width, height);

			if (map) {
				sk_sp<SkImageFilter> mapFilter = SkImageFilters::Image(
					map,
					SkRect::MakeWH(
						static_cast<float>(map->width()),
						static_cast<float>(map->height())),
					rect,
					SkSamplingOptions(SkFilterMode::kLinear));

				filter = SkImageFilters::DisplacementMap(
					SkColorChannel::kR,
					SkColorChannel::kG,
					displacement,
					std::move(mapFilter),
					std::move(filter));
			}
		}

		SkPaint paint;
		paint.setAntiAlias(true);
		paint.setAlphaf(alpha / 255.0f);
		if (colorFilter) {
			paint.setColorFilter(colorFilter);
		}
		if (filter) {
			paint.setImageFilter(std::move(filter));
		}

		canvas->drawImageRect(
			surface->backdrop,
			sourceRect,
			rect,
			SkSamplingOptions(SkFilterMode::kLinear),
			&paint,
			SkCanvas::kFast_SrcRectConstraint);
	}

	if (tintA > 0) {
		SkPaint tintPaint;
		tintPaint.setAntiAlias(true);
		tintPaint.setStyle(SkPaint::kFill_Style);
		tintPaint.setColor(SkColorSetARGB(tintA, tintR, tintG, tintB));
		canvas->drawRect(rect, tintPaint);
	}

	canvas->restore();
}

KINE_SKIA_API void Kine_Skia_Surface_DrawMagnifierRect(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float zoomAmount, float inset,
	uint8_t alpha) {
	if (surface) surface->recorderReadsTarget = true;
	if (!surface || !surface->surface || !surface->backdrop ||
		width <= 0.0f || height <= 0.0f || alpha == 0 || zoomAmount <= 1.0f) {
		return;
	}

	SkCanvas *canvas = kine_skia_canvas(surface);
	const SkRect rect = SkRect::MakeXYWH(x, y, width, height);
	const SkSamplingOptions sampling(SkFilterMode::kLinear);
	const SkRect backdropBounds = SkRect::Make(surface->backdrop->bounds());

	sk_sp<SkImageFilter> input = SkImageFilters::Image(
		surface->backdrop, backdropBounds, backdropBounds, sampling);

	const float insetClamped = std::clamp(
		inset, 0.0f, std::min(width, height) * 0.5f);

	sk_sp<SkImageFilter> magnifier = SkImageFilters::Magnifier(
		rect, zoomAmount, insetClamped, sampling, std::move(input));

	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setAlphaf(alpha / 255.0f);
	paint.setImageFilter(std::move(magnifier));

	canvas->save();
	canvas->clipRect(rect, SkClipOp::kIntersect, true);
	canvas->drawRect(rect, paint);
	canvas->restore();
}

KINE_SKIA_API void Kine_Skia_Surface_BeginMotionBlur(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float angleDegrees, float lengthPixels) {
	if (!surface || !surface->surface) {
		return;
	}

	SkCanvas *canvas = kine_skia_canvas(surface);
	canvas->save();
	surface->motionBlurSaves = 1;

	const SkRect bounds = SkRect::MakeXYWH(x, y, width, height);

	if (lengthPixels <= 0.5f || width <= 0.0f || height <= 0.0f) {
		return;
	}

	int radius = static_cast<int>(std::ceil(lengthPixels));
	radius = std::max(3, radius | 1);
	radius = std::min(radius, 63);

	std::vector<SkScalar> kernel(
		static_cast<size_t>(radius) * static_cast<size_t>(radius), 0.0f);

	const float radians = angleDegrees *
		static_cast<float>(3.14159265358979323846) / 180.0f;
	const float dirX = std::cos(radians);
	const float dirY = std::sin(radians);
	const float half = (radius - 1) * 0.5f;

	int hits = 0;
	const int steps = std::max(1, static_cast<int>(std::ceil(lengthPixels)));
	for (int i = 0; i <= steps; ++i) {
		const float t = static_cast<float>(i) / static_cast<float>(steps) - 0.5f;
		const int ix = static_cast<int>(std::lround(half + dirX * t * lengthPixels));
		const int iy = static_cast<int>(std::lround(half + dirY * t * lengthPixels));

		if (ix >= 0 && ix < radius && iy >= 0 && iy < radius) {
			kernel[static_cast<size_t>(iy) * radius + ix] += 1.0f;
			++hits;
		}
	}

	if (hits == 0) {
		return;
	}

	const float gain = 1.0f / static_cast<float>(hits);
	const SkIPoint offset = SkIPoint::Make(radius / 2, radius / 2);

	sk_sp<SkImageFilter> filter = SkImageFilters::MatrixConvolution(
		SkISize::Make(radius, radius),
		kernel.data(),
		gain,
		0.0f,
		offset,
		SkTileMode::kClamp,
		true,
		nullptr);

	SkRect layerBounds = bounds;
	layerBounds.outset(lengthPixels + 2.0f, lengthPixels + 2.0f);

	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setImageFilter(std::move(filter));

	canvas->saveLayer(&layerBounds, &paint);
	surface->motionBlurSaves = 2;
}

KINE_SKIA_API void Kine_Skia_Surface_EndMotionBlur(KineSkiaSurface *surface) {
	if (!surface || !surface->surface) {
		return;
	}

	SkCanvas *canvas = kine_skia_canvas(surface);
	for (int i = 0; i < surface->motionBlurSaves; ++i) {
		canvas->restore();
	}
	surface->motionBlurSaves = 0;
}

extern "C++" {

static sk_sp<SkShader> kine_skia_glass_gradient(
	const SkPoint &from,
	const SkPoint &to,
	const SkColor4f *colors,
	const float *positions,
	int count) {
	const SkPoint points[2] = {from, to};
#if __has_include("include/effects/SkGradient.h")
	const SkGradient gradient(
		SkGradient::Colors(
			SkSpan<const SkColor4f>(colors, count),
			SkSpan<const float>(positions, count),
			SkTileMode::kClamp),
		SkGradient::Interpolation{});
	return SkShaders::LinearGradient(points, gradient, nullptr);
#else
	return SkGradientShader::MakeLinear(
		points, colors, nullptr, positions, count, SkTileMode::kClamp);
#endif
}

static sk_sp<SkShader> kine_skia_liquid_refraction_shader(
	const sk_sp<SkImage> &backdrop,
	const SkRect &rect,
	const SkRect &sourceRect,
	float radiusX,
	float radiusY,
	float exponent,
	float displacement,
	float opacity) {
	static const sk_sp<SkRuntimeEffect> effect = []() -> sk_sp<SkRuntimeEffect> {
		const char *source = R"SKSL(
uniform shader backdrop;
uniform float2 origin;
uniform float2 dimensions;
uniform float2 radii;
uniform float curve;
uniform float strength;
uniform float opacity;

float glassDistance(float2 p) {
    float2 halfSize = dimensions * 0.5;
    float2 r = max(min(radii, halfSize), float2(0.001));
    float2 q = abs(p - origin - halfSize) - (halfSize - r);
    float2 c = max(q, float2(0.0));
    float n = max(curve, 2.0);
    float outer = pow(pow(c.x / r.x, n) + pow(c.y / r.y, n), 1.0 / n);
    return outer * min(r.x, r.y) + min(max(q.x, q.y), 0.0) - min(r.x, r.y);
}

half4 main(float2 xy) {
    float distanceInside = max(-glassDistance(xy), 0.0);
    float band = clamp(min(dimensions.x, dimensions.y) * 0.15, 5.0, 17.0);
    float edge = 1.0 - smoothstep(0.0, band, distanceInside);
    if (edge < 0.003) {
        return half4(0.0);
    }

    float2 stepX = float2(0.8, 0.0);
    float2 stepY = float2(0.0, 0.8);
    float2 gradient = float2(
        glassDistance(xy + stepX) - glassDistance(xy - stepX),
        glassDistance(xy + stepY) - glassDistance(xy - stepY));
    float2 normal = gradient * inversesqrt(max(dot(gradient, gradient), 0.0001));
    float shift = strength * edge * edge;
    float2 offset = normal * shift;

    half4 center = backdrop.eval(xy + offset);
    half4 red = backdrop.eval(xy + offset * 1.13);
    half4 blue = backdrop.eval(xy + offset * 0.87);
    half4 refracted = half4(red.r, center.g, blue.b, center.a);

    half refractAlpha = half(opacity * 0.46 * edge);
    half4 result = refracted * refractAlpha;
    float lightAngle = clamp(0.56 - normal.y * 0.36 - normal.x * 0.19, 0.0, 1.0);
    half shine = half(opacity * (0.035 + 0.12 * lightAngle) * edge * edge);
    result.rgb += half3(0.92, 0.97, 1.0) * shine * (1.0 - result.a);
    result.a += shine * (1.0 - result.a);
    return result;
}
)SKSL";
		auto compiled = SkRuntimeEffect::MakeForShader(SkString(source));
		if (!compiled.effect) {
			fprintf(stderr, "kine_skia: liquid glass shader compilation failed: %s\n",
				compiled.errorText.c_str());
		}
		return std::move(compiled.effect);
	}();

	if (!effect || !backdrop) {
		return nullptr;
	}

	SkRuntimeShaderBuilder builder(effect);
	SkMatrix imageToLocal;
	imageToLocal.setRectToRect(sourceRect, rect, SkMatrix::kFill_ScaleToFit);
	builder.child("backdrop") = backdrop->makeShader(
		SkTileMode::kClamp, SkTileMode::kClamp,
		SkSamplingOptions(SkFilterMode::kLinear), imageToLocal);
	const float origin[2] = {rect.left(), rect.top()};
	const float dimensions[2] = {rect.width(), rect.height()};
	const float radii[2] = {radiusX, radiusY};
	builder.uniform("origin").set(origin, 2);
	builder.uniform("dimensions").set(dimensions, 2);
	builder.uniform("radii").set(radii, 2);
	builder.uniform("curve").set(&exponent, 1);
	builder.uniform("strength").set(&displacement, 1);
	builder.uniform("opacity").set(&opacity, 1);
	return builder.makeShader();
}

static void kine_skia_draw_liquid_glass(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusX, float radiusY, float exponent,
	bool squircle,
	float blurSigma,
	float brightness, float contrast, float saturation, float hueShift,
	float distortion,
	uint8_t alpha,
	uint8_t tintR, uint8_t tintG, uint8_t tintB, uint8_t tintA,
	const SkRect &sourceRect) {
	if (surface) surface->recorderReadsTarget = true;
	if (!surface || !surface->surface || !surface->backdrop ||
		width <= 0.0f || height <= 0.0f || (alpha == 0 && tintA == 0)) {
		return;
	}

	SkCanvas *canvas = kine_skia_canvas(surface);
	const SkRect rect = SkRect::MakeXYWH(x, y, width, height);
	const float maxRadius = std::min(width, height) * 0.5f;
	radiusX = std::clamp(radiusX, 0.0f, maxRadius);
	radiusY = std::clamp(radiusY, 0.0f, maxRadius);
	const float shapeRadius = std::max(radiusX, radiusY);
	const float curve = squircle ? std::max(2.0f, exponent) : 2.0f;
	SkPath shapePath;
	SkRRect roundRect;

	SkAutoCanvasRestore restore(canvas, true);
	if (squircle) {
		shapePath = kine_skia_squircle_path(
			x, y, width, height, shapeRadius, curve);
		canvas->clipPath(shapePath, true);
	} else if (radiusX > 0.0f || radiusY > 0.0f) {
		roundRect = SkRRect::MakeRectXY(rect, radiusX, radiusY);
		canvas->clipRRect(roundRect, true);
	} else {
		canvas->clipRect(rect, SkClipOp::kIntersect, true);
	}

	const float opacity = alpha / 255.0f;
	const float sigma = std::max(0.0f, blurSigma);
	if (alpha > 0) {
		SkPaint blurredPaint;
		blurredPaint.setAntiAlias(true);
		blurredPaint.setAlphaf(opacity);
		SkMatrix imageToLocal;
		imageToLocal.setRectToRect(sourceRect, rect, SkMatrix::kFill_ScaleToFit);
		blurredPaint.setShader(surface->backdrop->makeShader(
			SkTileMode::kClamp, SkTileMode::kClamp,
			SkSamplingOptions(SkFilterMode::kLinear), imageToLocal));

		blurredPaint.setColorFilter(SkColorFilters::Matrix(
			kine_skia_color_matrix(
				brightness, contrast, saturation * 1.16f, hueShift)));
		if (sigma > 0.0f) {
			blurredPaint.setImageFilter(SkImageFilters::Blur(
				sigma, sigma, SkTileMode::kClamp, nullptr));
		}

		SkRect sampleRect = rect;
		const float padding = std::ceil(sigma * 3.5f + 2.0f);
		sampleRect.outset(padding, padding);
		canvas->drawRect(sampleRect, blurredPaint);

		const float refractionRadiusX = squircle ? shapeRadius : radiusX;
		const float refractionRadiusY = squircle ? shapeRadius : radiusY;
		const float displacement = distortion > 0.0f
			? std::clamp(distortion * 0.65f, 0.5f, 20.0f)
			: std::clamp(3.0f + sigma * 0.21f, 3.0f, 9.0f);
		SkPaint refractionPaint;
		refractionPaint.setAntiAlias(true);
		refractionPaint.setShader(kine_skia_liquid_refraction_shader(
			surface->backdrop, rect, sourceRect, refractionRadiusX, refractionRadiusY,
			curve, displacement, opacity));
		if (refractionPaint.getShader()) {
			canvas->drawRect(rect, refractionPaint);
		}
	}

	if (tintA > 0) {
		SkPaint tintPaint;
		tintPaint.setAntiAlias(true);
		tintPaint.setColor(SkColorSetARGB(tintA, tintR, tintG, tintB));
		canvas->drawRect(rect, tintPaint);
	}

	if (alpha > 0) {
		const SkColor4f sheenColors[] = {
			{1.0f, 1.0f, 1.0f, 0.115f * opacity},
			{1.0f, 1.0f, 1.0f, 0.025f * opacity},
			{1.0f, 1.0f, 1.0f, 0.0f},
			{1.0f, 1.0f, 1.0f, 0.026f * opacity}
		};
		const float sheenStops[] = {0.0f, 0.28f, 0.68f, 1.0f};
		SkPaint sheenPaint;
		sheenPaint.setAntiAlias(true);
		sheenPaint.setShader(kine_skia_glass_gradient(
			SkPoint::Make(x, y), SkPoint::Make(x, y + height),
			sheenColors, sheenStops, 4));
		canvas->drawRect(rect, sheenPaint);

		const SkColor4f rimColors[] = {
			{1.0f, 1.0f, 1.0f, 0.54f * opacity},
			{1.0f, 1.0f, 1.0f, 0.27f * opacity},
			{0.08f, 0.12f, 0.19f, 0.14f * opacity},
			{1.0f, 1.0f, 1.0f, 0.23f * opacity}
		};
		const float rimStops[] = {0.0f, 0.32f, 0.74f, 1.0f};
		SkPaint rimPaint;
		rimPaint.setAntiAlias(true);
		rimPaint.setStyle(SkPaint::kStroke_Style);
		rimPaint.setStrokeWidth(1.5f);
		rimPaint.setShader(kine_skia_glass_gradient(
			SkPoint::Make(x, y), SkPoint::Make(x + width, y + height),
			rimColors, rimStops, 4));
		if (squircle) {
			canvas->drawPath(shapePath, rimPaint);
		} else if (radiusX > 0.0f || radiusY > 0.0f) {
			canvas->drawRRect(roundRect, rimPaint);
		} else {
			canvas->drawRect(rect, rimPaint);
		}
	}
}

}

KINE_SKIA_API void Kine_Skia_Surface_DrawBackdropBlurRect(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusX, float radiusY,
	float blurSigma,
	uint8_t alpha,
	uint8_t tintR, uint8_t tintG, uint8_t tintB, uint8_t tintA) {
	if (!surface || !surface->surface) return;
	kine_skia_snap_rect(surface, x, y, width, height);
	kine_skia_draw_liquid_glass(
		surface, x, y, width, height, radiusX, radiusY, 2.0f, false,
		blurSigma, 0.0f, 1.0f, 1.0f, 0.0f, 0.0f,
		alpha, tintR, tintG, tintB, tintA,
		SkRect::MakeXYWH(x, y, width, height));
}

KINE_SKIA_API void Kine_Skia_Surface_DrawBackdropBlurSquircle(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radius, float exponent,
	float blurSigma,
	uint8_t alpha,
	uint8_t tintR, uint8_t tintG, uint8_t tintB, uint8_t tintA) {
	if (!surface || !surface->surface) return;
	kine_skia_snap_rect(surface, x, y, width, height);
	kine_skia_draw_liquid_glass(
		surface, x, y, width, height, radius, radius, exponent, true,
		blurSigma, 0.0f, 1.0f, 1.0f, 0.0f, 0.0f,
		alpha, tintR, tintG, tintB, tintA,
		SkRect::MakeXYWH(x, y, width, height));
}

KINE_SKIA_API void Kine_Skia_Surface_DrawCircle(
	KineSkiaSurface *surface,
	float cx, float cy, float radius,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	float strokeWidth) {
	if (!surface || !surface->surface || radius <= 0.0f) {
		return;
	}

	SkPaint paint = kine_skia_paint(r, g, b, a, strokeWidth);
	kine_skia_canvas(surface)->drawCircle(cx, cy, radius, paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawOval(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	float strokeWidth) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f) {
		return;
	}

	kine_skia_snap_box(surface, x, y, width, height, strokeWidth);
	SkPaint paint = kine_skia_paint(r, g, b, a, strokeWidth);
	kine_skia_canvas(surface)->drawOval(SkRect::MakeXYWH(x, y, width, height), paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawArc(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float startAngle, float sweepAngle, int useCenter,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	float strokeWidth) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f) {
		return;
	}

	SkPaint paint = kine_skia_paint(r, g, b, a, strokeWidth);
	kine_skia_canvas(surface)->drawArc(
		SkRect::MakeXYWH(x, y, width, height),
		startAngle, sweepAngle, useCenter != 0, paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawLine(
	KineSkiaSurface *surface,
	float x0, float y0, float x1, float y1,
	float strokeWidth,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
	if (!surface || !surface->surface || strokeWidth <= 0.0f) {
		return;
	}

	kine_skia_snap_line(surface, x0, y0, x1, y1, strokeWidth);
	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setColor(SkColorSetARGB(a, r, g, b));
	paint.setStyle(SkPaint::kStroke_Style);
	paint.setStrokeWidth(strokeWidth);

	kine_skia_canvas(surface)->drawLine(x0, y0, x1, y1, paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawPolygon(
	KineSkiaSurface *surface,
	const float *points, int pointCount,
	int closed,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	float strokeWidth) {
	if (!surface || !surface->surface || !points || pointCount < 2) {
		return;
	}

	SkPathBuilder builder;
	builder.moveTo(points[0], points[1]);
	for (int i = 1; i < pointCount; ++i) {
		builder.lineTo(points[i * 2], points[i * 2 + 1]);
	}
	if (closed) {
		builder.close();
	}
	SkPath path = builder.detach();

	SkPaint paint = kine_skia_paint(r, g, b, a, strokeWidth);
	kine_skia_canvas(surface)->drawPath(path, paint);
}


KINE_SKIA_API bool Kine_Skia_Surface_SetPixelSnap(KineSkiaSurface *surface, bool enabled) {
	if (!surface) return false;
	return std::exchange(surface->pixelSnap, enabled);
}

KINE_SKIA_API void Kine_Skia_Surface_Save(KineSkiaSurface *surface) {
	if (!surface || !surface->surface)
		return;
	kine_skia_state_canvas(surface)->save();
}

KINE_SKIA_API void Kine_Skia_Surface_SaveLayerAlpha(KineSkiaSurface *surface, float alpha) {
	if (!surface || !surface->surface)
		return;
	kine_skia_canvas(surface)->saveLayerAlphaf(nullptr, alpha);
}

KINE_SKIA_API void Kine_Skia_Surface_Restore(KineSkiaSurface *surface) {
    if (!surface || !surface->surface) return;
    SkCanvas *canvas = kine_skia_raw_canvas(surface);
    if (!canvas) return;
    if (canvas->getSaveCount() <= surface->sprites.cleanDepth) kine_skia_flush_sprites(surface);
    canvas->restore();
    if (!surface->uiShaderCaptures.empty()) {
        const auto &capture = surface->uiShaderCaptures.back();
        if (canvas == capture.recordingCanvas &&
            canvas->getSaveCount() == capture.initialSaveCount) {
            kine_skia_finish_ui_shader_capture(surface);
        }
    }
}

KINE_SKIA_API void Kine_Skia_Surface_Translate(KineSkiaSurface *surface, float dx, float dy) {
	if (!surface || !surface->surface)
		return;
	kine_skia_state_canvas(surface)->translate(dx, dy);
}

KINE_SKIA_API void Kine_Skia_Surface_Rotate(KineSkiaSurface *surface, float degrees) {
	if (!surface || !surface->surface)
		return;
	kine_skia_state_canvas(surface)->rotate(degrees);
}

KINE_SKIA_API void Kine_Skia_Surface_Scale(KineSkiaSurface *surface, float sx, float sy) {
	if (!surface || !surface->surface)
		return;
	kine_skia_state_canvas(surface)->scale(sx, sy);
}

KINE_SKIA_API void Kine_Skia_Surface_ClipRect(
	KineSkiaSurface *surface,
	float x, float y, float width, float height) {
	if (!surface || !surface->surface)
		return;
	kine_skia_snap_rect(surface, x, y, width, height);
	kine_skia_canvas(surface)->clipRect(SkRect::MakeXYWH(x, y, width, height));
}

KINE_SKIA_API void Kine_Skia_Surface_ClipRoundRect(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusX, float radiusY) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f)
		return;

	kine_skia_snap_rect(surface, x, y, width, height);
	SkRRect rrect = SkRRect::MakeRectXY(
		SkRect::MakeXYWH(x, y, width, height), radiusX, radiusY);

	kine_skia_canvas(surface)->clipRRect(rrect,  true);
}

static bool kine_skia_clip_squircle_shader(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusTL, float radiusTR, float radiusBR, float radiusBL, float exponent) {
	const SkMatrix matrix = kine_skia_total_matrix(surface);
	const float scale = matrix.getScaleX();
	if (!matrix.isScaleTranslate() || scale <= 0.0f ||
		std::abs(scale - matrix.getScaleY()) > 0.0001f) {
		return false;
	}
	sk_sp<SkShader> shader = kine_skia_squircle_shader(x, y, width, height,
		radiusTL, radiusTR, radiusBR, radiusBL, exponent, scale, 0.0f);
	if (!shader) return false;

	SkCanvas *canvas = kine_skia_canvas(surface);
	const float margin = 1.0f / scale;
	canvas->clipRect(SkRect::MakeXYWH(x, y, width, height).makeOutset(margin, margin));
	canvas->clipShader(std::move(shader));
	return true;
}

KINE_SKIA_API void Kine_Skia_Surface_ClipSquircle(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radius, float exponent) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f)
		return;

	kine_skia_snap_rect(surface, x, y, width, height);
	if (kine_skia_clip_squircle_shader(
			surface, x, y, width, height, radius, radius, radius, radius, exponent)) {
		return;
	}
	kine_skia_canvas(surface)->clipPath(
		kine_skia_squircle_path(x, y, width, height, radius, exponent),
		 true);
}

KINE_SKIA_API void Kine_Skia_Surface_ClipSquircleCorners(
	KineSkiaSurface *surface,
	float x, float y, float width, float height,
	float radiusTL, float radiusTR, float radiusBR, float radiusBL,
	float exponent) {
	if (!surface || !surface->surface || width <= 0.0f || height <= 0.0f)
		return;

	kine_skia_snap_rect(surface, x, y, width, height);
	if (kine_skia_clip_squircle_shader(
			surface, x, y, width, height, radiusTL, radiusTR, radiusBR, radiusBL, exponent)) {
		return;
	}
	kine_skia_canvas(surface)->clipPath(
		kine_skia_squircle_path_corners(
			x, y, width, height, radiusTL, radiusTR, radiusBR, radiusBL, exponent),
		 true);
}


static std::mutex kine_skia_fallback_mutex;
static std::vector<sk_sp<SkTypeface>> kine_skia_fallback_typefaces;

KINE_SKIA_API void Kine_Skia_Typeface_SetFallback(KineSkiaTypeface *typeface) {
    std::lock_guard<std::mutex> lock(kine_skia_fallback_mutex);
    kine_skia_fallback_typefaces.clear();
    if (typeface && typeface->typeface) {
        kine_skia_fallback_typefaces.push_back(typeface->typeface);
    }
}

KINE_SKIA_API void Kine_Skia_Typeface_AddFallback(KineSkiaTypeface *typeface) {
    if (!typeface || !typeface->typeface) return;
    std::lock_guard<std::mutex> lock(kine_skia_fallback_mutex);
    for (const auto &existing : kine_skia_fallback_typefaces) {
        if (existing.get() == typeface->typeface.get()) return;
    }
    kine_skia_fallback_typefaces.push_back(typeface->typeface);
}

static bool kine_skia_simple_text(const char *text) {
    for (const unsigned char *p = reinterpret_cast<const unsigned char *>(text); *p; ++p) {
        if (*p >= 0x80) return false;
    }
    return true;
}

static SkUnichar kine_skia_next_utf8(const char **cursor, const char *end) {
    if (*cursor >= end) return -1;
    const auto first = static_cast<unsigned char>(*(*cursor)++);
    if (first < 0x80) return first;
    int count;
    SkUnichar cp;
    if (first >= 0xc2 && first <= 0xdf) {
        count = 1;
        cp = first & 0x1f;
    } else if (first >= 0xe0 && first <= 0xef) {
        count = 2;
        cp = first & 0x0f;
    } else if (first >= 0xf0 && first <= 0xf4) {
        count = 3;
        cp = first & 0x07;
    } else {
        return -1;
    }
    if (end - *cursor < count) return -1;
    for (int i = 0; i < count; ++i) {
        const auto byte = static_cast<unsigned char>((*cursor)[i]);
        if ((byte & 0xc0) != 0x80) return -1;
        cp = (cp << 6) | (byte & 0x3f);
    }
    if ((count == 2 && cp < 0x800) || (count == 3 && cp < 0x10000) ||
        (cp >= 0xd800 && cp <= 0xdfff) || cp > 0x10ffff) return -1;
    *cursor += count;
    return cp;
}

static size_t kine_skia_to_utf16(SkUnichar cp, uint16_t *out) {
    if (cp <= 0xffff) {
        out[0] = static_cast<uint16_t>(cp);
        return 1;
    }
    cp -= 0x10000;
    out[0] = static_cast<uint16_t>(0xd800 + (cp >> 10));
    out[1] = static_cast<uint16_t>(0xdc00 + (cp & 0x3ff));
    return 2;
}

static bool kine_skia_is_default_ignorable(SkUnichar cp) {
    return cp == 0x00ad || cp == 0x034f || cp == 0x061c ||
           (cp >= 0x115f && cp <= 0x1160) ||
           (cp >= 0x17b4 && cp <= 0x17b5) ||
           (cp >= 0x180b && cp <= 0x180f) ||
           (cp >= 0x200b && cp <= 0x200f) ||
           (cp >= 0x202a && cp <= 0x202e) ||
           (cp >= 0x2060 && cp <= 0x206f) ||
           cp == 0x3164 ||
           (cp >= 0xfe00 && cp <= 0xfe0f) ||
           cp == 0xfeff || cp == 0xffa0 ||
           (cp >= 0xfff0 && cp <= 0xfff8) ||
           (cp >= 0x13430 && cp <= 0x1343f) ||
           (cp >= 0x1bca0 && cp <= 0x1bca3) ||
           (cp >= 0x1d173 && cp <= 0x1d17a) ||
           (cp >= 0xe0000 && cp <= 0xe0fff);
}

static uint8_t kine_skia_base_level(SkUnicode &unicode, const char *text, size_t size) {
    const char *end = text + size;
    for (const char *p = text; p < end;) {
        SkUnichar cp = kine_skia_next_utf8(&p, end);
        if (cp < 0) break;
        if ((cp >= 'A' && cp <= 'Z') || (cp >= 'a' && cp <= 'z') || cp == 0x200e) return 0;
        if (cp == 0x200f || cp == 0x061c) return 1;
        if (cp < 0x80 || unicode.isControl(cp) || kine_skia_is_default_ignorable(cp)) continue;
        uint16_t probe[4] = {0x0627, 0, 0, 0};
        size_t count = kine_skia_to_utf16(cp, probe + 1);
        probe[count + 1] = 0x0627;
        auto rtl = unicode.makeBidiIterator(probe, static_cast<int>(count + 2), SkBidiIterator::kLTR);
        if (rtl && rtl->getLevelAt(1) == 0) return 0;
        probe[0] = probe[count + 1] = 'A';
        auto ltr = unicode.makeBidiIterator(probe, static_cast<int>(count + 2), SkBidiIterator::kLTR);
        if (ltr && ltr->getLevelAt(1) == 1) return 1;
    }
    return 0;
}

class KineSkiaFontRuns final : public SkShaper::FontRunIterator {
public:
    KineSkiaFontRuns(const char *text, size_t size, const SkFont &font, SkUnicode &unicode)
        : begin(text), next(text), end(text + size), primary(font), current(font),
          unicode(unicode), manager(kine_skia_font_manager()) {
        std::lock_guard<std::mutex> lock(kine_skia_fallback_mutex);
        bundled = kine_skia_fallback_typefaces;
    }

    void consume() override {
        auto face = select(next, current.refTypeface());
        current.setTypeface(face);
        while (next < end) {
            const char *p = next;
            auto candidate = select(p, face);
            if (candidate != face) break;
            next = p;
        }
    }

    size_t endOfCurrentRun() const override { return next - begin; }
    bool atEnd() const override { return next == end; }
    const SkFont &currentFont() const override { return current; }

private:
    sk_sp<SkTypeface> select(const char *&p, const sk_sp<SkTypeface> &previous) {
        SkUnichar cp = kine_skia_next_utf8(&p, end);
        if (cp < 0 || kine_skia_is_default_ignorable(cp)) return previous;
        auto original = primary.refTypeface();
        if (original->unicharToGlyph(cp)) return original;
        for (const auto &fallback : bundled) {
            if (fallback && fallback->unicharToGlyph(cp)) return fallback;
        }
        if (previous && previous->unicharToGlyph(cp)) return previous;
        if (manager) {
            auto candidate = manager->matchFamilyStyleCharacter(
                nullptr, original->fontStyle(), nullptr, 0, cp);
            if (candidate) return candidate;
        }
        return original;
    }

    const char *begin;
    const char *next;
    const char *end;
    SkFont primary;
    SkFont current;
    SkUnicode &unicode;
    sk_sp<SkFontMgr> manager;
    std::vector<sk_sp<SkTypeface>> bundled;
};

class KineSkiaTextRuns final : public SkShaper::RunHandler {
public:
    void beginLine() override { position = SkPoint::Make(0, baseline); height = 0; }
    void runInfo(const RunInfo &info) override {
        SkFontMetrics metrics;
        info.fFont.getMetrics(&metrics);
        height = std::max(height, metrics.fDescent - metrics.fAscent + metrics.fLeading);
    }
    void commitRunInfo() override {}
    Buffer runBuffer(const RunInfo &info) override {
        if (!info.glyphCount) return {nullptr, nullptr, nullptr, nullptr, position};
        const auto &run = builder.allocRunPos(info.fFont, static_cast<int>(info.glyphCount));
        return {run.glyphs, run.points(), nullptr, nullptr, position};
    }
    void commitRunBuffer(const RunInfo &info) override { position += info.fAdvance; }
    void commitLine() override {
        width = std::max(width, position.x());
        baseline += height;
    }
    SkTextBlobBuilder builder;
    float width = 0;
private:
    SkPoint position = {0, 0};
    float baseline = 0;
    float height = 0;
};

struct KineSkiaShapedText {
    sk_sp<SkTextBlob> blob;
    float width = 0;
};

static KineSkiaShapedText kine_skia_shape_text(const char *text, const SkFont &font) {
    const size_t size = strlen(text);
    if (size == 0 || size > static_cast<size_t>(std::numeric_limits<int>::max())) return {};
    thread_local auto unicode = SkUnicodes::ICU::Make();
    if (!unicode || !font.getTypeface()) return {};
    thread_local auto shaper = SkShapers::HB::ShaperDrivenWrapper(unicode, nullptr);
    if (!shaper) return {};
    auto bidi = SkShapers::unicode::BidiRunIterator(
        unicode, text, size, kine_skia_base_level(*unicode, text, size));
    auto script = SkShapers::HB::ScriptRunIterator(text, size);
    if (!bidi || !script) return {};
    KineSkiaFontRuns fonts(text, size, font, *unicode);
    SkShaper::TrivialLanguageRunIterator language("und", size);
    KineSkiaTextRuns runs;
    shaper->shape(text, size, fonts, *bidi, *script, language, nullptr, 0,
                  std::numeric_limits<float>::max(), &runs);
    return {runs.builder.make(), runs.width};
}

static bool kine_skia_repair_utf8(const char *text, std::string &repaired) {
    const char *end = text + strlen(text);
    const char *valid = text;
    bool changed = false;
    for (const char *p = text; p < end;) {
        const char *start = p;
        if (kine_skia_next_utf8(&p, end) >= 0) continue;
        repaired.append(valid, start);
        repaired += "\xef\xbf\xbd";
        p = start + 1;
        valid = p;
        changed = true;
    }
    if (changed) repaired.append(valid, end);
    return changed;
}

static sk_sp<SkTextBlob> kine_skia_text_blob(const char *text, const SkFont &font) {
    std::string repaired;
    if (!kine_skia_simple_text(text)) {
        if (kine_skia_repair_utf8(text, repaired)) text = repaired.c_str();
        auto shaped = kine_skia_shape_text(text, font);
        if (shaped.blob) return shaped.blob;
    }
    return SkTextBlob::MakeFromText(text, strlen(text), font, SkTextEncoding::kUTF8);
}

static float kine_skia_text_width(const char *text, const SkFont &font) {
    std::string repaired;
    if (!kine_skia_simple_text(text)) {
        if (kine_skia_repair_utf8(text, repaired)) text = repaired.c_str();
        auto shaped = kine_skia_shape_text(text, font);
        if (shaped.blob) return shaped.width;
    }
    return font.measureText(text, strlen(text), SkTextEncoding::kUTF8);
}


KINE_SKIA_API void Kine_Skia_Surface_DrawText(
	KineSkiaSurface *surface,
	const char *text,
	float x, float y,
	float fontSize,
	const char *fontPath,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
	if (!surface || !surface->surface || !text || !text[0]) {
		return;
	}

	sk_sp<SkTypeface> typeface = kine_skia_get_typeface(fontPath);
	if (!typeface) {
		return;
	}

	SkFont font = kine_skia_font(typeface, fontSize);

	sk_sp<SkTextBlob> blob = kine_skia_text_blob(text, font);
	if (!blob) {
		return;
	}

	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setColor(SkColorSetARGB(a, r, g, b));

	kine_skia_canvas(surface)->drawTextBlob(blob, x, y, paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawTextShadow(
	KineSkiaSurface *surface,
	const char *text,
	float x, float y,
	float fontSize,
	const char *fontPath,

	float offsetX,
	float offsetY,
	float blurSigma,
	float spread,

	uint8_t shadowR,
	uint8_t shadowG,
	uint8_t shadowB,
	uint8_t shadowA) {
	if (!surface || !surface->surface || !text || !text[0] ||
		fontSize <= 0.0f || shadowA == 0) {
		return;
	}

	sk_sp<SkTypeface> typeface = kine_skia_get_typeface(fontPath);

	if (!typeface) {
		return;
	}

	SkFont font = kine_skia_font(typeface, fontSize);

	sk_sp<SkTextBlob> blob = kine_skia_text_blob(text, font);

	if (!blob) {
		return;
	}

	SkPaint shadowPaint;
	shadowPaint.setAntiAlias(true);
	shadowPaint.setColor(
		SkColorSetARGB(
			shadowA,
			shadowR,
			shadowG,
			shadowB));

	if (spread > 0.0f) {
		shadowPaint.setStyle(SkPaint::kStrokeAndFill_Style);
		shadowPaint.setStrokeWidth(spread * 2.0f);
		shadowPaint.setStrokeJoin(SkPaint::kRound_Join);
	} else {
		shadowPaint.setStyle(SkPaint::kFill_Style);
	}

	if (blurSigma > 0.0f) {
		shadowPaint.setMaskFilter(
			SkMaskFilter::MakeBlur(
				kNormal_SkBlurStyle,
				blurSigma));
	}

	kine_skia_canvas(surface)->drawTextBlob(
		blob,
		x + offsetX,
		y + offsetY,
		shadowPaint);
}

KINE_SKIA_API KineSkiaTypeface *Kine_Skia_Typeface_LoadFromMemory(
	const uint8_t *data,
	size_t size) {
	if (!data || size == 0) {
		return nullptr;
	}

	auto &cache = kine_skia_memory_typeface_cache();
	const size_t key = kine_skia_font_hash(data, size);

	auto it = cache.find(key);
	if (it != cache.end()) {
		const KineSkiaMemoryTypefaceEntry &entry = it->second;
		if (entry.bytes.size() == size &&
			memcmp(entry.bytes.data(), data, size) == 0 &&
			entry.typeface) {
			auto *wrapper = new KineSkiaTypeface();
			wrapper->typeface = entry.typeface;
			return wrapper;
		}
	}

	auto mgr = kine_skia_font_manager();

	if (!mgr) {
		return nullptr;
	}

	sk_sp<SkData> fontData =
		SkData::MakeWithCopy(data, size);

	if (!fontData) {
		return nullptr;
	}

	sk_sp<SkTypeface> typeface =
		mgr->makeFromData(
			fontData,
			0);

	if (!typeface) {
		return nullptr;
	}

	KineSkiaMemoryTypefaceEntry entry;
	entry.bytes.assign(data, data + size);
	entry.typeface = typeface;
	cache[key] = std::move(entry);

	auto *wrapper = new KineSkiaTypeface();
	wrapper->typeface = std::move(typeface);

	return wrapper;
}

KINE_SKIA_API KineSkiaTypeface *Kine_Skia_Typeface_LoadStatic(
	const uint8_t *data,
	size_t size,
	const uint32_t *axisTags,
	const float *axisValues,
	int axisCount) {
	if (!data || size == 0) {
		return nullptr;
	}
	using Axes = std::vector<std::pair<uint32_t, float>>;
	static std::mutex cacheMutex;
	static std::map<std::tuple<const uint8_t *, size_t, Axes>, sk_sp<SkTypeface>> cache;
	Axes axes;
	for (int i = 0; axisTags && axisValues && i < axisCount; ++i) {
		axes.emplace_back(axisTags[i], axisValues[i]);
	}

	std::lock_guard<std::mutex> lock(cacheMutex);
	sk_sp<SkTypeface> &base = cache[{data, size, {}}];
	if (!base) {
		auto manager = kine_skia_font_manager();
		base = manager ? manager->makeFromData(SkData::MakeWithoutCopy(data, size), 0) : nullptr;
		if (!base) {
			return nullptr;
		}
	}
	sk_sp<SkTypeface> face = base;
	if (!axes.empty()) {
		sk_sp<SkTypeface> &variant = cache[{data, size, axes}];
		if (!variant) {
			std::vector<SkFontArguments::VariationPosition::Coordinate> coordinates;
			for (const auto &axis : axes) {
				coordinates.push_back({static_cast<SkFourByteTag>(axis.first), axis.second});
			}
			SkFontArguments arguments;
			arguments.setVariationDesignPosition(
				{coordinates.data(), static_cast<int>(coordinates.size())});
			variant = base->makeClone(arguments);
			if (!variant) {
				variant = base;
			}
		}
		face = variant;
	}
	auto *wrapper = new KineSkiaTypeface();
	wrapper->typeface = std::move(face);
	return wrapper;
}

KINE_SKIA_API KineSkiaTypeface *Kine_Skia_Typeface_LoadFromMemoryWithVariation(
	const uint8_t *data,
	size_t size,
	const uint32_t *axisTags,
	const float *axisValues,
	int axisCount) {
	KineSkiaTypeface *base = Kine_Skia_Typeface_LoadFromMemory(data, size);
	if (!base || axisCount <= 0 || !axisTags || !axisValues) {
		return base;
	}

	static std::mutex cacheMutex;
	static std::unordered_map<std::string, sk_sp<SkTypeface>> cache;
	std::string key = std::to_string(kine_skia_font_hash(data, size)) + ":" + std::to_string(size);
	std::vector<SkFontArguments::VariationPosition::Coordinate> coordinates;
	coordinates.reserve(static_cast<size_t>(axisCount));
	for (int i = 0; i < axisCount; ++i) {
		coordinates.push_back({static_cast<SkFourByteTag>(axisTags[i]), axisValues[i]});
		key += ":" + std::to_string(axisTags[i]) + "=" + std::to_string(axisValues[i]);
	}

	{
		std::lock_guard<std::mutex> lock(cacheMutex);
		auto it = cache.find(key);
		if (it != cache.end() && it->second) {
			base->typeface = it->second;
			return base;
		}
	}

	SkFontArguments arguments;
	arguments.setVariationDesignPosition({coordinates.data(), static_cast<int>(coordinates.size())});
	sk_sp<SkTypeface> variant = base->typeface->makeClone(arguments);
	if (variant) {
		std::lock_guard<std::mutex> lock(cacheMutex);
		cache[key] = variant;
		base->typeface = std::move(variant);
	}
	return base;
}

KINE_SKIA_API KineSkiaTypeface *Kine_Skia_Typeface_LoadFromFile(
	const char *path) {
	if (!path || !path[0]) {
		return nullptr;
	}

	sk_sp<SkTypeface> typeface =
		kine_skia_get_typeface(path);

	if (!typeface) {
		return nullptr;
	}

	auto *wrapper = new KineSkiaTypeface();
	wrapper->typeface = std::move(typeface);

	return wrapper;
}

KINE_SKIA_API void Kine_Skia_Typeface_Destroy(
	KineSkiaTypeface *typeface) {
	delete typeface;
}

KINE_SKIA_API void Kine_Skia_Surface_DrawTextTypeface(
	KineSkiaSurface *surface,
	const char *text,
	float x,
	float y,
	float fontSize,
	KineSkiaTypeface *typeface,
	uint8_t r,
	uint8_t g,
	uint8_t b,
	uint8_t a) {
	if (!surface ||
		!surface->surface ||
		!text ||
		!text[0] ||
		!typeface ||
		!typeface->typeface) {
		return;
	}

	SkFont font = kine_skia_font(typeface->typeface, fontSize);

	sk_sp<SkTextBlob> blob =
		kine_skia_text_blob(text, font);

	if (!blob) {
		return;
	}

	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setColor(
		SkColorSetARGB(
			a,
			r,
			g,
			b));

	kine_skia_canvas(surface)->drawTextBlob(
		blob,
		x,
		y,
		paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawTextShadowTypeface(
	KineSkiaSurface *surface,
	const char *text,
	float x,
	float y,
	float fontSize,
	KineSkiaTypeface *typeface,

	float offsetX,
	float offsetY,
	float blurSigma,
	float spread,

	uint8_t shadowR,
	uint8_t shadowG,
	uint8_t shadowB,
	uint8_t shadowA) {
	if (!surface ||
		!surface->surface ||
		!text ||
		!text[0] ||
		!typeface ||
		!typeface->typeface ||
		shadowA == 0) {
		return;
	}

	SkFont font = kine_skia_font(typeface->typeface, fontSize);

	sk_sp<SkTextBlob> blob =
		kine_skia_text_blob(text, font);

	if (!blob) {
		return;
	}

	SkPaint paint;

	paint.setAntiAlias(true);

	paint.setColor(
		SkColorSetARGB(
			shadowA,
			shadowR,
			shadowG,
			shadowB));

	if (spread > 0.0f) {
		paint.setStyle(
			SkPaint::kStrokeAndFill_Style);

		paint.setStrokeWidth(
			spread * 2.0f);

		paint.setStrokeJoin(
			SkPaint::kRound_Join);
	}

	if (blurSigma > 0.0f) {
		paint.setMaskFilter(
			SkMaskFilter::MakeBlur(
				kNormal_SkBlurStyle,
				blurSigma));
	}

	kine_skia_canvas(surface)->drawTextBlob(
		blob,
		x + offsetX,
		y + offsetY,
		paint);
}

KINE_SKIA_API float Kine_Skia_Typeface_MeasureText(
	KineSkiaTypeface *typeface,
	const char *text,
	float fontSize) {
	if (!typeface ||
		!typeface->typeface ||
		!text ||
		fontSize <= 0.0f) {
		return 0.0f;
	}

	SkFont font = kine_skia_font(typeface->typeface, fontSize);

	return kine_skia_text_width(text, font);
}

KINE_SKIA_API float Kine_Skia_Typeface_GetLineHeight(
	KineSkiaTypeface *typeface,
	float fontSize) {
	if (!typeface ||
		!typeface->typeface ||
		fontSize <= 0.0f) {
		return 0.0f;
	}

	SkFont font = kine_skia_font(typeface->typeface, fontSize);

	SkFontMetrics metrics;
	font.getMetrics(&metrics);

	return (-metrics.fAscent) +
		   metrics.fDescent +
		   metrics.fLeading;
}

KINE_SKIA_API float Kine_Skia_Typeface_GetAscent(
	KineSkiaTypeface *typeface,
	float fontSize) {
	if (!typeface ||
		!typeface->typeface ||
		fontSize <= 0.0f) {
		return 0.0f;
	}

	SkFont font = kine_skia_font(typeface->typeface, fontSize);

	SkFontMetrics metrics;
	font.getMetrics(&metrics);

	return -metrics.fAscent;
}

KINE_SKIA_API float Kine_Skia_Surface_MeasureText(
	const char *text,
	float fontSize,
	const char *fontPath) {
	if (!text || fontSize <= 0.0f) {
		return 0.0f;
	}

	sk_sp<SkTypeface> tf = kine_skia_get_typeface(fontPath);
	SkFont font = kine_skia_font(tf, fontSize);
	return kine_skia_text_width(text, font);
}

KINE_SKIA_API float Kine_Skia_Surface_GetFontLineHeight(
	float fontSize,
	const char *fontPath) {
	if (fontSize <= 0.0f) {
		return 0.0f;
	}

	sk_sp<SkTypeface> tf = kine_skia_get_typeface(fontPath);
	SkFont font = kine_skia_font(tf, fontSize);

	SkFontMetrics metrics;
	font.getMetrics(&metrics);

	return (-metrics.fAscent) + metrics.fDescent + metrics.fLeading;
}


static constexpr int kine_skia_min_frame_duration_ms = 10;

static bool kine_skia_data_is_gif(const sk_sp<SkData> &data) {
	if (!data || data->size() < 6) {
		return false;
	}

	const char *bytes = static_cast<const char *>(data->data());

	return std::memcmp(bytes, "GIF87a", 6) == 0 ||
		   std::memcmp(bytes, "GIF89a", 6) == 0;
}

static int kine_skia_frame_duration(int durationMs) {
	return durationMs > kine_skia_min_frame_duration_ms
		? durationMs
		: kine_skia_min_frame_duration_ms;
}


static KineSkiaImage *kine_skia_load_animated_gif(
	const sk_sp<SkData> &data) {
	if (!kine_skia_data_is_gif(data)) {
		return nullptr;
	}

	std::unique_ptr<SkAndroidCodec> codec =
		SkAndroidCodec::MakeFromData(data);

	if (!codec) {
		return nullptr;
	}

	sk_sp<SkAnimatedImage> animated =
		SkAnimatedImage::Make(std::move(codec));

	if (!animated) {
		return nullptr;
	}

	sk_sp<SkImage> frame = animated->getCurrentFrame();

	if (!frame) {
		return nullptr;
	}

	auto *wrapper = new KineSkiaImage();

	wrapper->width = static_cast<float>(frame->width());
	wrapper->height = static_cast<float>(frame->height());
	wrapper->image = std::move(frame);
	wrapper->animated = std::move(animated);
	wrapper->animationFrameDurationMs = kine_skia_frame_duration(
		wrapper->animated->currentFrameDuration());

	return wrapper;
}

static void kine_skia_image_advance_animation(KineSkiaImage *image) {
	if (!image || !image->animated || image->animationFinished) {
		return;
	}

	const auto now = std::chrono::steady_clock::now();

	if (!image->animationStarted) {
		image->animationStarted = true;
		image->animationStartedAt = now;
		return;
	}

	const int minDuration = kine_skia_min_frame_duration_ms;


	for (int step = 0; step < 120; step++) {
		const int duration = kine_skia_frame_duration(
			image->animationFrameDurationMs);

		const auto elapsed =
			std::chrono::duration_cast<std::chrono::milliseconds>(
				now - image->animationStartedAt).count();

		if (elapsed < duration) {
			break;
		}

		const auto nextStart =
			image->animationStartedAt + std::chrono::milliseconds(duration);

		const int nextDuration = image->animated->decodeNextFrame();

		image->animationStartedAt = nextStart;

		sk_sp<SkImage> frame = image->animated->getCurrentFrame();

		if (frame) {
			image->image = std::move(frame);
		}

		if (nextDuration == SkAnimatedImage::kFinished) {
			image->animationFinished = true;
			break;
		}

		image->animationFrameDurationMs = nextDuration > 0
			? std::max(nextDuration, minDuration)
			: minDuration;
	}
}

static std::atomic<KineSkiaImageDecode> kine_skia_image_decode{nullptr};
static std::atomic<KineSkiaImageRelease> kine_skia_image_release{nullptr};

KINE_SKIA_API void Kine_Skia_Image_SetDecoder(KineSkiaImageDecode decode, KineSkiaImageRelease release) {
	kine_skia_image_release.store(release);
	kine_skia_image_decode.store(decode);
}

static KineSkiaImage *kine_skia_load_external(const sk_sp<SkData> &data) {
	const KineSkiaImageDecode decode = kine_skia_image_decode.load();
	const KineSkiaImageRelease release = kine_skia_image_release.load();
	if (!decode || !release)
		return nullptr;

	int32_t width = 0, height = 0;
	uint8_t *pixels = decode(data->data(), data->size(), &width, &height);
	if (!pixels)
		return nullptr;
	const SkImageInfo info = SkImageInfo::Make(width, height, kRGBA_8888_SkColorType, kUnpremul_SkAlphaType);
	sk_sp<SkImage> image = SkImages::RasterFromPixmapCopy(SkPixmap(info, pixels, size_t(width) * 4));
	release(pixels);
	if (!image)
		return nullptr;

	auto *wrapper = new KineSkiaImage();
	wrapper->width = static_cast<float>(width);
	wrapper->height = static_cast<float>(height);
	wrapper->image = std::move(image);
	return wrapper;
}

static std::mutex kine_skia_shared_images_mutex;

static std::unordered_multimap<size_t, std::weak_ptr<KineSkiaSharedImage>> &kine_skia_shared_images() {
	static auto *images = new std::unordered_multimap<size_t, std::weak_ptr<KineSkiaSharedImage>>();
	return *images;
}

static std::shared_ptr<KineSkiaSharedImage> kine_skia_find_shared_image(size_t key, const SkData *data) {
	std::lock_guard<std::mutex> lock(kine_skia_shared_images_mutex);
	auto [entry, end] = kine_skia_shared_images().equal_range(key);
	for (; entry != end; ++entry) {
		auto shared = entry->second.lock();
		if (shared && shared->data->equals(data)) return shared;
	}
	return nullptr;
}

static std::shared_ptr<KineSkiaSharedImage> kine_skia_share_image(
	size_t key, sk_sp<SkData> data, KineSkiaSharedImage content) {
	content.data = std::move(data);
	std::shared_ptr<KineSkiaSharedImage> shared(
		new KineSkiaSharedImage(std::move(content)),
		[key](KineSkiaSharedImage *image) {
			{
				std::lock_guard<std::mutex> lock(kine_skia_shared_images_mutex);
				auto &images = kine_skia_shared_images();
				auto [entry, end] = images.equal_range(key);
				while (entry != end) {
					entry = entry->second.expired() ? images.erase(entry) : std::next(entry);
				}
			}
			delete image;
		});
	std::lock_guard<std::mutex> lock(kine_skia_shared_images_mutex);
	kine_skia_shared_images().emplace(key, shared);
	return shared;
}

static KineSkiaImage *kine_skia_wrap_shared_image(std::shared_ptr<KineSkiaSharedImage> shared) {
	auto *wrapper = new KineSkiaImage();
	wrapper->image = shared->image;
	wrapper->svg = shared->svg;
	wrapper->width = shared->width;
	wrapper->height = shared->height;
	wrapper->shared = std::move(shared);
	return wrapper;
}

static KineSkiaImage *kine_skia_load_image(const sk_sp<SkData> &data) {
	const size_t key = std::hash<std::string_view>{}(
		std::string_view(static_cast<const char *>(data->data()), data->size()));
	if (auto shared = kine_skia_find_shared_image(key, data.get())) {
		return kine_skia_wrap_shared_image(std::move(shared));
	}

	if (KineSkiaImage *animated = kine_skia_load_animated_gif(data)) {
		return animated;
	}

	KineSkiaSharedImage content;
	content.image = SkImages::DeferredFromEncodedData(data);
	if (content.image) {
		content.width = static_cast<float>(content.image->width());
		content.height = static_cast<float>(content.image->height());
		return kine_skia_wrap_shared_image(kine_skia_share_image(key, data, std::move(content)));
	}

	content.svg = kine_skia_decode_svg(data, &content.width, &content.height);
	if (content.svg) {
		return kine_skia_wrap_shared_image(kine_skia_share_image(key, data, std::move(content)));
	}

	return kine_skia_load_external(data);
}

KINE_SKIA_API KineSkiaImage *Kine_Skia_Image_LoadFromFile(const char *path) {
	if (!path || path[0] == '\0') {
		return nullptr;
	}

	sk_sp<SkData> data = SkData::MakeFromFileName(path);
	if (!data) {
		fprintf(stderr, "kine_skia: failed to read image file '%s'\n", path);
		return nullptr;
	}

	if (KineSkiaImage *image = kine_skia_load_image(data)) return image;

	fprintf(
		stderr,
		"kine_skia: failed to decode raster or SVG image '%s'\n",
		path);

	return nullptr;
}

KINE_SKIA_API KineSkiaImage *Kine_Skia_Image_LoadFromMemory(
	const uint8_t *data,
	size_t size) {
	if (!data || size == 0) {
		return nullptr;
	}

	if (KineSkiaImage *image = kine_skia_load_image(SkData::MakeWithCopy(data, size))) return image;

	fprintf(
		stderr,
		"kine_skia: failed to decode raster or SVG image from memory buffer\n");

	return nullptr;
}

KINE_SKIA_API KineSkiaImage *Kine_Skia_Image_WrapVulkan(KineSkiaVulkanContext *context,
        int width, int height, const KineSkiaVulkanImageInfo *info) {
#if KINE_SKIA_BUILD_VULKAN
    if (!context || !context->context || !info || !info->image || width <= 0 || height <= 0) return nullptr;
    GrVkImageInfo vk{};
    vk.fImage = reinterpret_cast<VkImage>(info->image);
    vk.fImageLayout = static_cast<VkImageLayout>(info->imageLayout);
    vk.fImageTiling = VK_IMAGE_TILING_OPTIMAL;
    vk.fFormat = static_cast<VkFormat>(info->format);
    vk.fImageUsageFlags = info->imageUsageFlags;
    vk.fSampleCount = 1; vk.fLevelCount = 1;
    vk.fCurrentQueueFamily = VK_QUEUE_FAMILY_IGNORED;
    auto backend = GrBackendTextures::MakeVk(width, height, vk);
    auto image = SkImages::BorrowTextureFrom(context->context.get(), backend,
        kTopLeft_GrSurfaceOrigin, kRGBA_8888_SkColorType, kPremul_SkAlphaType, nullptr);
    if (!image) return nullptr;
    auto *result = new KineSkiaImage();
    result->strictSourceRect = true; result->image = std::move(image); result->width = float(width); result->height = float(height);
    return result;
#else
    (void)context; (void)width; (void)height; (void)info; return nullptr;
#endif
}
KINE_SKIA_API KineSkiaImage *Kine_Skia_Image_WrapGL(KineSkiaSurface *surface,
        uint32_t texture, int width, int height) {
#if KINE_SKIA_BUILD_GL
    if (!surface || !surface->glContext || !texture) return nullptr;
    GrGLTextureInfo info{};
    info.fTarget = 0x0DE1; info.fID = texture; info.fFormat = 0x8058;
    auto backend = GrBackendTextures::MakeGL(width, height, skgpu::Mipmapped::kNo, info);
    auto image = SkImages::BorrowTextureFrom(surface->glContext.get(), backend,
        kBottomLeft_GrSurfaceOrigin, kRGBA_8888_SkColorType, kPremul_SkAlphaType, nullptr);
    if (!image) return nullptr;
    auto *result = new KineSkiaImage();
    result->strictSourceRect = true; result->image = std::move(image); result->width = float(width); result->height = float(height);
    return result;
#else
    (void)surface; (void)texture; (void)width; (void)height; return nullptr;
#endif
}

KINE_SKIA_API void Kine_Skia_Image_Destroy(KineSkiaImage *image) {
	delete image;
}

KINE_SKIA_API int Kine_Skia_Image_IsAnimating(const KineSkiaImage *image) {
	return image && image->animated && !image->animationFinished;
}

KINE_SKIA_API int Kine_Skia_Image_GetWidth(const KineSkiaImage *image) {
	if (!image) {
		return 0;
	}

	return static_cast<int>(std::round(image->width));
}

KINE_SKIA_API int Kine_Skia_Image_GetHeight(const KineSkiaImage *image) {
	if (!image) {
		return 0;
	}

	return static_cast<int>(std::round(image->height));
}

KINE_SKIA_API void Kine_Skia_Surface_DrawImage(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	float x,
	float y,
	uint8_t alpha) {
	if (!surface || !surface->surface || !image) {
		return;
	}

	kine_skia_image_advance_animation(image);

	if (image->svg) {
		kine_skia_draw_svg(
			kine_skia_canvas(surface),
			image,
			x,
			y,
			image->width,
			image->height,
			alpha);

		return;
	}

	if (!image->image) {
		return;
	}

	SkPaint paint;
	paint.setAntiAlias(true);

	if (alpha < 255) {
		paint.setAlphaf(alpha / 255.0f);
	}

	kine_skia_canvas(surface)->drawImage(
		image->image,
		x,
		y,
		kine_skia_image_sampling(image),
		&paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawImageSized(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	float x,
	float y,
	float width,
	float height,
	uint8_t alpha) {
	if (!surface || !surface->surface || !image) {
		return;
	}

	if (width <= 0.0f || height <= 0.0f) {
		return;
	}

	kine_skia_snap_rect(surface, x, y, width, height);
	kine_skia_image_advance_animation(image);

	if (image->svg) {
		kine_skia_draw_svg(
			kine_skia_canvas(surface),
			image,
			x,
			y,
			width,
			height,
			alpha);

		return;
	}

	if (!image->image) {
		return;
	}

	SkPaint paint;
	paint.setAntiAlias(true);

	if (alpha < 255) {
		paint.setAlphaf(alpha / 255.0f);
	}

	const SkRect dst =
		SkRect::MakeXYWH(x, y, width, height);

	kine_skia_canvas(surface)->drawImageRect(
		image->image,
		dst,
		kine_skia_image_sampling(image),
		&paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawPixels(
	KineSkiaSurface *surface,
	const void *pixels,
	int sourceWidth, int sourceHeight,
	uint32_t sourceRowBytes,
	float x, float y,
	float width, float height,
	bool flipY,
	uint8_t alpha) {
	if (!surface || !surface->surface || !pixels ||
		sourceWidth <= 0 || sourceHeight <= 0 || sourceRowBytes == 0 ||
		width <= 0.0f || height <= 0.0f) {
		return;
	}

	SkImageInfo info = SkImageInfo::Make(
		sourceWidth,
		sourceHeight,
		kRGBA_8888_SkColorType,
		kPremul_SkAlphaType);
	SkPixmap pixmap(info, pixels, sourceRowBytes);
	sk_sp<SkImage> image = SkImages::RasterFromPixmapCopy(pixmap);
	if (!image)
		return;

	SkPaint paint;
	paint.setAntiAlias(true);
	if (alpha < 255)
		paint.setAlphaf(alpha / 255.0f);

	SkCanvas *canvas = kine_skia_canvas(surface);
	kine_skia_snap_rect(surface, x, y, width, height);
	canvas->save();
	if (flipY) {
		canvas->translate(x, y + height);
		canvas->scale(1.0f, -1.0f);
		x = 0.0f;
		y = 0.0f;
	}
	canvas->drawImageRect(
		image,
		SkRect::MakeXYWH(x, y, width, height),
		SkSamplingOptions(SkFilterMode::kLinear),
		&paint);
	canvas->restore();
}

KINE_SKIA_API void Kine_Skia_Surface_DrawImageOutlineSized(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	float x, float y,
	float width, float height,
	float thickness,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a,
	uint8_t alpha) {
	if (!surface || !surface->surface || !image ||
		width <= 0.0f || height <= 0.0f || thickness <= 0.0f || a == 0) {
		return;
	}

	kine_skia_image_advance_animation(image);

	if (!image->image) {
		return;
	}

	SkRect dst = SkRect::MakeXYWH(x, y, width, height);
	SkRect layerBounds = dst;
	layerBounds.outset(thickness, thickness);
	SkCanvas *canvas = kine_skia_canvas(surface);

	SkPaint outlinePaint;
	outlinePaint.setAntiAlias(true);
	outlinePaint.setImageFilter(SkImageFilters::Dilate(thickness, thickness, nullptr));

	canvas->saveLayer(&layerBounds, nullptr);
	canvas->drawImageRect(
		image->image,
		dst,
		SkSamplingOptions(SkFilterMode::kLinear),
		&outlinePaint);

	SkPaint tintPaint;
	tintPaint.setAntiAlias(true);
	tintPaint.setStyle(SkPaint::kFill_Style);
	tintPaint.setColor(SkColorSetARGB(a, r, g, b));
	tintPaint.setBlendMode(SkBlendMode::kSrcIn);
	canvas->drawRect(layerBounds, tintPaint);
	canvas->restore();

	SkPaint imagePaint;
	imagePaint.setAntiAlias(true);
	if (alpha < 255) {
		imagePaint.setAlphaf(alpha / 255.0f);
	}
	canvas->drawImageRect(
		image->image,
		dst,
		SkSamplingOptions(SkFilterMode::kLinear),
		&imagePaint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawImageShadow(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	float x, float y,
	float width, float height,
	float offsetX, float offsetY,
	float blurSigma, float spread,
	uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
	if (!surface || !surface->surface || !image ||
		width <= 0.0f || height <= 0.0f || a == 0) {
		return;
	}

	kine_skia_image_advance_animation(image);

	if (!image->image && !image->svg) {
		return;
	}

	SkCanvas *canvas = kine_skia_canvas(surface);

	const SkRect srcRect =
		SkRect::MakeXYWH(x, y, width, height);

	sk_sp<SkImageFilter> inputFilter = nullptr;


	if (spread > 0.0f) {
		inputFilter = SkImageFilters::Dilate(
			spread,
			spread,
			nullptr);
	}

	sk_sp<SkImageFilter> shadowFilter =
		SkImageFilters::DropShadowOnly(
			offsetX,
			offsetY,
			std::max(0.0f, blurSigma),
			std::max(0.0f, blurSigma),
			SkColorSetARGB(a, r, g, b),
			std::move(inputFilter));

	SkPaint layerPaint;
	layerPaint.setAntiAlias(true);
	layerPaint.setImageFilter(std::move(shadowFilter));


	const float blurPadding =
		std::max(0.0f, blurSigma) * 3.0f;

	const float padding =
		std::max(0.0f, spread) + blurPadding;

	SkRect layerBounds = srcRect;
	layerBounds.outset(
		padding + std::abs(offsetX),
		padding + std::abs(offsetY));

	canvas->saveLayer(&layerBounds, &layerPaint);

	if (image->svg) {
		kine_skia_draw_svg(
			canvas,
			image,
			x,
			y,
			width,
			height,
			255);
	} else {
		SkPaint imagePaint;
		imagePaint.setAntiAlias(true);

		canvas->drawImageRect(
			image->image,
			srcRect,
			SkSamplingOptions(SkFilterMode::kLinear),
			&imagePaint);
	}

	canvas->restore();
}

KINE_SKIA_API float Kine_Skia_Surface_GetFontAscent(
	float fontSize,
	const char *fontPath) {
	if (fontSize <= 0.0f) {
		return 0.0f;
	}

	sk_sp<SkTypeface> tf = kine_skia_get_typeface(fontPath);
	SkFont font = kine_skia_font(tf, fontSize);

	SkFontMetrics metrics;
	font.getMetrics(&metrics);

	return -metrics.fAscent;
}

KINE_SKIA_API void Kine_Skia_Surface_DrawTextBlurred(
	KineSkiaSurface *surface,
	const char *text,
	float x,
	float y,
	float fontSize,
	const char *fontPath,
	float blurSigma,
	uint8_t r,
	uint8_t g,
	uint8_t b,
	uint8_t a) {
	if (!surface ||
		!surface->surface ||
		!text ||
		!text[0] ||
		fontSize <= 0.0f ||
		a == 0) {
		return;
	}

	sk_sp<SkTypeface> typeface =
		kine_skia_get_typeface(fontPath);

	if (!typeface) {
		return;
	}

	SkFont font = kine_skia_font(typeface, fontSize);

	sk_sp<SkTextBlob> blob = kine_skia_text_blob(text, font);

	if (!blob) {
		return;
	}

	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setColor(SkColorSetARGB(a, r, g, b));

	if (blurSigma > 0.0f) {
		paint.setMaskFilter(
			SkMaskFilter::MakeBlur(
				kNormal_SkBlurStyle,
				blurSigma));
	}

	kine_skia_canvas(surface)->drawTextBlob(
		blob,
		x,
		y,
		paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawTextBlurredTypeface(
	KineSkiaSurface *surface,
	const char *text,
	float x,
	float y,
	float fontSize,
	KineSkiaTypeface *typeface,
	float blurSigma,
	uint8_t r,
	uint8_t g,
	uint8_t b,
	uint8_t a) {
	if (!surface ||
		!surface->surface ||
		!text ||
		!text[0] ||
		!typeface ||
		!typeface->typeface ||
		fontSize <= 0.0f ||
		a == 0) {
		return;
	}

	SkFont font = kine_skia_font(typeface->typeface, fontSize);

	sk_sp<SkTextBlob> blob = kine_skia_text_blob(text, font);

	if (!blob) {
		return;
	}

	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setColor(SkColorSetARGB(a, r, g, b));

	if (blurSigma > 0.0f) {
		paint.setMaskFilter(
			SkMaskFilter::MakeBlur(
				kNormal_SkBlurStyle,
				blurSigma));
	}

	kine_skia_canvas(surface)->drawTextBlob(
		blob,
		x,
		y,
		paint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawImageBlurredSized(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	float x,
	float y,
	float width,
	float height,
	float blurSigma,
	uint8_t alpha) {
	if (!surface ||
		!surface->surface ||
		!image ||
		width <= 0.0f ||
		height <= 0.0f ||
		alpha == 0) {
		return;
	}

	kine_skia_image_advance_animation(image);

	if (!image->image && !image->svg) {
		return;
	}

	if (blurSigma <= 0.0f) {
		Kine_Skia_Surface_DrawImageSized(
			surface,
			image,
			x,
			y,
			width,
			height,
			alpha);
		return;
	}

	SkCanvas *canvas =
		kine_skia_canvas(surface);

	const SkRect dst =
		SkRect::MakeXYWH(
			x,
			y,
			width,
			height);

	const float padding =
		std::max(0.0f, blurSigma) * 3.0f;

	SkRect layerBounds = dst;
	layerBounds.outset(
		padding,
		padding);

	SkPaint blurPaint;
	blurPaint.setAntiAlias(true);
	blurPaint.setImageFilter(
		SkImageFilters::Blur(
			blurSigma,
			blurSigma,
			SkTileMode::kDecal,
			nullptr));

	canvas->saveLayer(
		&layerBounds,
		&blurPaint);

	if (image->svg) {
		kine_skia_draw_svg(
			canvas,
			image,
			x,
			y,
			width,
			height,
			alpha);
	} else {
		SkPaint imagePaint;
		imagePaint.setAntiAlias(true);

		if (alpha < 255) {
			imagePaint.setAlphaf(
				alpha / 255.0f);
		}

		canvas->drawImageRect(
			image->image,
			dst,
			SkSamplingOptions(
				SkFilterMode::kLinear),
			&imagePaint);
	}

	canvas->restore();
}

KINE_SKIA_API void Kine_Skia_Surface_DrawImageRect(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	float srcX, float srcY, float srcWidth, float srcHeight,
	float dstX, float dstY, float dstWidth, float dstHeight,
	uint8_t alpha) {
	if (!surface || !surface->surface || !image) {
		return;
	}
	if (srcWidth <= 0.0f || srcHeight <= 0.0f || dstWidth <= 0.0f || dstHeight <= 0.0f) {
		return;
	}

	kine_skia_snap_rect(surface, dstX, dstY, dstWidth, dstHeight);
	kine_skia_image_advance_animation(image);

	if (!image->image) {
		return;
	}

	SkPaint paint;
	paint.setAntiAlias(true);
	if (alpha < 255) {
		paint.setAlphaf(alpha / 255.0f);
	}

	SkRect src = SkRect::MakeXYWH(srcX, srcY, srcWidth, srcHeight);
	SkRect dst = SkRect::MakeXYWH(dstX, dstY, dstWidth, dstHeight);

	kine_skia_canvas(surface)->drawImageRect(
		image->image, src, dst,
		kine_skia_image_sampling(image),
		&paint,
		SkCanvas::kStrict_SrcRectConstraint);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawImageScaledEx(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	float srcX, float srcY, float srcWidth, float srcHeight,
	float dstX, float dstY, float dstWidth, float dstHeight,
	float tileSizeX, float tileSizeY,
	int scaleType,
	int resample,
	uint8_t r, uint8_t g, uint8_t b, uint8_t colorA,
	uint8_t alpha,
	int blendMode,
	float brightness,
	float tileOffsetX,
	float tileOffsetY) {
	if (!surface || !surface->surface || !image ||
		dstWidth <= 0.0f || dstHeight <= 0.0f || alpha == 0) {
		return;
	}

	kine_skia_snap_rect(surface, dstX, dstY, dstWidth, dstHeight);
	kine_skia_image_advance_animation(image);

	SkCanvas *canvas = kine_skia_canvas(surface);
	const SkRect dst = SkRect::MakeXYWH(dstX, dstY, dstWidth, dstHeight);

	const bool hasTint = colorA > 0 && !(r == 255 && g == 255 && b == 255);
	const bool hasBrightness = std::isfinite(brightness) && std::abs(brightness - 1.0f) > 0.0001f;
	sk_sp<SkColorFilter> tintFilter;
	if (hasTint || hasBrightness) {
		const float rScale = (hasTint ? r / 255.0f : 1.0f) * (hasBrightness ? brightness : 1.0f);
		const float gScale = (hasTint ? g / 255.0f : 1.0f) * (hasBrightness ? brightness : 1.0f);
		const float bScale = (hasTint ? b / 255.0f : 1.0f) * (hasBrightness ? brightness : 1.0f);
		const float colorMatrix[20] = {
			rScale, 0, 0, 0, 0,
			0, gScale, 0, 0, 0,
			0, 0, bScale, 0, 0,
			0, 0, 0, 1, 0,
		};
		tintFilter = SkColorFilters::Matrix(colorMatrix);
	}

	if (image->svg) {
		if (blendMode != 3) {
			SkPaint blendPaint;
			blendPaint.setBlendMode(static_cast<SkBlendMode>(blendMode));
			surface->recorderReadsTarget = true;
			canvas->saveLayer(&dst, &blendPaint);
		}
		if (tintFilter) {
			SkPaint layerPaint;
			layerPaint.setColorFilter(tintFilter);
			canvas->saveLayer(&dst, &layerPaint);
			kine_skia_draw_svg(canvas, image, dstX, dstY, dstWidth, dstHeight, alpha);
			canvas->restore();
		} else {
			kine_skia_draw_svg(canvas, image, dstX, dstY, dstWidth, dstHeight, alpha);
		}
		if (blendMode != 3) canvas->restore();
		return;
	}

	if (!image->image) {
		return;
	}

	const float imageWidth = image->width;
	const float imageHeight = image->height;

	float sx = srcX;
	float sy = srcY;
	float sw = srcWidth;
	float sh = srcHeight;

	if (sw <= 0.0f) {
		sw = imageWidth - sx;
	}
	if (sh <= 0.0f) {
		sh = imageHeight - sy;
	}
	if (sw <= 0.0f || sh <= 0.0f) {
		sx = 0.0f;
		sy = 0.0f;
		sw = imageWidth;
		sh = imageHeight;
	}

	sx = std::clamp(sx, 0.0f, std::max(0.0f, imageWidth - 1.0f));
	sy = std::clamp(sy, 0.0f, std::max(0.0f, imageHeight - 1.0f));
	sw = std::min(sw, imageWidth - sx);
	sh = std::min(sh, imageHeight - sy);

	if (sw <= 0.0f || sh <= 0.0f) {
		return;
	}

	const SkRect src = SkRect::MakeXYWH(sx, sy, sw, sh);
	const SkSamplingOptions sampling = resample == 2
		? SkSamplingOptions(SkFilterMode::kNearest)
		: kine_skia_image_sampling(image);

	const auto sourceConstraint = image->strictSourceRect ? SkCanvas::kStrict_SrcRectConstraint : SkCanvas::kFast_SrcRectConstraint;
	SkPaint paint;
	paint.setAntiAlias(true);
	paint.setAlphaf(alpha / 255.0f);
	if (blendMode != 3) {
		paint.setBlendMode(static_cast<SkBlendMode>(blendMode));
		surface->recorderReadsTarget = true;
	}
	if (tintFilter) {
		paint.setColorFilter(tintFilter);
	}

	if (scaleType == 2) {
		const float stepX = tileSizeX > 0.0f ? tileSizeX : sw;
		const float stepY = tileSizeY > 0.0f ? tileSizeY : sh;
		if (stepX <= 0.0f || stepY <= 0.0f) {
			return;
		}

		const float offX = std::isfinite(tileOffsetX) ? tileOffsetX : 0.0f;
		const float offY = std::isfinite(tileOffsetY) ? tileOffsetY : 0.0f;
		float phaseX = std::fmod(offX, stepX);
		if (phaseX < 0.0f) phaseX += stepX;
		float phaseY = std::fmod(offY, stepY);
		if (phaseY < 0.0f) phaseY += stepY;
		const float startX = phaseX == 0.0f ? dstX : dstX + phaseX - stepX;
		const float startY = phaseY == 0.0f ? dstY : dstY + phaseY - stepY;

		canvas->save();
		canvas->clipRect(dst, SkClipOp::kIntersect, true);
		for (float ty = startY; ty < dstY + dstHeight; ty += stepY) {
			for (float tx = startX; tx < dstX + dstWidth; tx += stepX) {
				SkRect tile = SkRect::MakeXYWH(tx, ty, stepX, stepY);
				canvas->drawImageRect(
					image->image, src, tile, sampling,
					&paint, sourceConstraint);
			}
		}
		canvas->restore();
		return;
	}

	if (scaleType == 3) {
		const float scale = std::min(dstWidth / sw, dstHeight / sh);
		float w = sw * scale;
		float h = sh * scale;
		float fittedX = dstX + (dstWidth - w) * 0.5f;
		float fittedY = dstY + (dstHeight - h) * 0.5f;
		kine_skia_snap_rect(surface, fittedX, fittedY, w, h);
		SkRect fitted = SkRect::MakeXYWH(fittedX, fittedY, w, h);
		canvas->drawImageRect(
			image->image, src, fitted, sampling,
			&paint, sourceConstraint);
		return;
	}

	if (scaleType == 4) {
		const float scale = std::max(dstWidth / sw, dstHeight / sh);
		const float w = sw * scale;
		const float h = sh * scale;
		canvas->save();
		canvas->clipRect(dst, SkClipOp::kIntersect, true);
		SkRect covered = SkRect::MakeXYWH(
			dstX + (dstWidth - w) * 0.5f,
			dstY + (dstHeight - h) * 0.5f,
			w, h);
		canvas->drawImageRect(
			image->image, src, covered, sampling,
			&paint, sourceConstraint);
		canvas->restore();
		return;
	}

	canvas->drawImageRect(
		image->image, src, dst, sampling,
		&paint, sourceConstraint);
}

static bool kine_skia_batch_tinted_sprite(
	KineSkiaSurface *surface, const sk_sp<SkImage> &image, const SkSamplingOptions &sampling,
	const SkRect &src, const SkPoint corners[4], SkColor color) {
	const SkVector across = corners[1] - corners[0];
	const SkVector down = corners[3] - corners[0];
	const float acrossLength = across.length();
	const float downLength = down.length();
	const float area = std::abs(across.x() * down.y() - across.y() * down.x());
	if (!std::isfinite(area) || area < std::max(acrossLength, downLength) * 1.5f) return false;

	KineSkiaSpriteBatch &batch = surface->sprites;
	if (!batch.entries.empty() || batch.positions.size() > 65000 ||
		(!batch.positions.empty() && (batch.image != image || batch.sampling != sampling))) {
		kine_skia_flush_sprites(surface);
		kine_skia_state_canvas(surface);
	}
	batch.image = image;
	batch.sampling = sampling;

	bool aligned = (across.y() == 0.0f && down.x() == 0.0f) || (across.x() == 0.0f && down.y() == 0.0f);
	for (int i = 0; aligned && i < 4; ++i) {
		aligned = std::abs(corners[i].x() - std::round(corners[i].x())) < 0.001f &&
			std::abs(corners[i].y() - std::round(corners[i].y())) < 0.001f;
	}

	const float insetAcross = aligned ? 0.0f : 0.5f * downLength / area;
	const float insetDown = aligned ? 0.0f : 0.5f * acrossLength / area;
	const auto add = [&](float inset, SkColor vertexColor) {
		const float left = inset * insetAcross, right = 1.0f - left;
		const float top = inset * insetDown, bottom = 1.0f - top;
		const SkPoint units[4] = {{left, top}, {right, top}, {right, bottom}, {left, bottom}};
		for (const SkPoint &unit : units) {
			batch.positions.push_back({
				corners[0].x() + across.x() * unit.x() + down.x() * unit.y(),
				corners[0].y() + across.y() * unit.x() + down.y() * unit.y()});
			batch.coordinates.push_back({
				src.left() + src.width() * unit.x(), src.top() + src.height() * unit.y()});
			batch.colors.push_back(vertexColor);
		}
	};
	const auto first = static_cast<uint16_t>(batch.positions.size());
	add(1.0f, color);
	const auto triangle = [&](int a, int b, int c) {
		batch.indices.push_back(static_cast<uint16_t>(first + a));
		batch.indices.push_back(static_cast<uint16_t>(first + b));
		batch.indices.push_back(static_cast<uint16_t>(first + c));
	};
	triangle(0, 1, 2);
	triangle(0, 2, 3);
	if (!aligned) {
		add(-1.0f, SkColorSetA(color, 0));
		for (int i = 0; i < 4; ++i) {
			const int next = (i + 1) % 4;
			triangle(4 + i, 4 + next, next);
			triangle(4 + i, next, i);
		}
	}
	return true;
}

KINE_SKIA_API void Kine_Skia_Surface_DrawSprite(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	float srcX, float srcY, float srcWidth, float srcHeight,
	float x, float y, float width, float height,
	float rotation,
	int resample,
	uint8_t r, uint8_t g, uint8_t b, uint8_t alpha) {
	if (!surface || !surface->surface || !image || !(width > 0.0f) || !(height > 0.0f) || alpha == 0) {
		return;
	}
	const bool tinted = r != 255 || g != 255 || b != 255;
	const auto direct = [&]() {
		SkCanvas *canvas = kine_skia_canvas(surface);
		if (!canvas) return;
		SkAutoCanvasRestore restore(canvas, true);
		if (rotation != 0.0f) canvas->rotate(rotation, x + width * 0.5f, y + height * 0.5f);
		Kine_Skia_Surface_DrawImageScaledEx(
			surface, image, srcX, srcY, srcWidth, srcHeight, x, y, width, height,
			0.0f, 0.0f, 0, resample, r, g, b, tinted ? 255 : 0, alpha, 3, 1.0f, 0.0f, 0.0f);
	};
	if (!image->image || image->animated || image->strictSourceRect || surface->pixelSnap ||
		image->image->isTextureBacked()) {
		direct();
		return;
	}

	if (srcWidth <= 0.0f) srcWidth = image->width - srcX;
	if (srcHeight <= 0.0f) srcHeight = image->height - srcY;
	if (srcWidth <= 0.0f || srcHeight <= 0.0f) {
		srcX = srcY = 0.0f;
		srcWidth = image->width;
		srcHeight = image->height;
	}
	srcX = std::clamp(srcX, 0.0f, std::max(0.0f, image->width - 1.0f));
	srcY = std::clamp(srcY, 0.0f, std::max(0.0f, image->height - 1.0f));
	srcWidth = std::min(srcWidth, image->width - srcX);
	srcHeight = std::min(srcHeight, image->height - srcY);
	if (srcWidth <= 0.0f || srcHeight <= 0.0f) return;

	SkCanvas *canvas = kine_skia_state_canvas(surface);
	if (!canvas) return;
	SkMatrix matrix = canvas->getTotalMatrix();
	if (matrix.hasPerspective()) {
		direct();
		return;
	}
	if (rotation != 0.0f) matrix.preRotate(rotation, x + width * 0.5f, y + height * 0.5f);

	const SkRect src = SkRect::MakeXYWH(srcX, srcY, srcWidth, srcHeight);
	const SkRect dst = SkRect::MakeXYWH(x, y, width, height);
	const float acrossScale = std::hypot(matrix.getScaleX(), matrix.getSkewY()) * width / srcWidth;
	const float downScale = std::hypot(matrix.getSkewX(), matrix.getScaleY()) * height / srcHeight;
	const bool magnified = acrossScale >= 0.999f && downScale >= 0.999f;
	const SkSamplingOptions sampling = resample == 2
		? SkSamplingOptions(SkFilterMode::kNearest)
		: magnified ? SkSamplingOptions(SkFilterMode::kLinear) : kine_skia_image_sampling(image);

	KineSkiaSpriteBatch &batch = surface->sprites;
	const bool joinsTinted = !batch.positions.empty() && batch.image == image->image && batch.sampling == sampling;
	if (tinted || joinsTinted || sampling.mipmap != SkMipmapMode::kNone) {
		if (canvas->recordingContext()) {
			SkPoint corners[4] = {
				{dst.left(), dst.top()}, {dst.right(), dst.top()},
				{dst.right(), dst.bottom()}, {dst.left(), dst.bottom()}};
			for (SkPoint &corner : corners) corner = matrix.mapPoint(corner);
			if (kine_skia_batch_tinted_sprite(
					surface, image->image, sampling, src, corners, SkColorSetARGB(alpha, r, g, b))) {
				return;
			}
		}
		if (tinted || sampling.mipmap != SkMipmapMode::kNone) {
			direct();
			return;
		}
	}

	if (!batch.positions.empty() || (!batch.entries.empty() && batch.sampling != sampling)) {
		kine_skia_flush_sprites(surface);
		kine_skia_state_canvas(surface);
	}
	batch.sampling = sampling;
	if (batch.matrices.empty() || batch.matrices.back() != matrix) batch.matrices.push_back(matrix);
	batch.entries.emplace_back(
		image->image, src, dst, static_cast<int>(batch.matrices.size()) - 1, alpha / 255.0f,
		static_cast<unsigned>(SkCanvas::kAll_QuadAAFlags), false);
}

KINE_SKIA_API void Kine_Skia_Surface_FlushSprites(KineSkiaSurface *surface) {
	kine_skia_flush_sprites(surface);
}

KINE_SKIA_API void Kine_Skia_Surface_DrawShaderParticles(
	KineSkiaSurface *surface,
	KineSkiaRuntimeShader *shader,
	KineSkiaImage *image,
	const KineSkiaParticleDraw *draws,
	const KineSkiaParticleState *states,
	size_t drawCount) {
	if (!surface || !surface->surface || !shader || !shader->builder || !draws || !states || drawCount == 0) {
		return;
	}
	SkCanvas *canvas = kine_skia_canvas(surface);
	if (!canvas) {
		return;
	}
	SkRuntimeShaderBuilder &builder = *shader->builder;
	const char *required[] = {"kineSource", "kineColor", "kineState", "kineHalfSize", "kineTextured"};
	for (const char *name : required) {
		if (!shader->effect->findUniform(name)) {
			return;
		}
	}
	if (!shader->effect->findChild("kineTexture")) {
		return;
	}

	sk_sp<SkShader> texture;
	if (image) {
		kine_skia_image_advance_animation(image);
		if (image->image) {
			texture = image->image->makeShader(
				SkTileMode::kClamp, SkTileMode::kClamp, SkSamplingOptions(SkFilterMode::kLinear));
		} else if (image->svg && image->width > 0.0f && image->height > 0.0f) {
			const float detail = std::clamp(256.0f / std::max(image->width, image->height), 1.0f, 16.0f);
			if (!shader->vectorImage || shader->vectorId != image->svg->uniqueID()) {
				const auto info = SkImageInfo::MakeN32Premul(
					static_cast<int>(std::ceil(image->width * detail)),
					static_cast<int>(std::ceil(image->height * detail)));
				auto raster = SkSurfaces::Raster(info);
				if (raster) {
					raster->getCanvas()->clear(SK_ColorTRANSPARENT);
					raster->getCanvas()->scale(detail, detail);
					raster->getCanvas()->drawPicture(image->svg);
					shader->vectorImage = raster->makeImageSnapshot()->withDefaultMipmaps();
				}
				shader->vectorId = image->svg->uniqueID();
			}
			if (shader->vectorImage) {
				const SkMatrix local = SkMatrix::Scale(1.0f / detail, 1.0f / detail);
				texture = shader->vectorImage->makeShader(
					SkTileMode::kClamp, SkTileMode::kClamp,
					SkSamplingOptions(SkFilterMode::kLinear, SkMipmapMode::kLinear), &local);
			}
		}
	}
	builder.child("kineTexture") = texture ? texture : SkShaders::Color(SK_ColorWHITE);
	builder.uniform("kineTextured") = texture ? 1.0f : 0.0f;

	for (size_t index = 0; index < drawCount; ++index) {
		const KineSkiaParticleDraw &draw = draws[index];
		if (!std::isfinite(draw.halfSize) || draw.halfSize <= 0.0f ||
			!std::isfinite(draw.opacity) || draw.opacity <= 0.0f) {
			continue;
		}
		const KineSkiaParticleState &state = states[index];
		const float brightness = std::isfinite(draw.brightness) ? draw.brightness : 1.0f;
		builder.uniform("kineSource") = SkV4{draw.srcX, draw.srcY, draw.srcWidth, draw.srcHeight};
		builder.uniform("kineColor") = SkV4{
			draw.red * brightness, draw.green * brightness, draw.blue * brightness, std::min(draw.opacity, 1.0f)};
		builder.uniform("kineState") = SkV4{state.age, state.lifetime, state.seed, state.time};
		builder.uniform("kineHalfSize") = draw.halfSize;

		SkPaint paint;
		paint.setAntiAlias(true);
		paint.setShader(builder.makeShader());
		if (draw.blendMode != 3) {
			paint.setBlendMode(static_cast<SkBlendMode>(draw.blendMode));
		}
		canvas->save();
		canvas->translate(draw.x, draw.y);
		canvas->rotate(draw.rotation);
		canvas->scale(draw.scaleX, draw.scaleY);
		canvas->drawRect(
			SkRect::MakeLTRB(-draw.halfSize, -draw.halfSize, draw.halfSize, draw.halfSize), paint);
		canvas->restore();
	}
	builder.child("kineTexture") = nullptr;
}

KINE_SKIA_API void Kine_Skia_Surface_DrawParticleBatch(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	const KineSkiaParticleDraw *draws,
	size_t drawCount) {
	if (!surface || !surface->surface || !image || !draws || drawCount == 0) {
		return;
	}

	kine_skia_image_advance_animation(image);
	SkCanvas *canvas = kine_skia_canvas(surface);
	if (!canvas) {
		return;
	}

	for (size_t index = 0; index < drawCount; ++index) {
		const KineSkiaParticleDraw &draw = draws[index];
		if (!std::isfinite(draw.halfSize) || draw.halfSize <= 0.0f ||
			!std::isfinite(draw.opacity) || draw.opacity <= 0.0f) {
			continue;
		}

		const uint8_t red = static_cast<uint8_t>(
			std::round(std::clamp(draw.red, 0.0f, 1.0f) * 255.0f));
		const uint8_t green = static_cast<uint8_t>(
			std::round(std::clamp(draw.green, 0.0f, 1.0f) * 255.0f));
		const uint8_t blue = static_cast<uint8_t>(
			std::round(std::clamp(draw.blue, 0.0f, 1.0f) * 255.0f));
		const uint8_t alpha = static_cast<uint8_t>(
			std::round(std::clamp(draw.opacity, 0.0f, 1.0f) * 255.0f));
		if (alpha == 0) {
			continue;
		}

		const bool hasTint = red != 255 || green != 255 || blue != 255;
		const bool hasBrightness =
			std::isfinite(draw.brightness) &&
			std::abs(draw.brightness - 1.0f) > 0.0001f;
		sk_sp<SkColorFilter> tintFilter;
		if (hasTint || hasBrightness) {
			const float rScale =
				(hasTint ? red / 255.0f : 1.0f) *
				(hasBrightness ? draw.brightness : 1.0f);
			const float gScale =
				(hasTint ? green / 255.0f : 1.0f) *
				(hasBrightness ? draw.brightness : 1.0f);
			const float bScale =
				(hasTint ? blue / 255.0f : 1.0f) *
				(hasBrightness ? draw.brightness : 1.0f);
			const float colorMatrix[20] = {
				rScale, 0, 0, 0, 0,
				0, gScale, 0, 0, 0,
				0, 0, bScale, 0, 0,
				0, 0, 0, 1, 0,
			};
			tintFilter = SkColorFilters::Matrix(colorMatrix);
		}

		const float halfSize = draw.halfSize;
		const float dstSize = halfSize * 2.0f;
		const SkRect localDst =
			SkRect::MakeXYWH(-halfSize, -halfSize, dstSize, dstSize);

		canvas->save();
		canvas->translate(draw.x, draw.y);
		canvas->rotate(draw.rotation);
		canvas->scale(draw.scaleX, draw.scaleY);

		if (image->svg) {
			if (draw.blendMode != 3) {
				SkPaint blendPaint;
				blendPaint.setBlendMode(
					static_cast<SkBlendMode>(draw.blendMode));
				canvas->saveLayer(&localDst, &blendPaint);
			}
			if (tintFilter) {
				SkPaint layerPaint;
				layerPaint.setColorFilter(tintFilter);
				canvas->saveLayer(&localDst, &layerPaint);
				kine_skia_draw_svg(
					canvas, image, -halfSize, -halfSize,
					dstSize, dstSize, alpha);
				canvas->restore();
			} else {
				kine_skia_draw_svg(
					canvas, image, -halfSize, -halfSize,
					dstSize, dstSize, alpha);
			}
			if (draw.blendMode != 3) {
				canvas->restore();
			}
		} else if (image->image) {
			const float imageWidth = image->width;
			const float imageHeight = image->height;
			float sx = draw.srcX;
			float sy = draw.srcY;
			float sw = draw.srcWidth;
			float sh = draw.srcHeight;
			if (sw <= 0.0f) sw = imageWidth - sx;
			if (sh <= 0.0f) sh = imageHeight - sy;
			if (sw <= 0.0f || sh <= 0.0f) {
				sx = 0.0f;
				sy = 0.0f;
				sw = imageWidth;
				sh = imageHeight;
			}
			sx = std::clamp(sx, 0.0f, std::max(0.0f, imageWidth - 1.0f));
			sy = std::clamp(sy, 0.0f, std::max(0.0f, imageHeight - 1.0f));
			sw = std::min(sw, imageWidth - sx);
			sh = std::min(sh, imageHeight - sy);
			if (sw > 0.0f && sh > 0.0f) {
				SkPaint paint;
				paint.setAntiAlias(true);
				paint.setAlphaf(alpha / 255.0f);
				if (draw.blendMode != 3) {
					paint.setBlendMode(
						static_cast<SkBlendMode>(draw.blendMode));
				}
				if (tintFilter) {
					paint.setColorFilter(tintFilter);
				}
				const SkRect src = SkRect::MakeXYWH(sx, sy, sw, sh);
				canvas->drawImageRect(
					image->image, src, localDst,
					SkSamplingOptions(SkFilterMode::kLinear),
					&paint,
					image->strictSourceRect
						? SkCanvas::kStrict_SrcRectConstraint
						: SkCanvas::kFast_SrcRectConstraint);
			}
		}

		canvas->restore();
	}
}

KINE_SKIA_API void Kine_Skia_Surface_DrawImageScaled(
	KineSkiaSurface *surface,
	KineSkiaImage *image,
	float srcX, float srcY, float srcWidth, float srcHeight,
	float dstX, float dstY, float dstWidth, float dstHeight,
	float tileSizeX, float tileSizeY,
	int scaleType,
	int resample,
	uint8_t r, uint8_t g, uint8_t b, uint8_t colorA,
	uint8_t alpha) {
	Kine_Skia_Surface_DrawImageScaledEx(
		surface, image,
		srcX, srcY, srcWidth, srcHeight,
		dstX, dstY, dstWidth, dstHeight,
		tileSizeX, tileSizeY,
		scaleType, resample,
		r, g, b, colorA, alpha,
		3, 1.0f, 0.0f, 0.0f);
}
}
