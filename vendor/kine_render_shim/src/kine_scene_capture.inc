struct KineSceneCaptureImage {
	std::vector<uint8_t> pixels;
	int width = 0;
	int height = 0;
	uint64_t serial = 0;
	bool pending = false;
};

struct KineSceneCaptureRead {
	std::shared_ptr<KineSceneCaptureImage> image;
	int width;
	int height;
	bool bottomUp;
};

struct KineSceneCapture {
	Texture *color = nullptr;
	Texture *depth = nullptr;
	RenderTarget *target = nullptr;
	int width = 0;
	int height = 0;
	bool requested = false;
	std::shared_ptr<KineSceneCaptureImage> image = std::make_shared<KineSceneCaptureImage>();
};

static void kine_scene_capture_release_target(KineFilamentContext *ctx) {
	auto *capture = ctx->sceneCapture;
	if (capture->target)
		ctx->engine->destroy(capture->target);
	if (capture->color)
		ctx->engine->destroy(capture->color);
	if (capture->depth)
		ctx->engine->destroy(capture->depth);
	capture->target = nullptr;
	capture->color = nullptr;
	capture->depth = nullptr;
	capture->width = 0;
	capture->height = 0;
}

static void kine_destroy_scene_capture(KineFilamentContext *ctx) {
	if (!ctx->sceneCapture)
		return;
	kine_scene_capture_release_target(ctx);
	delete ctx->sceneCapture;
	ctx->sceneCapture = nullptr;
}

static bool kine_scene_capture_prepare(KineFilamentContext *ctx) {
	auto *capture = ctx->sceneCapture;
	if (capture->target && capture->width == ctx->width && capture->height == ctx->height)
		return true;
	kine_scene_capture_release_target(ctx);
	if (ctx->width <= 0 || ctx->height <= 0)
		return false;
	capture->color = Texture::Builder()
						 .width(uint32_t(ctx->width))
						 .height(uint32_t(ctx->height))
						 .levels(1)
						 .usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE | Texture::Usage::BLIT_SRC)
						 .format(Texture::InternalFormat::RGBA8)
						 .build(*ctx->engine);
	capture->depth = Texture::Builder()
						 .width(uint32_t(ctx->width))
						 .height(uint32_t(ctx->height))
						 .levels(1)
						 .usage(Texture::Usage::DEPTH_ATTACHMENT)
						 .format(Texture::InternalFormat::DEPTH32F)
						 .build(*ctx->engine);
	if (capture->color && capture->depth)
		capture->target = RenderTarget::Builder()
							  .texture(RenderTarget::AttachmentPoint::COLOR, capture->color)
							  .texture(RenderTarget::AttachmentPoint::DEPTH, capture->depth)
							  .build(*ctx->engine);
	if (!capture->target) {
		kine_scene_capture_release_target(ctx);
		return false;
	}
	capture->width = ctx->width;
	capture->height = ctx->height;
	return true;
}

static void kine_scene_capture_view(KineFilamentContext *ctx, View *view) {
	view->setRenderTarget(ctx->sceneCapture->target);
	ctx->renderer->render(view);
	view->setRenderTarget(ctx->renderTarget);
}

static void kine_render_scene_capture(KineFilamentContext *ctx, bool customPost, bool outline,
									  const Renderer::ClearOptions &restore) {
	auto *capture = ctx->sceneCapture;
	if (!capture || !capture->requested || capture->image->pending || !ctx->renderWorld)
		return;
	capture->requested = false;
	if (!kine_scene_capture_prepare(ctx))
		return;

	Renderer::ClearOptions options{};
	options.clear = true;
	options.discard = true;
	options.clearColor = ctx->skyColor;
	ctx->renderer->setClearOptions(options);
	kine_scene_capture_view(ctx, customPost ? ctx->postView : ctx->ssgi ? ctx->ssgi->view
																		: ctx->view);
	if (outline) {
		options.clear = false;
		options.discard = false;
		ctx->renderer->setClearOptions(options);
		kine_scene_capture_view(ctx, ctx->outlineView);
	}
	ctx->renderer->setClearOptions(restore);

	const int width = ctx->viewportWidth > 0 ? ctx->viewportWidth : ctx->width;
	const int height = ctx->viewportHeight > 0 ? ctx->viewportHeight : ctx->height;
	const int x = std::clamp(ctx->viewportX, 0, std::max(0, ctx->width - width));
	const int y = std::clamp(ctx->height - ctx->viewportY - height, 0, std::max(0, ctx->height - height));
	const size_t bytes = size_t(width) * size_t(height) * 4;
	auto *pixels = static_cast<uint8_t *>(std::malloc(bytes));
	if (!pixels)
		return;
	capture->image->pending = true;
	backend::PixelBufferDescriptor readback(
		pixels, bytes, backend::PixelDataFormat::RGBA, backend::PixelDataType::UBYTE,
		[](void *buffer, size_t, void *user) {
			std::unique_ptr<KineSceneCaptureRead> read(static_cast<KineSceneCaptureRead *>(user));
			auto &image = *read->image;
			const size_t stride = size_t(read->width) * 4;
			const auto *source = static_cast<const uint8_t *>(buffer);
			image.pixels.resize(stride * size_t(read->height));
			for (int row = 0; row < read->height; ++row) {
				const int sourceRow = read->bottomUp ? read->height - 1 - row : row;
				memcpy(image.pixels.data() + size_t(row) * stride, source + size_t(sourceRow) * stride, stride);
			}
			for (size_t i = 3; i < image.pixels.size(); i += 4)
				image.pixels[i] = 255;
			image.width = read->width;
			image.height = read->height;
			++image.serial;
			image.pending = false;
			std::free(buffer);
		},
		new KineSceneCaptureRead{capture->image, width, height,
								 ctx->engine->getBackend() == backend::Backend::OPENGL});
	ctx->renderer->readPixels(capture->target, uint32_t(x), uint32_t(y),
							  uint32_t(width), uint32_t(height), std::move(readback));
}
