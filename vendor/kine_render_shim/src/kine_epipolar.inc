extern "C++" {

static constexpr int KINE_EFFECT_EPIPOLAR = 27;

struct KineEpipolarState {
    Texture *color = nullptr;
    RenderTarget *target = nullptr;
    Material *material = nullptr;
    MaterialInstance *mi = nullptr;
    Scene *scene = nullptr;
    View *view = nullptr;
    Camera *camera = nullptr;
    Entity entity, cameraEntity;
    int samples = 0, lines = 0;
};

static bool kine_epipolar_active(const KineFilamentContext *ctx) {
    const auto &effect = ctx->advancedEffects[KINE_EFFECT_EPIPOLAR];
    return effect.enabled && effect.values[0] > 0.0f && effect.values[1] > 0.0f && ctx->sunIntensity > 0.0f;
}

static void kine_destroy_epipolar(KineFilamentContext *ctx, KineEpipolarState *&state) {
    if (!state) return;
    if (state->view) ctx->engine->destroy(state->view);
    if (state->scene) ctx->engine->destroy(state->scene);
    if (!state->entity.isNull()) {
        ctx->engine->destroy(state->entity);
        EntityManager::get().destroy(state->entity);
    }
    if (!state->cameraEntity.isNull()) {
        ctx->engine->destroyCameraComponent(state->cameraEntity);
        EntityManager::get().destroy(state->cameraEntity);
    }
    if (state->mi) ctx->engine->destroy(state->mi);
    if (state->material) ctx->engine->destroy(state->material);
    if (state->target) ctx->engine->destroy(state->target);
    if (state->color) ctx->engine->destroy(state->color);
    delete state;
    state = nullptr;
}

static bool kine_create_epipolar(KineFilamentContext *ctx, KineEpipolarState *&state, int samples, int lines) {
    if (state && state->samples == samples && state->lines == lines) return true;
    kine_destroy_epipolar(ctx, state);
    state = new KineEpipolarState();
    state->samples = samples;
    state->lines = lines;
    state->color = Texture::Builder().width(uint32_t(samples)).height(uint32_t(lines)).levels(1)
            .format(Texture::InternalFormat::RGBA16F)
            .usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE).build(*ctx->engine);
    state->target = RenderTarget::Builder().texture(RenderTarget::AttachmentPoint::COLOR, state->color)
            .build(*ctx->engine);
    state->material = Material::Builder().package(KINE_EPIPOLAR_PACKAGE_KINE_EPIPOLAR_DATA,
            KINE_EPIPOLAR_PACKAGE_KINE_EPIPOLAR_SIZE).build(*ctx->engine);
    if (!state->color || !state->target || !state->material) {
        fprintf(stderr, "[Kine] failed to create the epipolar scattering pass\n");
        kine_destroy_epipolar(ctx, state);
        return false;
    }
    state->mi = state->material->createInstance();
    state->scene = ctx->engine->createScene();
    state->entity = EntityManager::get().create();
    RenderableManager::Builder(1).boundingBox({{0, 0, 0}, {1, 1, 0.1f}}).material(0, state->mi)
            .geometry(0, RenderableManager::PrimitiveType::TRIANGLES,
                    ctx->postProcessQuadMesh->vb, ctx->postProcessQuadMesh->ib)
            .culling(false).castShadows(false).receiveShadows(false).build(*ctx->engine, state->entity);
    state->scene->addEntity(state->entity);
    state->cameraEntity = EntityManager::get().create();
    state->camera = ctx->engine->createCamera(state->cameraEntity);
    state->camera->setProjection(Camera::Projection::ORTHO, -0.5, 0.5, -0.5, 0.5, 0.1, 10);
    state->camera->lookAt({0, 0, 1}, {0, 0, 0}, {0, 1, 0});
    state->view = ctx->engine->createView();
    state->view->setScene(state->scene);
    state->view->setCamera(state->camera);
    state->view->setViewport({0, 0, uint32_t(samples), uint32_t(lines)});
    state->view->setRenderTarget(state->target);
    state->view->setPostProcessingEnabled(false);
    state->view->setShadowingEnabled(false);
    return true;
}

static void kine_epipolar_range(const math::double3 &sun, const math::double3 &x, const math::double3 &y,
        const math::mat4 &model, const math::double2 &focal, math::float4 &range) {
    constexpr double pi = 3.14159265358979;
    double nearest = pi, farthest = 0, low = pi, high = -pi;
    for (int edge = 0; edge < 4; ++edge) {
        for (int step = 0; step <= 16; ++step) {
            const double along = step / 8.0 - 1.0, side = edge & 1 ? 1.0 : -1.0;
            const math::double2 ndc = (edge < 2 ? math::double2{along, side} : math::double2{side, along}) * 1.04;
            const math::double3 ray = normalize(model[0].xyz * (ndc.x / focal.x) + model[1].xyz * (ndc.y / focal.y) -
                    model[2].xyz);
            const double angle = std::acos(std::clamp(dot(ray, sun), -1.0, 1.0));
            const double plane = std::atan2(dot(ray, y), dot(ray, x));
            nearest = std::min(nearest, angle);
            farthest = std::max(farthest, angle);
            low = std::min(low, plane);
            high = std::max(high, plane);
        }
    }
    const auto onScreen = [&](const math::double3 &direction) {
        const double ahead = -dot(direction, model[2].xyz);
        return ahead > 1e-4 && std::abs(dot(direction, model[0].xyz)) / ahead * focal.x < 1.1 &&
                std::abs(dot(direction, model[1].xyz)) / ahead * focal.y < 1.1;
    };
    const bool towards = onScreen(sun), away = onScreen(-sun);
    if (towards) nearest = 0;
    if (away) farthest = pi;
    if (towards || away || high - low >= pi) {
        low = -pi;
        high = pi;
    } else {
        const double margin = (high - low) * 0.01;
        low -= margin;
        high += margin;
    }
    const double margin = (farthest - nearest) * 0.01;
    nearest = std::max(nearest - margin, 0.0);
    farthest = std::min(farthest + margin, pi);
    range = {float(nearest), float(std::max(farthest - nearest, 1e-3)), float(low), float(std::max(high - low, 1e-3))};
}

static void kine_bind_epipolar(KineFilamentContext *ctx, KineEpipolarState *&state, MaterialInstance *composite,
        Texture *depth, Texture *sunDepth, bool sunReady, const math::mat4 &model, const math::double2 &focal) {
    TextureSampler nearest(TextureSampler::MinFilter::NEAREST, TextureSampler::MagFilter::NEAREST,
            TextureSampler::WrapMode::CLAMP_TO_EDGE);
    const float *v = ctx->advancedEffects[KINE_EFFECT_EPIPOLAR].values;
    const bool active = sunReady && kine_epipolar_active(ctx);
    const int lines = std::clamp(int(v[5]), 0, 2048), samples = std::clamp(int(v[6]), 16, 1024);
    const bool sampled = active && lines > 0 && kine_create_epipolar(ctx, state, samples, std::max(lines, 32));
    if (!sampled) kine_destroy_epipolar(ctx, state);
    composite->setParameter("epipolarIntensity", active ? std::clamp(v[0], 0.0f, 10.0f) : 0.0f);
    composite->setParameter("epipolarTexture", sampled ? state->color : depth, nearest);
    composite->setParameter("epipolarSize", sampled ? math::int2{state->samples, state->lines} : math::int2{0, 0});
    if (!active) return;
    const math::double3 sun = normalize(math::double3(ctx->sunDirection));
    const math::double3 forward = -model[2].xyz;
    math::double3 x = forward - sun * dot(forward, sun);
    if (length(x) < 1e-3) x = model[1].xyz - sun * dot(model[1].xyz, sun);
    x = normalize(x);
    const math::double3 y = cross(sun, x);
    math::float4 range;
    kine_epipolar_range(sun, x, y, model, focal, range);
    const float density = std::clamp(v[1], 0.0f, 1.0f), distance = std::clamp(v[3], 1.0f, 512.0f);
    const int steps = std::clamp(int(v[4]), 4, 128);
    for (MaterialInstance *mi : {composite, sampled ? state->mi : nullptr}) {
        if (!mi) continue;
        mi->setParameter("epipolarX", math::float3(x));
        mi->setParameter("epipolarY", math::float3(y));
        mi->setParameter("epipolarRange", range);
        mi->setParameter("epipolarDensity", density);
        mi->setParameter("epipolarDistance", distance);
        mi->setParameter("epipolarSteps", steps);
    }
    composite->setParameter("epipolarAnisotropy", std::clamp(v[2], 0.0f, 0.95f));
    if (!sampled) return;
    state->mi->setParameter("depthTexture", depth, nearest);
    state->mi->setParameter("sunOcclusion", sunDepth, nearest);
    state->mi->setParameter("focal", math::float2(focal));
    state->mi->setParameter("nearPlane", float(ctx->camera->getNear()));
    state->mi->setParameter("cameraRight", math::float3(model[0].xyz));
    state->mi->setParameter("cameraUp", math::float3(model[1].xyz));
    state->mi->setParameter("cameraForward", math::float3(forward));
    state->mi->setParameter("sunDirection", math::float3(sun));
}

}
