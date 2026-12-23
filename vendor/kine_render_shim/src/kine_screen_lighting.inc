extern "C++" {

struct KineScreenLightingState {
    Texture *color = nullptr;
    RenderTarget *target = nullptr;
    Material *material = nullptr;
    MaterialInstance *mi = nullptr;
    Scene *scene = nullptr;
    View *view = nullptr;
    Camera *camera = nullptr;
    Entity entity, cameraEntity;
};

static void kine_destroy_screen_lighting(KineFilamentContext *ctx, KineScreenLightingState *&state) {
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

static bool kine_create_screen_lighting(KineFilamentContext *ctx, KineScreenLightingState *&state, int width, int height) {
    if (state) return true;
    state = new KineScreenLightingState();
    state->color = Texture::Builder().width(uint32_t(width)).height(uint32_t(height)).levels(1)
            .format(Texture::InternalFormat::RGBA16F)
            .usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE).build(*ctx->engine);
    state->target = RenderTarget::Builder().texture(RenderTarget::AttachmentPoint::COLOR, state->color)
            .build(*ctx->engine);
    state->material = Material::Builder().package(KINE_SCREEN_LIGHTING_PACKAGE_KINE_SCREEN_LIGHTING_DATA,
            KINE_SCREEN_LIGHTING_PACKAGE_KINE_SCREEN_LIGHTING_SIZE).build(*ctx->engine);
    if (!state->color || !state->target || !state->material) {
        fprintf(stderr, "[Kine] failed to create the half-resolution lighting pass\n");
        kine_destroy_screen_lighting(ctx, state);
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
    state->view->setViewport({0, 0, uint32_t(width), uint32_t(height)});
    state->view->setRenderTarget(state->target);
    state->view->setPostProcessingEnabled(false);
    state->view->setShadowingEnabled(false);
    return true;
}

static void kine_bind_screen_lighting(KineFilamentContext *ctx, KineScreenLightingState *&state,
        MaterialInstance *composite, Texture *input, Texture *depth, Texture *sunDepth, bool sunReady, int width, int height) {
    const auto &bounce = ctx->advancedEffects[1], &rays = ctx->advancedEffects[15];
    const bool bounces = bounce.enabled && bounce.values[0] > 0.0f;
    const bool shafts = sunReady && rays.enabled && rays.values[0] > 0.0f;
    const math::int2 size{(width + 1) / 2, (height + 1) / 2};
    const bool active = ctx->halfResolutionLighting && (bounces || shafts) &&
            kine_create_screen_lighting(ctx, state, size.x, size.y);
    if (!active) kine_destroy_screen_lighting(ctx, state);
    TextureSampler nearest(TextureSampler::MinFilter::NEAREST, TextureSampler::MagFilter::NEAREST,
            TextureSampler::WrapMode::CLAMP_TO_EDGE);
    TextureSampler linear(TextureSampler::MinFilter::LINEAR, TextureSampler::MagFilter::LINEAR,
            TextureSampler::WrapMode::CLAMP_TO_EDGE);
    composite->setParameter("lightingTexture", active ? state->color : depth, nearest);
    composite->setParameter("lightingSize", active ? size : math::int2{0, 0});
    if (!active) return;
    MaterialInstance *mi = state->mi;
    mi->setParameter("inputTexture", input, linear);
    mi->setParameter("depthTexture", depth, nearest);
    mi->setParameter("sunOcclusion", sunReady ? sunDepth : depth, nearest);
    for (const char *name : {"nearPlane", "intensity", "radius", "bias", "maxDistance", "giColorBleeding",
                 "rayIntensity", "dustAmount", "rayDistance"})
        mi->setParameter(name, composite->getParameter<float>(name));
    for (const char *name : {"sampleCount", "giVisibilitySteps", "raySteps"})
        mi->setParameter(name, composite->getParameter<int32_t>(name));
    for (const char *name : {"cameraPosition", "cameraRight", "cameraUp", "cameraForward", "sunDirection"})
        mi->setParameter(name, composite->getParameter<math::float3>(name));
    for (const char *name : {"texel", "focal"})
        mi->setParameter(name, composite->getParameter<math::float2>(name));
    mi->setParameter("effectTime", ctx->time);
    if (!sunReady) return;
    mi->setParameter("sunRight", composite->getParameter<math::float3>("sunRight"));
    mi->setParameter("sunUp", composite->getParameter<math::float3>("sunUp"));
    mi->setParameter("sunDepthRange", composite->getParameter<math::float2>("sunDepthRange"));
}

}
