

















extern "C++" {
static constexpr uint32_t KINE_AERIAL_FACE = 32;
static constexpr float KINE_AERIAL_PATH_KM = 6.0f;

static std::array<float, 3> kine_aerial_color(float dx, float dy, float dz,
        float sx, float sy, float sz, float intensity,
        float skyR, float skyG, float skyB,
        float horizonR, float horizonG, float horizonB,
        float groundR, float groundG, float groundB) {
    constexpr float pi = 3.14159265358979323846f;
    constexpr float bottom = 6360.0f;
    constexpr float rayleigh[3] = {0.005802f, 0.013558f, 0.033100f};
    constexpr float mie[3] = {0.003996f, 0.003996f, 0.003996f};
    constexpr float g = 0.76f;


    const float ry = std::max(dy, -0.15f);
    const float rayCos = std::clamp(dx * sx + ry * sy + dz * sz, -1.0f, 1.0f);
    const float rayPhase = (3.0f / (16.0f * pi)) * (1.0f + rayCos * rayCos);
    const float miePhase = 1.5f * (1.0f - g * g) / (2.0f + g * g) *
            (1.0f + rayCos * rayCos) /
            std::pow(std::max(1.0f + g * g - 2.0f * g * rayCos, 0.0001f), 1.5f) *
            (1.0f / (4.0f * pi));
    const float sunAmount = std::clamp((sy + 0.13f) / 0.20f, 0.0f, 1.0f);

    const std::array<float, 3> ambient = {
        0.55f * skyR + 0.45f * horizonR, 0.55f * skyG + 0.45f * horizonG, 0.55f * skyB + 0.45f * horizonB};
    const float radius = bottom + 0.001f;
    std::array<float, 3> scattered{}, transmission{1.0f, 1.0f, 1.0f};
    constexpr int count = 10;
    const float dt = KINE_AERIAL_PATH_KM / float(count);
    for (int step = 0; step < count; ++step) {
        const float t = (float(step) + 0.5f) * dt;
        const float height = std::sqrt(radius * radius + t * t + 2.0f * radius * ry * t);
        const float altitude = std::max(height - bottom, 0.0f);
        const float rayDensity = std::exp(-altitude / 8.0f);
        const float mieDensity = std::exp(-altitude / 1.2f);
        const float localSun = (radius * sy + t * rayCos) / height;
        const float opticalPath = 1.0f / std::max(localSun, 0.04f);
        const float sunShadow = std::clamp((localSun + 0.012f) * 60.0f, 0.0f, 1.0f);
        for (int c = 0; c < 3; ++c) {
            const float extinction = rayleigh[c] * rayDensity + mie[c] * mieDensity * 1.11f;
            const float sunlight = std::exp(-opticalPath * (rayleigh[c] * 8.0f + mie[c] * 1.2f)) *
                                   sunShadow * sunAmount;
            const float single = (rayleigh[c] * rayDensity * rayPhase + mie[c] * mieDensity * miePhase) *
                                 sunlight * 4.0f * pi;
            const float multiple = (rayleigh[c] * rayDensity + mie[c] * mieDensity) * ambient[c] * 0.9f;
            scattered[c] += transmission[c] * dt * (single + multiple);
            transmission[c] *= std::exp(-extinction * dt);
        }
    }
    std::array<float, 3> color{};
    float luma = 0.0f;
    for (int c = 0; c < 3; ++c) {
        color[c] = scattered[c] / std::max(1.0f - transmission[c], 1e-4f);
    }
    luma = 0.2126f * color[0] + 0.7152f * color[1] + 0.0722f * color[2];

    const float hy = std::clamp(dy, 0.02f, 0.35f);
    const float hl = 1.0f / std::sqrt(dx * dx + hy * hy + dz * dz);
    const auto sky = kine_sky_wicked_color(dx * hl, hy * hl, dz * hl, sx, sy, sz, intensity,
        skyR, skyG, skyB, horizonR, horizonG, horizonB, groundR, groundG, groundB);
    const float skyLuma = 0.2126f * sky[0] + 0.7152f * sky[1] + 0.0722f * sky[2];
    const float scale = luma > 1e-5f ? skyLuma * 0.92f / luma : 0.0f;
    for (int c = 0; c < 3; ++c) {


        color[c] = std::clamp(0.6f * color[c] * scale + 0.4f * sky[c], 0.0f, 1.0f);
    }
    return color;
}

static void kine_destroy_aerial_perspective(KineFilamentContext *ctx) {
    if (!ctx || !ctx->aerialTexture) return;
    if (ctx->view) {
        FogOptions fog = ctx->view->getFogOptions();
        if (fog.skyColor == ctx->aerialTexture) {
            fog.skyColor = nullptr;
            ctx->view->setFogOptions(fog);
        }
    }
    if (ctx->engine) ctx->engine->destroy(ctx->aerialTexture);
    ctx->aerialTexture = nullptr;
}


static void kine_update_aerial_perspective(KineFilamentContext *ctx,
        float sx, float sy, float sz, float sunIntensity,
        float skyR, float skyG, float skyB,
        float horizonR, float horizonG, float horizonB,
        float groundR, float groundG, float groundB) {
    if (!ctx || !ctx->engine || !ctx->view) return;
    constexpr uint32_t face = KINE_AERIAL_FACE;
    if (!ctx->aerialTexture) {
        ctx->aerialTexture = Texture::Builder()
            .width(face).height(face).levels(6)
            .sampler(Texture::Sampler::SAMPLER_CUBEMAP)
            .format(Texture::InternalFormat::SRGB8_A8)
            .usage(Texture::Usage::UPLOADABLE | Texture::Usage::SAMPLEABLE | Texture::Usage::GEN_MIPMAPPABLE)
            .build(*ctx->engine);
        if (!ctx->aerialTexture) return;
    }
    const size_t faceBytes = size_t(face) * face * 4;
    auto *pixels = static_cast<uint8_t *>(malloc(faceBytes * 6));
    if (!pixels) return;
    auto toSrgb = [](float v) {

        return uint8_t(std::lround(std::clamp(v, 0.0f, 1.0f) * 255.0f));
    };
    for (uint32_t f = 0; f < 6; ++f) {
        for (uint32_t y = 0; y < face; ++y) {
            for (uint32_t x = 0; x < face; ++x) {
                const float u = 2.0f * (float(x) + 0.5f) / float(face) - 1.0f;
                const float v = 1.0f - 2.0f * (float(y) + 0.5f) / float(face);
                float dx = 0, dy = 0, dz = 0;
                switch (f) {
                case 0: dx = 1.0f; dy = v; dz = -u; break;
                case 1: dx = -1.0f; dy = v; dz = u; break;
                case 2: dx = u; dy = 1.0f; dz = -v; break;
                case 3: dx = u; dy = -1.0f; dz = v; break;
                case 4: dx = u; dy = v; dz = 1.0f; break;
                default: dx = -u; dy = v; dz = -1.0f; break;
                }
                const float l = 1.0f / std::sqrt(dx * dx + dy * dy + dz * dz);
                auto c = kine_aerial_color(dx * l, dy * l, dz * l, sx, sy, sz, sunIntensity,
                    skyR, skyG, skyB, horizonR, horizonG, horizonB, groundR, groundG, groundB);
                kine_atmosphere_apply(ctx, c, dx * l, dy * l, dz * l, sx, sy, sz);
                uint8_t *p = pixels + f * faceBytes + (size_t(y) * face + x) * 4;
                p[0] = toSrgb(c[0]);
                p[1] = toSrgb(c[1]);
                p[2] = toSrgb(c[2]);
                p[3] = 255;
            }
        }
    }
    ctx->aerialTexture->setImage(*ctx->engine, 0, 0, 0, 0, face, face, 6,
        Texture::PixelBufferDescriptor(pixels, faceBytes * 6, Texture::Format::RGBA, Texture::Type::UBYTE,
            [](void *buffer, size_t, void *) { free(buffer); }));
    ctx->aerialTexture->generateMipmaps(*ctx->engine);

    FogOptions fog = ctx->view->getFogOptions();
    const float daylight = std::clamp((sy + 0.14f) / 0.28f, 0.0f, 1.0f);
    const float atmosphere = std::clamp(sunIntensity / 100000.0f, 0.0f, 2.0f);
    fog.enabled = true;
    fog.distance = 25.0f;




    fog.cutOffDistance = ctx->camera ? float(ctx->camera->getCullingFar()) * 0.97f : 1.0e7f;
    fog.maximumOpacity = 0.92f;
    fog.height = 0.0f;

    fog.heightFalloff = 1.0f / 2200.0f;

    fog.density = (0.00030f + 0.00018f * daylight) * std::clamp(0.35f + 0.65f * atmosphere, 0.35f, 1.65f);
    fog.inScatteringStart = 40.0f;
    fog.inScatteringSize = 12.0f + 16.0f * daylight;
    fog.color = {1.0f, 1.0f, 1.0f};
    fog.fogColorFromIbl = true;
    fog.skyColor = ctx->aerialTexture;
    kine_atmosphere_fog(ctx, fog);
    ctx->view->setFogOptions(fog);
}


static void kine_aerial_frame(KineFilamentContext *ctx) {
    if (!ctx || !ctx->view || !ctx->camera || !ctx->aerialTexture) return;
    FogOptions fog = ctx->view->getFogOptions();
    if (fog.skyColor != ctx->aerialTexture) return;
    const float cutOff = float(ctx->camera->getCullingFar()) * 0.97f;
    if (std::abs(fog.cutOffDistance - cutOff) > 0.5f) {
        fog.cutOffDistance = cutOff;
        ctx->view->setFogOptions(fog);
    }
}
}
