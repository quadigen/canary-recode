struct KineMirrorSlot {
    uint64_t id = 0;
    View *view = nullptr;
    Camera *camera = nullptr;
    Entity cameraEntity, quad;
    Texture *color = nullptr, *depth = nullptr;
    RenderTarget *target = nullptr;
    MaterialInstance *material = nullptr;
    int width = 0, height = 0;
    uint64_t lastUsedFrame = 0;
    bool active = false;
};

static constexpr size_t KINE_MAX_ACTIVE_MIRRORS = 4;

static void kine_release_mirror_target(KineFilamentContext *ctx, KineMirrorSlot &slot) {
    if (slot.target) ctx->engine->destroy(slot.target);
    if (slot.color) ctx->engine->destroy(slot.color);
    if (slot.depth) ctx->engine->destroy(slot.depth);
    slot.target = nullptr;
    slot.color = slot.depth = nullptr;
    slot.width = slot.height = 0;
}

static void kine_destroy_mirror_slot(KineFilamentContext *ctx, KineMirrorSlot &slot) {
    if (!slot.quad.isNull()) {
        ctx->scene->remove(slot.quad);
        ctx->engine->destroy(slot.quad);
        EntityManager::get().destroy(slot.quad);
    }
    if (slot.material) ctx->engine->destroy(slot.material);
    if (slot.view) ctx->engine->destroy(slot.view);
    kine_release_mirror_target(ctx, slot);
    if (!slot.cameraEntity.isNull()) {
        ctx->engine->destroyCameraComponent(slot.cameraEntity);
        EntityManager::get().destroy(slot.cameraEntity);
    }
}

static void kine_destroy_mirrors(KineFilamentContext *ctx) {
    for (auto &slot : ctx->mirrorSlots) kine_destroy_mirror_slot(ctx, *slot);
    ctx->mirrorSlots.clear();
    ctx->mirrorsActive = 0;
}

static KineMirrorSlot *kine_acquire_mirror_slot(KineFilamentContext *ctx, uint64_t id) {
    for (auto &slot : ctx->mirrorSlots)
        if (slot->id == id) return slot.get();
    auto slot = std::make_unique<KineMirrorSlot>();
    slot->id = id;
    slot->material = ctx->mirrorMaterial->createInstance();
    slot->cameraEntity = EntityManager::get().create();
    slot->camera = ctx->engine->createCamera(slot->cameraEntity);
    slot->view = ctx->engine->createView();
    slot->view->setScene(ctx->scene);
    slot->view->setCamera(slot->camera);
    slot->view->setPostProcessingEnabled(false);
    slot->view->setDynamicLightingOptions(0.1f, 500.0f);
    slot->view->setVisibleLayers(0xff, 1 | KINE_HIDDEN_LAYER);
    slot->quad = EntityManager::get().create();
    const auto *mesh = ctx->particleQuadMesh;
    RenderableManager::Builder(1)
            .boundingBox({{0.0f, 0.0f, 0.0f}, {0.5f, 0.5f, 0.01f}})
            .geometry(0, RenderableManager::PrimitiveType::TRIANGLES, mesh->vb, mesh->ib, 0, mesh->indexCount)
            .material(0, slot->material)
            .layerMask(0xff, KINE_REFRACTIVE_LAYER)
            .castShadows(false).receiveShadows(false)
            .build(*ctx->engine, slot->quad);
    ctx->engine->getTransformManager().create(slot->quad);
    ctx->mirrorSlots.push_back(std::move(slot));
    return ctx->mirrorSlots.back().get();
}

static bool kine_size_mirror_target(KineFilamentContext *ctx, KineMirrorSlot &slot, int width, int height) {
    constexpr int step = 128;
    const int wantedWidth = (width + step - 1) / step * step, wantedHeight = (height + step - 1) / step * step;
    const bool fits = slot.width >= wantedWidth && slot.height >= wantedHeight;
    const bool wasteful = int64_t(slot.width) * slot.height > int64_t(wantedWidth) * wantedHeight * 4;
    if (slot.target && fits && !wasteful) return true;
    const int nextWidth = wasteful ? wantedWidth : std::max(slot.width, wantedWidth);
    const int nextHeight = wasteful ? wantedHeight : std::max(slot.height, wantedHeight);
    slot.view->setRenderTarget(nullptr);
    slot.material->setParameter("reflection", ctx->whiteTex, TextureSampler());
    kine_release_mirror_target(ctx, slot);
    slot.color = Texture::Builder().width(nextWidth).height(nextHeight).levels(1)
            .format(Texture::InternalFormat::RGBA16F)
            .usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE).build(*ctx->engine);
    slot.depth = Texture::Builder().width(nextWidth).height(nextHeight).levels(1)
            .format(Texture::InternalFormat::DEPTH32F)
            .usage(Texture::Usage::DEPTH_ATTACHMENT).build(*ctx->engine);
    slot.target = RenderTarget::Builder()
            .texture(RenderTarget::AttachmentPoint::COLOR, slot.color)
            .texture(RenderTarget::AttachmentPoint::DEPTH, slot.depth).build(*ctx->engine);
    if (!slot.target) {
        kine_release_mirror_target(ctx, slot);
        return false;
    }
    slot.width = nextWidth;
    slot.height = nextHeight;
    slot.view->setRenderTarget(slot.target);
    return true;
}

struct KineMirrorView {
    const KineFilamentMirrorItem *item;
    math::double3 position, normal;
    math::mat4 model, crop;
    double fractionX, fractionY, score;
};

static bool kine_measure_mirror(const KineFilamentMirrorItem &item, const math::mat4 &cameraModel,
        const math::mat4 &projection, KineMirrorView &out) {
    const math::double3 eye = cameraModel[3].xyz;
    out.item = &item;
    out.normal = normalize(math::double3{item.normal[0], item.normal[1], item.normal[2]});
    out.position = {item.position[0], item.position[1], item.position[2]};
    const double range = dot(eye - out.position, out.normal);
    if (!(range > 0.02) || !(item.size[0] > 0.0f) || !(item.size[1] > 0.0f)) return false;
    const auto reflect = [&](const math::double3 &v) { return v - out.normal * (2.0 * dot(v, out.normal)); };
    const math::double3 mirroredEye = eye - out.normal * (2.0 * range);
    const math::double3 backward = reflect(cameraModel[2].xyz), up = reflect(cameraModel[1].xyz);
    out.model = math::mat4(math::double4{cross(up, backward), 0.0}, math::double4{up, 0.0},
            math::double4{backward, 0.0}, math::double4{mirroredEye, 1.0});
    const math::mat4 clipFromWorld = projection * inverse(out.model);
    const math::double3 right = math::double3{item.right[0], item.right[1], item.right[2]} * (item.size[0] * 0.5);
    const math::double3 top = math::double3{item.up[0], item.up[1], item.up[2]} * (item.size[1] * 0.5);
    math::double2 low(1.0), high(-1.0);
    for (int corner = 0; corner < 4; ++corner) {
        const math::double3 point = out.position + right * (corner & 1 ? 1.0 : -1.0) + top * (corner & 2 ? 1.0 : -1.0);
        const math::double4 clip = clipFromWorld * math::double4{point, 1.0};
        if (clip.w <= 0.01) {
            low = math::double2(-1.0);
            high = math::double2(1.0);
            break;
        }
        low = min(low, clip.xy / clip.w);
        high = max(high, clip.xy / clip.w);
    }
    low = max(low - 0.01, math::double2(-1.0));
    high = min(high + 0.01, math::double2(1.0));
    if (high.x - low.x < 0.004 || high.y - low.y < 0.004) return false;
    out.fractionX = (high.x - low.x) * 0.5;
    out.fractionY = (high.y - low.y) * 0.5;
    out.crop = math::mat4::scaling(math::double3{1.0 / out.fractionX, 1.0 / out.fractionY, 1.0}) *
            math::mat4::translation(math::double3{-(low.x + high.x) * 0.5, -(low.y + high.y) * 0.5, 0.0});
    out.score = out.fractionX * out.fractionY;
    return true;
}

static void kine_prepare_mirrors(KineFilamentContext *ctx) {
    ctx->mirrorsActive = 0;
    for (auto &slot : ctx->mirrorSlots) slot->active = false;
    std::vector<KineMirrorView> visible;
    if (ctx->renderWorld && ctx->camera && ctx->mirrorMaterial && ctx->particleQuadMesh && !ctx->xr) {
        const math::mat4 cameraModel = ctx->camera->getModelMatrix(), projection = ctx->camera->getProjectionMatrix();
        for (const auto &item : ctx->mirrorItems) {
            KineMirrorView view;
            if (!kine_measure_mirror(item, cameraModel, projection, view)) continue;
            for (const auto &slot : ctx->mirrorSlots)
                if (slot->id == item.id && slot->lastUsedFrame + 1 >= ctx->batchFrame) view.score *= 1.25;
            visible.push_back(view);
        }
        std::sort(visible.begin(), visible.end(), [](const auto &a, const auto &b) { return a.score > b.score; });
        if (visible.size() > KINE_MAX_ACTIVE_MIRRORS) visible.resize(KINE_MAX_ACTIVE_MIRRORS);
    }
    const int screenWidth = ctx->viewportWidth > 0 ? ctx->viewportWidth : ctx->width;
    const int screenHeight = ctx->viewportHeight > 0 ? ctx->viewportHeight : ctx->height;
    auto &transforms = ctx->engine->getTransformManager();
    for (const auto &view : visible) {
        const auto &item = *view.item;
        auto &slot = *kine_acquire_mirror_slot(ctx, item.id);
        const double resolution = std::clamp(double(item.resolution), 0.1, 1.0);
        const int width = std::max(16, int(std::ceil(screenWidth * view.fractionX * resolution)));
        const int height = std::max(16, int(std::ceil(screenHeight * view.fractionY * resolution)));
        if (!kine_size_mirror_target(ctx, slot, width, height)) continue;
        slot.view->setViewport({0, 0, uint32_t(width), uint32_t(height)});
        slot.view->setShadowingEnabled(item.shadows != 0 && ctx->view->isShadowingEnabled());
        slot.view->setShadowType(ctx->view->getShadowType());
        slot.view->setFogOptions(ctx->view->getFogOptions());

        const math::mat4 projection = ctx->camera->getProjectionMatrix();
        const math::double4 plane = transpose(view.model) *
                math::double4{view.normal, -dot(view.normal, view.position) - 0.001};
        slot.camera->setModelMatrix(view.model);
        slot.camera->setCustomProjection(view.crop * kine_oblique_projection(projection, plane),
                view.crop * ctx->camera->getCullingProjectionMatrix(), ctx->camera->getNear(),
                ctx->camera->getCullingFar());
        slot.camera->setExposure(ctx->camera->getAperture(), ctx->camera->getShutterSpeed(),
                ctx->camera->getSensitivity());

        const math::double3 eye = ctx->camera->getModelMatrix()[3].xyz;
        const double lift = 0.01 + length(eye - view.position) * 0.0004;
        const math::double3 right{item.right[0], item.right[1], item.right[2]}, up{item.up[0], item.up[1], item.up[2]};
        transforms.setTransform(transforms.getInstance(slot.quad), math::mat4(
                math::double4{right * double(item.size[0]), 0.0}, math::double4{up * double(item.size[1]), 0.0},
                math::double4{view.normal, 0.0}, math::double4{view.position + view.normal * lift, 1.0}));

        const math::float2 scale{float(width) / slot.width, float(height) / slot.height};
        slot.material->setParameter("reflection", slot.color, TextureSampler(TextureSampler::MinFilter::LINEAR,
                TextureSampler::MagFilter::LINEAR, TextureSampler::WrapMode::CLAMP_TO_EDGE));
        slot.material->setParameter("clipFromWorld", math::mat4f(view.crop * projection * inverse(view.model) *
                math::mat4::translation(eye)));
        slot.material->setParameter("eye", math::float3(eye));
        slot.material->setParameter("uvScale", scale);
        slot.material->setParameter("texel", math::float2{0.5f / slot.width, 0.5f / slot.height});
        slot.material->setParameter("tint", math::float3{item.tint[0], item.tint[1], item.tint[2]});
        slot.material->setParameter("reflectivity", std::clamp(item.reflectivity, 0.0f, 1.0f));
        slot.active = true;
        slot.lastUsedFrame = ctx->batchFrame;
        ++ctx->mirrorsActive;
    }
    for (auto it = ctx->mirrorSlots.begin(); it != ctx->mirrorSlots.end();) {
        auto &slot = **it;
        const bool shown = ctx->scene->hasEntity(slot.quad);
        if (slot.active && !shown) ctx->scene->addEntity(slot.quad);
        if (!slot.active && shown) ctx->scene->remove(slot.quad);
        if (!slot.active && slot.lastUsedFrame + 120 < ctx->batchFrame) {
            kine_destroy_mirror_slot(ctx, slot);
            it = ctx->mirrorSlots.erase(it);
        } else ++it;
    }
}

static void kine_render_mirrors(KineFilamentContext *ctx) {
    Renderer::ClearOptions clear;
    clear.clear = true;
    clear.discard = true;
    clear.clearColor = ctx->skyColor;
    ctx->renderer->setClearOptions(clear);
    for (auto &slot : ctx->mirrorSlots)
        if (slot->active) ctx->renderer->render(slot->view);
}

KINE_API void Kine_Filament_SetMirrors(KineFilamentContext *ctx, const KineFilamentMirrorItem *items, uint32_t count) {
    static_assert(sizeof(KineFilamentMirrorItem) == 104, "KineFilamentMirrorItem ABI must match filament.odin");
    if (!ctx) return;
    ctx->mirrorItems.clear();
    if (items && count) ctx->mirrorItems.assign(items, items + count);
}

KINE_API uint32_t Kine_Filament_GetActiveMirrorCount(KineFilamentContext *ctx) {
    return ctx ? ctx->mirrorsActive : 0;
}
