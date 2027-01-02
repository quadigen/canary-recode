extern "C++" {

struct KineLocalProbe {
    int id = 0;
    KineReflectionProbeDesc desc{};
    math::mat3f worldFromLocal{};
    math::quatf rotation{};
    uint32_t revision = 1;
    uint32_t inputRevision = 0;
    uint32_t capturedRevision = 0;
    uint64_t capturedSkyRevision = 0;
    float nextRefresh = 0.0f;
    bool captured = false;
    View *view = nullptr;
    Entity cameraEntity;
    Camera *camera = nullptr;
    Texture *capture = nullptr, *filtered = nullptr, *irradiance = nullptr, *depth = nullptr;
    RenderTarget *targets[6] = {};
    IndirectLight *light = nullptr;
    int resolution = 0;
    int nextFace = -1;
    uint64_t captures = 0;
};

static int kine_local_probe_resolution(int requested) {
    int resolution = 32;
    while (resolution < requested && resolution < 512)
        resolution *= 2;
    return resolution;
}

static void kine_local_probe_release(KineFilamentContext *ctx, KineLocalProbe *probe) {
    if (!probe)
        return;
    if (probe->light) {
        if (ctx->scene && ctx->scene->getIndirectLight() == probe->light)
            ctx->scene->setIndirectLight(ctx->indirectLight);
        ctx->engine->destroy(probe->light);
        probe->light = nullptr;
    }
    for (auto *&target : probe->targets) {
        if (target)
            ctx->engine->destroy(target);
        target = nullptr;
    }
    for (Texture **texture : {&probe->capture, &probe->filtered, &probe->irradiance, &probe->depth}) {
        if (*texture)
            ctx->engine->destroy(*texture);
        *texture = nullptr;
    }
    if (probe->view)
        ctx->engine->destroy(probe->view);
    probe->view = nullptr;
    if (!probe->cameraEntity.isNull()) {
        ctx->engine->destroyCameraComponent(probe->cameraEntity);
        EntityManager::get().destroy(probe->cameraEntity);
        probe->cameraEntity = {};
    }
    probe->camera = nullptr;
    probe->captured = false;
    probe->nextFace = -1;
    probe->resolution = 0;
}

static void kine_local_probe_filters(KineFilamentContext *ctx) {
    if (ctx->localProbeFilterContext)
        return;
    ctx->localProbeFilterContext = std::make_unique<IBLPrefilterContext>(*ctx->engine);
    IBLPrefilterContext::SpecularFilter::Config specular;
    specular.sampleCount = 64;
    specular.levelCount = 5;
    ctx->localProbeSpecularFilter =
            std::make_unique<IBLPrefilterContext::SpecularFilter>(*ctx->localProbeFilterContext, specular);
    IBLPrefilterContext::IrradianceFilter::Config irradiance;
    irradiance.sampleCount = 256;
    ctx->localProbeIrradianceFilter =
            std::make_unique<IBLPrefilterContext::IrradianceFilter>(*ctx->localProbeFilterContext, irradiance);
}

static void kine_update_sky_reflections(KineFilamentContext *ctx) {
    if (!ctx->skyReflectionsDirty || !ctx->skyTexture || !ctx->indirectLight)
        return;
    ctx->skyReflectionsDirty = false;
    const size_t size = ctx->skyTexture->getWidth();
    const size_t filterLevels = size_t(std::log2(float(size)) + 0.5f) + 1;
    if (size < 16 || ctx->skyTexture->getLevels() != filterLevels)
        return;
    kine_local_probe_filters(ctx);
    if (!ctx->skyReflections) {
        const uint32_t resolution = size >= 256 ? 256u : size >= 128 ? 128u : size >= 64 ? 64u : size >= 32 ? 32u : 16u;
        ctx->skyReflections = Texture::Builder().width(resolution).height(resolution).levels(5)
            .sampler(Texture::Sampler::SAMPLER_CUBEMAP).format(Texture::InternalFormat::RGBA16F)
            .usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE).build(*ctx->engine);
        if (!ctx->skyReflections)
            return;
    }
    (*ctx->localProbeSpecularFilter)(ctx->skyTexture, ctx->skyReflections);
    kine_update_environment_irradiance(ctx, ctx->indirectLight, ctx->skyReflections, ctx->skyIrradiance);
}

static void kine_local_probe_allocate(KineFilamentContext *ctx, KineLocalProbe *probe) {
    const int resolution = kine_local_probe_resolution(probe->desc.resolution);
    if (probe->view && probe->resolution == resolution)
        return;
    kine_local_probe_release(ctx, probe);
    probe->resolution = resolution;
    probe->cameraEntity = EntityManager::get().create();
    probe->camera = ctx->engine->createCamera(probe->cameraEntity);
    probe->view = ctx->engine->createView();
    probe->view->setScene(ctx->scene);
    probe->view->setCamera(probe->camera);
    probe->view->setViewport({0, 0, uint32_t(resolution), uint32_t(resolution)});
    probe->view->setPostProcessingEnabled(false);
    probe->view->setVisibleLayers(0xff, 1 | KINE_REFRACTIVE_LAYER | KINE_HIDDEN_LAYER | KINE_HIDDEN_REFRACTIVE_LAYER);
    probe->capture = Texture::Builder()
            .width(resolution).height(resolution).levels(0xff)
            .sampler(Texture::Sampler::SAMPLER_CUBEMAP)
            .format(Texture::InternalFormat::RGBA16F)
            .usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE |
                   Texture::Usage::GEN_MIPMAPPABLE)
            .build(*ctx->engine);
    probe->filtered = Texture::Builder()
            .width(resolution).height(resolution).levels(5)
            .sampler(Texture::Sampler::SAMPLER_CUBEMAP)
            .format(Texture::InternalFormat::RGBA16F)
            .usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE)
            .build(*ctx->engine);
    probe->irradiance = Texture::Builder()
            .width(32).height(32).levels(1)
            .sampler(Texture::Sampler::SAMPLER_CUBEMAP)
            .format(Texture::InternalFormat::RGBA16F)
            .usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE)
            .build(*ctx->engine);
    probe->depth = Texture::Builder()
            .width(resolution).height(resolution)
            .format(Texture::InternalFormat::DEPTH32F)
            .usage(Texture::Usage::DEPTH_ATTACHMENT)
            .build(*ctx->engine);
    for (int face = 0; face < 6; ++face) {
        probe->targets[face] = RenderTarget::Builder()
                .texture(RenderTarget::AttachmentPoint::COLOR, probe->capture)
                .face(RenderTarget::AttachmentPoint::COLOR, Texture::CubemapFace(face))
                .texture(RenderTarget::AttachmentPoint::DEPTH, probe->depth)
                .build(*ctx->engine);
    }
}

static math::double3 kine_local_probe_center(const KineLocalProbe *probe) {
    return {probe->desc.position[0], probe->desc.position[1], probe->desc.position[2]};
}

static math::float3 kine_local_probe_local(const KineLocalProbe *probe, math::double3 point) {
    const math::float3 offset = math::float3(point - kine_local_probe_center(probe));
    return transpose(probe->worldFromLocal) * offset;
}

static bool kine_local_probe_contains(const KineLocalProbe *probe, math::double3 point) {
    const math::float3 local = kine_local_probe_local(probe, point);
    return std::abs(local.x) <= probe->desc.halfExtents[0] &&
           std::abs(local.y) <= probe->desc.halfExtents[1] &&
           std::abs(local.z) <= probe->desc.halfExtents[2];
}

static bool kine_local_probe_needs_capture(const KineFilamentContext *ctx, const KineLocalProbe *probe) {
    if (!probe->captured || probe->capturedRevision != probe->revision ||
            probe->capturedSkyRevision != ctx->skyboxRevision)
        return true;
    return probe->desc.refreshInterval > 0.0f && ctx->time >= probe->nextRefresh;
}

static bool kine_local_probe_capture(KineFilamentContext *ctx, KineLocalProbe *probe, bool allFaces) {
    kine_local_probe_allocate(ctx, probe);
    kine_local_probe_filters(ctx);
    if (probe->nextFace < 0) {
        probe->nextFace = 0;
        probe->capturedRevision = probe->revision;
        probe->capturedSkyRevision = ctx->skyboxRevision;
        probe->camera->setProjection(90.0, 1.0, 0.05, 4000.0, Camera::Fov::VERTICAL);
        probe->camera->setExposure(
                ctx->camera->getAperture(), ctx->camera->getShutterSpeed(), ctx->camera->getSensitivity());
    }
    IndirectLight *previous = ctx->scene->getIndirectLight();
    ctx->scene->setIndirectLight(ctx->indirectLight);
    const math::float3 directions[6] = {{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}};
    const math::float3 up[6] = {{0, -1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}, {0, -1, 0}, {0, -1, 0}};
    const math::double3 eye = kine_local_probe_center(probe);
    Camera *mainCamera = ctx->camera;
    Renderer::ClearOptions clear;
    clear.clear = true;
    clear.discard = true;
    clear.clearColor = ctx->skyColor;
    ctx->renderer->setClearOptions(clear);
    const int endFace = allFaces ? 6 : std::min(6, probe->nextFace + 1);
    for (; probe->nextFace < endFace; ++probe->nextFace) {
        const int face = probe->nextFace;
        probe->camera->lookAt(eye, eye + math::double3(directions[face]), math::double3(up[face]));
        ctx->camera = probe->camera;
        kine_update_cloud_layer(ctx);
        probe->view->setRenderTarget(probe->targets[face]);
        ++ctx->passStats.reflectionFaces;
        ctx->renderer->renderStandaloneView(probe->view);
    }
    ctx->camera = mainCamera;
    kine_update_cloud_layer(ctx);
    ctx->scene->setIndirectLight(previous);
    if (probe->nextFace < 6)
        return false;
    probe->nextFace = -1;
    (*ctx->localProbeSpecularFilter)(probe->capture, probe->filtered);
    IBLPrefilterContext::IrradianceFilter::Options options;
    options.generateMipmap = false;
    (*ctx->localProbeIrradianceFilter)(options, probe->capture, probe->irradiance);
    IndirectLight *rebuilt = IndirectLight::Builder()
            .reflections(probe->filtered)
            .irradiance(probe->irradiance)
            .intensity(std::max(0.0f, probe->desc.intensity) / std::max(Exposure::exposure(*probe->camera), 1e-12f))
            .build(*ctx->engine);
    if (probe->light) {
        if (ctx->scene->getIndirectLight() == probe->light)
            ctx->scene->setIndirectLight(rebuilt);
        ctx->engine->destroy(probe->light);
    }
    probe->light = rebuilt;
    probe->captured = true;
    probe->nextRefresh = ctx->time + std::max(probe->desc.refreshInterval, 0.0f);
    probe->captures++;
    return true;
}

static void kine_apply_material_global3(KineFilamentContext *ctx) {
    if (ctx->view)
        ctx->view->setMaterialGlobal(3, ctx->materialGlobal3);
}

static void kine_local_probe_clear_globals(KineFilamentContext *ctx) {
    for (uint32_t i = 0; i < 3; ++i)
        ctx->view->setMaterialGlobal(i, math::float4{0.0f, 0.0f, 0.0f, 1.0f});
    ctx->materialGlobal3.x = 0.0f;
    kine_apply_material_global3(ctx);
}

static void kine_local_probe_apply_globals(KineFilamentContext *ctx, const KineLocalProbe *probe) {
    const auto &d = probe->desc;
    ctx->view->setMaterialGlobal(0, math::float4{float(d.position[0]), float(d.position[1]), float(d.position[2]), 2.0f});
    ctx->view->setMaterialGlobal(1, math::float4{d.halfExtents[0], d.halfExtents[1], d.halfExtents[2], std::max(d.blendDistance, 0.0f)});
    const math::quatf q = probe->rotation;
    ctx->view->setMaterialGlobal(2, math::float4{q.x, q.y, q.z, q.w});
    ctx->materialGlobal3.x = d.boxProjection ? 1.0f : 0.0f;
    kine_apply_material_global3(ctx);
}

static KineLocalProbe *kine_local_probe_find(KineFilamentContext *ctx, int id) {
    for (auto *probe : ctx->localProbes)
        if (probe->id == id)
            return probe;
    return nullptr;
}

static bool kine_update_local_probes(KineFilamentContext *ctx) {
    if (!ctx->view || !ctx->scene || !ctx->camera)
        return false;
    KineLocalProbe *active = nullptr;
    if (ctx->renderWorld && ctx->skyTexture) {
        const math::double3 eye = ctx->camera->getPosition();
        float smallest = std::numeric_limits<float>::max();
        for (auto *probe : ctx->localProbes) {
            if (!probe->desc.enabled || !kine_local_probe_contains(probe, eye))
                continue;
            const float volume = probe->desc.halfExtents[0] * probe->desc.halfExtents[1] * probe->desc.halfExtents[2];
            if (volume < smallest) {
                smallest = volume;
                active = probe;
            }
        }
    }
    if (active && kine_local_probe_needs_capture(ctx, active))
        kine_local_probe_capture(ctx, active, !active->captured);
    else if (ctx->renderWorld && ctx->skyTexture) {
        for (auto *probe : ctx->localProbes) {
            if (probe != active && probe->desc.enabled && kine_local_probe_needs_capture(ctx, probe)) {
                kine_local_probe_capture(ctx, probe, false);
                break;
            }
        }
    }
    const int activeId = active && active->light ? active->id : 0;
    if (activeId) {
        ctx->scene->setIndirectLight(active->light);
        kine_local_probe_apply_globals(ctx, active);
    } else if (ctx->activeLocalProbe) {
        ctx->scene->setIndirectLight(ctx->indirectLight);
        kine_local_probe_clear_globals(ctx);
    }
    ctx->activeLocalProbe = activeId;
    return activeId != 0;
}

static void kine_destroy_local_probes(KineFilamentContext *ctx) {
    for (auto *probe : ctx->localProbes) {
        kine_local_probe_release(ctx, probe);
        delete probe;
    }
    ctx->localProbes.clear();
    ctx->localProbeIrradianceFilter.reset();
    ctx->localProbeSpecularFilter.reset();
    ctx->localProbeFilterContext.reset();
    ctx->activeLocalProbe = 0;
}

}

KINE_API int Kine_Filament_SetReflectionProbe(KineFilamentContext *ctx, int id, const KineReflectionProbeDesc *desc) {
    if (!ctx || !ctx->engine || !desc)
        return 0;
    KineLocalProbe *probe = id > 0 ? kine_local_probe_find(ctx, id) : nullptr;
    if (!probe) {
        probe = new KineLocalProbe();
        probe->id = ctx->nextLocalProbeId++;
        ctx->localProbes.push_back(probe);
    }
    const bool changed = !std::equal(std::begin(desc->position), std::end(desc->position), std::begin(probe->desc.position)) ||
                         !std::equal(std::begin(desc->rotation), std::end(desc->rotation), std::begin(probe->desc.rotation)) ||
                         !std::equal(std::begin(desc->halfExtents), std::end(desc->halfExtents), std::begin(probe->desc.halfExtents)) ||
                         desc->resolution != probe->desc.resolution || desc->revision != probe->inputRevision;
    probe->inputRevision = desc->revision;
    probe->desc = *desc;
    for (float &extent : probe->desc.halfExtents)
        extent = std::max(extent, 0.01f);
    if (changed)
        probe->revision++;
    const float *r = probe->desc.rotation;
    probe->worldFromLocal = math::mat3f(
            math::float3{r[0], r[3], r[6]},
            math::float3{r[1], r[4], r[7]},
            math::float3{r[2], r[5], r[8]});
    probe->rotation = normalize(probe->worldFromLocal.toQuaternion());
    if (probe->light && probe->camera) {
        probe->light->setIntensity(std::max(0.0f, probe->desc.intensity) /
                                   std::max(Exposure::exposure(*probe->camera), 1e-12f));
    }
    return probe->id;
}

KINE_API void Kine_Filament_RemoveReflectionProbe(KineFilamentContext *ctx, int id) {
    if (!ctx || !ctx->engine)
        return;
    for (auto it = ctx->localProbes.begin(); it != ctx->localProbes.end(); ++it) {
        if ((*it)->id != id)
            continue;
        if (ctx->activeLocalProbe == id) {
            ctx->scene->setIndirectLight(ctx->indirectLight);
            kine_local_probe_clear_globals(ctx);
            ctx->activeLocalProbe = 0;
        }
        kine_local_probe_release(ctx, *it);
        delete *it;
        ctx->localProbes.erase(it);
        return;
    }
}

KINE_API int Kine_Filament_GetActiveReflectionProbe(KineFilamentContext *ctx) {
    return ctx ? ctx->activeLocalProbe : 0;
}

KINE_API uint64_t Kine_Filament_GetReflectionProbeCaptures(KineFilamentContext *ctx, int id) {
    if (!ctx)
        return 0;
    const KineLocalProbe *probe = kine_local_probe_find(ctx, id);
    return probe ? probe->captures : 0;
}
