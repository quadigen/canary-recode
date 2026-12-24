extern "C++" {

static constexpr int KINE_SNOW_SIZE = 512;
static constexpr double KINE_SNOW_CELL = 0.25;
static constexpr int KINE_SNOW_LEVELS = 5;
static constexpr int KINE_SNOW_LEVEL_CELLS = 160;
static constexpr double KINE_SNOW_LEVEL_CELL[KINE_SNOW_LEVELS] = {0.25, 0.5, 1.0, 2.0, 4.0};
static constexpr double KINE_SNOW_LEVEL_HOLE[KINE_SNOW_LEVELS] = {0.0, 18.0, 36.0, 72.0, 144.0};
static constexpr float KINE_SNOW_DEFAULT_DISTANCE = 48.0f;
static constexpr double KINE_SNOW_MARGIN = 4.0;

struct KineSnowState {
    Material *material = nullptr;
    MaterialInstance *mi = nullptr;
    VertexBuffer *vb = nullptr;
    IndexBuffer *ib = nullptr;
    Texture *field = nullptr;
    Entity entity;
    std::vector<float> height;
    std::vector<uint8_t> dirty;
    std::vector<float> away, share;
    std::unordered_map<uint64_t, math::double3> pushers;
    int64_t centreX = 0, centreZ = 0;
    int levelCells[KINE_SNOW_LEVELS] = {};
    float depth = 0, settled = 0, distance = 0;
    bool placed = false;
};

static void kine_destroy_snow_sheet(KineFilamentContext *ctx, KineSnowState *state) {
    if (!state->entity.isNull()) {
        ctx->scene->remove(state->entity);
        ctx->engine->destroy(state->entity);
        EntityManager::get().destroy(state->entity);
        state->entity = {};
    }
    if (state->vb) ctx->engine->destroy(state->vb);
    if (state->ib) ctx->engine->destroy(state->ib);
    state->vb = nullptr;
    state->ib = nullptr;
}

static void kine_destroy_snow(KineFilamentContext *ctx) {
    KineSnowState *state = ctx->snow;
    if (!state) return;
    ctx->snow = nullptr;
    kine_destroy_snow_sheet(ctx, state);
    if (state->mi) ctx->engine->destroy(state->mi);
    if (state->material) ctx->engine->destroy(state->material);
    if (state->field) ctx->engine->destroy(state->field);
    delete state;
}

static float &kine_snow_at(KineSnowState *state, int64_t x, int64_t z) {
    constexpr int64_t mask = KINE_SNOW_SIZE - 1;
    state->dirty[size_t(z & mask)] = 1;
    return state->height[size_t(z & mask) * KINE_SNOW_SIZE + size_t(x & mask)];
}

static bool kine_snow_inside(const KineSnowState *state, int64_t x, int64_t z) {
    constexpr int64_t half = KINE_SNOW_SIZE / 2;
    return x >= state->centreX - half && x < state->centreX + half &&
            z >= state->centreZ - half && z < state->centreZ + half;
}

static void kine_snow_place(KineSnowState *state, const math::double3 &eye) {
    constexpr int64_t half = KINE_SNOW_SIZE / 2;
    const int64_t x = int64_t(std::floor(eye.x / KINE_SNOW_CELL)), z = int64_t(std::floor(eye.z / KINE_SNOW_CELL));
    if (state->placed && x == state->centreX && z == state->centreZ) return;
    const int64_t oldX = state->centreX, oldZ = state->centreZ;
    const bool fresh = !state->placed || std::abs(x - state->centreX) >= KINE_SNOW_SIZE ||
            std::abs(z - state->centreZ) >= KINE_SNOW_SIZE;
    state->centreX = x;
    state->centreZ = z;
    state->placed = true;
    if (fresh) {
        std::fill(state->height.begin(), state->height.end(), state->depth);
        std::fill(state->dirty.begin(), state->dirty.end(), uint8_t(1));
        return;
    }
    for (int64_t row = z - half; row < z + half; ++row) {
        const bool newRow = row < oldZ - half || row >= oldZ + half;
        const int64_t from = newRow || x < oldX ? x - half : oldX + half;
        const int64_t to = newRow || x > oldX ? x + half : oldX - half;
        for (int64_t column = from; column < to; ++column) kine_snow_at(state, column, row) = state->depth;
    }
}

static math::double2 kine_snow_flat(const math::double3 &value) {
    return {value.x, value.z};
}

struct KineSnowFootprint {
    math::double2 along, half;
    double corner = 0, lowest = 0;
    math::double3 columnX, columnY, columnZ;
    int shape = 0;

    explicit KineSnowFootprint(const KineFilamentSnowPusher &pusher) : shape(pusher.shape) {
        math::double3 axes[3], unit[3];
        for (int i = 0; i < 3; ++i) {
            const math::double3 axis{pusher.axes[i][0], pusher.axes[i][1], pusher.axes[i][2]};
            const double size = length(axis);
            unit[i] = size > 1e-6 ? axis / size : math::double3{i == 0, i == 1, i == 2};
            axes[i] = unit[i] * std::max(size, KINE_SNOW_CELL * 0.72);
            const math::double3 row = unit[i] / length(axes[i]);
            columnX[i] = row.x;
            columnY[i] = row.y;
            columnZ[i] = row.z;
        }
        int widest = 0;
        for (int i = 1; i < 3; ++i)
            if (length(kine_snow_flat(unit[i])) > length(kine_snow_flat(unit[widest])) + 1e-6) widest = i;
        along = normalize(kine_snow_flat(unit[widest]));
        const auto reach = [&](const math::double3 &direction) {
            const double x = std::abs(dot(axes[0], direction)), y = std::abs(dot(axes[1], direction)),
                         z = std::abs(dot(axes[2], direction));
            if (shape == KINE_SNOW_PUSHER_BALL) return std::sqrt(x * x + y * y + z * z);
            if (shape == KINE_SNOW_PUSHER_CYLINDER) return x + std::sqrt(y * y + z * z);
            return x + y + z;
        };
        half = {reach({along.x, 0, along.y}), reach({-along.y, 0, along.x})};
        lowest = -reach({0, 1, 0});
        const double round = shape == KINE_SNOW_PUSHER_BALL ? 1.0 :
                shape == KINE_SNOW_PUSHER_CYLINDER ? unit[0].y * unit[0].y : 0.0;
        corner = std::min(half.x, half.y) * round;
    }

    math::double2 bounds() const {
        return {std::abs(along.x) * half.x + std::abs(along.y) * half.y,
                std::abs(along.y) * half.x + std::abs(along.x) * half.y};
    }

    double distance(const math::double2 &offset, math::double2 *outward = nullptr) const {
        const math::double2 local{dot(offset, along), dot(offset, math::double2{-along.y, along.x})};
        const math::double2 edge = abs(local) - (half - corner);
        const math::double2 beyond = max(edge, math::double2{0.0});
        const double away = length(beyond);
        if (outward && away > 1e-9) {
            const math::double2 side{std::copysign(beyond.x, local.x), std::copysign(beyond.y, local.y)};
            *outward = (along * side.x + math::double2{-along.y, along.x} * side.y) / away;
        }
        return away + std::min(std::max(edge.x, edge.y), 0.0) - corner;
    }

    bool underside(const math::double2 &offset, double &height) const {
        const math::double3 origin = columnX * offset.x + columnZ * offset.y;
        double low = -1e30, high = 1e30;
        const auto slab = [&](int axis) {
            if (std::abs(columnY[axis]) < 1e-9) return std::abs(origin[axis]) <= 1.0;
            const double a = (-1.0 - origin[axis]) / columnY[axis], b = (1.0 - origin[axis]) / columnY[axis];
            low = std::max(low, std::min(a, b));
            high = std::min(high, std::max(a, b));
            return low <= high;
        };
        const auto round = [&](int first) {
            double a = 0, b = 0, c = -1;
            for (int i = first; i < 3; ++i) {
                a += columnY[i] * columnY[i];
                b += origin[i] * columnY[i];
                c += origin[i] * origin[i];
            }
            if (a < 1e-12) return c <= 0;
            const double root = b * b - a * c;
            if (root < 0) return false;
            low = std::max(low, (-b - std::sqrt(root)) / a);
            high = std::min(high, (-b + std::sqrt(root)) / a);
            return low <= high;
        };
        const bool hit = shape == KINE_SNOW_PUSHER_BALL ? round(0) :
                shape == KINE_SNOW_PUSHER_CYLINDER ? slab(0) && round(1) : slab(0) && slab(1) && slab(2);
        height = low;
        return hit;
    }
};

struct KineSnowRange {
    int64_t x0, x1, z0, z1;
};

static KineSnowRange kine_snow_range(const KineSnowState *state, const math::double2 &at, const math::double2 &reach) {
    constexpr int64_t half = KINE_SNOW_SIZE / 2;
    const auto cell = [](double value) { return int64_t(std::floor(value / KINE_SNOW_CELL)); };
    return {std::max(cell(at.x - reach.x), state->centreX - half), std::min(cell(at.x + reach.x), state->centreX + half - 1),
            std::max(cell(at.y - reach.y), state->centreZ - half), std::min(cell(at.y + reach.y), state->centreZ + half - 1)};
}

static math::double2 kine_snow_offset(int64_t x, int64_t z, const math::double2 &at) {
    return math::double2{double(x) + 0.5, double(z) + 0.5} * KINE_SNOW_CELL - at;
}

static constexpr double KINE_SNOW_SLUMP_REACH = 3.0;

static void kine_snow_slump(KineSnowState *state, const KineSnowRange &range) {
    constexpr float loose = float(KINE_SNOW_CELL) * 1.2f, settled = float(KINE_SNOW_CELL) * 3.0f;
    const size_t stride = size_t(range.x1 - range.x0 + 1);
    const float *away = state->away.data();
    for (int64_t z = range.z0; z <= range.z1; ++z) {
        for (int64_t x = range.x0; x <= range.x1; ++x, ++away) {
            if (*away < 0 || *away >= float(KINE_SNOW_SLUMP_REACH)) continue;
            float &here = kine_snow_at(state, x, z);
            for (int side = 0; side < 2; ++side) {
                if (side == 0 ? x == range.x1 : z == range.z1) continue;
                if (away[side == 0 ? 1 : stride] < 0) continue;
                float &other = kine_snow_at(state, x + (side == 0), z + (side == 1));
                const float drop = here - other;
                const bool heaped = std::max(here, other) > state->depth + 0.02f;
                const float excess = std::max(std::abs(drop) - (heaped ? loose : settled), 0.0f);
                const float moved = std::copysign(excess * 0.25f, drop) + (heaped ? drop * 0.08f : 0.0f);
                if (moved == 0.0f) continue;
                here -= moved;
                other += moved;
            }
        }
    }
}

static KineSnowRange kine_snow_push(KineSnowState *state, const math::double2 &at, const math::double2 &heading,
        const KineSnowFootprint &footprint, double clearance, float packed) {
    constexpr double ring = 1.0;
    const KineSnowRange range = kine_snow_range(state, at, footprint.bounds() + KINE_SNOW_SLUMP_REACH);
    if (range.x1 < range.x0 || range.z1 < range.z0) return range;
    const size_t cells = size_t(range.x1 - range.x0 + 1) * size_t(range.z1 - range.z0 + 1);
    state->away.resize(cells);
    state->share.resize(cells);
    const bool resting = heading.x == 0 && heading.y == 0;
    double moved = 0, total = 0;
    size_t cell = 0;
    for (int64_t z = range.z0; z <= range.z1; ++z) {
        for (int64_t x = range.x0; x <= range.x1; ++x, ++cell) {
            const math::double2 offset = kine_snow_offset(x, z, at);
            math::double2 outward{};
            const double away = footprint.distance(offset, &outward);
            state->away[cell] = float(away);
            state->share[cell] = 0;
            if (away >= ring) continue;
            if (away >= 0) {
                const double ahead = dot(outward, heading);
                if (resting || ahead >= -0.1)
                    state->share[cell] = float((resting ? 1.0 : ahead * ahead + 0.1) * (ring - away));
                total += state->share[cell];
            }
            double under = 0;
            if (!footprint.underside(offset, under)) continue;
            const float floor = packed + float(std::max(under + clearance, 0.0));
            float &height = kine_snow_at(state, x, z);
            if (height <= floor) continue;
            moved += height - floor;
            height = floor;
        }
    }
    if (moved <= 0 || total <= 0) return range;
    const float scale = float(moved * 0.75 / total);
    cell = 0;
    for (int64_t z = range.z0; z <= range.z1; ++z)
        for (int64_t x = range.x0; x <= range.x1; ++x, ++cell)
            if (state->share[cell] > 0) kine_snow_at(state, x, z) += state->share[cell] * scale;
    return range;
}

static void kine_snow_simulate(KineFilamentContext *ctx, KineSnowState *state, float deltaTime) {
    const float packed = std::min(0.08f, state->depth * 0.15f);
    std::unordered_map<uint64_t, math::double3> seen;
    for (const auto &pusher : ctx->snowPushers) {
        const math::double3 position{pusher.position[0], pusher.position[1], pusher.position[2]};
        const auto last = state->pushers.find(pusher.id);
        math::double3 from = last == state->pushers.end() ? position : last->second;
        seen[pusher.id] = position;
        const KineSnowFootprint footprint(pusher);
        if (length(position - from) > 12.0) from = position;
        const math::double3 travel = position - from;
        const double distance = length(kine_snow_flat(travel));
        const math::double2 heading = distance > 1e-3 ? kine_snow_flat(travel) / distance : math::double2{};
        const double stride = std::clamp(std::min(footprint.half.x, footprint.half.y) * 0.25, KINE_SNOW_CELL, 1.0);
        const int slumps = int(stride / KINE_SNOW_CELL) * 2;
        const int steps = std::max(1, int(std::ceil(distance / stride)));
        for (int step = 1; step <= steps; ++step) {
            const double part = double(step) / steps;
            const math::double2 at = kine_snow_flat(from) + kine_snow_flat(travel) * part;
            const double clearance = double(pusher.ground) - travel.y * (1.0 - part);
            if (footprint.lowest + clearance > state->depth + 2.0) continue;
            const KineSnowRange range = kine_snow_push(state, at, heading, footprint, clearance, packed);
            for (int i = 0; i < slumps; ++i) kine_snow_slump(state, range);
        }
    }
    state->pushers = std::move(seen);
    state->settled += deltaTime * std::clamp(ctx->advancedEffects[KINE_EFFECT_WEATHER].values[3], 0.0f, 1.0f);
    if (state->settled < 1.0f) return;
    const float fallen = state->settled * 0.012f * std::max(state->depth, 0.25f);
    state->settled = 0;
    for (int z = 0; z < KINE_SNOW_SIZE; ++z) {
        float *row = state->height.data() + size_t(z) * KINE_SNOW_SIZE;
        for (int x = 0; x < KINE_SNOW_SIZE; ++x) {
            if (row[x] == state->depth) continue;
            row[x] = row[x] < state->depth ? std::min(row[x] + fallen, state->depth) :
                    std::max(row[x] - fallen, state->depth);
            state->dirty[size_t(z)] = 1;
        }
    }
}

static void kine_snow_upload(KineFilamentContext *ctx, KineSnowState *state) {
    for (int first = 0; first < KINE_SNOW_SIZE; ++first) {
        if (!state->dirty[size_t(first)]) continue;
        int last = first;
        while (last < KINE_SNOW_SIZE && state->dirty[size_t(last)]) state->dirty[size_t(last++)] = 0;
        const size_t count = size_t(last - first) * KINE_SNOW_SIZE;
        auto *texels = new std::vector<math::half>(count);
        const float *source = state->height.data() + size_t(first) * KINE_SNOW_SIZE;
        for (size_t i = 0; i < count; ++i) (*texels)[i] = math::half(source[i]);
        state->field->setImage(*ctx->engine, 0, 0, uint32_t(first), KINE_SNOW_SIZE, uint32_t(last - first),
                Texture::PixelBufferDescriptor(texels->data(), count * sizeof(math::half), Texture::Format::R,
                        Texture::Type::HALF, [](void *, size_t, void *user) {
                            delete static_cast<std::vector<math::half> *>(user);
                        }, texels));
        first = last;
    }
}

static float kine_snow_distance(const KineFilamentContext *ctx) {
    const float wanted = ctx->advancedEffects[KINE_EFFECT_WEATHER].values[5];
    return wanted > 0.0f ? std::clamp(wanted, 16.0f, 256.0f) : KINE_SNOW_DEFAULT_DISTANCE;
}

static bool kine_create_snow(KineFilamentContext *ctx) {
    if (ctx->snow) return true;
    auto *state = ctx->snow = new KineSnowState();
    Engine &engine = *ctx->engine;
    state->material = Material::Builder().package(KINE_SNOW_PACKAGE_KINE_SNOW_DATA, KINE_SNOW_PACKAGE_KINE_SNOW_SIZE)
            .build(engine);
    state->field = Texture::Builder().width(KINE_SNOW_SIZE).height(KINE_SNOW_SIZE).levels(1)
            .format(Texture::InternalFormat::R16F)
            .usage(Texture::Usage::UPLOADABLE | Texture::Usage::SAMPLEABLE).build(engine);
    if (!state->material || !state->field) {
        fprintf(stderr, "[Kine] failed to create the snow surface\n");
        kine_destroy_snow(ctx);
        return false;
    }
    state->height.resize(size_t(KINE_SNOW_SIZE) * KINE_SNOW_SIZE);
    state->dirty.resize(KINE_SNOW_SIZE);
    state->mi = state->material->createInstance();
    return true;
}

static void kine_build_snow_sheet(KineFilamentContext *ctx, KineSnowState *state, float distance) {
    if (state->distance == distance && !state->entity.isNull()) return;
    kine_destroy_snow_sheet(ctx, state);
    state->distance = distance;
    Engine &engine = *ctx->engine;
    const double extent = distance + KINE_SNOW_MARGIN;
    int levels = 0;
    for (double covered = 0; levels < KINE_SNOW_LEVELS && covered < extent; ++levels) {
        const double cell = KINE_SNOW_LEVEL_CELL[levels];
        state->levelCells[levels] = std::min(KINE_SNOW_LEVEL_CELLS, int(std::ceil(extent / (cell * 2.0))) * 4);
        covered = state->levelCells[levels] * cell * 0.5;
    }
    std::vector<math::float3> points;
    std::vector<uint32_t> indices;
    for (int layer = 0; layer < KINE_SNOW_LEVELS * 2; ++layer) {
        const int level = layer % KINE_SNOW_LEVELS;
        if (level >= levels) continue;
        const int cells = state->levelCells[level];
        const uint32_t first = uint32_t(points.size()), stride = uint32_t(cells) + 1;
        for (int z = 0; z <= cells; ++z)
            for (int x = 0; x <= cells; ++x) points.push_back({float(x), float(z), float(layer)});
        for (int z = 0; z < cells; ++z) {
            for (int x = 0; x < cells; ++x) {
                const double away = std::max(std::abs(x + 0.5 - cells * 0.5), std::abs(z + 0.5 - cells * 0.5));
                if (away * KINE_SNOW_LEVEL_CELL[level] < KINE_SNOW_LEVEL_HOLE[level]) continue;
                const uint32_t corner = first + uint32_t(z) * stride + uint32_t(x);
                for (uint32_t index : {corner, corner + stride, corner + 1, corner + 1, corner + stride, corner + stride + 1})
                    indices.push_back(index);
            }
        }
    }
    const uint32_t indexCount = uint32_t(indices.size());
    auto *frames = new std::vector<math::float4>(points.size(), math::float4{0, 0, 0, 1});
    auto *positions = new std::vector<math::float3>(std::move(points));
    state->vb = VertexBuffer::Builder().vertexCount(uint32_t(positions->size())).bufferCount(2)
            .attribute(VertexAttribute::POSITION, 0, VertexBuffer::AttributeType::FLOAT3)
            .attribute(VertexAttribute::TANGENTS, 1, VertexBuffer::AttributeType::FLOAT4).build(engine);
    state->vb->setBufferAt(engine, 0, VertexBuffer::BufferDescriptor(positions->data(),
            positions->size() * sizeof(math::float3), [](void *, size_t, void *user) {
                delete static_cast<std::vector<math::float3> *>(user);
            }, positions));
    state->vb->setBufferAt(engine, 1, VertexBuffer::BufferDescriptor(frames->data(),
            frames->size() * sizeof(math::float4), [](void *, size_t, void *user) {
                delete static_cast<std::vector<math::float4> *>(user);
            }, frames));
    state->ib = kine_rain_indices(engine, std::move(indices));
    state->entity = EntityManager::get().create();
    RenderableManager::Builder(1).boundingBox({{0, 0, 0}, {float(extent), 150, float(extent)}}).material(0, state->mi)
            .geometry(0, RenderableManager::PrimitiveType::TRIANGLES, state->vb, state->ib, 0, indexCount)
            .layerMask(0xff, 1).culling(false).castShadows(false).receiveShadows(true)
            .build(engine, state->entity);
    ctx->scene->addEntity(state->entity);
}

static float kine_snow_depth(const KineFilamentContext *ctx) {
    const auto &weather = ctx->advancedEffects[KINE_EFFECT_WEATHER];
    if (!weather.enabled) return 0;
    return std::clamp(weather.values[3], 0.0f, 1.0f) * std::clamp(weather.values[4], 0.0f, 4.0f);
}

static void kine_update_snow(KineFilamentContext *ctx, const math::double3 &eye, float deltaTime) {
    const float depth = kine_snow_depth(ctx);
    if (depth < 0.01f) {
        kine_destroy_snow(ctx);
        return;
    }
    if (!kine_create_snow(ctx)) return;
    KineSnowState *state = ctx->snow;
    kine_build_snow_sheet(ctx, state, kine_snow_distance(ctx));
    if (state->depth != depth) {
        const float scale = state->depth > 0 ? depth / state->depth : 1.0f;
        for (float &height : state->height) height = state->depth > 0 ? height * scale : depth;
        std::fill(state->dirty.begin(), state->dirty.end(), uint8_t(1));
        state->depth = depth;
    }
    kine_snow_place(state, eye);
    kine_snow_simulate(ctx, state, deltaTime);
    kine_snow_upload(ctx, state);

    math::float2 origins[KINE_SNOW_LEVELS];
    for (int level = 0; level < KINE_SNOW_LEVELS; ++level) {
        const double cell = KINE_SNOW_LEVEL_CELL[level], half = cell * state->levelCells[level] * 0.5;
        const auto start = [&](double centre) { return float(std::floor(centre / (cell * 2)) * cell * 2 - centre - half); };
        origins[level] = {start(eye.x), start(eye.z)};
    }
    constexpr double span = KINE_SNOW_SIZE * KINE_SNOW_CELL;
    const auto wrap = [](double value, double period) { return float(value - std::floor(value / period) * period); };
    state->mi->setParameter("levelOrigin", origins, KINE_SNOW_LEVELS);
    state->mi->setParameter("fieldOrigin", math::float2{wrap(eye.x, span) / float(span), wrap(eye.z, span) / float(span)});
    state->mi->setParameter("noiseOrigin", math::float2{wrap(eye.x, 4096), wrap(eye.z, 4096)});
    state->mi->setParameter("depth", depth);
    state->mi->setParameter("distance", state->distance);
    state->mi->setParameter("field", state->field, TextureSampler(TextureSampler::MinFilter::LINEAR,
            TextureSampler::MagFilter::LINEAR, TextureSampler::WrapMode::REPEAT));
    auto &tm = ctx->engine->getTransformManager();
    if (!tm.hasComponent(state->entity)) tm.create(state->entity);
    tm.setTransform(tm.getInstance(state->entity), math::mat4::translation(eye));
}

}
