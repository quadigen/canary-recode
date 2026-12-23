extern "C++" {

struct KineAreaLight {
    int id = 0;
    KineAreaLightDesc desc{};
};

static void kine_update_area_lights(KineFilamentContext *ctx) {
    if (!ctx->view || !ctx->camera)
        return;
    std::vector<std::pair<double, const KineAreaLight *>> visible;
    const math::double3 eye = ctx->camera->getPosition();
    for (const auto *light : ctx->areaLights) {
        const auto &d = light->desc;
        if (!d.enabled || d.intensity <= 0.0f || d.range <= 0.0f)
            continue;
        const math::double3 center{d.position[0], d.position[1], d.position[2]};
        const double extent = std::sqrt(double(d.right[0]) * d.right[0] + double(d.right[1]) * d.right[1] + double(d.right[2]) * d.right[2] +
                                        double(d.up[0]) * d.up[0] + double(d.up[1]) * d.up[1] + double(d.up[2]) * d.up[2]);
        visible.emplace_back(std::max(length(center - eye) - double(d.range) - extent, 0.0), light);
    }
    std::stable_sort(visible.begin(), visible.end(), [](const auto &a, const auto &b) { return a.first < b.first; });
    const uint32_t count = uint32_t(std::min<size_t>(visible.size(), KINE_AREA_LIGHT_CAPACITY));
    if (count > 0 && !kine_area_light_texture(ctx))
        return;
    std::vector<float> &data = ctx->areaLightData;
    std::fill(data.begin(), data.end(), 0.0f);
    for (uint32_t i = 0; i < count; ++i) {
        const auto &d = visible[i].second->desc;
        float *row = data.data() + size_t(i) * KINE_AREA_LIGHT_TEXELS * 4;
        const float rightLength = std::sqrt(d.right[0] * d.right[0] + d.right[1] * d.right[1] + d.right[2] * d.right[2]);
        const float upLength = std::sqrt(d.up[0] * d.up[0] + d.up[1] * d.up[1] + d.up[2] * d.up[2]);
        const float area = std::max(4.0f * rightLength * upLength, 1e-4f);
        const float radiance = d.intensity / (float(M_PI) * area);
        const float outer = std::clamp(d.outerCone, 0.00873f, 1.570796327f);
        const float inner = std::clamp(d.innerCone, 0.0f, outer);
        row[0] = float(d.position[0]);
        row[1] = float(d.position[1]);
        row[2] = float(d.position[2]);
        row[3] = d.range;
        row[4] = d.right[0];
        row[5] = d.right[1];
        row[6] = d.right[2];
        row[7] = std::cos(outer);
        row[8] = d.up[0];
        row[9] = d.up[1];
        row[10] = d.up[2];
        row[11] = std::cos(inner);
        row[12] = std::max(d.color[0], 0.0f) * radiance;
        row[13] = std::max(d.color[1], 0.0f) * radiance;
        row[14] = std::max(d.color[2], 0.0f) * radiance;
        row[15] = 1.0f;
    }
    if (ctx->areaLightTexture && data != ctx->areaLightUploaded) {
        const size_t bytes = data.size() * sizeof(float);
        void *copy = std::malloc(bytes);
        if (copy) {
            std::memcpy(copy, data.data(), bytes);
            ctx->areaLightTexture->setImage(*ctx->engine, 0, 0, 0, KINE_AREA_LIGHT_TEXELS, KINE_AREA_LIGHT_CAPACITY,
                    Texture::PixelBufferDescriptor(copy, bytes, Texture::Format::RGBA, Texture::Type::FLOAT,
                            [](void *buffer, size_t, void *) { std::free(buffer); }));
            ctx->areaLightUploaded = data;
        }
    }
    if (ctx->materialGlobal3.y != float(count)) {
        ctx->materialGlobal3.y = float(count);
        kine_apply_material_global3(ctx);
    }
}

static void kine_destroy_area_lights(KineFilamentContext *ctx) {
    for (auto *light : ctx->areaLights)
        delete light;
    ctx->areaLights.clear();
    if (ctx->areaLightTexture && ctx->engine)
        ctx->engine->destroy(ctx->areaLightTexture);
    ctx->areaLightTexture = nullptr;
    ctx->areaLightData.clear();
    ctx->areaLightUploaded.clear();
}

}

KINE_API int Kine_Filament_SetAreaLight(KineFilamentContext *ctx, int id, const KineAreaLightDesc *desc) {
    if (!ctx || !ctx->engine || !desc)
        return 0;
    for (auto *light : ctx->areaLights) {
        if (light->id == id) {
            light->desc = *desc;
            return id;
        }
    }
    auto *light = new KineAreaLight();
    light->id = ctx->nextAreaLightId++;
    light->desc = *desc;
    ctx->areaLights.push_back(light);
    return light->id;
}

KINE_API void Kine_Filament_RemoveAreaLight(KineFilamentContext *ctx, int id) {
    if (!ctx)
        return;
    for (auto it = ctx->areaLights.begin(); it != ctx->areaLights.end(); ++it) {
        if ((*it)->id == id) {
            delete *it;
            ctx->areaLights.erase(it);
            return;
        }
    }
}

KINE_API int Kine_Filament_GetActiveAreaLightCount(KineFilamentContext *ctx) {
    return ctx ? int(ctx->materialGlobal3.y + 0.5f) : 0;
}
