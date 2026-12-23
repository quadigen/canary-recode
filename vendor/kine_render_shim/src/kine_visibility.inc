static constexpr uint8_t KINE_HIDDEN_LAYER = 32;
static constexpr uint8_t KINE_HIDDEN_REFRACTIVE_LAYER = 64;
static constexpr uint8_t KINE_MAIN_VIEW_LAYERS = 1 | 2 | KINE_REFRACTIVE_LAYER;
static constexpr size_t KINE_MAX_OCCLUDERS = 32;

static bool kine_chunks_can_be_reordered(const KineBatchKey &key) {
    return !key.particleEffects && (key.materialKind == KINE_MAT_DEFAULT || key.materialKind == KINE_MAT_NEON);
}

static uint32_t kine_morton(uint32_t x) {
    x = (x | (x << 16)) & 0x030000FF;
    x = (x | (x << 8)) & 0x0300F00F;
    x = (x | (x << 4)) & 0x030C30C3;
    return (x | (x << 2)) & 0x09249249;
}

static void kine_order_instances(const std::vector<math::mat4f> &transforms, std::vector<uint32_t> &order) {
    math::float3 low(std::numeric_limits<float>::max()), high(std::numeric_limits<float>::lowest());
    for (const auto &transform : transforms) {
        low = min(low, transform[3].xyz);
        high = max(high, transform[3].xyz);
    }
    const math::float3 size = high - low;
    const float scale = 1023.0f / std::max({size.x, size.y, size.z, 1e-3f});
    std::vector<std::pair<uint32_t, uint32_t>> codes(transforms.size());
    for (size_t i = 0; i < transforms.size(); ++i) {
        const math::float3 p = (transforms[i][3].xyz - low) * scale;
        codes[i] = {kine_morton(uint32_t(p.x)) | (kine_morton(uint32_t(p.y)) << 1) | (kine_morton(uint32_t(p.z)) << 2),
                uint32_t(i)};
    }
    std::sort(codes.begin(), codes.end());
    order.resize(codes.size());
    for (size_t i = 0; i < codes.size(); ++i) order[i] = codes[i].second;
}

static bool kine_can_occlude(const KineFilamentContext *ctx, const KineBatchKey &key) {
    return key.mesh->solidBox && !key.shader && !ctx->globalShader && !key.particleEffects &&
            (key.materialKind == KINE_MAT_DEFAULT || key.materialKind == KINE_MAT_NEON) &&
            !(key.texture && key.texture->heightTex);
}

static void kine_collect_occluders(const KineFilamentContext *ctx, const KineBatchKey &key,
        const std::vector<math::mat4f> &transforms, KinePersistentBatch &batch) {
    batch.occluders.clear();
    batch.rainCovers.clear();
    if (key.materialKind == KINE_MAT_WATER || key.materialKind == KINE_MAT_GLASS) {
        for (const auto &m : transforms) {
            const math::float3 size = 2.0f * (abs(m[0].xyz) * key.mesh->localBounds.halfExtent.x +
                    abs(m[1].xyz) * key.mesh->localBounds.halfExtent.y +
                    abs(m[2].xyz) * key.mesh->localBounds.halfExtent.z);
            if (size.x * size.z >= 1.0f) batch.rainCovers.push_back(m);
        }
    }
    if (!kine_can_occlude(ctx, key)) return;
    for (size_t i = 0; i < transforms.size(); ++i) {
        const auto &m = transforms[i];
        std::array<float, 3> size{length(m[0].xyz), length(m[1].xyz), length(m[2].xyz)};
        std::sort(size.begin(), size.end());
        if (size[1] >= 2.0f && size[2] * size[1] >= 16.0f) batch.occluders.push_back(m);
    }
}

static bool kine_build_occluder(const math::mat4 &transform, const Box &local, const math::double3 &eye,
        KineOccluderVolume &out) {
    const math::double3 center = (transform * math::double4(math::double3(local.center), 1.0)).xyz;
    math::double3 axis[3];
    double extent[3];
    for (int a = 0; a < 3; ++a) {
        const math::double3 column = transform[a].xyz * double(local.halfExtent[a]);
        extent[a] = length(column);
        if (extent[a] <= 1e-9) return false;
        axis[a] = column / extent[a];
    }
    if (std::abs(dot(axis[0], axis[1])) > 1e-4 || std::abs(dot(axis[1], axis[2])) > 1e-4 ||
            std::abs(dot(axis[0], axis[2])) > 1e-4)
        return false;
    const math::double3 view = eye - center;
    int facing[3];
    bool outside = false;
    out.planeCount = 0;
    for (int a = 0; a < 3; ++a) {
        const double along = dot(view, axis[a]);
        facing[a] = along > extent[a] ? 1 : along < -extent[a] ? -1 : 0;
        if (!facing[a]) continue;
        outside = true;
        const math::double3 normal = axis[a] * double(facing[a]);
        out.planes[out.planeCount++] = {normal, -dot(normal, center) - extent[a]};
    }
    if (!outside) return false;
    for (int a = 0; a < 3; ++a) {
        for (int b = a + 1; b < 3; ++b) {
            const int along = 3 - a - b;
            for (int sa = -1; sa <= 1; sa += 2) {
                for (int sb = -1; sb <= 1; sb += 2) {
                    if ((facing[a] == sa) == (facing[b] == sb)) continue;
                    const math::double3 corner = center + axis[a] * (extent[a] * sa) + axis[b] * (extent[b] * sb);
                    math::double3 normal = cross(corner - eye, axis[along]);
                    const double size = length(normal);
                    if (size <= 1e-9 || out.planeCount == out.planes.size()) return false;
                    normal /= size;
                    double offset = -dot(normal, eye);
                    if (dot(normal, center) + offset > 0) {
                        normal = -normal;
                        offset = -offset;
                    }
                    out.planes[out.planeCount++] = {normal, offset};
                }
            }
        }
    }
    return true;
}

static bool kine_box_hidden(const std::vector<KineOccluderVolume> &occluders, const math::double3 &center,
        const math::double3 &half, const math::double3 &sweep) {
    for (const auto &occluder : occluders) {
        bool inside = true;
        for (size_t i = 0; i < occluder.planeCount && inside; ++i) {
            const auto &plane = occluder.planes[i];
            const double reach = std::abs(plane.normal.x) * half.x + std::abs(plane.normal.y) * half.y +
                    std::abs(plane.normal.z) * half.z + std::max(0.0, dot(plane.normal, sweep));
            inside = dot(plane.normal, center) + plane.offset + reach < -1e-3;
        }
        if (inside) return true;
    }
    return false;
}

static void kine_release_mesh_lods(KineFilamentContext *ctx, KineMesh *mesh) {
    if (mesh->lods.job) mesh->lods.job->cancelled = true;
    if (mesh->lods.ib) ctx->engine->destroy(mesh->lods.ib);
    mesh->lods = {};
}

static bool kine_mesh_supports_lod(const KineMesh *mesh) {
    const uint32_t triangles = mesh->indexCount / 3;
#ifdef __EMSCRIPTEN__
    constexpr uint32_t most = 40000;
#else
    constexpr uint32_t most = KINE_LOD_MAX_TRIANGLES;
#endif
    return !mesh->changesShape && !mesh->terrainField && mesh->terrainWeights.empty() && mesh->bones.empty() &&
            !mesh->waterGrid && triangles >= KINE_LOD_MIN_TRIANGLES && triangles <= most &&
            mesh->indices.size() == mesh->indexCount;
}

static void kine_request_mesh_lods(KineFilamentContext *ctx, KineMesh *mesh) {
    if (mesh->lods.requested || !kine_mesh_supports_lod(mesh)) return;
    mesh->lods.requested = true;
    auto job = std::make_shared<KineLodJob>();
    job->positions.reserve(mesh->vertices.size());
    job->normals.reserve(mesh->vertices.size());
    for (const auto &vertex : mesh->vertices) {
        job->positions.push_back({vertex.px, vertex.py, vertex.pz});
        job->normals.push_back({vertex.nx, vertex.ny, vertex.nz});
    }
    for (uint32_t index : mesh->indices)
        if (index >= mesh->vertices.size()) return;
    job->indices = mesh->indices;
    for (const auto &primitive : mesh->primitives) job->ranges.push_back({primitive.offset, primitive.count});
    if (job->ranges.empty()) job->ranges.push_back({0, mesh->indexCount});
    mesh->lods.job = job;
    if (!ctx->lodWorker) ctx->lodWorker = std::make_unique<KineLodWorker>();
    ctx->lodWorker->submit(std::move(job));
}

static void kine_receive_mesh_lods(KineFilamentContext *ctx, KineMesh *mesh) {
    auto &lods = mesh->lods;
    if (!lods.job || !lods.job->done.load(std::memory_order_acquire)) return;
    auto job = std::move(lods.job);
    lods.job.reset();
    if (job->result.levels.empty()) return;
    lods.ib = IndexBuffer::Builder().indexCount(uint32_t(job->result.indices.size()))
            .bufferType(IndexBuffer::IndexType::UINT).build(*ctx->engine);
    auto *copy = new std::vector<uint32_t>(std::move(job->result.indices));
    lods.ib->setBuffer(*ctx->engine, IndexBuffer::BufferDescriptor(copy->data(), copy->size() * sizeof(uint32_t),
            [](void *, size_t, void *user) { delete static_cast<std::vector<uint32_t> *>(user); }, copy));
    lods.levels = std::move(job->result.levels);
}

static void kine_set_chunk_lod(KineFilamentContext *ctx, const KineBatchKey &key, KineBuiltBatch &chunk, int level) {
    if (chunk.lod == level) return;
    chunk.lod = level;
    auto &rm = ctx->engine->getRenderableManager();
    const auto renderable = rm.getInstance(chunk.entity);
    if (!renderable.isValid()) return;
    KineMesh *mesh = key.mesh;
    const size_t primitives = rm.getPrimitiveCount(renderable);
    const bool split = kine_uses_imported_materials(ctx, key);
    for (size_t p = 0; p < primitives; ++p) {
        IndexBuffer *indices = mesh->ib;
        KineLodRange range{0, mesh->indexCount};
        if (level > 0) {
            const auto &lod = mesh->lods.levels[size_t(level - 1)];
            const KineLodRange reduced = split ? lod.primitives[p] : lod.whole;
            if (reduced.count) {
                indices = mesh->lods.ib;
                range = reduced;
            } else if (split) {
                range = {mesh->primitives[p].offset, mesh->primitives[p].count};
            }
        } else if (split) {
            range = {mesh->primitives[p].offset, mesh->primitives[p].count};
        }
        rm.setGeometryAt(renderable, p, RenderableManager::PrimitiveType::TRIANGLES, mesh->vb, indices,
                range.offset, range.count);
    }
}

static void kine_set_chunk_hidden(KineFilamentContext *ctx, const KineBatchKey &key, KineBuiltBatch &chunk, bool hidden) {
    if (chunk.hidden == hidden) return;
    chunk.hidden = hidden;
    auto &rm = ctx->engine->getRenderableManager();
    const auto renderable = rm.getInstance(chunk.entity);
    if (!renderable.isValid()) return;
    uint8_t layers = kine_scene_geometry_layer(key.materialKind, key.castShadow);
    if (hidden) {
        layers = uint8_t((layers & ~(1 | KINE_REFRACTIVE_LAYER)) | ((layers & 1) ? KINE_HIDDEN_LAYER : 0) |
                ((layers & KINE_REFRACTIVE_LAYER) ? KINE_HIDDEN_REFRACTIVE_LAYER : 0));
    }
    rm.setLayerMask(renderable, 0xff, layers);
}

static float kine_largest_scale(const math::mat4f &m) {
    return std::sqrt(std::max({dot(m[0].xyz, m[0].xyz), dot(m[1].xyz, m[1].xyz), dot(m[2].xyz, m[2].xyz)}));
}

static void kine_update_visibility(KineFilamentContext *ctx) {
    ctx->cullingStats = {};
    if (!ctx->camera || !ctx->view) return;
    const auto started = std::chrono::steady_clock::now();
    auto &stats = ctx->cullingStats;
    auto &rm = ctx->engine->getRenderableManager();
    const bool overridden = ctx->cullingOcclusion || ctx->minimumPixels > 0 || ctx->automaticLod;
    const math::double3 eye = ctx->camera->getPosition();
    const Frustum frustum = ctx->camera->getFrustum();
    const math::mat4 projection = ctx->camera->getProjectionMatrix();
    const bool perspective = std::abs(projection[2][3]) > 0.5;
    const int height = ctx->viewportHeight > 0 ? ctx->viewportHeight : ctx->height;
    const double focal = projection[1][1] * height * 0.5;

    auto &volumes = ctx->occluderScratch;
    volumes.clear();
    double lowest = 0;
    bool haveLowest = false;
    for (auto &[key, batch] : ctx->builtBatches) {
        if (batch.lastUsedFrame != ctx->batchFrame || batch.detached) continue;
        const math::double3 origin{key.originX, key.originY, key.originZ};
        for (const auto &chunk : batch.chunks) {
            const auto renderable = rm.getInstance(chunk.entity);
            if (!renderable.isValid()) continue;
            const Box &box = rm.getAxisAlignedBoundingBox(renderable);
            const double bottom = origin.y + box.center.y - box.halfExtent.y;
            lowest = haveLowest ? std::min(lowest, bottom) : bottom;
            haveLowest = true;
        }
        if (!ctx->cullingOcclusion || !perspective) continue;
        for (const auto &local : batch.occluders) {
            KineOccluderVolume volume;
            volume.transform = math::mat4::translation(origin) * math::mat4(local);
            const double x = length(volume.transform[0].xyz), y = length(volume.transform[1].xyz),
                         z = length(volume.transform[2].xyz);
            const math::double3 offset = eye - volume.transform[3].xyz;
            const double area = std::abs(dot(offset, volume.transform[0].xyz)) / x * y * z +
                    std::abs(dot(offset, volume.transform[1].xyz)) / y * x * z +
                    std::abs(dot(offset, volume.transform[2].xyz)) / z * x * y;
            volume.score = area / std::max(std::pow(dot(offset, offset), 1.5), 1e-3);
            if (volume.score < 0.01) continue;
            const auto worldBox = rigidTransform(key.mesh->localBounds, math::mat4f(volume.transform));
            if (!frustum.intersects(worldBox)) continue;
            if (!kine_build_occluder(volume.transform, key.mesh->localBounds, eye, volume)) continue;
            volumes.push_back(volume);
        }
    }
    if (volumes.size() > KINE_MAX_OCCLUDERS) {
        std::nth_element(volumes.begin(), volumes.begin() + KINE_MAX_OCCLUDERS, volumes.end(),
                [](const auto &a, const auto &b) { return a.score > b.score; });
        volumes.resize(KINE_MAX_OCCLUDERS);
    }
    stats.occluders = uint32_t(volumes.size());

    auto &lights = ctx->engine->getLightManager();
    const bool shadows = ctx->view->isShadowingEnabled();
    bool sunShadows = false;
    if (shadows && !ctx->sunLight.isNull()) {
        const auto sun = lights.getInstance(ctx->sunLight);
        sunShadows = sun.isValid() && lights.isShadowCaster(sun);
    }
    std::vector<std::pair<math::double3, double>> casters;
    if (shadows) {
        auto &nodes = ctx->engine->getTransformManager();
        for (Entity entity : ctx->lights) {
            const auto light = lights.getInstance(entity);
            if (light.isValid() && lights.isShadowCaster(light))
                casters.emplace_back(nodes.getWorldTransformAccurate(nodes.getInstance(entity))[3].xyz,
                        double(lights.getFalloff(light)));
        }
    }
    const math::double3 travel = -math::double3(ctx->sunDirection);

    for (auto &[key, batch] : ctx->builtBatches) {
        if (batch.lastUsedFrame != ctx->batchFrame || batch.detached) continue;
        const bool overlay = kine_scene_geometry_layer(key.materialKind, key.castShadow) == 2;
        const bool eligible = overridden && perspective && !overlay && key.mesh->bones.empty() &&
                key.materialKind != KINE_MAT_WATER;
        const bool lodCapable = ctx->automaticLod && perspective && !overlay && ctx->lodPixelError > 0 &&
                kine_render_geometry(ctx, key.mesh, nullptr) == key.mesh && kine_mesh_supports_lod(key.mesh);
        if (lodCapable) {
            kine_request_mesh_lods(ctx, key.mesh);
            kine_receive_mesh_lods(ctx, key.mesh);
            stats.pendingLods += key.mesh->lods.job != nullptr;
        }
        const math::double3 origin{key.originX, key.originY, key.originZ};
        const double radius = length(key.mesh->localBounds.halfExtent);
        for (auto &chunk : batch.chunks) {
            const auto renderable = rm.getInstance(chunk.entity);
            if (!renderable.isValid()) continue;
            ++stats.chunks;
            const Box box = rm.getAxisAlignedBoundingBox(renderable);
            const math::double3 center = origin + math::double3(box.center), half(box.halfExtent);
            const math::double3 outside = max(abs(eye - center) - half, math::double3(0.0));
            const double distance = length(outside);
            const bool inView = frustum.intersects(Box{math::float3(center), box.halfExtent});
            bool hidden = false;
            if (eligible && ctx->minimumPixels > 0 && distance > 0 && !key.particleEffects &&
                    key.materialKind != KINE_MAT_PARTICLE && !key.shader) {
                hidden = 2.0 * radius * chunk.largestScale * focal < ctx->minimumPixels * distance;
                stats.tooSmall += hidden;
            }
            if (!hidden && eligible && inView && distance > 0 && !volumes.empty()) {
                math::double3 sweep(0.0);
                bool testable = true;
                if (key.castShadow) {
                    if (sunShadows) {
                        const double drop = center.y + half.y - lowest;
                        const double reach = travel.y < -0.01 ? std::min(drop / -travel.y, 100000.0) : 100000.0;
                        sweep = travel * std::max(reach, 0.0);
                    }
                    for (const auto &[position, falloff] : casters) {
                        const math::double3 gap = max(abs(position - center) - half, math::double3(0.0));
                        if (dot(gap, gap) < falloff * falloff) {
                            testable = false;
                            break;
                        }
                    }
                }
                hidden = testable && kine_box_hidden(volumes, center, half, sweep);
                stats.occluded += hidden;
            }
            kine_set_chunk_hidden(ctx, key, chunk, hidden);

            int level = 0;
            if (lodCapable && distance > 0) {
                const auto &levels = key.mesh->lods.levels;
                const double pixels = focal * chunk.largestScale / distance;
                for (int l = int(levels.size()); l > 0; --l) {
                    const double allowed = ctx->lodPixelError * (l > chunk.lod ? 0.8 : 1.0);
                    if (levels[size_t(l - 1)].error * pixels <= allowed) {
                        level = l;
                        break;
                    }
                }
            }
            kine_set_chunk_lod(ctx, key, chunk, level);
            if (!inView) {
                ++stats.outsideView;
                continue;
            }
            if (hidden) continue;
            const uint64_t full = uint64_t(key.mesh->indexCount / 3) * chunk.instanceCount;
            const uint64_t drawn = level ? uint64_t(key.mesh->lods.levels[size_t(level - 1)].whole.count / 3) *
                    chunk.instanceCount : full;
            stats.triangles += drawn;
            stats.trianglesSkipped += full - drawn;
            stats.reducedChunks += level > 0;
        }
    }
    stats.milliseconds = std::chrono::duration<float, std::milli>(std::chrono::steady_clock::now() - started).count();
}
