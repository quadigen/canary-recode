extern "C++" {

static constexpr int KINE_EFFECT_WEATHER = 23;
static constexpr uint8_t KINE_RAIN_COVER_LAYER = 128;
static constexpr uint32_t KINE_RAIN_DROPS = 16000;
static constexpr uint32_t KINE_RAIN_SPLASHES = 3000;
static constexpr uint32_t KINE_RAIN_COVER_SIZE = 1024, KINE_SNOW_COVER_SIZE = 2048;
static constexpr size_t KINE_RAIN_MAX_COVERS = 64;
static constexpr double KINE_RAIN_REACH = 52.0;
static constexpr double KINE_RAIN_CEILING = 150.0;

struct KineRainState {
    Material *material = nullptr, *coverMaterial = nullptr;
    MaterialInstance *mi = nullptr, *flakeMi = nullptr, *coverMi = nullptr;
    VertexBuffer *vb = nullptr, *coverVb = nullptr;
    IndexBuffer *ib = nullptr, *coverIb = nullptr;
    InstanceBuffer *coverInstances = nullptr;
    Texture *depth = nullptr, *color = nullptr;
    RenderTarget *target = nullptr;
    View *view = nullptr;
    Camera *camera = nullptr;
    Entity entity, flakeEntity, coverEntity, cameraEntity;
    size_t covers = 0;
    uint32_t coverSize = 0;
};

static void kine_destroy_rain(KineFilamentContext *ctx) {
    KineRainState *state = ctx->rain;
    if (!state) return;
    ctx->rain = nullptr;
    for (Entity entity : {state->entity, state->flakeEntity, state->coverEntity}) {
        if (entity.isNull()) continue;
        ctx->scene->remove(entity);
        ctx->engine->destroy(entity);
        EntityManager::get().destroy(entity);
    }
    if (state->view) ctx->engine->destroy(state->view);
    if (!state->cameraEntity.isNull()) {
        ctx->engine->destroyCameraComponent(state->cameraEntity);
        EntityManager::get().destroy(state->cameraEntity);
    }
    for (MaterialInstance *mi : {state->mi, state->flakeMi, state->coverMi}) if (mi) ctx->engine->destroy(mi);
    if (state->material) ctx->engine->destroy(state->material);
    if (state->coverMaterial) ctx->engine->destroy(state->coverMaterial);
    if (state->target) ctx->engine->destroy(state->target);
    if (state->depth) ctx->engine->destroy(state->depth);
    if (state->color) ctx->engine->destroy(state->color);
    if (state->coverInstances) ctx->engine->destroy(state->coverInstances);
    for (VertexBuffer *buffer : {state->vb, state->coverVb}) if (buffer) ctx->engine->destroy(buffer);
    for (IndexBuffer *buffer : {state->ib, state->coverIb}) if (buffer) ctx->engine->destroy(buffer);
    delete state;
}

static VertexBuffer *kine_rain_vertices(Engine &engine, std::vector<math::float3> points) {
    auto *data = new std::vector<math::float3>(std::move(points));
    auto *buffer = VertexBuffer::Builder().vertexCount(uint32_t(data->size())).bufferCount(1)
            .attribute(VertexAttribute::POSITION, 0, VertexBuffer::AttributeType::FLOAT3).build(engine);
    buffer->setBufferAt(engine, 0, VertexBuffer::BufferDescriptor(data->data(), data->size() * sizeof(math::float3),
            [](void *, size_t, void *user) { delete static_cast<std::vector<math::float3> *>(user); }, data));
    return buffer;
}

static IndexBuffer *kine_rain_indices(Engine &engine, std::vector<uint32_t> indices) {
    auto *data = new std::vector<uint32_t>(std::move(indices));
    auto *buffer = IndexBuffer::Builder().indexCount(uint32_t(data->size()))
            .bufferType(IndexBuffer::IndexType::UINT).build(engine);
    buffer->setBuffer(engine, IndexBuffer::BufferDescriptor(data->data(), data->size() * sizeof(uint32_t),
            [](void *, size_t, void *user) { delete static_cast<std::vector<uint32_t> *>(user); }, data));
    return buffer;
}

#include "kine_snow.inc"

static bool kine_create_rain(KineFilamentContext *ctx, uint32_t coverSize) {
    if (ctx->rain && ctx->rain->coverSize == coverSize) return true;
    kine_destroy_rain(ctx);
    auto *state = ctx->rain = new KineRainState();
    state->coverSize = coverSize;
    Engine &engine = *ctx->engine;
    state->material = Material::Builder().package(KINE_RAIN_PACKAGE_KINE_RAIN_DATA, KINE_RAIN_PACKAGE_KINE_RAIN_SIZE)
            .build(engine);
    state->coverMaterial = Material::Builder()
            .package(KINE_RAIN_COVER_PACKAGE_KINE_RAIN_COVER_DATA, KINE_RAIN_COVER_PACKAGE_KINE_RAIN_COVER_SIZE)
            .build(engine);
    state->depth = Texture::Builder().width(coverSize).height(coverSize).levels(1)
            .format(Texture::InternalFormat::DEPTH32F)
            .usage(Texture::Usage::DEPTH_ATTACHMENT | Texture::Usage::SAMPLEABLE).build(engine);
    state->color = Texture::Builder().width(coverSize).height(coverSize).levels(1)
            .format(Texture::InternalFormat::RGBA8).usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE)
            .build(engine);
    if (state->depth && state->color)
        state->target = RenderTarget::Builder().texture(RenderTarget::AttachmentPoint::COLOR, state->color)
                .texture(RenderTarget::AttachmentPoint::DEPTH, state->depth).build(engine);
    if (!state->material || !state->coverMaterial || !state->target) {
        fprintf(stderr, "[Kine] failed to create the rain\n");
        kine_destroy_rain(ctx);
        return false;
    }
    std::vector<math::float3> points;
    std::vector<uint32_t> indices;
    points.reserve((KINE_RAIN_DROPS + KINE_RAIN_SPLASHES) * 4);
    indices.reserve((KINE_RAIN_DROPS + KINE_RAIN_SPLASHES) * 6);
    for (uint32_t i = 0; i < KINE_RAIN_DROPS + KINE_RAIN_SPLASHES; ++i) {
        const bool splash = i >= KINE_RAIN_DROPS;
        const float id = float(splash ? (i - KINE_RAIN_DROPS) * 2 + 1 : i * 2), low = splash ? -0.1f : 0.0f;
        const uint32_t first = uint32_t(points.size());
        points.insert(points.end(), {{-1, low, id}, {1, low, id}, {1, 1, id}, {-1, 1, id}});
        for (uint32_t corner : {0u, 1u, 2u, 0u, 2u, 3u}) indices.push_back(first + corner);
    }
    state->vb = kine_rain_vertices(engine, std::move(points));
    state->ib = kine_rain_indices(engine, std::move(indices));
    std::vector<math::float3> corners;
    for (int i = 0; i < 8; ++i) corners.push_back({i & 1 ? 1.f : -1.f, i & 2 ? 1.f : -1.f, i & 4 ? 1.f : -1.f});
    state->coverVb = kine_rain_vertices(engine, std::move(corners));
    state->coverIb = kine_rain_indices(engine, {0, 1, 3, 0, 3, 2, 4, 5, 7, 4, 7, 6, 0, 1, 5, 0, 5, 4,
            2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 3, 7, 1, 7, 5});
    state->coverInstances = InstanceBuffer::Builder(KINE_RAIN_MAX_COVERS).build(engine);

    state->mi = state->material->createInstance();
    state->flakeMi = state->material->createInstance();
    state->coverMi = state->coverMaterial->createInstance();
    for (const bool flakes : {false, true}) {
        Entity &entity = flakes ? state->flakeEntity : state->entity;
        entity = EntityManager::get().create();
        RenderableManager::Builder(1).boundingBox({{0, 0, 0}, {1, 1, 1}}).material(0, flakes ? state->flakeMi : state->mi)
                .geometry(0, RenderableManager::PrimitiveType::TRIANGLES, state->vb, state->ib)
                .layerMask(0xff, 2).culling(false).castShadows(false).receiveShadows(false).fog(false).priority(6)
                .build(engine, entity);
    }

    state->cameraEntity = EntityManager::get().create();
    state->camera = engine.createCamera(state->cameraEntity);
    state->view = engine.createView();
    state->view->setScene(ctx->scene);
    state->view->setCamera(state->camera);
    state->view->setViewport({0, 0, coverSize, coverSize});
    state->view->setRenderTarget(state->target);
    state->view->setVisibleLayers(0xff, KINE_WATER_CONTACT_LAYER | KINE_RAIN_COVER_LAYER);
    state->view->setShadowingEnabled(false);
    state->view->setPostProcessingEnabled(false);
    return true;
}

static void kine_update_rain_covers(KineFilamentContext *ctx, KineRainState *state, const math::double3 &eye, double reach) {
    struct Cover {
        double distance;
        bool water;
        math::mat4f transform;
    };
    std::vector<Cover> covers;
    for (const auto &[key, batch] : ctx->builtBatches) {
        if (batch.lastUsedFrame != ctx->batchFrame || batch.detached || batch.rainCovers.empty()) continue;
        const Box &local = key.mesh->localBounds;
        for (const auto &transform : batch.rainCovers) {
            math::mat4 world = math::mat4::translation(math::double3{key.originX, key.originY, key.originZ}) *
                    math::mat4(transform) * math::mat4::translation(math::double3(local.center)) *
                    math::mat4::scaling(math::double3(local.halfExtent));
            const double x = std::max(std::abs(world[3].x - eye.x) - std::abs(world[0].x) - std::abs(world[1].x) -
                    std::abs(world[2].x), 0.0);
            const double z = std::max(std::abs(world[3].z - eye.z) - std::abs(world[0].z) - std::abs(world[1].z) -
                    std::abs(world[2].z), 0.0);
            if (x > reach || z > reach) continue;
            world[3].xyz -= eye;
            covers.push_back({x * x + z * z, key.materialKind == KINE_MAT_WATER, math::mat4f(world)});
        }
    }
    const size_t count = std::min(covers.size(), KINE_RAIN_MAX_COVERS);
    std::partial_sort(covers.begin(), covers.begin() + long(count), covers.end(),
            [](const auto &a, const auto &b) { return a.distance < b.distance; });
    const auto glass = std::partition(covers.begin(), covers.begin() + long(count),
            [](const Cover &cover) { return cover.water; });
    state->coverMi->setParameter("waterCount", int(glass - covers.begin()));
    if (count != state->covers) {
        if (state->covers) {
            ctx->scene->remove(state->coverEntity);
            ctx->engine->destroy(state->coverEntity);
            EntityManager::get().destroy(state->coverEntity);
            state->coverEntity = {};
        }
        state->covers = count;
        if (count) {
            state->coverEntity = EntityManager::get().create();
            RenderableManager::Builder(1).boundingBox({{0, 0, 0}, {1, 1, 1}})
                    .material(0, state->coverMi)
                    .geometry(0, RenderableManager::PrimitiveType::TRIANGLES, state->coverVb, state->coverIb)
                    .instances(count, state->coverInstances).layerMask(0xff, KINE_RAIN_COVER_LAYER)
                    .culling(false).castShadows(false).receiveShadows(false).build(*ctx->engine, state->coverEntity);
            ctx->scene->addEntity(state->coverEntity);
        }
    }
    if (!count) return;
    std::vector<math::mat4f> transforms;
    for (size_t i = 0; i < count; ++i) transforms.push_back(covers[i].transform);
    state->coverInstances->setLocalTransforms(transforms.data(), count, 0);
    auto &tm = ctx->engine->getTransformManager();
    if (!tm.hasComponent(state->coverEntity)) tm.create(state->coverEntity);
    tm.setTransform(tm.getInstance(state->coverEntity), math::mat4::translation(eye));
}

static void kine_show_rain(KineFilamentContext *ctx, Entity entity, bool shown) {
    if (shown == ctx->scene->hasEntity(entity)) return;
    if (shown) ctx->scene->addEntity(entity);
    else ctx->scene->remove(entity);
}

static void kine_update_rain(KineFilamentContext *ctx, float deltaTime) {
    const auto &weather = ctx->advancedEffects[KINE_EFFECT_WEATHER];
    const float rain = weather.enabled ? std::clamp(weather.values[2], 0.0f, 1.0f) : 0.0f;
    const float snow = weather.enabled ? std::clamp(weather.values[3], 0.0f, 1.0f) : 0.0f;
    if ((rain <= 0.0f && snow <= 0.0f) || !ctx->renderWorld || !ctx->camera) {
        kine_destroy_rain(ctx);
        kine_destroy_snow(ctx);
        return;
    }
    const double reach = kine_snow_depth(ctx) >= 0.01f ?
            std::max(double(kine_snow_distance(ctx)) + KINE_SNOW_MARGIN, KINE_RAIN_REACH) : KINE_RAIN_REACH;
    if (!kine_create_rain(ctx, reach > KINE_RAIN_REACH * 1.5 ? KINE_SNOW_COVER_SIZE : KINE_RAIN_COVER_SIZE)) return;
    KineRainState *state = ctx->rain;
    const math::mat4 model = ctx->camera->getModelMatrix();
    const math::double3 eye = model[3].xyz;
    const math::double3 velocity = snow > 0.0f ? math::double3{0, -9.0, 0} : math::double3{0.7, -9.0, 0.35};
    const math::double3 upwards = -normalize(velocity);
    kine_update_rain_covers(ctx, state, eye, reach);
    kine_update_snow(ctx, eye, deltaTime);

    const double texel = 2 * reach / state->coverSize;
    constexpr double near = 0.1, far = KINE_RAIN_CEILING * 2;
    state->camera->lookAt(eye + upwards * KINE_RAIN_CEILING, eye, {0, 0, 1});
    const math::mat4 oriented = state->camera->getModelMatrix();
    const double shiftX = std::remainder(dot(eye, oriented[0].xyz), texel);
    const double shiftY = std::remainder(dot(eye, oriented[1].xyz), texel);
    const math::double3 anchor = eye - oriented[0].xyz * shiftX - oriented[1].xyz * shiftY;
    state->camera->lookAt(anchor + upwards * KINE_RAIN_CEILING, anchor, {0, 0, 1});
    state->camera->setProjection(Camera::Projection::ORTHO, -reach, reach,
            -reach, reach, near, far);

    const math::mat4 projection = ctx->camera->getProjectionMatrix();
    const int height = std::max(1, ctx->viewportHeight > 0 ? ctx->viewportHeight : ctx->height);
    const float sky = std::max({ctx->skyColor.r, ctx->skyColor.g, ctx->skyColor.b});
    const math::float3 rainLight = math::float3{ctx->skyColor.r, ctx->skyColor.g, ctx->skyColor.b} * 0.55f +
            math::float3{0.62f, 0.68f, 0.75f} * (sky * 0.6f + 0.03f);
    const math::float3 snowLight = math::float3{0.95f, 0.97f, 1.0f} * (sky * 1.1f + 0.05f);
    const TextureSampler nearest(TextureSampler::MinFilter::NEAREST, TextureSampler::MagFilter::NEAREST,
            TextureSampler::WrapMode::CLAMP_TO_EDGE);
    auto &tm = ctx->engine->getTransformManager();
    for (const bool flakes : {false, true}) {
        const Entity entity = flakes ? state->flakeEntity : state->entity;
        const float amount = flakes ? snow : rain;
        kine_show_rain(ctx, entity, amount > 0.0f && !ctx->underwater);
        if (!tm.hasComponent(entity)) tm.create(entity);
        tm.setTransform(tm.getInstance(entity), math::mat4::translation(eye));
        MaterialInstance *mi = flakes ? state->flakeMi : state->mi;
        const math::double3 speed = flakes ? math::double3{0.5, -2.4, 0.3} : velocity;
        mi->setParameter("eye", math::float3(float(std::fmod(eye.x, 4200.0)), float(std::fmod(eye.y, 624.0)),
                float(std::fmod(eye.z, 4200.0))));
        mi->setParameter("fall", math::float3(speed * double(ctx->time)));
        mi->setParameter("velocity", math::float3(speed));
        mi->setParameter("time", ctx->time);
        mi->setParameter("amount", amount);
        mi->setParameter("flakes", flakes);
        mi->setParameter("pixelAngle", float(2.0 / (std::max(projection[1][1], 1e-6) * height)));
        mi->setParameter("light", flakes ? snowLight : rainLight);
    }
    for (MaterialInstance *mi : {state->mi, state->flakeMi, ctx->snow ? ctx->snow->mi : nullptr}) {
        if (!mi) continue;
        mi->setParameter("coverRight", math::float3(oriented[0].xyz / (2 * reach)));
        mi->setParameter("coverUp", math::float3(oriented[1].xyz / (2 * reach)));
        mi->setParameter("coverDirection", math::float3(upwards));
        mi->setParameter("coverShift", math::float2(float(shiftX), float(shiftY)) / float(2 * reach));
        mi->setParameter("coverDepthRange", math::float2{float((far - KINE_RAIN_CEILING) / (far - near)),
                float(1 / (far - near))});
        mi->setParameter("cover", state->depth, nearest);
    }
    if (ctx->snow) ctx->snow->mi->setParameter("coverKind", state->color, nearest);
}

static void kine_render_rain_cover(KineFilamentContext *ctx) {
    if (!ctx->rain) return;
    std::vector<RenderableManager::Instance> movers;
    auto &rm = ctx->engine->getRenderableManager();
    if (ctx->snow) {
        for (const auto &[key, batch] : ctx->builtBatches) {
            if (!key.snowMover || batch.detached) continue;
            for (const auto &chunk : batch.chunks) {
                const auto renderable = rm.getInstance(chunk.entity);
                if (renderable.isValid()) movers.push_back(renderable);
            }
        }
    }
    for (const auto renderable : movers) rm.setLayerMask(renderable, KINE_WATER_CONTACT_LAYER, 0);
    ctx->renderer->render(ctx->rain->view);
    for (const auto renderable : movers)
        rm.setLayerMask(renderable, KINE_WATER_CONTACT_LAYER, KINE_WATER_CONTACT_LAYER);
}

}

KINE_API void Kine_Filament_SetSnowPushers(KineFilamentContext *ctx, const KineFilamentSnowPusher *pushers, int count) {
    if (!ctx) return;
    ctx->snowPushers.clear();
    for (int i = 0; pushers && i < std::min(count, KINE_MAX_SNOW_PUSHERS); ++i) {
        const auto &pusher = pushers[i];
        const float *axes = &pusher.axes[0][0];
        if (std::all_of(pusher.position, pusher.position + 3, [](double value) { return std::isfinite(value); }) &&
                std::all_of(axes, axes + 9, [](float value) { return std::isfinite(value); }) &&
                std::isfinite(pusher.ground))
            ctx->snowPushers.push_back(pusher);
    }
}
