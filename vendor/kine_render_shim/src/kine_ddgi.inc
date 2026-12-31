extern "C++" {

static constexpr float KINE_DDGI_PI = 3.14159265358979f;
static constexpr int KINE_DDGI_MAX_X = 32;
static constexpr int KINE_DDGI_MAX_Y = 16;
static constexpr int KINE_DDGI_MAX_Z = 32;
static constexpr int KINE_DDGI_MAX_PROBES = KINE_DDGI_MAX_X * KINE_DDGI_MAX_Y * KINE_DDGI_MAX_Z;
static constexpr int KINE_DDGI_TILES_PER_ROW = 128;
static constexpr int KINE_DDGI_TILE_ROWS = KINE_DDGI_MAX_PROBES / KINE_DDGI_TILES_PER_ROW;
static constexpr int KINE_DDGI_IRRADIANCE_INTERIOR = 6;
static constexpr int KINE_DDGI_IRRADIANCE_TILE = KINE_DDGI_IRRADIANCE_INTERIOR + 2;
static constexpr int KINE_DDGI_DEPTH_INTERIOR = 14;
static constexpr int KINE_DDGI_DEPTH_TILE = KINE_DDGI_DEPTH_INTERIOR + 2;
static constexpr int KINE_DDGI_IRRADIANCE_TEXELS = KINE_DDGI_IRRADIANCE_INTERIOR * KINE_DDGI_IRRADIANCE_INTERIOR;
static constexpr int KINE_DDGI_DEPTH_TEXELS = KINE_DDGI_DEPTH_INTERIOR * KINE_DDGI_DEPTH_INTERIOR;
static constexpr int KINE_DDGI_MAX_RAYS = 256;

struct KineDdgiBox {
    math::float3 lo{std::numeric_limits<float>::max()};
    math::float3 hi{-std::numeric_limits<float>::max()};
    void grow(const math::float3& p) { lo = min(lo, p); hi = max(hi, p); }
    void grow(const KineDdgiBox& b) { lo = min(lo, b.lo); hi = max(hi, b.hi); }
    float area() const {
        const math::float3 d = max(hi - lo, math::float3{0.0f});
        return d.x * d.y + d.y * d.z + d.z * d.x;
    }
};

struct KineDdgiNode {
    KineDdgiBox box;
    uint32_t first = 0;
    uint32_t count = 0;
};

struct KineDdgiTriangle {
    math::float3 v0, e1, e2;
    math::float2 uv0, uv1, uv2;
    uint32_t material = 0;
};

struct KineDdgiAlbedo {
    int width = 0, height = 0;
    std::vector<math::float4> texels;
    math::float4 average{1.0f};
    const uint8_t* source = nullptr;
    size_t sourceSize = 0;
    uint64_t lastUsed = 0;

    math::float4 sample(math::float2 uv) const {
        if (texels.empty()) return average;
        const float u = uv.x - std::floor(uv.x);
        const float v = uv.y - std::floor(uv.y);
        const int x = std::min(int(u * float(width)), width - 1);
        const int y = std::min(int(v * float(height)), height - 1);
        return texels[size_t(y) * size_t(width) + size_t(x)];
    }
};

struct KineDdgiMaterial {
    math::float4 color{1.0f};
    const KineDdgiAlbedo* albedo = nullptr;
    float alphaCutoff = 0.0f;
    bool doubleSided = false;
};

struct KineDdgiBlas {
    std::vector<KineDdgiNode> nodes;
    std::vector<KineDdgiTriangle> triangles;
    std::vector<KineDdgiMaterial> materials;
    size_t vertexCount = 0, indexCount = 0;
    uint64_t revision = 0;
    uint64_t lastUsed = 0;
};

struct KineDdgiInstance {
    math::mat4f world, local;
    KineDdgiBox box;
    const KineDdgiBlas* blas = nullptr;
    math::float3 color{1.0f};
    const KineDdgiAlbedo* albedo = nullptr;
    float emission = 0.0f;
    bool imported = false;
    bool doubleSided = false;
};

struct KineDdgiScene {
    std::vector<KineDdgiInstance> instances;
    std::vector<KineDdgiNode> nodes;
};

struct KineDdgiLight {
    math::float3 position{}, color{}, direction{};
    float intensity = 0.0f, range = 0.0f, cosOuter = -2.0f, cosInner = -2.0f;
    bool shadow = false;
};

struct KineDdgiHit {
    float t = 0.0f;
    float u = 0.0f, v = 0.0f;
    uint32_t instance = 0, triangle = 0;
};

struct KineDdgiState {
    Texture* irradiance = nullptr;
    Texture* depth = nullptr;
    Texture* info = nullptr;
    Texture* fallbackIrradiance = nullptr;
    Texture* fallbackDepth = nullptr;
    Texture* fallbackInfo = nullptr;
    bool bound = false;
    bool active = false;

    std::vector<math::float4> probeIrradiance;
    std::vector<math::float2> probeDepth;
    std::vector<uint32_t> probeSamples;
    std::vector<uint8_t> probeInactive;
    math::float3 origin{};
    float spacing = 0.0f;
    int count[3]{};
    bool infoDirty = true;
    bool fullUpload = true;
    uint32_t cursor = 0;
    uint64_t updated = 0;
    uint32_t generations = 0;
    uint64_t frame = 0;

    std::unordered_map<const KineMesh*, KineDdgiBlas> blas;
    std::unordered_map<const KineTexHandle*, KineDdgiAlbedo> albedo;
    math::float3 irradianceDirections[KINE_DDGI_IRRADIANCE_TEXELS];
    math::float3 depthDirections[KINE_DDGI_DEPTH_TEXELS];
};

static math::float2 kine_ddgi_oct_encode(math::float3 d) {
    d /= std::abs(d.x) + std::abs(d.y) + std::abs(d.z);
    math::float2 p{d.x, d.z};
    if (d.y < 0.0f) {
        p = math::float2{
            (1.0f - std::abs(p.y)) * (p.x >= 0.0f ? 1.0f : -1.0f),
            (1.0f - std::abs(p.x)) * (p.y >= 0.0f ? 1.0f : -1.0f)};
    }
    return p;
}

static math::float3 kine_ddgi_oct_decode(math::float2 p) {
    math::float3 d{p.x, 1.0f - std::abs(p.x) - std::abs(p.y), p.y};
    if (d.y < 0.0f) {
        const float x = d.x, z = d.z;
        d.x = (1.0f - std::abs(z)) * (x >= 0.0f ? 1.0f : -1.0f);
        d.z = (1.0f - std::abs(x)) * (z >= 0.0f ? 1.0f : -1.0f);
    }
    return normalize(d);
}

static math::float3 kine_ddgi_srgb(uint8_t value) {
    const float c = float(value) / 255.0f;
    const float l = c <= 0.04045f ? c / 12.92f : std::pow((c + 0.055f) / 1.055f, 2.4f);
    return math::float3{l};
}

static float kine_ddgi_srgb_scalar(uint8_t value) {
    const float c = float(value) / 255.0f;
    return c <= 0.04045f ? c / 12.92f : std::pow((c + 0.055f) / 1.055f, 2.4f);
}

static const KineDdgiAlbedo* kine_ddgi_albedo(KineDdgiState* state, const KineTexHandle* handle) {
    if (!handle || handle->cpuPixels.empty() || handle->cpuWidth <= 0 || handle->cpuHeight <= 0)
        return nullptr;
    auto& entry = state->albedo[handle];
    entry.lastUsed = state->frame;
    if (entry.source == handle->cpuPixels.data() && entry.sourceSize == handle->cpuPixels.size())
        return &entry;
    const int sourceWidth = handle->cpuWidth;
    const int sourceHeight = handle->cpuHeight;
    const int width = std::max(1, std::min(64, sourceWidth));
    const int height = std::max(1, std::min(64, sourceHeight));
    entry.width = width;
    entry.height = height;
    entry.texels.assign(size_t(width) * size_t(height), math::float4{0.0f});
    math::float4 total{0.0f};
    for (int y = 0; y < height; ++y)
        for (int x = 0; x < width; ++x) {
            const int x0 = x * sourceWidth / width, x1 = std::max(x0 + 1, (x + 1) * sourceWidth / width);
            const int y0 = y * sourceHeight / height, y1 = std::max(y0 + 1, (y + 1) * sourceHeight / height);
            math::float4 sum{0.0f};
            int samples = 0;
            const int stepX = std::max(1, (x1 - x0) / 4), stepY = std::max(1, (y1 - y0) / 4);
            for (int sy = y0; sy < y1; sy += stepY)
                for (int sx = x0; sx < x1; sx += stepX) {
                    const uint8_t* p = handle->cpuPixels.data() +
                            (size_t(sy) * size_t(sourceWidth) + size_t(sx)) * 4;
                    sum += math::float4{kine_ddgi_srgb_scalar(p[0]), kine_ddgi_srgb_scalar(p[1]),
                            kine_ddgi_srgb_scalar(p[2]), float(p[3]) / 255.0f};
                    ++samples;
                }
            const math::float4 texel = sum / float(std::max(samples, 1));
            entry.texels[size_t(y) * size_t(width) + size_t(x)] = texel;
            total += texel;
        }
    entry.average = total / float(width * height);
    entry.source = handle->cpuPixels.data();
    entry.sourceSize = handle->cpuPixels.size();
    return &entry;
}

template <typename BoxOf>
static void kine_ddgi_build_bvh(std::vector<KineDdgiNode>& nodes, std::vector<uint32_t>& order,
        size_t itemCount, BoxOf boxOf, uint32_t leafSize) {
    nodes.clear();
    order.resize(itemCount);
    for (size_t i = 0; i < itemCount; ++i) order[i] = uint32_t(i);
    if (itemCount == 0) return;
    std::vector<KineDdgiBox> boxes(itemCount);
    std::vector<math::float3> centers(itemCount);
    for (size_t i = 0; i < itemCount; ++i) {
        boxes[i] = boxOf(i);
        centers[i] = (boxes[i].lo + boxes[i].hi) * 0.5f;
    }
    nodes.reserve(itemCount * 2);
    nodes.push_back({});
    struct Task { uint32_t node, first, count; };
    std::vector<Task> stack{{0, 0, uint32_t(itemCount)}};
    constexpr int BINS = 12;
    while (!stack.empty()) {
        const Task task = stack.back();
        stack.pop_back();
        KineDdgiBox bounds, centroidBounds;
        for (uint32_t i = task.first; i < task.first + task.count; ++i) {
            bounds.grow(boxes[order[i]]);
            centroidBounds.grow(centers[order[i]]);
        }
        nodes[task.node].box = bounds;
        auto makeLeaf = [&] {
            nodes[task.node].first = task.first;
            nodes[task.node].count = task.count;
        };
        if (task.count <= leafSize) { makeLeaf(); continue; }
        int bestAxis = -1, bestSplit = 0;
        float bestCost = float(task.count) * bounds.area();
        for (int axis = 0; axis < 3; ++axis) {
            const float lo = centroidBounds.lo[axis], hi = centroidBounds.hi[axis];
            if (!(hi - lo > 1e-6f)) continue;
            KineDdgiBox binBoxes[BINS];
            uint32_t binCounts[BINS]{};
            const float scale = float(BINS) / (hi - lo);
            for (uint32_t i = task.first; i < task.first + task.count; ++i) {
                const int b = std::min(BINS - 1, int((centers[order[i]][axis] - lo) * scale));
                binBoxes[b].grow(boxes[order[i]]);
                ++binCounts[b];
            }
            float leftArea[BINS - 1], rightArea[BINS - 1];
            uint32_t leftCount[BINS - 1], rightCount[BINS - 1];
            KineDdgiBox left, right;
            uint32_t l = 0, r = 0;
            for (int i = 0; i < BINS - 1; ++i) {
                left.grow(binBoxes[i]); l += binCounts[i];
                leftArea[i] = l ? left.area() : 0.0f; leftCount[i] = l;
                right.grow(binBoxes[BINS - 1 - i]); r += binCounts[BINS - 1 - i];
                rightArea[BINS - 2 - i] = r ? right.area() : 0.0f; rightCount[BINS - 2 - i] = r;
            }
            for (int i = 0; i < BINS - 1; ++i) {
                if (!leftCount[i] || !rightCount[i]) continue;
                const float cost = float(leftCount[i]) * leftArea[i] + float(rightCount[i]) * rightArea[i];
                if (cost < bestCost) { bestCost = cost; bestAxis = axis; bestSplit = i; }
            }
        }
        uint32_t middle = 0;
        if (bestAxis >= 0) {
            const float lo = centroidBounds.lo[bestAxis];
            const float scale = float(BINS) / (centroidBounds.hi[bestAxis] - lo);
            auto* begin = order.data() + task.first;
            auto* split = std::partition(begin, begin + task.count, [&](uint32_t item) {
                return std::min(BINS - 1, int((centers[item][bestAxis] - lo) * scale)) <= bestSplit;
            });
            middle = uint32_t(split - begin);
        }
        if (middle == 0 || middle == task.count) {
            if (task.count <= leafSize * 4) { makeLeaf(); continue; }
            int axis = 0;
            const math::float3 extent = centroidBounds.hi - centroidBounds.lo;
            if (extent.y > extent[axis]) axis = 1;
            if (extent.z > extent[axis]) axis = 2;
            auto* begin = order.data() + task.first;
            middle = task.count / 2;
            std::nth_element(begin, begin + middle, begin + task.count, [&](uint32_t a, uint32_t b) {
                return centers[a][axis] < centers[b][axis];
            });
        }
        const uint32_t leftIndex = uint32_t(nodes.size());
        nodes.push_back({});
        nodes.push_back({});
        nodes[task.node].first = leftIndex;
        nodes[task.node].count = 0;
        stack.push_back({leftIndex, task.first, middle});
        stack.push_back({leftIndex + 1, task.first + middle, task.count - middle});
    }
}

static bool kine_ddgi_slab(const KineDdgiBox& box, const math::float3& origin,
        const math::float3& inverse, float tMax, float& tNear) {
    const math::float3 a = (box.lo - origin) * inverse;
    const math::float3 b = (box.hi - origin) * inverse;
    const math::float3 lo = min(a, b), hi = max(a, b);
    const float enter = std::max(std::max(lo.x, lo.y), std::max(lo.z, 0.0f));
    const float exit = std::min(std::min(hi.x, hi.y), std::min(hi.z, tMax));
    tNear = enter;
    return enter <= exit;
}

static math::float3 kine_ddgi_inverse(const math::float3& d) {
    auto inv = [](float v) {
        return std::abs(v) > 1e-12f ? 1.0f / v : (v >= 0.0f ? 1e12f : -1e12f);
    };
    return {inv(d.x), inv(d.y), inv(d.z)};
}

static bool kine_ddgi_alpha_pass(const KineDdgiBlas& blas, const KineDdgiTriangle& tri, float u, float v) {
    if (tri.material >= blas.materials.size()) return false;
    const auto& material = blas.materials[tri.material];
    if (!(material.alphaCutoff > 0.0f) || !material.albedo) return false;
    const math::float2 uv = tri.uv0 * (1.0f - u - v) + tri.uv1 * u + tri.uv2 * v;
    return material.albedo->sample(uv).w * material.color.w < material.alphaCutoff;
}

static bool kine_ddgi_trace_blas(const KineDdgiBlas& blas, const math::float3& origin,
        const math::float3& direction, float tMax, bool any, KineDdgiHit& hit) {
    if (blas.nodes.empty()) return false;
    const math::float3 inverse = kine_ddgi_inverse(direction);
    uint32_t stack[64];
    int top = 0;
    stack[top++] = 0;
    bool found = false;
    float best = tMax;
    while (top > 0) {
        const auto& node = blas.nodes[stack[--top]];
        float entry;
        if (!kine_ddgi_slab(node.box, origin, inverse, best, entry)) continue;
        if (node.count == 0) {
            float leftEntry, rightEntry;
            const bool left = kine_ddgi_slab(blas.nodes[node.first].box, origin, inverse, best, leftEntry);
            const bool right = kine_ddgi_slab(blas.nodes[node.first + 1].box, origin, inverse, best, rightEntry);
            if (left && right && top < 62) {
                const bool leftFirst = leftEntry <= rightEntry;
                stack[top++] = leftFirst ? node.first + 1 : node.first;
                stack[top++] = leftFirst ? node.first : node.first + 1;
            } else if (left && top < 63) {
                stack[top++] = node.first;
            } else if (right && top < 63) {
                stack[top++] = node.first + 1;
            }
            continue;
        }
        for (uint32_t i = node.first; i < node.first + node.count; ++i) {
            const auto& tri = blas.triangles[i];
            const math::float3 p = cross(direction, tri.e2);
            const float det = dot(tri.e1, p);
            if (std::abs(det) < 1e-12f) continue;
            const float invDet = 1.0f / det;
            const math::float3 s = origin - tri.v0;
            const float u = dot(s, p) * invDet;
            if (u < 0.0f || u > 1.0f) continue;
            const math::float3 q = cross(s, tri.e1);
            const float v = dot(direction, q) * invDet;
            if (v < 0.0f || u + v > 1.0f) continue;
            const float t = dot(tri.e2, q) * invDet;
            if (t <= 0.0f || t >= best) continue;
            if (kine_ddgi_alpha_pass(blas, tri, u, v)) continue;
            best = t;
            hit.t = t;
            hit.u = u;
            hit.v = v;
            hit.triangle = i;
            found = true;
            if (any) return true;
        }
    }
    return found;
}

static bool kine_ddgi_trace(const KineDdgiScene& scene, const math::float3& origin,
        const math::float3& direction, float tMax, bool any, KineDdgiHit& hit) {
    if (scene.nodes.empty()) return false;
    const math::float3 inverse = kine_ddgi_inverse(direction);
    uint32_t stack[64];
    int top = 0;
    stack[top++] = 0;
    bool found = false;
    float best = tMax;
    while (top > 0) {
        const auto& node = scene.nodes[stack[--top]];
        float entry;
        if (!kine_ddgi_slab(node.box, origin, inverse, best, entry)) continue;
        if (node.count == 0) {
            if (top < 63) stack[top++] = node.first + 1;
            if (top < 63) stack[top++] = node.first;
            continue;
        }
        for (uint32_t i = node.first; i < node.first + node.count; ++i) {
            const auto& instance = scene.instances[i];
            float instanceEntry;
            if (!kine_ddgi_slab(instance.box, origin, inverse, best, instanceEntry)) continue;
            const math::float3 localOrigin = (instance.local * math::float4{origin, 1.0f}).xyz;
            const math::float3 localDirection = (instance.local * math::float4{direction, 0.0f}).xyz;
            KineDdgiHit candidate;
            if (!kine_ddgi_trace_blas(*instance.blas, localOrigin, localDirection, best, any, candidate))
                continue;
            best = candidate.t;
            hit = candidate;
            hit.instance = i;
            found = true;
            if (any) return true;
        }
    }
    return found;
}

static const KineDdgiBlas* kine_ddgi_blas(KineFilamentContext* ctx, KineDdgiState* state,
        KineMesh* mesh, bool imported) {
    if (!mesh || mesh->vertices.empty() || mesh->indices.size() < 3) return nullptr;
    auto& blas = state->blas[mesh];
    blas.lastUsed = state->frame;
    if (!blas.nodes.empty() && blas.vertexCount == mesh->vertices.size() &&
            blas.indexCount == mesh->indices.size() && blas.revision == mesh->boundsRevision)
        return &blas;
    blas.vertexCount = mesh->vertices.size();
    blas.indexCount = mesh->indices.size();
    blas.revision = mesh->boundsRevision;
    blas.materials.clear();
    for (const auto& material : mesh->materials) {
        KineDdgiMaterial entry;
        entry.color = material.baseColor;
        entry.albedo = kine_ddgi_albedo(state, material.texture);
        entry.alphaCutoff = material.alphaCutoff;
        entry.doubleSided = material.doubleSided;
        blas.materials.push_back(entry);
    }
    std::vector<KineDdgiTriangle> triangles;
    triangles.reserve(mesh->indices.size() / 3);
    auto addRange = [&](uint32_t offset, uint32_t count, uint32_t material) {
        const uint32_t end = std::min<uint32_t>(offset + count, uint32_t(mesh->indices.size()));
        for (uint32_t i = offset; i + 2 < end; i += 3) {
            const uint32_t a = mesh->indices[i], b = mesh->indices[i + 1], c = mesh->indices[i + 2];
            if (a >= mesh->vertices.size() || b >= mesh->vertices.size() || c >= mesh->vertices.size())
                continue;
            const auto& va = mesh->vertices[a];
            const auto& vb = mesh->vertices[b];
            const auto& vc = mesh->vertices[c];
            KineDdgiTriangle tri;
            tri.v0 = {va.px, va.py, va.pz};
            tri.e1 = math::float3{vb.px, vb.py, vb.pz} - tri.v0;
            tri.e2 = math::float3{vc.px, vc.py, vc.pz} - tri.v0;
            if (length2(cross(tri.e1, tri.e2)) < 1e-14f) continue;
            tri.uv0 = {va.u, va.v};
            tri.uv1 = {vb.u, vb.v};
            tri.uv2 = {vc.u, vc.v};
            tri.material = material;
            triangles.push_back(tri);
        }
    };
    if (imported && !mesh->primitives.empty()) {
        for (const auto& primitive : mesh->primitives)
            addRange(primitive.offset, primitive.count, primitive.material);
    } else {
        addRange(0, uint32_t(mesh->indices.size()), std::numeric_limits<uint32_t>::max());
    }
    std::vector<uint32_t> order;
    kine_ddgi_build_bvh(blas.nodes, order, triangles.size(), [&](size_t i) {
        KineDdgiBox box;
        box.grow(triangles[i].v0);
        box.grow(triangles[i].v0 + triangles[i].e1);
        box.grow(triangles[i].v0 + triangles[i].e2);
        return box;
    }, 4);
    blas.triangles.resize(triangles.size());
    for (size_t i = 0; i < order.size(); ++i) blas.triangles[i] = triangles[order[i]];
    (void)ctx;
    return &blas;
}

static KineDdgiScene kine_ddgi_scene(KineFilamentContext* ctx, KineDdgiState* state,
        const math::float3& lower, const math::float3& upper) {
    KineDdgiScene scene;
    for (const auto& [key, batch] : ctx->pendingBatches) {
        const auto built = ctx->builtBatches.find(key);
        const bool active = batch.lastQueuedFrame == ctx->batchFrame ||
                (built != ctx->builtBatches.end() && !built->second.detached &&
                 built->second.lastUsedFrame == ctx->batchFrame);
        if (!key.mesh || !active ||
                (key.materialKind != KINE_MAT_DEFAULT &&
                 key.materialKind != KINE_MAT_NEON &&
                 key.materialKind != KINE_MAT_TERRAIN && key.materialKind != KINE_MAT_TERRAIN_DETAIL)) continue;
        const bool imported = kine_uses_imported_materials(ctx, key);
        const KineDdgiBlas* blas = kine_ddgi_blas(ctx, state, key.mesh, imported);
        if (!blas || blas->nodes.empty()) continue;
        const auto& bounds = blas->nodes[0].box;
        const KineDdgiAlbedo* albedo = imported ? nullptr : kine_ddgi_albedo(state, key.texture);
        const math::float3 offset{float(key.originX), float(key.originY), float(key.originZ)};
        for (size_t i = 0; i < batch.transforms.size(); ++i) {
            math::mat4f world = batch.transforms[i];
            world[3].xyz += offset;
            const math::float3 center = (world * math::float4{(bounds.lo + bounds.hi) * 0.5f, 1.0f}).xyz;
            const math::float3 half = (bounds.hi - bounds.lo) * 0.5f;
            const math::float3 extent{
                std::abs(world[0].x) * half.x + std::abs(world[1].x) * half.y + std::abs(world[2].x) * half.z,
                std::abs(world[0].y) * half.x + std::abs(world[1].y) * half.y + std::abs(world[2].y) * half.z,
                std::abs(world[0].z) * half.x + std::abs(world[1].z) * half.y + std::abs(world[2].z) * half.z};
            if (!std::isfinite(center.x) || !std::isfinite(center.y) || !std::isfinite(center.z) ||
                    !std::isfinite(extent.x) || !std::isfinite(extent.y) || !std::isfinite(extent.z)) continue;
            KineDdgiInstance instance;
            instance.box.lo = center - extent;
            instance.box.hi = center + extent;
            if (instance.box.hi.x < lower.x || instance.box.hi.y < lower.y || instance.box.hi.z < lower.z ||
                    instance.box.lo.x > upper.x || instance.box.lo.y > upper.y || instance.box.lo.z > upper.z)
                continue;
            const math::mat4f localFromWorld = inverse(world);
            if (!std::isfinite(localFromWorld[0].x) || !std::isfinite(localFromWorld[3].x)) continue;
            instance.world = world;
            instance.local = localFromWorld;
            instance.blas = blas;
            const math::float4 color = i < batch.colors.size() ? batch.colors[i] : math::float4{1.0f};
            instance.color = clamp(color.rgb, 0.0f, 16.0f);
            instance.albedo = albedo;
            instance.imported = imported;
            instance.doubleSided = key.mesh->doubleSided || !key.culling;
            instance.emission = key.materialKind == KINE_MAT_NEON ? std::clamp(key.param1, 0.0f, 64.0f) : 0.0f;
            scene.instances.push_back(instance);
        }
    }
    std::vector<uint32_t> order;
    kine_ddgi_build_bvh(scene.nodes, order, scene.instances.size(),
            [&](size_t i) { return scene.instances[i].box; }, 2);
    std::vector<KineDdgiInstance> sorted(scene.instances.size());
    for (size_t i = 0; i < order.size(); ++i) sorted[i] = scene.instances[order[i]];
    scene.instances.swap(sorted);
    return scene;
}

static std::vector<KineDdgiLight> kine_ddgi_collect_lights(KineFilamentContext* ctx,
        const math::float3& lower, const math::float3& upper) {
    std::vector<KineDdgiLight> results;
    const auto& manager = ctx->engine->getLightManager();
    auto& transforms = ctx->engine->getTransformManager();
    for (const auto entity : ctx->lights) {
        if (!ctx->scene->hasEntity(entity)) continue;
        const auto instance = manager.getInstance(entity);
        if (!instance.isValid()) continue;
        const auto type = manager.getType(instance);
        if (type != LightManager::Type::POINT && type != LightManager::Type::SPOT &&
                type != LightManager::Type::FOCUSED_SPOT) continue;
        const auto transform = transforms.getInstance(entity);
        const auto position = transform.isValid()
                ? transforms.getWorldTransformAccurate(transform)[3].xyz
                : math::double3(manager.getPosition(instance));
        const math::float3 world{float(position.x), float(position.y), float(position.z)};
        const float range = std::max(0.01f, manager.getFalloff(instance));
        if (world.x + range < lower.x || world.y + range < lower.y || world.z + range < lower.z ||
                world.x - range > upper.x || world.y - range > upper.y || world.z - range > upper.z) continue;
        KineDdgiLight light;
        light.position = world;
        light.color = manager.getColor(instance);
        light.direction = normalize(manager.getDirection(instance));
        light.intensity = manager.getIntensity(instance);
        light.range = range;
        if (type != LightManager::Type::POINT) {
            light.cosOuter = std::cos(manager.getSpotLightOuterCone(instance));
            light.cosInner = std::cos(manager.getSpotLightInnerCone(instance));
        }
        light.shadow = manager.isShadowCaster(instance);
        results.push_back(light);
        if (results.size() >= 64) break;
    }
    return results;
}

struct KineDdgiFrame {
    const KineDdgiScene* scene = nullptr;
    const std::vector<KineDdgiLight>* lights = nullptr;
    const std::vector<math::float4>* previous = nullptr;
    const std::vector<uint8_t>* inactive = nullptr;
    math::float3 origin{};
    float spacing = 1.0f;
    int count[3]{};
    math::float3 sunDirection{};
    math::float3 sunIlluminance{};
    math::float3 skyIlluminance{};
    float inverseExposure = 1.0f;
    float reach = 100.0f;
};

static math::float4 kine_ddgi_previous(const KineDdgiFrame& frame, const math::float3& position,
        const math::float3& normal) {
    const math::float3 g = (position + normal * (frame.spacing * 0.25f) - frame.origin) / frame.spacing;
    math::float3 base;
    int cell[3];
    for (int axis = 0; axis < 3; ++axis) {
        if (g[axis] < -0.5f || g[axis] > float(frame.count[axis] - 1) + 0.5f) return {0.0f, 0.0f, 0.0f, 1.0f};
        cell[axis] = std::clamp(int(std::floor(g[axis])), 0, frame.count[axis] - 2);
        base[axis] = std::clamp(g[axis] - float(cell[axis]), 0.0f, 1.0f);
    }
    const math::float2 oct = kine_ddgi_oct_encode(normal);
    const int tx = std::clamp(int((oct.x * 0.5f + 0.5f) * KINE_DDGI_IRRADIANCE_INTERIOR), 0, KINE_DDGI_IRRADIANCE_INTERIOR - 1);
    const int ty = std::clamp(int((oct.y * 0.5f + 0.5f) * KINE_DDGI_IRRADIANCE_INTERIOR), 0, KINE_DDGI_IRRADIANCE_INTERIOR - 1);
    math::float4 sum{0.0f};
    float total = 0.0f;
    for (int corner = 0; corner < 8; ++corner) {
        const int o[3] = {corner & 1, (corner >> 1) & 1, (corner >> 2) & 1};
        const int x = cell[0] + o[0], y = cell[1] + o[1], z = cell[2] + o[2];
        const size_t index = (size_t(z) * frame.count[1] + size_t(y)) * frame.count[0] + size_t(x);
        if ((*frame.inactive)[index]) continue;
        const math::float3 probe = frame.origin + math::float3{float(x), float(y), float(z)} * frame.spacing;
        const math::float3 toward = normalize(probe - position);
        const float wrap = (dot(toward, normal) + 1.0f) * 0.5f;
        float w = (wrap * wrap + 0.2f);
        for (int axis = 0; axis < 3; ++axis) w *= o[axis] ? base[axis] : 1.0f - base[axis];
        const auto& texel = (*frame.previous)[index * KINE_DDGI_IRRADIANCE_TEXELS +
                size_t(ty) * KINE_DDGI_IRRADIANCE_INTERIOR + size_t(tx)];
        sum += texel * w;
        total += w;
    }
    if (!(total > 0.0f)) return {0.0f, 0.0f, 0.0f, 1.0f};
    return sum / total;
}

static math::float3 kine_ddgi_shade(const KineDdgiFrame& frame, const KineDdgiHit& hit,
        const math::float3& origin, const math::float3& direction, bool& backface) {
    const auto& instance = frame.scene->instances[hit.instance];
    const auto& tri = instance.blas->triangles[hit.triangle];
    const math::float3 localNormal = cross(tri.e1, tri.e2);
    math::float3 normal = normalize((transpose(instance.local) * math::float4{localNormal, 0.0f}).xyz);
    const KineDdgiMaterial* material = tri.material < instance.blas->materials.size()
            ? &instance.blas->materials[tri.material] : nullptr;
    const bool doubleSided = instance.doubleSided || (material && material->doubleSided);
    backface = false;
    if (dot(normal, direction) > 0.0f) {
        if (!doubleSided) { backface = true; return {}; }
        normal = -normal;
    }
    math::float3 albedo = instance.color;
    const math::float2 uv = tri.uv0 * (1.0f - hit.u - hit.v) + tri.uv1 * hit.u + tri.uv2 * hit.v;
    if (material) {
        albedo *= material->color.rgb;
        if (material->albedo) albedo *= material->albedo->sample(uv).xyz;
    } else if (instance.albedo) {
        albedo *= instance.albedo->average.xyz;
    }
    albedo = clamp(albedo, 0.0f, 0.95f);
    if (instance.emission > 0.0f) return instance.color * instance.emission * frame.inverseExposure;
    const math::float3 position = origin + direction * hit.t;
    const math::float3 lifted = position + normal * 0.02f;
    math::float3 irradiance{0.0f};
    const float sunCosine = dot(normal, frame.sunDirection);
    if (sunCosine > 0.0f && (frame.sunIlluminance.x + frame.sunIlluminance.y + frame.sunIlluminance.z) > 0.0f) {
        KineDdgiHit blocker;
        if (!kine_ddgi_trace(*frame.scene, lifted, frame.sunDirection, 1e4f, true, blocker))
            irradiance += frame.sunIlluminance * sunCosine;
    }
    for (const auto& light : *frame.lights) {
        const math::float3 delta = light.position - position;
        const float squared = dot(delta, delta);
        if (squared < 1e-4f || squared >= light.range * light.range) continue;
        const float distance = std::sqrt(squared);
        const math::float3 toward = delta / distance;
        const float cosine = dot(normal, toward);
        if (cosine <= 0.0f) continue;
        float cone = 1.0f;
        if (light.cosOuter > -1.5f) {
            const float c = dot(-toward, light.direction);
            cone = std::clamp((c - light.cosOuter) / std::max(light.cosInner - light.cosOuter, 1e-4f), 0.0f, 1.0f);
            cone *= cone;
            if (cone <= 0.0f) continue;
        }
        const float ratio = squared / (light.range * light.range);
        const float window = std::clamp(1.0f - ratio * ratio, 0.0f, 1.0f);
        const float attenuation = window * window / std::max(squared, 1e-4f);
        if (light.shadow) {
            KineDdgiHit blocker;
            if (kine_ddgi_trace(*frame.scene, lifted, toward, distance - 0.05f, true, blocker)) continue;
        }
        irradiance += light.color * (light.intensity * attenuation * cosine * cone);
    }
    const math::float4 previous = kine_ddgi_previous(frame, position, normal);
    irradiance += frame.skyIlluminance * previous.w + previous.xyz;
    return albedo * irradiance * (1.0f / KINE_DDGI_PI);
}

static void kine_ddgi_update_probe(const KineDdgiFrame& frame, KineDdgiState* state,
        uint32_t probeIndex, uint32_t rays, float hysteresis, uint32_t generation) {
    const int px = int(probeIndex % uint32_t(frame.count[0]));
    const int py = int((probeIndex / uint32_t(frame.count[0])) % uint32_t(frame.count[1]));
    const int pz = int(probeIndex / uint32_t(frame.count[0] * frame.count[1]));
    const math::float3 position = frame.origin + math::float3{float(px), float(py), float(pz)} * frame.spacing;
    uint32_t seed = probeIndex * 747796405u + generation * 2891336453u + 1u;
    auto random = [&seed] {
        seed = seed * 1664525u + 1013904223u;
        return float(seed >> 8) / float(1u << 24);
    };
    const float u1 = random(), u2 = random(), u3 = random();
    const math::quatf rotation = math::quatf{
        std::sqrt(1.0f - u1) * std::sin(2.0f * KINE_DDGI_PI * u2),
        std::sqrt(1.0f - u1) * std::cos(2.0f * KINE_DDGI_PI * u2),
        std::sqrt(u1) * std::sin(2.0f * KINE_DDGI_PI * u3),
        std::sqrt(u1) * std::cos(2.0f * KINE_DDGI_PI * u3)};
    math::float3 directions[KINE_DDGI_MAX_RAYS];
    math::float3 radiance[KINE_DDGI_MAX_RAYS];
    float distances[KINE_DDGI_MAX_RAYS];
    float sky[KINE_DDGI_MAX_RAYS];
    uint32_t backfaces = 0;
    for (uint32_t ray = 0; ray < rays; ++ray) {
        const float z = 1.0f - 2.0f * (float(ray) + 0.5f) / float(rays);
        const float radius = std::sqrt(std::max(0.0f, 1.0f - z * z));
        const float angle = float(ray) * 2.39996322973f;
        const math::float3 base{radius * std::cos(angle), z, radius * std::sin(angle)};
        const math::float3 direction = normalize(rotation * base);
        directions[ray] = direction;
        KineDdgiHit hit;
        if (!kine_ddgi_trace(*frame.scene, position, direction, frame.reach, false, hit)) {
            radiance[ray] = {};
            distances[ray] = frame.reach;
            sky[ray] = 1.0f;
            continue;
        }
        bool backface = false;
        radiance[ray] = kine_ddgi_shade(frame, hit, position, direction, backface);
        sky[ray] = 0.0f;
        distances[ray] = backface ? hit.t * 0.2f : hit.t;
        backfaces += backface ? 1u : 0u;
    }
    const bool inactive = float(backfaces) > float(rays) * 0.25f;
    const bool first = state->probeSamples[probeIndex] == 0;
    const float keep = first ? 0.0f : hysteresis;
    auto* irradiance = &state->probeIrradiance[size_t(probeIndex) * KINE_DDGI_IRRADIANCE_TEXELS];
    for (int texel = 0; texel < KINE_DDGI_IRRADIANCE_TEXELS; ++texel) {
        const math::float3 n = state->irradianceDirections[texel];
        math::float3 sum{0.0f};
        float visible = 0.0f, total = 0.0f;
        for (uint32_t ray = 0; ray < rays; ++ray) {
            const float w = dot(n, directions[ray]);
            if (w <= 0.0f) continue;
            sum += radiance[ray] * w;
            visible += sky[ray] * w;
            total += w;
        }
        const math::float4 measured = total > 0.0f
                ? math::float4{sum * (KINE_DDGI_PI / total), visible / total}
                : math::float4{0.0f, 0.0f, 0.0f, 1.0f};
        irradiance[texel] = irradiance[texel] * keep + measured * (1.0f - keep);
    }
    auto* depth = &state->probeDepth[size_t(probeIndex) * KINE_DDGI_DEPTH_TEXELS];
    for (int texel = 0; texel < KINE_DDGI_DEPTH_TEXELS; ++texel) {
        const math::float3 n = state->depthDirections[texel];
        float mean = 0.0f, mean2 = 0.0f, total = 0.0f;
        for (uint32_t ray = 0; ray < rays; ++ray) {
            const float c = dot(n, directions[ray]);
            if (c <= 0.0f) continue;
            const float w = std::pow(c, 50.0f);
            const float d = std::min(distances[ray], frame.reach);
            mean += d * w;
            mean2 += d * d * w;
            total += w;
        }
        const math::float2 measured = total > 1e-8f
                ? math::float2{mean / total, mean2 / total}
                : math::float2{frame.reach, frame.reach * frame.reach};
        depth[texel] = depth[texel] * keep + measured * (1.0f - keep);
    }
    state->probeInactive[probeIndex] = inactive ? 1 : 0;
    ++state->probeSamples[probeIndex];
}

static Texture* kine_ddgi_texture(Engine& engine, uint32_t width, uint32_t height,
        Texture::InternalFormat format) {
    return Texture::Builder().width(width).height(height).levels(1)
            .sampler(Texture::Sampler::SAMPLER_2D).format(format)
            .usage(Texture::Usage::UPLOADABLE | Texture::Usage::SAMPLEABLE).build(engine);
}

template <typename T>
static void kine_ddgi_upload(Engine& engine, Texture* texture, uint32_t y, uint32_t width,
        uint32_t height, std::vector<T>&& data, Texture::Format format, Texture::Type type) {
    auto* buffer = new std::vector<T>(std::move(data));
    Texture::PixelBufferDescriptor descriptor(buffer->data(), buffer->size() * sizeof(T), format, type,
            [](void*, size_t, void* user) { delete static_cast<std::vector<T>*>(user); }, buffer);
    texture->setImage(engine, 0, 0, y, width, height, std::move(descriptor));
}

static KineDdgiState* kine_ddgi_state(KineFilamentContext* ctx) {
    if (ctx->ddgi) return ctx->ddgi;
    auto* state = new KineDdgiState();
    for (int y = 0; y < KINE_DDGI_IRRADIANCE_INTERIOR; ++y)
        for (int x = 0; x < KINE_DDGI_IRRADIANCE_INTERIOR; ++x)
            state->irradianceDirections[y * KINE_DDGI_IRRADIANCE_INTERIOR + x] = kine_ddgi_oct_decode({
                (float(x) + 0.5f) / KINE_DDGI_IRRADIANCE_INTERIOR * 2.0f - 1.0f,
                (float(y) + 0.5f) / KINE_DDGI_IRRADIANCE_INTERIOR * 2.0f - 1.0f});
    for (int y = 0; y < KINE_DDGI_DEPTH_INTERIOR; ++y)
        for (int x = 0; x < KINE_DDGI_DEPTH_INTERIOR; ++x)
            state->depthDirections[y * KINE_DDGI_DEPTH_INTERIOR + x] = kine_ddgi_oct_decode({
                (float(x) + 0.5f) / KINE_DDGI_DEPTH_INTERIOR * 2.0f - 1.0f,
                (float(y) + 0.5f) / KINE_DDGI_DEPTH_INTERIOR * 2.0f - 1.0f});
    auto& engine = *ctx->engine;
    state->fallbackIrradiance = kine_ddgi_texture(engine, 1, 1, Texture::InternalFormat::RGBA16F);
    state->fallbackDepth = kine_ddgi_texture(engine, 1, 1, Texture::InternalFormat::RG16F);
    state->fallbackInfo = kine_ddgi_texture(engine, 4, 1, Texture::InternalFormat::RGBA32F);
    if (state->fallbackIrradiance)
        kine_ddgi_upload(engine, state->fallbackIrradiance, 0, 1, 1,
                std::vector<math::half>(4, math::half(0.0f)), Texture::Format::RGBA, Texture::Type::HALF);
    if (state->fallbackDepth)
        kine_ddgi_upload(engine, state->fallbackDepth, 0, 1, 1,
                std::vector<math::half>(2, math::half(0.0f)), Texture::Format::RG, Texture::Type::HALF);
    if (state->fallbackInfo)
        kine_ddgi_upload(engine, state->fallbackInfo, 0, 4, 1,
                std::vector<float>(16, 1.0f), Texture::Format::RGBA, Texture::Type::FLOAT);
    ctx->ddgi = state;
    return state;
}

namespace {
static void kine_bind_ddgi_material(KineFilamentContext* ctx, MaterialInstance* mi) {
    if (!ctx || !mi || !mi->getMaterial()->hasParameter("kineDdgiIrradiance")) return;
    auto* state = kine_ddgi_state(ctx);
    TextureSampler linear(TextureSampler::MinFilter::LINEAR, TextureSampler::MagFilter::LINEAR,
            TextureSampler::WrapMode::CLAMP_TO_EDGE);
    TextureSampler nearest(TextureSampler::MinFilter::NEAREST, TextureSampler::MagFilter::NEAREST,
            TextureSampler::WrapMode::CLAMP_TO_EDGE);
    Texture* irradiance = state->irradiance ? state->irradiance : state->fallbackIrradiance;
    Texture* depth = state->depth ? state->depth : state->fallbackDepth;
    Texture* info = state->info ? state->info : state->fallbackInfo;
    if (!irradiance || !depth || !info) return;
    mi->setParameter("kineDdgiIrradiance", irradiance, linear);
    mi->setParameter("kineDdgiDepth", depth, linear);
    mi->setParameter("kineDdgiInfo", info, nearest);
}
}

static void kine_ddgi_rebind(KineFilamentContext* ctx) {
    auto bind = [ctx](std::vector<KineBuiltBatch>& chunks) {
        for (auto& chunk : chunks) {
            kine_bind_ddgi_material(ctx, chunk.materialInstance);
            for (auto* extra : chunk.extraMaterials) kine_bind_ddgi_material(ctx, extra);
        }
    };
    for (auto& [key, batch] : ctx->builtBatches) bind(batch.chunks);
    for (auto* batch : ctx->instanceBatches)
        if (batch) bind(batch->chunks);
}

static void kine_ddgi_set_intensity(KineFilamentContext* ctx, float intensity) {
    if (ctx->materialGlobal3.z == intensity) return;
    ctx->materialGlobal3.z = intensity;
    if (ctx->view) ctx->view->setMaterialGlobal(3, ctx->materialGlobal3);
}

static void kine_destroy_ddgi(KineFilamentContext* ctx) {
    auto* state = ctx->ddgi;
    if (!state) return;
    for (Texture* texture : {state->irradiance, state->depth, state->info, state->fallbackIrradiance,
            state->fallbackDepth, state->fallbackInfo})
        if (texture) ctx->engine->destroy(texture);
    delete state;
    ctx->ddgi = nullptr;
}

static void kine_ddgi_upload_rows(KineFilamentContext* ctx, KineDdgiState* state, uint32_t firstRow,
        uint32_t lastRow) {
    auto& engine = *ctx->engine;
    const size_t total = size_t(state->count[0]) * state->count[1] * state->count[2];
    const uint32_t rows = lastRow - firstRow + 1;
    {
        const uint32_t width = KINE_DDGI_TILES_PER_ROW * KINE_DDGI_IRRADIANCE_TILE;
        const uint32_t height = rows * KINE_DDGI_IRRADIANCE_TILE;
        std::vector<math::half> pixels(size_t(width) * height * 4, math::half(0.0f));
        constexpr int S = KINE_DDGI_IRRADIANCE_INTERIOR;
        for (uint32_t row = firstRow; row <= lastRow; ++row)
            for (uint32_t column = 0; column < KINE_DDGI_TILES_PER_ROW; ++column) {
                const size_t probe = size_t(row) * KINE_DDGI_TILES_PER_ROW + column;
                if (probe >= total) break;
                const bool valid = state->probeSamples[probe] > 0 && !state->probeInactive[probe];
                const auto* texels = &state->probeIrradiance[probe * KINE_DDGI_IRRADIANCE_TEXELS];
                for (int y = 0; y < S + 2; ++y)
                    for (int x = 0; x < S + 2; ++x) {
                        int sx = x - 1, sy = y - 1;
                        if (y == 0 || y == S + 1) { sx = S - 1 - sx; sy = y == 0 ? 0 : S - 1; }
                        if (x == 0 || x == S + 1) { sy = S - 1 - sy; sx = x == 0 ? 0 : S - 1; }
                        if ((x == 0 || x == S + 1) && (y == 0 || y == S + 1)) {
                            sx = x == 0 ? S - 1 : 0;
                            sy = y == 0 ? S - 1 : 0;
                        }
                        sx = std::clamp(sx, 0, S - 1);
                        sy = std::clamp(sy, 0, S - 1);
                        const math::float4 value = valid ? texels[sy * S + sx] : math::float4{0.0f, 0.0f, 0.0f, -1.0f};
                        const size_t px = size_t(column) * KINE_DDGI_IRRADIANCE_TILE + size_t(x);
                        const size_t py = size_t(row - firstRow) * KINE_DDGI_IRRADIANCE_TILE + size_t(y);
                        auto* out = &pixels[(py * width + px) * 4];
                        for (int c = 0; c < 4; ++c)
                            out[c] = math::half(std::clamp(value[c], -60000.0f, 60000.0f));
                    }
            }
        kine_ddgi_upload(engine, state->irradiance, firstRow * KINE_DDGI_IRRADIANCE_TILE, width, height,
                std::move(pixels), Texture::Format::RGBA, Texture::Type::HALF);
    }
    {
        const uint32_t width = KINE_DDGI_TILES_PER_ROW * KINE_DDGI_DEPTH_TILE;
        const uint32_t height = rows * KINE_DDGI_DEPTH_TILE;
        std::vector<math::half> pixels(size_t(width) * height * 2, math::half(0.0f));
        constexpr int S = KINE_DDGI_DEPTH_INTERIOR;
        for (uint32_t row = firstRow; row <= lastRow; ++row)
            for (uint32_t column = 0; column < KINE_DDGI_TILES_PER_ROW; ++column) {
                const size_t probe = size_t(row) * KINE_DDGI_TILES_PER_ROW + column;
                if (probe >= total) break;
                const auto* texels = &state->probeDepth[probe * KINE_DDGI_DEPTH_TEXELS];
                for (int y = 0; y < S + 2; ++y)
                    for (int x = 0; x < S + 2; ++x) {
                        int sx = x - 1, sy = y - 1;
                        if (y == 0 || y == S + 1) { sx = S - 1 - sx; sy = y == 0 ? 0 : S - 1; }
                        if (x == 0 || x == S + 1) { sy = S - 1 - sy; sx = x == 0 ? 0 : S - 1; }
                        if ((x == 0 || x == S + 1) && (y == 0 || y == S + 1)) {
                            sx = x == 0 ? S - 1 : 0;
                            sy = y == 0 ? S - 1 : 0;
                        }
                        sx = std::clamp(sx, 0, S - 1);
                        sy = std::clamp(sy, 0, S - 1);
                        const math::float2 value = texels[sy * S + sx];
                        const size_t px = size_t(column) * KINE_DDGI_DEPTH_TILE + size_t(x);
                        const size_t py = size_t(row - firstRow) * KINE_DDGI_DEPTH_TILE + size_t(y);
                        pixels[(py * width + px) * 2] = math::half(std::min(value.x, 60000.0f));
                        pixels[(py * width + px) * 2 + 1] = math::half(std::min(value.y, 60000.0f));
                    }
            }
        kine_ddgi_upload(engine, state->depth, firstRow * KINE_DDGI_DEPTH_TILE, width, height,
                std::move(pixels), Texture::Format::RG, Texture::Type::HALF);
    }
}

static void kine_update_ddgi(KineFilamentContext* ctx) {
    const auto& options = ctx->advancedEffects[19];
    // DDGI scene acceleration/probe textures assume the Vulkan backend;
    // on OpenGL engines the probe workers dereference missing GPU
    // resources and crash. Degrade to no DDGI intensity on GL.
    const bool enabled = !ctx->glEngine && ctx->renderWorld && ctx->camera && options.enabled && options.values[0] > 0.0f;
    if (!enabled) {
        if (ctx->ddgi) ctx->ddgi->active = false;
        kine_ddgi_set_intensity(ctx, 0.0f);
        return;
    }
    auto* state = kine_ddgi_state(ctx);
    auto& engine = *ctx->engine;
    if (!state->irradiance) {
        state->irradiance = kine_ddgi_texture(engine, KINE_DDGI_TILES_PER_ROW * KINE_DDGI_IRRADIANCE_TILE,
                KINE_DDGI_TILE_ROWS * KINE_DDGI_IRRADIANCE_TILE, Texture::InternalFormat::RGBA16F);
        state->depth = kine_ddgi_texture(engine, KINE_DDGI_TILES_PER_ROW * KINE_DDGI_DEPTH_TILE,
                KINE_DDGI_TILE_ROWS * KINE_DDGI_DEPTH_TILE, Texture::InternalFormat::RG16F);
        state->info = kine_ddgi_texture(engine, 4, 1, Texture::InternalFormat::RGBA32F);
        if (!state->irradiance || !state->depth || !state->info) {
            if (state->irradiance) engine.destroy(state->irradiance);
            if (state->depth) engine.destroy(state->depth);
            if (state->info) engine.destroy(state->info);
            state->irradiance = state->depth = state->info = nullptr;
            kine_ddgi_set_intensity(ctx, 0.0f);
            return;
        }
        kine_ddgi_rebind(ctx);
    }
    ++state->frame;
    const float spacing = std::clamp(options.values[1], 0.25f, 100.0f);
    const int counts[3] = {
        std::clamp(int(options.values[2]), 2, KINE_DDGI_MAX_X),
        std::clamp(int(options.values[3]), 2, KINE_DDGI_MAX_Y),
        std::clamp(int(options.values[4]), 2, KINE_DDGI_MAX_Z)};
    const uint32_t rays = uint32_t(std::clamp(int(options.values[5]), 8, KINE_DDGI_MAX_RAYS));
    const uint32_t budget = uint32_t(std::clamp(int(options.values[6]), 1, 1024));
    const float hysteresis = std::clamp(options.values[7], 0.0f, 0.99f);
    const float reach = std::clamp(options.values[8], 1.0f, 1000.0f);
    const auto model = ctx->camera->getModelMatrix();
    const math::float3 eye = math::float3(model[3].xyz);
    const math::float3 forward = normalize(-math::float3(model[2].xyz));
    const math::float3 focus = eye + forward * (spacing * float(counts[2]) * 0.25f);
    math::float3 origin{};
    for (int axis = 0; axis < 3; ++axis)
        origin[axis] = std::floor(focus[axis] / spacing + 0.5f) * spacing - float(counts[axis] / 2) * spacing;
    const size_t total = size_t(counts[0]) * counts[1] * counts[2];
    const bool resized = state->spacing != spacing || state->count[0] != counts[0] ||
            state->count[1] != counts[1] || state->count[2] != counts[2] || !state->active;
    if (resized) {
        state->spacing = spacing;
        for (int axis = 0; axis < 3; ++axis) state->count[axis] = counts[axis];
        state->origin = origin;
        state->probeIrradiance.assign(total * KINE_DDGI_IRRADIANCE_TEXELS, math::float4{0.0f, 0.0f, 0.0f, 1.0f});
        state->probeDepth.assign(total * KINE_DDGI_DEPTH_TEXELS, math::float2{reach, reach * reach});
        state->probeSamples.assign(total, 0);
        state->probeInactive.assign(total, 0);
        state->cursor = 0;
        state->infoDirty = true;
        state->fullUpload = true;
        state->active = true;
    } else if (length2(state->origin - origin) > 1e-6f) {
        const int shift[3] = {
            int(std::lround((origin.x - state->origin.x) / spacing)),
            int(std::lround((origin.y - state->origin.y) / spacing)),
            int(std::lround((origin.z - state->origin.z) / spacing))};
        std::vector<math::float4> irradiance(total * KINE_DDGI_IRRADIANCE_TEXELS, math::float4{0.0f, 0.0f, 0.0f, 1.0f});
        std::vector<math::float2> depth(total * KINE_DDGI_DEPTH_TEXELS, math::float2{reach, reach * reach});
        std::vector<uint32_t> samples(total, 0);
        std::vector<uint8_t> inactive(total, 0);
        for (int z = 0; z < counts[2]; ++z)
            for (int y = 0; y < counts[1]; ++y)
                for (int x = 0; x < counts[0]; ++x) {
                    const int ox = x + shift[0], oy = y + shift[1], oz = z + shift[2];
                    if (ox < 0 || ox >= counts[0] || oy < 0 || oy >= counts[1] || oz < 0 || oz >= counts[2]) continue;
                    const size_t to = (size_t(z) * counts[1] + y) * counts[0] + x;
                    const size_t from = (size_t(oz) * counts[1] + oy) * counts[0] + ox;
                    std::copy_n(&state->probeIrradiance[from * KINE_DDGI_IRRADIANCE_TEXELS], KINE_DDGI_IRRADIANCE_TEXELS,
                            &irradiance[to * KINE_DDGI_IRRADIANCE_TEXELS]);
                    std::copy_n(&state->probeDepth[from * KINE_DDGI_DEPTH_TEXELS], KINE_DDGI_DEPTH_TEXELS,
                            &depth[to * KINE_DDGI_DEPTH_TEXELS]);
                    samples[to] = state->probeSamples[from];
                    inactive[to] = state->probeInactive[from];
                }
        state->probeIrradiance.swap(irradiance);
        state->probeDepth.swap(depth);
        state->probeSamples.swap(samples);
        state->probeInactive.swap(inactive);
        state->origin = origin;
        state->cursor = 0;
        state->infoDirty = true;
        state->fullUpload = true;
    }
    const math::float3 extent = math::float3{float(counts[0] - 1), float(counts[1] - 1), float(counts[2] - 1)} * spacing;
    const math::float3 lower = origin - math::float3{reach};
    const math::float3 upper = origin + extent + math::float3{reach};
    const KineDdgiScene scene = kine_ddgi_scene(ctx, state, lower, upper);
    const auto lights = kine_ddgi_collect_lights(ctx, lower, upper);
    KineDdgiFrame frame;
    frame.scene = &scene;
    frame.lights = &lights;
    const std::vector<math::float4> previous = state->probeIrradiance;
    frame.previous = &previous;
    frame.inactive = &state->probeInactive;
    frame.origin = origin;
    frame.spacing = spacing;
    for (int axis = 0; axis < 3; ++axis) frame.count[axis] = counts[axis];
    frame.reach = reach;
    frame.sunDirection = normalize(ctx->sunDirection);
    {
        const auto& manager = engine.getLightManager();
        const auto sun = manager.getInstance(ctx->sunLight);
        if (sun.isValid() && ctx->scene->hasEntity(ctx->sunLight))
            frame.sunIlluminance = manager.getColor(sun) * manager.getIntensity(sun);
    }
    if (const IndirectLight* sky = ctx->scene->getIndirectLight())
        frame.skyIlluminance = ctx->skyIrradiance * kine_skylight_multiplier(ctx) * sky->getIntensity() * KINE_DDGI_PI;
    frame.inverseExposure = 1.0f / std::max(Exposure::exposure(*ctx->camera), 1e-12f);
    std::vector<uint32_t> selected;
    selected.reserve(std::min<size_t>(budget, total));
    for (uint32_t index = 0; index < total && selected.size() < budget; ++index) {
        const uint32_t candidate = (state->cursor + index) % uint32_t(total);
        if (state->probeSamples[candidate] == 0) selected.push_back(candidate);
    }
    while (selected.size() < std::min<size_t>(budget, total)) {
        selected.push_back(state->cursor);
        state->cursor = (state->cursor + 1) % uint32_t(total);
        if (state->cursor == 0) ++state->generations;
    }
    const uint32_t generation = state->generations;
    std::atomic<size_t> next{0};
    auto worker = [&] {
        for (size_t i = next.fetch_add(1); i < selected.size(); i = next.fetch_add(1))
            kine_ddgi_update_probe(frame, state, selected[i], rays, hysteresis, generation + selected[i]);
    };
    const unsigned hardware = std::max(1u, std::thread::hardware_concurrency());
    const size_t threadCount = std::min<size_t>(std::max(1u, std::min(hardware > 2 ? hardware - 2 : 1u, 8u)), selected.size());
    std::vector<std::thread> threads;
    for (size_t i = 1; i < threadCount; ++i) threads.emplace_back(worker);
    worker();
    for (auto& thread : threads) thread.join();
    state->updated += selected.size();
    for (auto it = state->blas.begin(); it != state->blas.end();)
        it = state->frame - it->second.lastUsed > 600 ? state->blas.erase(it) : std::next(it);
    for (auto it = state->albedo.begin(); it != state->albedo.end();)
        it = state->frame - it->second.lastUsed > 600 ? state->albedo.erase(it) : std::next(it);
    if (state->infoDirty) {
        std::vector<float> info{
            origin.x, origin.y, origin.z, spacing,
            float(counts[0]), float(counts[1]), float(counts[2]), float(KINE_DDGI_TILES_PER_ROW),
            float(KINE_DDGI_TILES_PER_ROW * KINE_DDGI_IRRADIANCE_TILE), float(KINE_DDGI_TILE_ROWS * KINE_DDGI_IRRADIANCE_TILE),
            float(KINE_DDGI_TILES_PER_ROW * KINE_DDGI_DEPTH_TILE), float(KINE_DDGI_TILE_ROWS * KINE_DDGI_DEPTH_TILE),
            0.0f, 0.0f, 0.0f, 0.0f};
        kine_ddgi_upload(engine, state->info, 0, 4, 1, std::move(info), Texture::Format::RGBA, Texture::Type::FLOAT);
        state->infoDirty = false;
    }
    const uint32_t lastRow = uint32_t((total - 1) / KINE_DDGI_TILES_PER_ROW);
    if (state->fullUpload) {
        kine_ddgi_upload_rows(ctx, state, 0, lastRow);
        state->fullUpload = false;
    } else if (!selected.empty()) {
        uint32_t firstRow = lastRow, finalRow = 0;
        for (uint32_t probe : selected) {
            firstRow = std::min(firstRow, probe / KINE_DDGI_TILES_PER_ROW);
            finalRow = std::max(finalRow, probe / KINE_DDGI_TILES_PER_ROW);
        }
        kine_ddgi_upload_rows(ctx, state, firstRow, finalRow);
    }
    kine_ddgi_set_intensity(ctx, std::clamp(options.values[0], 0.0f, 8.0f));
    if (std::getenv("KINE_TRACE_DDGI") && (state->frame % 30) == 1) {
        size_t triangles = 0;
        for (const auto& instance : scene.instances) triangles += instance.blas->triangles.size();
        size_t inactive = 0, initialized = 0;
        double energy = 0.0, visibility = 0.0, peak = 0.0;
        for (size_t i = 0; i < total; ++i) {
            inactive += state->probeInactive[i];
            initialized += state->probeSamples[i] > 0;
            for (int t = 0; t < KINE_DDGI_IRRADIANCE_TEXELS; ++t) {
                const auto& e = state->probeIrradiance[i * KINE_DDGI_IRRADIANCE_TEXELS + t];
                energy += e.y;
                visibility += e.w;
                peak = std::max(peak, double(e.y));
            }
        }
        energy /= double(total * KINE_DDGI_IRRADIANCE_TEXELS);
        visibility /= double(total * KINE_DDGI_IRRADIANCE_TEXELS);
        std::fprintf(stderr, "[Kine] DDGI mean irradiance=%.1f peak=%.1f sky visibility=%.3f exposure=%.3g\n",
                energy, peak, visibility, double(1.0f / frame.inverseExposure));
        std::fprintf(stderr,
                "[Kine] DDGI instances=%zu triangles=%zu lights=%zu probes=%zu initialized=%zu inactive=%zu sun=%.0f sky=%.0f updates=%llu\n",
                scene.instances.size(), triangles, lights.size(), total, initialized, inactive,
                frame.sunIlluminance.y, frame.skyIlluminance.y, static_cast<unsigned long long>(state->updated));
    }
}

}

KINE_API bool Kine_Filament_GetDDGIStats(KineFilamentContext* ctx,
        uint32_t* total, uint32_t* initialized, uint64_t* updated) {
    if (!ctx || !ctx->ddgi || !ctx->ddgi->active || !total || !initialized || !updated) return false;
    const auto& samples = ctx->ddgi->probeSamples;
    *total = uint32_t(samples.size());
    *initialized = uint32_t(std::count_if(samples.begin(), samples.end(),
            [](uint32_t count) { return count > 0; }));
    *updated = ctx->ddgi->updated;
    return true;
}
