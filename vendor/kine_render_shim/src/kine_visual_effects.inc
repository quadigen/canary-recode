extern "C++" {

static constexpr int KINE_EFFECT_ATMOSPHERE = 24;
static constexpr int KINE_EFFECT_NIGHT_SKY = 25;
static constexpr int KINE_EFFECT_CAUSTICS = 26;

static void kine_atmosphere_apply(const KineFilamentContext *ctx, std::array<float, 3> &color,
        float dx, float dy, float dz, float sx, float sy, float sz) {
    const auto &effect = ctx->advancedEffects[KINE_EFFECT_ATMOSPHERE];
    if (!effect.enabled) return;
    const float *v = effect.values;
    const float haze = std::max(v[2], 0.0f), glare = std::clamp(v[3], 0.0f, 1.0f);
    if (haze <= 0.0f && glare <= 0.0f) return;
    const float day = std::clamp((sy + 0.13f) / 0.20f, 0.0f, 1.0f);
    const float facing = std::clamp(dx * sx + dy * sy + dz * sz, -1.0f, 1.0f);
    const float amount = 1.0f - std::exp(-haze * 0.45f);
    const float height = std::max(dy - v[1] * 0.35f, 0.0f);
    const float band = std::exp(-height * 7.0f / (1.0f + haze * 0.6f));
    const float toward = 0.5f + 0.5f * facing;
    const float glow = glare * std::pow(std::max(facing, 0.0f), 10.0f) * (0.35f + 0.65f * amount) * day;
    for (int c = 0; c < 3; ++c) {
        const float tint = (v[7 + c] + (v[4 + c] - v[7 + c]) * toward) * (0.06f + 0.94f * day);
        color[c] += (tint - color[c]) * amount * band * 0.85f;
        const float light = std::clamp(v[4 + c] * 1.1f + 0.15f, 0.0f, 1.0f);
        color[c] = std::clamp(color[c] + (std::max(light, color[c]) - color[c]) * glow * 0.8f, 0.0f, 1.0f);
    }
}

static void kine_atmosphere_fog(const KineFilamentContext *ctx, FogOptions &fog) {
    const auto &effect = ctx->advancedEffects[KINE_EFFECT_ATMOSPHERE];
    if (!ctx->atmosphereConfigured) return;
    if (!effect.enabled) {
        fog.enabled = false;
        return;
    }
    const float *v = effect.values;
    fog.density *= std::max(v[0], 0.0f) / 0.3f * (1.0f + std::max(v[2], 0.0f) * 0.35f);
    fog.height = v[1] * 200.0f;
    fog.enabled = fog.density > 0.0f;
}

static void kine_destroy_night_sky(KineFilamentContext *ctx) {
    if (!ctx->nightSkyEntity.isNull()) {
        if (ctx->nightSkyInScene) ctx->scene->remove(ctx->nightSkyEntity);
        ctx->engine->destroy(ctx->nightSkyEntity);
        EntityManager::get().destroy(ctx->nightSkyEntity);
        ctx->nightSkyEntity = {};
    }
    ctx->nightSkyInScene = false;
    if (ctx->nightSkyMI) ctx->engine->destroy(ctx->nightSkyMI);
    if (ctx->nightSkyMaterial) ctx->engine->destroy(ctx->nightSkyMaterial);
    ctx->nightSkyMI = nullptr;
    ctx->nightSkyMaterial = nullptr;
}

static void kine_update_night_sky(KineFilamentContext *ctx) {
    const auto &effect = ctx->advancedEffects[KINE_EFFECT_NIGHT_SKY];
    const float *v = effect.values;
    const float night = std::clamp((-ctx->sunDirection.y - 0.02f) * 6.0f, 0.0f, 1.0f);
    const bool wanted = effect.enabled && night > 0.0f && ctx->camera && ctx->scene && ctx->postProcessQuadMesh &&
            (v[0] > 0.0f || (v[3] > 0.0f && v[5] > 0.0f) || v[6] > 0.0f);
    if (!wanted) {
        if (ctx->nightSkyInScene) {
            ctx->scene->remove(ctx->nightSkyEntity);
            ctx->nightSkyInScene = false;
        }
        return;
    }
    if (!ctx->nightSkyMaterial) {
        ctx->nightSkyMaterial = Material::Builder()
            .package(KINE_NIGHT_SKY_PACKAGE_KINE_NIGHT_SKY_DATA, KINE_NIGHT_SKY_PACKAGE_KINE_NIGHT_SKY_SIZE)
            .build(*ctx->engine);
        if (!ctx->nightSkyMaterial) {
            fprintf(stderr, "[Kine] failed to build the night sky material\n");
            return;
        }
        ctx->nightSkyMI = ctx->nightSkyMaterial->createInstance();
        ctx->nightSkyEntity = EntityManager::get().create();
        RenderableManager::Builder(1)
            .boundingBox({{0, 0, 0}, {1, 1, 1}})
            .material(0, ctx->nightSkyMI)
            .geometry(0, RenderableManager::PrimitiveType::TRIANGLES,
                    ctx->postProcessQuadMesh->vb, ctx->postProcessQuadMesh->ib)
            .culling(false).castShadows(false).receiveShadows(false).fog(false).priority(1)
            .build(*ctx->engine, ctx->nightSkyEntity);
    }
    if (!ctx->nightSkyInScene) {
        ctx->scene->addEntity(ctx->nightSkyEntity);
        ctx->nightSkyInScene = true;
    }
    auto *mi = ctx->nightSkyMI;
    mi->setParameter("moonDirection", -ctx->sunDirection);
    mi->setParameter("night", night);
    mi->setParameter("time", ctx->time);
    mi->setParameter("starBrightness", std::clamp(v[0], 0.0f, 10.0f));
    mi->setParameter("starDensity", std::clamp(v[1], 0.0f, 5.0f));
    mi->setParameter("twinkle", std::clamp(v[2], 0.0f, 1.0f));
    mi->setParameter("moonRadius", std::clamp(v[3], 0.0f, 60.0f) * float(M_PI) / 360.0f);
    mi->setParameter("moonPhase", v[4] - std::floor(v[4]));
    mi->setParameter("moonBrightness", std::clamp(v[5], 0.0f, 10.0f));
    mi->setParameter("aurora", std::clamp(v[6], 0.0f, 10.0f));
    mi->setParameter("auroraSpeed", std::clamp(v[7], 0.0f, 10.0f));
    mi->setParameter("auroraHue", v[8]);
}

static void kine_bind_object_motion(KineFilamentContext *ctx, MaterialInstance *mi, bool enabled,
        const math::mat4 &projection, const math::mat4 &model, const math::mat4 &previousProjection,
        const math::mat4 &previousModel) {
    struct Candidate {
        const KineMovingInstance *instance;
        double score;
        math::float2 velocity;
        math::float4 rect;
    };
    std::vector<Candidate> candidates;
    const math::mat4 view = inverse(model), previousView = inverse(previousModel);
    if (enabled) {
        for (const auto &moving : ctx->movingInstances) {
            const math::mat4 currentClip = projection * view * moving.current;
            const math::mat4 previousClip = previousProjection * previousView * moving.previous;
            math::double2 low{1e9}, high{-1e9}, motion{0.0};
            bool valid = true;
            for (int corner = 0; corner < 8; ++corner) {
                const math::double3 sign{corner & 1 ? 1.0 : -1.0, corner & 2 ? 1.0 : -1.0, corner & 4 ? 1.0 : -1.0};
                const math::double4 local{math::double3(moving.bounds.center) + math::double3(moving.bounds.halfExtent) * sign, 1.0};
                const math::double4 now = currentClip * local, before = previousClip * local;
                if (now.w < 0.02 || before.w < 0.02) {
                    valid = false;
                    break;
                }
                const math::double2 a = now.xy / now.w, b = before.xy / before.w;
                low = min(low, a);
                high = max(high, a);
                motion += (a - b) / 8.0;
            }
            if (!valid || high.x < -1.2 || high.y < -1.2 || low.x > 1.2 || low.y > 1.2) continue;
            const double speed = length(motion);
            const math::double2 size = high - low;
            if (length(size) < 0.004) continue;
            candidates.push_back({&moving, speed * std::sqrt(std::max(size.x * size.y, 1e-6)),
                    math::float2(motion), math::float4{float(low.x), float(low.y), float(high.x), float(high.y)}});
        }
        std::sort(candidates.begin(), candidates.end(),
                [](const Candidate &a, const Candidate &b) { return a.score > b.score; });
    }
    ctx->movingInstanceTotal = uint32_t(ctx->movingInstances.size());
    const int count = int(std::min<size_t>(candidates.size(), KINE_MOTION_OBJECTS));
    std::array<math::float4, KINE_MOTION_OBJECTS * 3> localRows{};
    std::array<math::mat4f, KINE_MOTION_OBJECTS> previousClip{};
    std::array<math::float4, KINE_MOTION_OBJECTS> rects{};
    std::array<math::float4, KINE_MOTION_OBJECTS> velocities{};
    for (int i = 0; i < count; ++i) {
        const auto &moving = *candidates[i].instance;
        const math::mat4 inverseCurrent = inverse(moving.current);
        const math::double3 half = max(math::double3(moving.bounds.halfExtent), math::double3{1e-4});
        const math::mat4 normalize = math::mat4::scaling(1.0 / half) *
                math::mat4::translation(-math::double3(moving.bounds.center));
        const math::mat4 rows = transpose(normalize * inverseCurrent * model);
        for (int row = 0; row < 3; ++row) localRows[i * 3 + row] = math::float4(rows[row]);
        previousClip[i] = math::mat4f(previousProjection * previousView * moving.previous * inverseCurrent * model);
        rects[i] = candidates[i].rect;
        velocities[i] = {candidates[i].velocity, 0.0f, 0.0f};
    }
    mi->setParameter("motionCount", count);
    mi->setParameter("motionLocalFromView", localRows.data(), localRows.size());
    mi->setParameter("motionPreviousClip", previousClip.data(), previousClip.size());
    mi->setParameter("motionRect", rects.data(), rects.size());
    mi->setParameter("motionVelocity", velocities.data(), velocities.size());
}

static void kine_bind_caustics(KineFilamentContext *ctx, MaterialInstance *mi) {
    const auto &effect = ctx->advancedEffects[KINE_EFFECT_CAUSTICS];
    const float *v = effect.values;
    const bool on = effect.enabled && ctx->sunDirection.y > 0.02f && ctx->sunIntensity > 0.0f;
    const float sun = std::clamp(ctx->sunIntensity / 100000.0f, 0.0f, 2.0f) *
            std::clamp((ctx->sunDirection.y - 0.02f) * 6.0f, 0.0f, 1.0f);
    mi->setParameter("causticIntensity", on ? std::clamp(v[0], 0.0f, 5.0f) * sun : 0.0f);
    mi->setParameter("causticScale", std::clamp(v[1], 0.1f, 100.0f));
    mi->setParameter("causticSpeed", std::clamp(v[2], 0.0f, 10.0f));
    mi->setParameter("causticLevel", v[3]);
    mi->setParameter("causticDepth", std::max(v[4], 0.1f));
}

}

KINE_API bool Kine_Filament_SetColorLut(KineFilamentContext *ctx, const float *rgb, int size, float intensity) {
    if (!ctx || !ctx->engine) return false;
    std::vector<math::float3> next;
    int nextSize = 0;
    if (rgb) {
        if (size < 2 || size > 64 || !std::isfinite(intensity)) return false;
        const size_t entries = size_t(size) * size * size;
        const float amount = std::clamp(intensity, 0.0f, 1.0f);
        if (amount > 0.0f) {
            next.reserve(entries);
            for (size_t i = 0; i < entries; ++i) {
                const math::float3 identity{float(i % size) / (size - 1), float(i / size % size) / (size - 1),
                        float(i / (size * size)) / (size - 1)};
                const math::float3 value{rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]};
                if (!std::isfinite(value.r) || !std::isfinite(value.g) || !std::isfinite(value.b)) return false;
                next.push_back(identity + (clamp(value, math::float3{0.0f}, math::float3{1.0f}) - identity) * amount);
            }
            nextSize = size;
        }
    }
    if (next == ctx->colorLut) return true;
    ctx->colorLut = std::move(next);
    ctx->colorLutSize = nextSize;
    const float *g = ctx->gradingInputs;
    const float neutral[] = {0, 1, 1, 1, 0, 0};
    if (std::equal(std::begin(neutral), std::end(neutral), g)) Kine_Filament_ClearColorGrading(ctx);
    else Kine_Filament_SetColorGrading(ctx, g[0], g[1], g[2], g[3], g[4], g[5]);
    return true;
}
