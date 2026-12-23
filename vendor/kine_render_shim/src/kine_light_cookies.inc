extern "C++" {

static void kine_remove_light_cookie(KineFilamentContext *ctx, int light) {
    const auto it = ctx->lightCookies.find(light);
    if (it == ctx->lightCookies.end()) return;
    auto &map = ctx->cookieMaps[size_t(it->second.map)];
    if (--map.users == 0) map.values.clear();
    ctx->lightCookies.erase(it);
}

static void kine_upload_light_rows(KineFilamentContext *ctx, uint32_t row, uint32_t width, uint32_t height,
        const float *values) {
    const size_t bytes = size_t(width) * height * 4 * sizeof(float);
    void *copy = std::malloc(bytes);
    if (!copy) return;
    std::memcpy(copy, values, bytes);
    ctx->areaLightTexture->setImage(*ctx->engine, 0, 0, row, width, height,
            Texture::PixelBufferDescriptor(copy, bytes, Texture::Format::RGBA, Texture::Type::FLOAT,
                    [](void *buffer, size_t, void *) { std::free(buffer); }));
}

static void kine_update_light_cookies(KineFilamentContext *ctx) {
    if (!ctx->view) return;
    size_t count = 0;
    if (!ctx->lightCookies.empty() && kine_area_light_texture(ctx)) {
        auto &rows = ctx->cookieRows;
        rows.assign(KINE_AREA_LIGHT_TEXELS * KINE_COOKIE_CAPACITY * 4, 0.0f);
        auto &lights = ctx->engine->getLightManager();
        auto &transforms = ctx->engine->getTransformManager();
        for (const auto &[id, cookie] : ctx->lightCookies) {
            const Entity entity = Entity::import(id);
            const auto light = lights.getInstance(entity);
            const auto node = transforms.getInstance(entity);
            if (count == KINE_COOKIE_CAPACITY || !light.isValid() || !node.isValid() || !ctx->scene->hasEntity(entity))
                continue;
            const math::double3 position = transforms.getWorldTransformAccurate(node)[3].xyz;
            math::float3 forward = lights.getDirection(light);
            forward = dot(forward, forward) > 1e-8f ? normalize(forward) : math::float3{0.0f, -1.0f, 0.0f};
            math::float3 right = cross(forward, cookie.up);
            if (dot(right, right) < 1e-6f)
                right = cross(forward, std::abs(forward.x) < 0.9f ? math::float3{1, 0, 0} : math::float3{0, 0, 1});
            right = normalize(right);
            const math::float3 up = cross(right, forward);
            const float outer = std::clamp(lights.getSpotLightOuterCone(light), 0.01f, 1.55f);
            float *row = rows.data() + count * KINE_AREA_LIGHT_TEXELS * 4;
            const double farthest = std::max({std::abs(position.x), std::abs(position.y), std::abs(position.z)});
            const float values[16] = {
                float(position.x), float(position.y), float(position.z), float(0.02 + farthest * 1e-6),
                right.x, right.y, right.z, float(cookie.map),
                up.x, up.y, up.z, std::tan(outer),
                forward.x, forward.y, forward.z, cookie.polar ? 1.0f : 0.0f,
            };
            std::memcpy(row, values, sizeof(values));
            ++count;
        }
        if (ctx->cookieRowsUploaded.empty()) {
            for (size_t i = 0; i < ctx->cookieMaps.size(); ++i)
                if (ctx->cookieMaps[i].users)
                    kine_upload_light_rows(ctx, KINE_AREA_LIGHT_CAPACITY + KINE_COOKIE_CAPACITY + uint32_t(i) * KINE_COOKIE_ROWS,
                            KINE_LIGHT_TABLE_WIDTH, KINE_COOKIE_ROWS, ctx->cookieMaps[i].values.data());
        }
        if (rows != ctx->cookieRowsUploaded) {
            kine_upload_light_rows(ctx, KINE_AREA_LIGHT_CAPACITY, KINE_AREA_LIGHT_TEXELS, KINE_COOKIE_CAPACITY, rows.data());
            ctx->cookieRowsUploaded = rows;
        }
    }
    if (ctx->materialGlobal3.w != 1.0f + float(count)) {
        ctx->materialGlobal3.w = 1.0f + float(count);
        kine_apply_material_global3(ctx);
    }
}

}

KINE_API bool Kine_Filament_SetLightCookie(KineFilamentContext *ctx, int light, const float *values, int width,
        int height, bool polar, float upX, float upY, float upZ) {
    if (!ctx || !ctx->engine) return false;
    if (!values) {
        kine_remove_light_cookie(ctx, light);
        return true;
    }
    if (width < 1 || height < 1 || width > 8192 || height > 8192 ||
            std::find(ctx->lights.begin(), ctx->lights.end(), Entity::import(light)) == ctx->lights.end())
        return false;
    std::vector<float> resized(KINE_COOKIE_SIZE * KINE_COOKIE_SIZE);
    for (uint32_t y = 0; y < KINE_COOKIE_SIZE; ++y) {
        for (uint32_t x = 0; x < KINE_COOKIE_SIZE; ++x) {
            const int x0 = int(x) * width / int(KINE_COOKIE_SIZE), y0 = int(y) * height / int(KINE_COOKIE_SIZE);
            const int x1 = std::max(x0 + 1, int(x + 1) * width / int(KINE_COOKIE_SIZE));
            const int y1 = std::max(y0 + 1, int(y + 1) * height / int(KINE_COOKIE_SIZE));
            double sum = 0;
            for (int sy = y0; sy < y1; ++sy)
                for (int sx = x0; sx < x1; ++sx) sum += values[size_t(sy) * size_t(width) + size_t(sx)];
            const float value = float(sum / double((x1 - x0) * (y1 - y0)));
            if (!std::isfinite(value)) return false;
            resized[y * KINE_COOKIE_SIZE + x] = std::clamp(value, 0.0f, 16.0f);
        }
    }
    const math::float3 up{upX, upY, upZ};
    int slot = -1;
    for (size_t i = 0; i < ctx->cookieMaps.size(); ++i)
        if (ctx->cookieMaps[i].users && ctx->cookieMaps[i].values == resized) slot = int(i);
    const auto existing = ctx->lightCookies.find(light);
    if (slot < 0 || existing == ctx->lightCookies.end() || existing->second.map != slot) {
        kine_remove_light_cookie(ctx, light);
        for (size_t i = 0; i < ctx->cookieMaps.size() && slot < 0; ++i)
            if (!ctx->cookieMaps[i].users) slot = int(i);
        if (slot < 0) return false;
        auto &map = ctx->cookieMaps[size_t(slot)];
        if (map.users++ == 0) {
            map.values = std::move(resized);
            ctx->cookieRowsUploaded.clear();
        }
    }
    ctx->lightCookies[light] = {slot, polar, up};
    return true;
}
