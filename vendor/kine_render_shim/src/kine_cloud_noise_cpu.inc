                                                                    
                                                                             
                                                                               
                                                                            
                                                                           
  
                                                                               
                                      

namespace kine_cloud_cpu {

struct V3 {
    float x, y, z;
};
struct V4 {
    float x, y, z, w;
};

static inline float fractf(float v) { return v - std::floor(v); }
static inline float saturate(float v) { return std::clamp(v, 0.0f, 1.0f); }
static inline float remap01(float value, float low, float high) {
    return saturate((value - low) / (high - low));
}
static inline float mixf(float a, float b, float t) { return a + (b - a) * t; }
            
static inline float modGlsl(float x, float y) { return x - y * std::floor(x / y); }

static inline V4 mul(V4 a, V4 b) { return {a.x * b.x, a.y * b.y, a.z * b.z, a.w * b.w}; }
static inline V4 mul(V4 a, float s) { return {a.x * s, a.y * s, a.z * s, a.w * s}; }
static inline V4 add(V4 a, V4 b) { return {a.x + b.x, a.y + b.y, a.z + b.z, a.w + b.w}; }
static inline V4 sub(V4 a, float s) { return {a.x - s, a.y - s, a.z - s, a.w - s}; }
static inline V4 fract4(V4 a) { return {fractf(a.x), fractf(a.y), fractf(a.z), fractf(a.w)}; }
static inline V4 rsqrt4(V4 a) {
    return {1.0f / std::sqrt(a.x), 1.0f / std::sqrt(a.y), 1.0f / std::sqrt(a.z), 1.0f / std::sqrt(a.w)};
}
static inline V4 mix4(V4 a, V4 b, float t) {
    return {mixf(a.x, b.x, t), mixf(a.y, b.y, t), mixf(a.z, b.z, t), mixf(a.w, b.w, t)};
}

static void perlinHash(V3 gridcell, float s, bool tile, V4& lowz0, V4& lowz1, V4& lowz2,
        V4& highz0, V4& highz1, V4& highz2) {
    const float OFFSET_X = 50.0f, OFFSET_Y = 161.0f;
    const float NOISE_DOMAIN = 69.0f;
    const V3 SOMELARGEFLOATS{635.298681f, 682.357502f, 668.926525f};
    const V3 ZINC{48.500388f, 65.294118f, 63.934599f};

    gridcell.x = gridcell.x - std::floor(gridcell.x * (1.0f / NOISE_DOMAIN)) * NOISE_DOMAIN;
    gridcell.y = gridcell.y - std::floor(gridcell.y * (1.0f / NOISE_DOMAIN)) * NOISE_DOMAIN;
    gridcell.z = gridcell.z - std::floor(gridcell.z * (1.0f / NOISE_DOMAIN)) * NOISE_DOMAIN;
    const float d = NOISE_DOMAIN - 1.5f;
                                                  
    V3 inc1{(d >= gridcell.x ? 1.0f : 0.0f) * (gridcell.x + 1.0f),
            (d >= gridcell.y ? 1.0f : 0.0f) * (gridcell.y + 1.0f),
            (d >= gridcell.z ? 1.0f : 0.0f) * (gridcell.z + 1.0f)};
    if (tile) {
        inc1 = {modGlsl(inc1.x, s), modGlsl(inc1.y, s), modGlsl(inc1.z, s)};
    }

    V4 P{gridcell.x + OFFSET_X, gridcell.y + OFFSET_Y, inc1.x + OFFSET_X, inc1.y + OFFSET_Y};
    P = mul(P, P);
    P = mul(V4{P.x, P.z, P.x, P.z}, V4{P.y, P.y, P.w, P.w});
    const V3 lowMod{1.0f / (SOMELARGEFLOATS.x + gridcell.z * ZINC.x),
            1.0f / (SOMELARGEFLOATS.y + gridcell.z * ZINC.y),
            1.0f / (SOMELARGEFLOATS.z + gridcell.z * ZINC.z)};
    const V3 highMod{1.0f / (SOMELARGEFLOATS.x + inc1.z * ZINC.x),
            1.0f / (SOMELARGEFLOATS.y + inc1.z * ZINC.y),
            1.0f / (SOMELARGEFLOATS.z + inc1.z * ZINC.z)};
    lowz0 = fract4(mul(P, lowMod.x));
    highz0 = fract4(mul(P, highMod.x));
    lowz1 = fract4(mul(P, lowMod.y));
    highz1 = fract4(mul(P, highMod.y));
    lowz2 = fract4(mul(P, lowMod.z));
    highz2 = fract4(mul(P, highMod.z));
}

static float perlin(V3 P, float s, bool tile) {
    P = {P.x * s, P.y * s, P.z * s};
    const V3 Pi{std::floor(P.x), std::floor(P.y), std::floor(P.z)};
    const V3 Pf{P.x - Pi.x, P.y - Pi.y, P.z - Pi.z};
    const V3 Pf1{Pf.x - 1.0f, Pf.y - 1.0f, Pf.z - 1.0f};

    V4 hashx0, hashy0, hashz0, hashx1, hashy1, hashz1;
    perlinHash(Pi, s, tile, hashx0, hashy0, hashz0, hashx1, hashy1, hashz1);

    const V4 gx0 = sub(hashx0, 0.49999f), gy0 = sub(hashy0, 0.49999f), gz0 = sub(hashz0, 0.49999f);
    const V4 gx1 = sub(hashx1, 0.49999f), gy1 = sub(hashy1, 0.49999f), gz1 = sub(hashz1, 0.49999f);
    const V4 px{Pf.x, Pf1.x, Pf.x, Pf1.x};
    const V4 py{Pf.y, Pf.y, Pf1.y, Pf1.y};
    const V4 r0 = mul(rsqrt4(add(add(mul(gx0, gx0), mul(gy0, gy0)), mul(gz0, gz0))),
            add(add(mul(px, gx0), mul(py, gy0)), mul(gz0, Pf.z)));
    const V4 r1 = mul(rsqrt4(add(add(mul(gx1, gx1), mul(gy1, gy1)), mul(gz1, gz1))),
            add(add(mul(px, gx1), mul(py, gy1)), mul(gz1, Pf1.z)));

    auto c2 = [](float x) { return x * x * x * (x * (x * 6.0f - 15.0f) + 10.0f); };
    const V3 blend{c2(Pf.x), c2(Pf.y), c2(Pf.z)};
    const V4 res0 = mix4(r0, r1, blend.z);
    const V4 blend2{blend.x, blend.y, 1.0f - blend.x, 1.0f - blend.y};
                                           
    float result = res0.x * (blend2.z * blend2.w) + res0.y * (blend2.x * blend2.w) +
            res0.z * (blend2.z * blend2.y) + res0.w * (blend2.x * blend2.y);
    result *= 1.0f / std::sqrt(0.75f);
    return ((result * 1.5f) + 1.0f) * 0.5f;
}

static float perlin5Octaves(V3 p, bool tile) {
    V3 xyz = p;
    float a = 1.0f, value = 0.0f;
    const float steps[4] = {2.02f, 2.03f, 2.01f, 2.01f};
    value += a * perlin(xyz, 1.0f, tile);
    for (float factor : steps) {
        a *= 0.5f;
        xyz = {xyz.x * factor, xyz.y * factor, xyz.z * factor};
        value += a * perlin(xyz, 1.0f, tile);
    }
    return value;
}

static float perlin7Octaves(V3 p, float s, bool tile) {
    float f = 1.0f, a = 1.0f, value = 0.0f;
    for (int octave = 0; octave < 7; ++octave) {
        value += a * perlin(p, s * f, tile);
        a *= 0.5f;
        f *= 2.0f;
    }
    return value;
}

static inline void pcg3d(uint32_t& x, uint32_t& y, uint32_t& z) {
    x = x * 1664525u + 1013904223u;
    y = y * 1664525u + 1013904223u;
    z = z * 1664525u + 1013904223u;
    x += y * z;
    y += z * x;
    z += x * y;
    x ^= x >> 16u;
    y ^= y >> 16u;
    z ^= z >> 16u;
    x += y * z;
    y += z * x;
    z += x * y;
}

                                                                            
                                                                            
static inline uint32_t tileCell(float v, int period) {
    const int doubled = int(v * 2.0f);
                                                                     
    if (doubled > -period && doubled < period) return uint32_t(doubled + 4096);
    if (doubled >= period && doubled < 2 * period) return uint32_t(doubled - period + 4096);
    const int tiled = std::abs(doubled) % period;
    return uint32_t((doubled < 0 ? -tiled : tiled) + 4096);
}

                                                                            
                                                                              
                                                            
static float voronoiF1(V3 x, float s, float seed, bool inverted) {
    x = {x.x * s + 0.5f, x.y * s + 0.5f, x.z * s + 0.5f};
    const V3 p{std::floor(x.x), std::floor(x.y), std::floor(x.z)};
    const V3 f{x.x - p.x, x.y - p.y, x.z - p.z};
    const int period = int(s * 2.0f);
    uint32_t tx[3], ty[3], tz[3];
    for (int n = 0; n < 3; ++n) {
        const float b = float(n - 1);
        tx[n] = tileCell(p.x + b + seed * 10.0f, period);
        ty[n] = tileCell(p.y + b + seed * 10.0f, period);
        tz[n] = tileCell(p.z + b + seed * 10.0f, period);
    }
    const float scale = 1.0f / 16777216.0f;
    float nearest = 1.0f;
    for (int k = 0; k < 3; k++) {
        for (int j = 0; j < 3; j++) {
            for (int i = 0; i < 3; i++) {
                uint32_t hx = tx[i], hy = ty[j], hz = tz[k];
                pcg3d(hx, hy, hz);
                const V3 r{float(i - 1) - f.x + float(hx >> 8) * scale,
                        float(j - 1) - f.y + float(hy >> 8) * scale,
                        float(k - 1) - f.z + float(hz >> 8) * scale};
                nearest = std::min(nearest, r.x * r.x + r.y * r.y + r.z * r.z);
            }
        }
    }
    return inverted ? 1.0f - nearest : nearest;
}

static float worley3Octaves(V3 p, float s) {
    const float w1 = saturate(voronoiF1(p, 1.0f * s, 0.0f, true));
    const float w2 = saturate(voronoiF1(p, 2.0f * s, 0.0f, false));
    const float w3 = saturate(voronoiF1(p, 4.0f * s, 0.0f, false));
    float value = w1;
    value = value - w2 * 0.3f;
    value = value - w3 * 0.3f;
    return value;
}

static V3 curlNoise(V3 pos) {
    const float e = 0.05f;
    auto n = [&](float dx, float dy, float dz) {
        return perlin5Octaves({pos.x + dx, pos.y + dy, pos.z + dz}, false);
    };
    V3 c;
    float a = (n(0, e, 0) - n(0, -e, 0)) / (2.0f * e);
    float b = (n(0, 0, e) - n(0, 0, -e)) / (2.0f * e);
    c.x = a - b;
    a = (n(0, 0, e) - n(0, 0, -e)) / (2.0f * e);
    b = (n(e, 0, 0) - n(-e, 0, 0)) / (2.0f * e);
    c.y = a - b;
    a = (n(e, 0, 0) - n(-e, 0, 0)) / (2.0f * e);
    b = (n(0, e, 0) - n(0, -e, 0)) / (2.0f * e);
    c.z = a - b;
    return c;
}

static float dilatePerlinWorley(float p, float w, float x) {
    const float curve = 0.75f;
    if (x < 0.5f) {
        x = x / 0.5f;
        const float n = p + w * x;
        return n * mixf(1.0f, 0.5f, std::pow(x, curve));
    }
    x = (x - 0.5f) / 0.5f;
    const float n = w + p * (1.0f - x);
    return n * mixf(0.5f, 1.0f, std::pow(x, 1.0f / curve));
}

                                             
static inline uint8_t unorm8(float v) { return uint8_t(saturate(v) * 255.0f + 0.5f); }

                                                                     
constexpr float kShape[4] = {0.3f, 0.3f, 1.4f, 1.0f};
constexpr float kWorley[4] = {-0.3f, 1.3f, -0.4f, 1.0f};
constexpr float kShapeScales[4] = {4.0f, 6.0f, 6.0f, 12.0f};
constexpr float kShapeSmall = 24.0f;
constexpr float kDetail[3] = {5.0f, 7.5f, 10.0f};
constexpr float kDetailRemap[2] = {-1.0f, 1.0f};
constexpr float kCurl[3] = {4.0f, -0.5f, 3.0f};

                                                                          
                                             
static void generate(std::array<std::vector<uint8_t>, 3>& out) {
    constexpr uint32_t shapeSize = 64, detailSize = 32, curlSize = 128;
    out[0].resize(size_t(shapeSize) * shapeSize * shapeSize * 4);
    out[1].resize(size_t(detailSize) * detailSize * detailSize * 4);
    out[2].resize(size_t(curlSize) * curlSize * 4);

    const float totalSize = kShape[3];
    for (uint32_t z = 0; z < shapeSize; ++z)
        for (uint32_t y = 0; y < shapeSize; ++y)
            for (uint32_t x = 0; x < shapeSize; ++x) {
                const V3 pos{float(x) / shapeSize, float(y) / shapeSize, float(z) / shapeSize};
                float perlinDilate = perlin7Octaves(pos, kShapeScales[0] * totalSize, true);
                float worleyDilate = worley3Octaves(pos, kShapeScales[1] * totalSize);
                                                                               
                static_assert(kShapeScales[1] == kShapeScales[2]);
                float worleyLarge = worleyDilate;
                float worleyMedium = worley3Octaves(pos, kShapeScales[3] * totalSize);
                float worleySmall = worley3Octaves(pos, kShapeSmall * totalSize);
                perlinDilate = remap01(perlinDilate, kShape[1], kShape[2]);
                worleyDilate = remap01(worleyDilate, kWorley[0], kWorley[1]);
                worleyLarge = remap01(worleyLarge, kWorley[2], kWorley[3]);
                worleyMedium = remap01(worleyMedium, kWorley[2], kWorley[3]);
                worleySmall = remap01(worleySmall, kWorley[2], kWorley[3]);
                const float perlinWorley = dilatePerlinWorley(perlinDilate, worleyDilate, kShape[0]);
                uint8_t* texel = &out[0][((size_t(z) * shapeSize + y) * shapeSize + x) * 4];
                texel[0] = unorm8(perlinWorley);
                texel[1] = unorm8(worleyLarge);
                texel[2] = unorm8(worleyMedium);
                texel[3] = unorm8(worleySmall);
            }

    for (uint32_t z = 0; z < detailSize; ++z)
        for (uint32_t y = 0; y < detailSize; ++y)
            for (uint32_t x = 0; x < detailSize; ++x) {
                const V3 pos{float(x) / detailSize, float(y) / detailSize, float(z) / detailSize};
                uint8_t* texel = &out[1][((size_t(z) * detailSize + y) * detailSize + x) * 4];
                for (int octave = 0; octave < 3; ++octave)
                    texel[octave] = unorm8(remap01(worley3Octaves(pos, kDetail[octave]),
                            kDetailRemap[0], kDetailRemap[1]));
                texel[3] = 255;
            }

    for (uint32_t y = 0; y < curlSize; ++y)
        for (uint32_t x = 0; x < curlSize; ++x) {
            const float u = float(x) / float(curlSize), v = float(y) / float(curlSize);
            V3 noise = curlNoise({u * kCurl[0], v * kCurl[0], 0.0f});
            const float range = kCurl[2] - kCurl[1];
            noise = {(noise.x - kCurl[1]) / range, (noise.y - kCurl[1]) / range, (noise.z - kCurl[1]) / range};
            uint8_t* texel = &out[2][(size_t(y) * curlSize + x) * 4];
            texel[0] = unorm8((noise.x + 1.0f) * 0.5f);
            texel[1] = unorm8((noise.y + 1.0f) * 0.5f);
            texel[2] = unorm8((noise.z + 1.0f) * 0.5f);
            texel[3] = 255;
        }
}

}                            
