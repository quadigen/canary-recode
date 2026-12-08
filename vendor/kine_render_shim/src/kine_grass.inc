


























static constexpr const char *KINE_GRASS_MATERIAL_SOURCE = R"KINE_GRASS_MAT(
material {
    name : "kine_grass",
    shadingModel : lit,
    blending : masked,
    maskThreshold : 0.5,
    doubleSided : false,
    culling : none,
    instanced : true,
    flipUV : false,
    requires : [uv0, color, custom0, custom1],
    variables : [ grassData ],
    parameters : [
        { type : float, name : windStrength },
        { type : float2, name : windDirection },
        { type : float, name : fadeStart },
        { type : float, name : fadeEnd },
        { type : float, name : lodStart },
        { type : float, name : lodEnd },
        { type : float, name : lodMinKeep },
        { type : float3, name : viewerPosition },
        { type : float4, name : interact0 },
        { type : float4, name : interact1 },
        { type : float4, name : interact2 },
        { type : float4, name : interact3 },
        { type : float4, name : interact4 },
        { type : float4, name : interact5 },
        { type : float4, name : interact6 },
        { type : float4, name : interact7 },
        { type : float, name : hasGrassAlbedo },
        { type : sampler2d, name : grassAlbedo },
        { type : sampler2d, name : grassAtlas }
    ]
}

vertex {
    // Characters push grass aside (Wicked's hair particles collide with the
    // scene's colliders). Each interactor is a disc at the character's feet:
    // xyz = feet position (user world), w = sign * (radius * 100 rounded +
    // amplitude in [0, 1)). The sign flips while a trail point springs back,
    // so flattened grass overshoots before it settles.
    void grassInteract(highp vec4 c, highp vec3 root, highp float len,
                       inout highp vec2 push, inout highp float press) {
        highp float packed = abs(c.w);
        if (packed < 0.001) return;
        highp float radius = floor(packed) * 0.01;
        highp float amplitude = fract(packed) * sign(c.w);
        highp vec2 d = root.xz - c.xz;
        highp float horizontal = length(d);
        // Feet height above the strand root: only grass the character is
        // standing in (not grass on a ledge far below or above) reacts.
        highp float above = c.y - root.y;
        highp float vertical = (1.0 - smoothstep(len * 0.7, len + 0.8, above)) *
                               smoothstep(-2.5, -0.6, above);
        highp float radial = 1.0 - smoothstep(radius * 0.35, radius + len * 0.45, horizontal);
        highp float k = radial * vertical * amplitude;
        highp vec2 away = horizontal > 0.001 ? d / horizontal : vec2(0.7071, 0.7071);
        push += away * k;
        press = max(press, k);
    }

    void materialVertex(inout MaterialVertexInputs material) {
        highp float h = clamp(material.uv0.y, 0.0, 1.0);
        // custom0 = strand root (model space) + LOD random, custom1.x = card
        // height. Every per-strand decision uses the root, so all four
        // corners of a card always agree.
        highp vec4 strand = getCustom0();
        highp float strandLength = max(getCustom1().x, 0.01);
        highp vec3 rootWorld = (getWorldFromModelMatrix() * vec4(strand.xyz, 1.0)).xyz;
        highp vec3 root = (getUserWorldFromWorldMatrix() * vec4(rootWorld, 1.0)).xyz;

        // Distance LOD: thin out strands with distance (consistent between the
        // camera and the shadow passes because it uses the viewer position).
        highp float dist = distance(root, materialParams.viewerPosition);
        highp float keep = mix(1.0, materialParams.lodMinKeep,
            smoothstep(materialParams.lodStart, materialParams.lodEnd, dist));
        if (strand.w > keep || dist > materialParams.fadeEnd) {
            // Collapse the whole card onto its root: zero area, no fragments.
            material.worldPosition.xyz = rootWorld;
            material.grassData = vec4(1.0, 0.0, 0.0, 0.0);
            return;
        }

        highp float t = getUserTime().x;
        highp vec2 dir = normalize(materialParams.windDirection + vec2(0.0001, 0.0));
        highp vec2 side = vec2(-dir.y, dir.x);
        // Gust fronts travel downwind; a slower cross wave breaks them up.
        highp float along = dot(root.xz, dir);
        highp float across = dot(root.xz, side);
        highp float gust = sin(along * 0.21 - t * 1.9 + sin(across * 0.13) * 1.7) * 0.5 + 0.5;
        gust = gust * gust * (0.6 + 0.4 * sin(along * 0.047 - t * 0.53 + across * 0.031));
        highp float flutter = sin(t * 5.3 + dot(root.xz, vec2(1.71, 2.37)) + material.color.a * 6.28);
        highp float weight = h * h;
        highp float windPush = materialParams.windStrength * (0.35 + 1.25 * gust) * weight;
        highp vec2 offset = dir * windPush + side * (flutter * 0.18 * materialParams.windStrength * weight);

        highp vec2 push = vec2(0.0);
        highp float press = 0.0;
        grassInteract(materialParams.interact0, root, strandLength, push, press);
        grassInteract(materialParams.interact1, root, strandLength, push, press);
        grassInteract(materialParams.interact2, root, strandLength, push, press);
        grassInteract(materialParams.interact3, root, strandLength, push, press);
        grassInteract(materialParams.interact4, root, strandLength, push, press);
        grassInteract(materialParams.interact5, root, strandLength, push, press);
        grassInteract(materialParams.interact6, root, strandLength, push, press);
        grassInteract(materialParams.interact7, root, strandLength, push, press);
        highp float bend = min(length(push), 1.0);
        if (bend > 0.0001) {
            push *= bend / length(push);
            // Bent strands lean over (more towards the tip) and lose height,
            // so grass under the feet lies flat instead of poking through.
            offset += push * strandLength * 0.9 * (0.35 * h + 0.65 * weight);
            material.worldPosition.y -= strandLength * h * 0.62 * max(bend, press);
        }
        material.worldPosition.xz += offset;
        // Keep the strand length roughly constant while it bends in the wind.
        material.worldPosition.y -= min(dot(offset, offset) * 0.6, strandLength * 0.3) * h;

        // Wicked: fade = saturate(saturate(dist / viewDistance) - 0.8) * 5.
        material.grassData = vec4(
            clamp((dist - materialParams.fadeStart) / max(materialParams.fadeEnd - materialParams.fadeStart, 0.001), 0.0, 1.0),
            h, 0.0, 0.0);
    }
}

fragment {
    void material(inout MaterialInputs material) {
        prepareMaterial(material);
        vec2 uv = getUV0();
        vec4 texel = texture(materialParams_grassAtlas, uv);
        vec3 color = texel.rgb * getColor().rgb;
        if (materialParams.hasGrassAlbedo > 0.5) {
            // Let the terrain's grass layer steer the overall hue.
            vec3 world = getUserWorldPosition();
            vec3 ground = texture(materialParams_grassAlbedo, world.xz * 0.25).rgb;
            float luma = max(dot(ground, vec3(0.299, 0.587, 0.114)), 0.02);
            color = mix(color, color * ground / luma, 0.30);
        }
        // Self occlusion towards the root (Wicked relies on SSAO for this).
        float h = variable_grassData.y;
        color *= mix(0.62, 1.0, smoothstep(0.0, 0.5, h));
        float fade = variable_grassData.x;
        float dither = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
        material.baseColor = vec4(color, fade > dither ? 0.0 : texel.a);
        material.roughness = 0.78;
        material.metallic = 0.0;
        material.reflectance = 0.32;
    }
}
)KINE_GRASS_MAT";

static constexpr float KINE_GRASS_CELL_SIZE = 16.0f;
static constexpr uint32_t KINE_GRASS_MAX_STRANDS_PER_CELL = 9000;
static constexpr uint32_t KINE_GRASS_BILLBOARDS = 2;
static constexpr uint32_t KINE_GRASS_ATLAS_FRAMES = 4;
static constexpr uint32_t KINE_GRASS_CELLS_PER_FRAME = 24;
static constexpr uint64_t KINE_GRASS_RELEASE_FRAMES = 180;

struct KineGrassTriangle {
    uint32_t a, b, c;
    float area, slope, averageWeight;
};

struct KineGrassCell {
    std::vector<uint32_t> triangles;
    math::float3 center{};
    float radius = 0.0f;
    KineMesh *mesh = nullptr;
    bool attempted = false;
    int level = 0;
    uint64_t lastUsedFrame = 0;
};






static constexpr float KINE_GRASS_LOD_KEEP[] = {1.0f, 0.66f, 0.42f, 0.30f};
static constexpr int KINE_GRASS_LOD_LEVELS = int(sizeof(KINE_GRASS_LOD_KEEP) / sizeof(float));

struct KineGrassField {
    std::vector<KineGrassTriangle> triangles;
    std::unordered_map<uint64_t, KineGrassCell> cells;
};

static bool kine_grass_casts_shadows() {
    static const bool enabled = [] {
        const char *env = std::getenv("KINE_GRASS_SHADOWS");
        return !(env && env[0] == '0');
    }();
    return enabled;
}

static bool kine_grass_debug_enabled() {
    static const bool enabled = [] {
        const char *env = std::getenv("KINE_GRASS_DEBUG");
        return env && env[0] != '\0' && env[0] != '0';
    }();
    return enabled;
}

static uint32_t kine_grass_hash(uint32_t x) {
    x ^= x >> 16;
    x *= 0x7feb352du;
    x ^= x >> 15;
    x *= 0x846ca68bu;
    x ^= x >> 16;
    return x;
}

static float kine_grass_random(uint32_t &seed) {
    seed = kine_grass_hash(seed + 0x9e3779b9u);
    return float(seed >> 8) * (1.0f / 16777216.0f);
}

static float kine_grass_weight(const KineTerrainWeights &weight, uint32_t mask) {
    float result = 0.0f;
    for (uint32_t i = 0; i < 8; ++i) {
        if ((mask & (1u << i)) != 0)
            result += std::max(0.0f, weight.values[i]);
    }
    return std::clamp(result, 0.0f, 1.0f);
}



static float kine_grass_noise(math::float3 p) {
    const math::float3 i{std::floor(p.x), std::floor(p.y), std::floor(p.z)};
    const math::float3 f = p - i;
    const math::float3 u = f * f * (3.0f - 2.0f * f);
    auto h = [](float x, float y, float z) {
        uint32_t s = kine_grass_hash(uint32_t(int32_t(x)) * 73856093u ^ uint32_t(int32_t(y)) * 19349663u ^
                                     uint32_t(int32_t(z)) * 83492791u);
        return float(s >> 8) * (1.0f / 16777216.0f);
    };
    const float x00 = h(i.x, i.y, i.z) + (h(i.x + 1, i.y, i.z) - h(i.x, i.y, i.z)) * u.x;
    const float x10 = h(i.x, i.y + 1, i.z) + (h(i.x + 1, i.y + 1, i.z) - h(i.x, i.y + 1, i.z)) * u.x;
    const float x01 = h(i.x, i.y, i.z + 1) + (h(i.x + 1, i.y, i.z + 1) - h(i.x, i.y, i.z + 1)) * u.x;
    const float x11 = h(i.x, i.y + 1, i.z + 1) + (h(i.x + 1, i.y + 1, i.z + 1) - h(i.x, i.y + 1, i.z + 1)) * u.x;
    const float y0 = x00 + (x10 - x00) * u.y;
    const float y1 = x01 + (x11 - x01) * u.y;
    return y0 + (y1 - y0) * u.z;
}






struct KineGrassAtlasRect {
    float aspect;
    float size;
};

static const KineGrassAtlasRect KINE_GRASS_ATLAS_RECTS[KINE_GRASS_ATLAS_FRAMES] = {
    {1.30f, 1.00f},
    {1.10f, 1.18f},
    {1.00f, 1.30f},
    {1.40f, 0.72f},
};

static void kine_grass_paint_blade(std::vector<math::float4> &image, uint32_t width, uint32_t height,
                                   float frameX0, float frameWidth, uint32_t &seed,
                                   float rootX, float bladeHeight, float lean, float baseWidth,
                                   math::float3 baseColor, math::float3 tipColor, bool seedHead) {
    const int rows = int(bladeHeight * float(height));
    for (int y = 0; y < rows && y < int(height); ++y) {
        const float t = float(y) / float(std::max(rows, 1));
        const float cx = frameX0 + (rootX + lean * t * t) * frameWidth;
        float halfWidth = 0.5f * baseWidth * frameWidth * std::pow(std::max(1.0f - t, 0.0f), 0.7f);
        halfWidth = std::max(halfWidth, 0.55f);
        math::float3 color = baseColor + (tipColor - baseColor) * std::pow(t, 0.85f);
        if (seedHead && t > 0.72f) {

            const float s = (t - 0.72f) / 0.28f;
            halfWidth = std::max(halfWidth, 2.6f * std::sin(s * 3.14159f) * frameWidth / 256.0f);
            color = math::float3{0.62f, 0.50f, 0.30f} * (0.85f + 0.3f * std::sin(float(y) * 1.7f));
        }
        const int x0 = int(std::floor(cx - halfWidth - 1.0f));
        const int x1 = int(std::ceil(cx + halfWidth + 1.0f));
        for (int x = x0; x <= x1; ++x) {
            if (x < int(frameX0) + 1 || x >= int(frameX0 + frameWidth) - 1)
                continue;
            const float d = std::abs(float(x) + 0.5f - cx);
            const float coverage = std::clamp(halfWidth - d + 0.5f, 0.0f, 1.0f);
            if (coverage <= 0.0f)
                continue;

            const float rib = 0.82f + 0.30f * (1.0f - std::clamp(d / halfWidth, 0.0f, 1.0f));
            math::float4 &dst = image[size_t(y) * width + size_t(x)];
            const math::float3 c = color * rib;
            dst.x = dst.x * (1.0f - coverage) + c.x * coverage;
            dst.y = dst.y * (1.0f - coverage) + c.y * coverage;
            dst.z = dst.z * (1.0f - coverage) + c.z * coverage;
            dst.w = dst.w + (1.0f - dst.w) * coverage;
        }
    }
    (void)seed;
}

static void kine_grass_paint_atlas(std::vector<math::float4> &image, uint32_t width, uint32_t height) {
    image.assign(size_t(width) * height, math::float4{0.0f});
    const float frameWidth = float(width) / float(KINE_GRASS_ATLAS_FRAMES);
    for (uint32_t frame = 0; frame < KINE_GRASS_ATLAS_FRAMES; ++frame) {
        uint32_t seed = 0x51f15e5u + frame * 7919u;
        const float x0 = float(frame) * frameWidth;
        const KineGrassAtlasRect rect = KINE_GRASS_ATLAS_RECTS[frame];
        const int blades = frame == 2 ? 24 : (frame == 3 ? 62 : 52);
        for (int i = 0; i < blades; ++i) {


            const float spread = 0.5f * rect.aspect * 0.86f;
            const float root = 0.5f + (kine_grass_random(seed) * 2.0f - 1.0f) * spread;
            const float outward = (root - 0.5f) * 0.9f;
            const float lean = outward * (0.15f + 0.35f * kine_grass_random(seed)) +
                               (kine_grass_random(seed) - 0.5f) * 0.22f;
            float bladeHeight = 0.45f + 0.53f * kine_grass_random(seed);
            const float baseWidth = (frame == 2 ? 0.016f : 0.024f) * (0.7f + 0.6f * kine_grass_random(seed));
            const float dry = kine_grass_random(seed);
            math::float3 baseColor{0.10f, 0.16f, 0.045f};
            math::float3 tipColor;
            bool seedHead = false;
            switch (frame) {
            default:
            case 0:
                tipColor = dry < 0.25f ? math::float3{0.70f, 0.64f, 0.32f} : math::float3{0.40f, 0.58f, 0.14f};
                break;
            case 1:
                tipColor = dry < 0.6f ? math::float3{0.74f, 0.66f, 0.38f} : math::float3{0.46f, 0.56f, 0.18f};
                baseColor = math::float3{0.13f, 0.17f, 0.06f};
                break;
            case 2:
                seedHead = i % 3 != 0;
                tipColor = seedHead ? math::float3{0.50f, 0.52f, 0.24f} : math::float3{0.36f, 0.55f, 0.13f};
                if (!seedHead) bladeHeight *= 0.6f;
                break;
            case 3:
                tipColor = math::float3{0.34f, 0.58f, 0.12f} * (0.85f + 0.3f * dry);
                bladeHeight *= 0.85f;
                break;
            }
            kine_grass_paint_blade(image, width, height, x0, frameWidth, seed, root,
                                   bladeHeight * 0.97f, lean, baseWidth, baseColor, tipColor, seedHead);
        }
    }


    math::double3 sum{0.0};
    double weight = 0.0;
    for (const math::float4 &p : image) {
        sum += math::double3{p.x, p.y, p.z} * double(p.w);
        weight += p.w;
    }
    const math::float3 average = weight > 0.0 ? math::float3(sum / weight) : math::float3{0.2f, 0.3f, 0.1f};
    for (math::float4 &p : image) {
        if (p.w <= 0.0f) {
            p.x = average.x;
            p.y = average.y;
            p.z = average.z;
        } else if (p.w < 1.0f) {

            const float k = 1.0f / p.w;
            p.x = std::min(p.x * k, 1.0f);
            p.y = std::min(p.y * k, 1.0f);
            p.z = std::min(p.z * k, 1.0f);
        }
    }
}

static float kine_grass_coverage(const std::vector<math::float4> &level, float scale) {
    size_t covered = 0;
    for (const math::float4 &p : level)
        if (p.w * scale > 0.5f) ++covered;
    return level.empty() ? 0.0f : float(covered) / float(level.size());
}



static Texture *kine_grass_build_atlas(Engine *engine) {
    if (!engine) return nullptr;
    constexpr uint32_t width = 1024, height = 256;
    std::vector<math::float4> level;
    kine_grass_paint_atlas(level, width, height);
    const float targetCoverage = kine_grass_coverage(level, 1.0f);
    uint32_t levels = 1;
    while ((width >> levels) >= 4 && (height >> levels) >= 1) ++levels;
    Texture *texture = Texture::Builder()
        .width(width).height(height).levels(uint8_t(levels))
        .usage(Texture::Usage::UPLOADABLE | Texture::Usage::SAMPLEABLE)
        .format(Texture::InternalFormat::SRGB8_A8)
        .build(*engine);
    if (!texture) return nullptr;
    uint32_t w = width, h = height;
    for (uint32_t mip = 0; mip < levels; ++mip) {
        float scale = 1.0f;
        if (mip > 0) {
            float lo = 0.0f, hi = 4.0f;
            for (int it = 0; it < 12; ++it) {
                const float mid = 0.5f * (lo + hi);
                if (kine_grass_coverage(level, mid) < targetCoverage) lo = mid; else hi = mid;
            }
            scale = hi;
        }
        const size_t bytes = size_t(w) * h * 4;
        auto *pixels = static_cast<uint8_t *>(malloc(bytes));
        if (!pixels) break;

        auto toSrgb = [](float v) { return uint8_t(std::lround(std::clamp(v, 0.0f, 1.0f) * 255.0f)); };
        for (size_t i = 0; i < size_t(w) * h; ++i) {
            pixels[i * 4 + 0] = toSrgb(level[i].x);
            pixels[i * 4 + 1] = toSrgb(level[i].y);
            pixels[i * 4 + 2] = toSrgb(level[i].z);
            pixels[i * 4 + 3] = uint8_t(std::lround(std::clamp(level[i].w * scale, 0.0f, 1.0f) * 255.0f));
        }
        texture->setImage(*engine, mip, Texture::PixelBufferDescriptor(
            pixels, bytes, Texture::Format::RGBA, Texture::Type::UBYTE,
            [](void *buffer, size_t, void *) { free(buffer); }));
        if (mip + 1 >= levels) break;


        const uint32_t nw = std::max(w / 2, 1u), nh = std::max(h / 2, 1u);
        std::vector<math::float4> next(size_t(nw) * nh);
        for (uint32_t y = 0; y < nh; ++y) {
            for (uint32_t x = 0; x < nw; ++x) {
                math::float3 c{0.0f};
                float a = 0.0f, n = 0.0f;
                for (uint32_t dy = 0; dy < 2; ++dy) {
                    for (uint32_t dx = 0; dx < 2; ++dx) {
                        const uint32_t sx = std::min(x * 2 + dx, w - 1), sy = std::min(y * 2 + dy, h - 1);
                        const math::float4 &p = level[size_t(sy) * w + sx];
                        c += math::float3{p.x, p.y, p.z} * std::max(p.w, 0.02f);
                        a += p.w;
                        n += std::max(p.w, 0.02f);
                    }
                }
                c /= n;
                next[size_t(y) * nw + x] = math::float4{c.x, c.y, c.z, a * 0.25f};
            }
        }
        level.swap(next);
        w = nw;
        h = nh;
    }
    return texture;
}



static math::double3 kine_grass_to_world(const float *m, const double *worldPosition, math::float3 p) {
    return math::double3{
        double(m[0]) * p.x + double(m[1]) * p.y + double(m[2]) * p.z + (worldPosition ? worldPosition[0] : m[3]),
        double(m[4]) * p.x + double(m[5]) * p.y + double(m[6]) * p.z + (worldPosition ? worldPosition[1] : m[7]),
        double(m[8]) * p.x + double(m[9]) * p.y + double(m[10]) * p.z + (worldPosition ? worldPosition[2] : m[11])};
}

static double kine_grass_scale(const float *m) {
    const double sx = std::sqrt(double(m[0]) * m[0] + double(m[4]) * m[4] + double(m[8]) * m[8]);
    const double sy = std::sqrt(double(m[1]) * m[1] + double(m[5]) * m[5] + double(m[9]) * m[9]);
    const double sz = std::sqrt(double(m[2]) * m[2] + double(m[6]) * m[6] + double(m[10]) * m[10]);
    return std::max({sx, sy, sz});
}

static bool kine_grass_is_near(
    const KineFilamentContext *ctx, const KineMesh *terrain, const float *m, const double *worldPosition) {
    if (!ctx || !terrain || !m)
        return false;
    const math::double3 c = kine_grass_to_world(m, worldPosition, terrain->localBounds.center);
    const math::float3 e = terrain->localBounds.halfExtent;
    const double radius = std::sqrt(double(e.x) * e.x + double(e.y) * e.y + double(e.z) * e.z) * kine_grass_scale(m);
    const double dx = c.x - ctx->cameraEye.x, dy = c.y - ctx->cameraEye.y, dz = c.z - ctx->cameraEye.z;
    const double maxDistance = double(ctx->grassDistance) + radius + 2.0;
    return dx * dx + dy * dy + dz * dz <= maxDistance * maxDistance;
}

static uint64_t kine_grass_cell_key(int32_t x, int32_t z) {
    return (uint64_t(uint32_t(x)) << 32) | uint64_t(uint32_t(z));
}

static void kine_grass_destroy_mesh(KineFilamentContext *ctx, KineMesh *grass) {
    if (!grass) return;
    kine_invalidate_batches(ctx, grass, nullptr);
    if (ctx->engine) {
        if (grass->vb) ctx->engine->destroy(grass->vb);
        if (grass->ib) ctx->engine->destroy(grass->ib);
    }
    delete grass;
}

static void kine_grass_release(KineFilamentContext *ctx, KineMesh *terrain) {
    if (!ctx || !terrain)
        return;
    ctx->grassOwners.erase(terrain);
    terrain->grassAttempted = false;
    KineGrassField *field = terrain->grassField;
    terrain->grassField = nullptr;
    if (!field)
        return;
    for (auto &[key, cell] : field->cells) {
        (void)key;
        kine_grass_destroy_mesh(ctx, cell.mesh);
        cell.mesh = nullptr;
    }
    delete field;
}


static KineGrassField *kine_grass_build_field(KineFilamentContext *ctx, KineMesh *terrain) {
    if (!ctx || !terrain || terrain->terrainWeights.size() != terrain->vertices.size() ||
        terrain->indices.size() < 3 || ctx->grassDensity <= 0.0f || ctx->grassLayerMask == 0)
        return nullptr;
    auto *field = new KineGrassField();
    field->triangles.reserve(terrain->indices.size() / 3);
    for (size_t t = 0; t + 2 < terrain->indices.size(); t += 3) {
        const uint32_t a = terrain->indices[t], b = terrain->indices[t + 1], c = terrain->indices[t + 2];
        if (a >= terrain->vertices.size() || b >= terrain->vertices.size() || c >= terrain->vertices.size())
            continue;
        const KineVertex &v0 = terrain->vertices[a];
        const KineVertex &v1 = terrain->vertices[b];
        const KineVertex &v2 = terrain->vertices[c];
        const math::float3 p0{v0.px, v0.py, v0.pz};
        const math::float3 p1{v1.px, v1.py, v1.pz};
        const math::float3 p2{v2.px, v2.py, v2.pz};
        const math::float3 crossed = cross(p1 - p0, p2 - p0);
        const float twiceArea = length(crossed);
        if (twiceArea <= 0.000001f)
            continue;
        const float slope = std::abs(crossed.y / twiceArea);
        if (slope < 0.62f)
            continue;
        const float weight = (
            kine_grass_weight(terrain->terrainWeights[a], ctx->grassLayerMask) +
            kine_grass_weight(terrain->terrainWeights[b], ctx->grassLayerMask) +
            kine_grass_weight(terrain->terrainWeights[c], ctx->grassLayerMask)) / 3.0f;
        if (weight < 0.06f)
            continue;
        const float slopeFactor = std::clamp((slope - 0.62f) / 0.25f, 0.0f, 1.0f);
        const uint32_t index = uint32_t(field->triangles.size());
        field->triangles.push_back({a, b, c, twiceArea * 0.5f, slopeFactor, weight});
        const math::float3 centroid = (p0 + p1 + p2) / 3.0f;
        const int32_t cx = int32_t(std::floor(centroid.x / KINE_GRASS_CELL_SIZE));
        const int32_t cz = int32_t(std::floor(centroid.z / KINE_GRASS_CELL_SIZE));
        field->cells[kine_grass_cell_key(cx, cz)].triangles.push_back(index);
    }
    if (field->cells.empty()) {
        if (kine_grass_debug_enabled())
            fprintf(stderr, "[Kine Grass] skipped terrain mesh=%p: no eligible upward-facing triangles on layer mask=0x%02x\n",
                (void *)terrain, (unsigned)ctx->grassLayerMask);
        delete field;
        return nullptr;
    }
    for (auto &[key, cell] : field->cells) {
        (void)key;
        math::float3 lo{std::numeric_limits<float>::max()}, hi{std::numeric_limits<float>::lowest()};
        for (uint32_t index : cell.triangles) {
            const KineGrassTriangle &tri = field->triangles[index];
            for (uint32_t v : {tri.a, tri.b, tri.c}) {
                const KineVertex &vertex = terrain->vertices[v];
                lo = min(lo, math::float3{vertex.px, vertex.py, vertex.pz});
                hi = max(hi, math::float3{vertex.px, vertex.py, vertex.pz});
            }
        }
        cell.center = (lo + hi) * 0.5f;
        cell.radius = length(hi - lo) * 0.5f + ctx->grassHeight * 1.5f;
    }
    if (kine_grass_debug_enabled())
        fprintf(stderr, "[Kine Grass] terrain=%p: %zu eligible triangles in %zu cells\n",
            (void *)terrain, field->triangles.size(), field->cells.size());
    return field;
}

static float kine_grass_lod_start(const KineFilamentContext *ctx) {
    return std::min(12.0f, ctx->grassDistance * 0.2f);
}

static float kine_grass_lod_end(const KineFilamentContext *ctx) {
    return std::max(ctx->grassDistance * 0.55f, kine_grass_lod_start(ctx) + 1.0f);
}
static constexpr float KINE_GRASS_LOD_MIN_KEEP = 0.30f;


static float kine_grass_lod_keep(const KineFilamentContext *ctx, float distance) {
    const float a = kine_grass_lod_start(ctx), b = kine_grass_lod_end(ctx);
    float t = std::clamp((distance - a) / (b - a), 0.0f, 1.0f);
    t = t * t * (3.0f - 2.0f * t);
    return 1.0f + (KINE_GRASS_LOD_MIN_KEEP - 1.0f) * t;
}

static int kine_grass_lod_level(const KineFilamentContext *ctx, float nearestDistance) {
    const float keep = kine_grass_lod_keep(ctx, nearestDistance);
    int level = 0;
    while (level + 1 < KINE_GRASS_LOD_LEVELS && KINE_GRASS_LOD_KEEP[level + 1] >= keep)
        ++level;
    return level;
}

static KineMesh *kine_grass_generate_cell(KineFilamentContext *ctx, KineMesh *terrain,
                                          KineGrassField *field, const KineGrassCell &cell, uint64_t cellKey,
                                          int level) {
    const float levelKeep = KINE_GRASS_LOD_KEEP[std::clamp(level, 0, KINE_GRASS_LOD_LEVELS - 1)];
    double weightedArea = 0.0;
    for (uint32_t index : cell.triangles) {
        const KineGrassTriangle &tri = field->triangles[index];
        weightedArea += double(tri.area) * tri.averageWeight * tri.slope;
    }
    if (weightedArea <= 0.0)
        return nullptr;
    const float density = float(std::min<double>(ctx->grassDensity,
        double(KINE_GRASS_MAX_STRANDS_PER_CELL) / weightedArea));


    const uint32_t billboards = level >= 2 ? 1u : KINE_GRASS_BILLBOARDS;
    const uint32_t vertsPerStrand = billboards * 4;
    auto *grass = new KineMesh();
    grass->useImportedMaterials = false;
    grass->doubleSided = true;
    const size_t expected = size_t(weightedArea * density * levelKeep * 1.1) + 16;
    grass->vertices.reserve(expected * vertsPerStrand);
    grass->vertexColors.reserve(expected * vertsPerStrand);
    grass->terrainWeights.reserve(expected * vertsPerStrand);
    grass->indices.reserve(expected * billboards * 6);
    size_t strands = 0;
    const float randomness = 0.55f;
    const float frameWidth = 1.0f / float(KINE_GRASS_ATLAS_FRAMES);

    for (uint32_t index : cell.triangles) {
        if (strands >= KINE_GRASS_MAX_STRANDS_PER_CELL) break;
        const KineGrassTriangle &tri = field->triangles[index];
        uint32_t triangleSeed = kine_grass_hash(uint32_t(cellKey) ^ uint32_t(cellKey >> 32) ^
            uint32_t(tri.a * 73856093u) ^ uint32_t(tri.b * 19349663u) ^ uint32_t(tri.c * 83492791u));
        const float expectedCount = tri.area * density * tri.averageWeight * tri.slope;
        int candidates = int(expectedCount);
        if (kine_grass_random(triangleSeed) < expectedCount - float(candidates))
            ++candidates;
        const KineVertex &v0 = terrain->vertices[tri.a];
        const KineVertex &v1 = terrain->vertices[tri.b];
        const KineVertex &v2 = terrain->vertices[tri.c];
        const math::float3 p0{v0.px, v0.py, v0.pz}, p1{v1.px, v1.py, v1.pz}, p2{v2.px, v2.py, v2.pz};
        const math::float3 n0{v0.nx, v0.ny, v0.nz}, n1{v1.nx, v1.ny, v1.nz}, n2{v2.nx, v2.ny, v2.nz};
        const float m0 = kine_grass_weight(terrain->terrainWeights[tri.a], ctx->grassLayerMask);
        const float m1 = kine_grass_weight(terrain->terrainWeights[tri.b], ctx->grassLayerMask);
        const float m2 = kine_grass_weight(terrain->terrainWeights[tri.c], ctx->grassLayerMask);
        for (int j = 0; j < candidates && strands < KINE_GRASS_MAX_STRANDS_PER_CELL; ++j) {
            uint32_t seed = kine_grass_hash(triangleSeed ^ (uint32_t(j + 1) * 0x9e3779b1u));

            const float lodRandom = kine_grass_random(seed);
            if (lodRandom >= levelKeep)
                continue;

            float f = kine_grass_random(seed), g = kine_grass_random(seed);
            if (f + g > 1.0f) { f = 1.0f - f; g = 1.0f - g; }
            const float w0 = 1.0f - f - g;
            const float mask = w0 * m0 + f * m1 + g * m2;
            if (mask < 0.30f || kine_grass_random(seed) > std::min(mask * 1.4f, 1.0f))
                continue;
            math::float3 target = normalize(n0 * w0 + n1 * f + n2 * g);
            if (!(target.y > 0.05f)) target = math::float3{0.0f, 1.0f, 0.0f};


            const math::float3 base = p0 * w0 + p1 * f + p2 * g - math::float3{0.0f, 0.06f * ctx->grassHeight, 0.0f};

            const float patch = kine_grass_noise(base * 0.09f);

            const math::float3 helper = std::abs(target.y) < 0.95f ? math::float3{0, 1, 0} : math::float3{1, 0, 0};
            const math::float3 t0 = normalize(cross(helper, target));
            const math::float3 b0 = cross(target, t0);
            const float angle = kine_grass_random(seed) * 6.2831853f;
            const math::float3 tangent = t0 * std::cos(angle) + b0 * std::sin(angle);
            const math::float3 binormal = cross(target, tangent);

            const uint32_t frame = uint32_t(kine_grass_noise(base * 0.35f + math::float3{17.0f}) * 1000.0f +
                                            kine_grass_random(seed) * 1.6f) % KINE_GRASS_ATLAS_FRAMES;
            const KineGrassAtlasRect rect = KINE_GRASS_ATLAS_RECTS[frame];
            float len = (1.0f + (kine_grass_random(seed) - 1.0f) * randomness) * ctx->grassHeight * rect.size;
            len *= 0.70f + 0.55f * patch;
            const float halfWidth = rect.aspect * len * 0.5f;
            const float tint = 0.86f + 0.26f * kine_grass_random(seed);
            const float warm = (kine_grass_random(seed) - 0.5f) * 0.12f;
            const math::float4 color{tint * (1.0f + warm), tint, tint * (1.0f - warm), lodRandom};
            const float u0 = float(frame) * frameWidth, u1 = u0 + frameWidth;

            for (uint32_t billboard = 0; billboard < billboards; ++billboard) {


                const float siz = billboard == 0 ? 1.0f : 0.45f + 0.55f * kine_grass_random(seed);
                const float rot = billboard == 0 ? 0.0f : 0.35f * 3.14159265f + kine_grass_random(seed) * 0.3f * 3.14159265f;
                const math::float3 axis = tangent * std::cos(rot) + binormal * std::sin(rot);
                const uint32_t start = uint32_t(grass->vertices.size());
                for (uint32_t corner = 0; corner < 4; ++corner) {
                    const float x = (corner == 0 || corner == 3) ? -1.0f : 1.0f;
                    const float y = corner < 2 ? 0.0f : 1.0f;
                    const math::float3 position = base + axis * (x * halfWidth * siz) + target * (y * len * siz);
                    KineVertex vertex{};
                    vertex.px = position.x;
                    vertex.py = position.y;
                    vertex.pz = position.z;
                    vertex.nx = target.x;
                    vertex.ny = target.y;
                    vertex.nz = target.z;
                    vertex.u = x < 0.0f ? u0 : u1;
                    vertex.v = y;
                    grass->vertices.push_back(vertex);
                    grass->vertexColors.push_back(color);

                    KineTerrainWeights strandData{};
                    strandData.values[0] = base.x;
                    strandData.values[1] = base.y;
                    strandData.values[2] = base.z;
                    strandData.values[3] = lodRandom;
                    strandData.values[4] = len * siz;
                    grass->terrainWeights.push_back(strandData);
                }
                grass->indices.insert(grass->indices.end(), {start, start + 1, start + 2, start, start + 2, start + 3});
            }
            ++strands;
        }
    }

    if (grass->vertices.empty()) {
        delete grass;
        return nullptr;
    }
    grass->indexCount = uint32_t(grass->indices.size());
    uploadMesh(grass, ctx->engine);
    if (!grass->vb || !grass->ib) {
        if (grass->vb) ctx->engine->destroy(grass->vb);
        if (grass->ib) ctx->engine->destroy(grass->ib);
        delete grass;
        return nullptr;
    }
    if (kine_grass_debug_enabled())
        fprintf(stderr, "[Kine Grass] cell (%d,%d) level %d of terrain=%p: %zu strands\n",
            int32_t(cellKey >> 32), int32_t(uint32_t(cellKey)), level, (void *)terrain, strands);

    std::vector<KineVertex>().swap(grass->vertices);
    std::vector<math::float4>().swap(grass->vertexColors);
    std::vector<KineTerrainWeights>().swap(grass->terrainWeights);
    std::vector<uint32_t>().swap(grass->indices);
    return grass;
}



static void kine_grass_collect(KineFilamentContext *ctx, KineMesh *terrain, const float *transform,
                               const double *worldPosition, std::vector<KineMesh *> &out) {
    if (!ctx || !terrain || !ctx->grassEnabled || !ctx->grassShader || !ctx->grassAtlas ||
        !terrain->vb || !terrain->ib || terrain->terrainWeights.empty() ||
        !kine_grass_is_near(ctx, terrain, transform, worldPosition))
        return;
    if (!terrain->grassAttempted) {
        terrain->grassAttempted = true;
        ctx->grassOwners.insert(terrain);
        terrain->grassField = kine_grass_build_field(ctx, terrain);
    }
    KineGrassField *field = terrain->grassField;
    if (!field)
        return;
    if (ctx->grassBudgetFrame != ctx->batchFrame) {
        ctx->grassBudgetFrame = ctx->batchFrame;
        ctx->grassBuildBudget = KINE_GRASS_CELLS_PER_FRAME;
    }
    const double scale = kine_grass_scale(transform);
    const double reach = double(ctx->grassDistance);
    for (auto &[key, cell] : field->cells) {
        const math::double3 c = kine_grass_to_world(transform, worldPosition, cell.center);
        const double dx = c.x - ctx->cameraEye.x, dy = c.y - ctx->cameraEye.y, dz = c.z - ctx->cameraEye.z;
        const double limit = reach + double(cell.radius) * scale;
        const double distanceSq = dx * dx + dy * dy + dz * dz;
        if (distanceSq > limit * limit)
            continue;
        const float nearest = float(std::max(std::sqrt(distanceSq) - double(cell.radius) * scale, 0.0));
        const int level = kine_grass_lod_level(ctx, nearest);
        const bool upgrade = cell.attempted && cell.mesh && level < cell.level;
        if ((!cell.attempted || upgrade) && ctx->grassBuildBudget > 0) {
            --ctx->grassBuildBudget;
            KineMesh *mesh = kine_grass_generate_cell(ctx, terrain, field, cell, key, level);
            if (cell.mesh) {


                ctx->grassRetired.push_back({cell.mesh, ctx->batchFrame});
            }
            cell.attempted = true;
            cell.mesh = mesh;
            cell.level = level;
        }
        if (cell.mesh) {
            cell.lastUsedFrame = ctx->batchFrame;
            out.push_back(cell.mesh);
        }
    }
}


static void kine_grass_prune(KineFilamentContext *ctx) {
    if (!ctx)
        return;
    for (size_t i = 0; i < ctx->grassRetired.size();) {
        if (ctx->grassRetired[i].second + 4 < ctx->batchFrame) {
            kine_grass_destroy_mesh(ctx, ctx->grassRetired[i].first);
            ctx->grassRetired[i] = ctx->grassRetired.back();
            ctx->grassRetired.pop_back();
        } else {
            ++i;
        }
    }
    if (ctx->grassOwners.empty() || ctx->batchFrame % 30 != 0)
        return;
    for (KineMesh *terrain : ctx->grassOwners) {
        KineGrassField *field = terrain ? terrain->grassField : nullptr;
        if (!field) continue;
        for (auto &[key, cell] : field->cells) {
            (void)key;
            if (cell.attempted && cell.lastUsedFrame + KINE_GRASS_RELEASE_FRAMES < ctx->batchFrame) {
                kine_grass_destroy_mesh(ctx, cell.mesh);
                cell.mesh = nullptr;
                cell.attempted = false;
            }
        }
    }
}

static void kine_grass_apply_uniforms(KineFilamentContext *ctx) {
    if (!ctx || !ctx->grassShader) return;
    auto &u = ctx->grassShader->uniforms;
    u["windStrength"] = {ctx->grassWind};
    u["windDirection"] = {ctx->grassWindDirection.x, ctx->grassWindDirection.y};
    u["fadeStart"] = {ctx->grassDistance * 0.80f};
    u["fadeEnd"] = {ctx->grassDistance};
    u["lodStart"] = {kine_grass_lod_start(ctx)};
    u["lodEnd"] = {kine_grass_lod_end(ctx)};
    u["lodMinKeep"] = {KINE_GRASS_LOD_MIN_KEEP};
    u["viewerPosition"] = {float(ctx->cameraEye.x), float(ctx->cameraEye.y), float(ctx->cameraEye.z)};
    ctx->grassShader->boundsPadding = ctx->grassWind * 1.6f + ctx->grassHeight * 1.2f + 0.2f;
    for (int i = 0; i < KINE_GRASS_INTERACTORS; ++i)
        u[std::string("interact") + char('0' + i)] = {ctx->grassInteractUniform[i].x, ctx->grassInteractUniform[i].y,
            ctx->grassInteractUniform[i].z, ctx->grassInteractUniform[i].w};
}








static constexpr float KINE_GRASS_TRAIL_LIFETIME = 2.2f;

static math::float4 kine_grass_pack_interactor(math::float3 p, float radius, float amplitude) {
    const float r = std::clamp(std::round(radius * 100.0f), 1.0f, 100000.0f);
    const float a = std::clamp(std::abs(amplitude), 0.0f, 0.99f);
    if (a < 0.004f) return math::float4{0.0f};
    return math::float4{p.x, p.y, p.z, (amplitude < 0.0f ? -1.0f : 1.0f) * (r + a)};
}

static void kine_grass_update_interaction(KineFilamentContext *ctx) {
    const double now = std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();

    ctx->grassInteractLast.resize(ctx->grassInteractors.size(), math::float4{0.0f, 0.0f, 0.0f, -1.0f});
    for (size_t i = 0; i < ctx->grassInteractors.size(); ++i) {
        const math::float4 current = ctx->grassInteractors[i];
        math::float4 &last = ctx->grassInteractLast[i];
        const math::float3 delta = current.xyz - last.xyz;
        if (last.w < 0.0f || length(delta) > 3.0f * current.w) {
            last = current;
        } else if (length(delta) > 0.55f * current.w) {
            ctx->grassTrail.push_back({last.xyz, last.w, now});
            last = current;
        }
    }
    ctx->grassTrail.erase(std::remove_if(ctx->grassTrail.begin(), ctx->grassTrail.end(),
        [now](const KineGrassTrailPoint &point) { return now - point.born > KINE_GRASS_TRAIL_LIFETIME; }),
        ctx->grassTrail.end());

    std::array<math::float4, KINE_GRASS_INTERACTORS> slots{};
    int used = 0;
    for (const math::float4 &current : ctx->grassInteractors) {
        if (used == KINE_GRASS_INTERACTORS) break;
        slots[used++] = kine_grass_pack_interactor(current.xyz, current.w, 0.99f);
    }

    for (auto it = ctx->grassTrail.rbegin(); it != ctx->grassTrail.rend() && used < KINE_GRASS_INTERACTORS; ++it) {
        const float age = float(now - it->born);
        const float amplitude = std::exp(-2.4f * age) * std::cos(5.2f * age);
        slots[used++] = kine_grass_pack_interactor(it->position, it->radius, amplitude);
    }
    bool changed = false;
    for (int i = 0; i < KINE_GRASS_INTERACTORS; ++i) {
        if (slots[i] != ctx->grassInteractUniform[i]) {
            changed = true;
            ctx->grassInteractUniform[i] = slots[i];
            ctx->grassShader->uniforms[std::string("interact") + char('0' + i)] = {slots[i].x, slots[i].y, slots[i].z, slots[i].w};
        }
    }
    if (changed) ctx->grassInteractDirty = true;
}


static void kine_grass_frame(KineFilamentContext *ctx) {
    if (!ctx || !ctx->grassShader) return;
    kine_grass_prune(ctx);
    const math::float3 eye{float(ctx->cameraEye.x), float(ctx->cameraEye.y), float(ctx->cameraEye.z)};
    bool refresh = false;
    if (length(eye - ctx->grassUniformEye) > 0.25f) {
        ctx->grassUniformEye = eye;
        ctx->grassShader->uniforms["viewerPosition"] = {eye.x, eye.y, eye.z};
        refresh = true;
    }
    kine_grass_update_interaction(ctx);
    if (ctx->grassInteractDirty) {
        ctx->grassInteractDirty = false;
        refresh = true;
    }
    if (refresh)
        kine_refresh_shader_instances(ctx->grassShader);
}

static void kine_grass_release_all(KineFilamentContext *ctx) {
    while (ctx && !ctx->grassOwners.empty())
        kine_grass_release(ctx, *ctx->grassOwners.begin());
    if (ctx) {
        for (auto &retired : ctx->grassRetired)
            kine_grass_destroy_mesh(ctx, retired.first);
        ctx->grassRetired.clear();
    }
}
