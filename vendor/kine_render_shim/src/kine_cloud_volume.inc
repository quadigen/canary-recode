                                                                       
                                                           
static Texture* kine_cloud_lut_create(Engine* engine, uint32_t size, bool volume, const uint8_t* generated) {
    const size_t slices = volume ? size : 1u;
    const size_t bytes = size_t(size) * size * slices * 4;
    auto* pixels = static_cast<uint8_t*>(std::malloc(bytes));
    if (!pixels) return nullptr;
    std::memcpy(pixels, generated, bytes);
    auto builder = Texture::Builder().width(size).height(size).levels(uint8_t(1u + std::log2(float(size))))
            .sampler(volume ? Texture::Sampler::SAMPLER_3D : Texture::Sampler::SAMPLER_2D)
            .format(Texture::InternalFormat::RGBA8);
    if (volume) builder.depth(size);
    Texture* texture = builder.build(*engine);
    if (!texture) {
        std::free(pixels);
        return nullptr;
    }
    const uint32_t levels = 1u + uint32_t(std::log2(float(size)));
    uint8_t* current = pixels;
    uint32_t dimension = size;
    for (uint32_t level = 0; level < levels; ++level) {
        const uint32_t nextDimension = std::max(dimension / 2, 1u);
        uint8_t* next = nullptr;
        if (level + 1 < levels) {
            const size_t nextSlices = volume ? nextDimension : 1u;
            next = static_cast<uint8_t*>(std::malloc(
                    size_t(nextDimension) * nextDimension * nextSlices * 4));
            if (!next) {
                std::free(current);
                engine->destroy(texture);
                return nullptr;
            }
            for (uint32_t z = 0; z < nextSlices; ++z)
                for (uint32_t y = 0; y < nextDimension; ++y)
                    for (uint32_t x = 0; x < nextDimension; ++x)
                        for (uint32_t channel = 0; channel < 4; ++channel) {
                            uint32_t sum = 0;
                            const uint32_t samples = volume ? 8u : 4u;
                            for (uint32_t dz = 0; dz < (volume ? 2u : 1u); ++dz)
                                for (uint32_t dy = 0; dy < 2; ++dy)
                                    for (uint32_t dx = 0; dx < 2; ++dx) {
                                        const uint32_t px = std::min(x * 2 + dx, dimension - 1);
                                        const uint32_t py = std::min(y * 2 + dy, dimension - 1);
                                        const uint32_t pz = volume ? std::min(z * 2 + dz, dimension - 1) : 0;
                                        const size_t offset = ((size_t(pz) * dimension + py) *
                                                dimension + px) * 4 + channel;
                                        sum += current[offset];
                                    }
                            next[((size_t(z) * nextDimension + y) * nextDimension + x) * 4 +
                                    channel] = uint8_t((sum + samples / 2) / samples);
                        }
        }
        const size_t currentSlices = volume ? dimension : 1u;
        const size_t currentBytes = size_t(dimension) * dimension * currentSlices * 4;
        Texture::PixelBufferDescriptor descriptor(current, currentBytes,
                Texture::Format::RGBA, Texture::Type::UBYTE,
                [](void* data, size_t, void*) { std::free(data); });
        if (volume)
            texture->setImage(*engine, level, 0, 0, 0, dimension, dimension,
                    uint32_t(currentSlices), std::move(descriptor));
        else
            texture->setImage(*engine, level, std::move(descriptor));
        current = next;
        dimension = nextDimension;
    }
    return texture;
}

static void kine_cloud_release_luts(KineFilamentContext* ctx) {
    ctx->cloudNoiseSource = 0;
    for (Texture*& texture : ctx->cloudVolumeTextures) {
        if (texture) ctx->engine->destroy(texture);
        texture = nullptr;
    }
}

static bool kine_cloud_prepare_luts(KineFilamentContext* ctx) {
    if (ctx->cloudVolumeTextures[0] && ctx->cloudVolumeTextures[1] &&
            ctx->cloudVolumeTextures[2]) return true;
    kine_cloud_release_luts(ctx);
    std::array<std::vector<uint8_t>, 3> generated;
    bool gpuGenerated = false;
#if defined(KINE_GPU_CLOUD_NOISE_AVAILABLE) && KINE_FILAMENT_USE_VULKAN && defined(__linux__)
    gpuGenerated = kine_cloud_gpu_generate(ctx, generated);
    std::fprintf(stderr, "[Kine] Cloud noise source: %s\n",
            gpuGenerated ? "Vulkan compute" : "CPU fallback");
#endif
    if (gpuGenerated && std::getenv("KINE_TRACE_CLOUD_NOISE")) {
        double average = 0.0;
        uint32_t buckets[8]{};
        for (size_t i = 0; i < generated[0].size(); i += 4) {
            const uint8_t value = generated[0][i];
            ++buckets[std::min(size_t(value / 32), size_t(7))];
            average += value;
        }
        average /= double(generated[0].size() / 4);
        std::fprintf(stderr, "[Kine] Wicked shape noise mean %.2f distribution",
                average);
        for (auto bucket : buckets)
            std::fprintf(stderr, " %u", bucket);
        std::fprintf(stderr, "\n");
    }
    if (gpuGenerated && std::getenv("KINE_VERIFY_CLOUD_NOISE")) {
                                                           
        std::array<std::vector<uint8_t>, 3> cpu;
        kine_cloud_cpu::generate(cpu);
        for (size_t t = 0; t < 3; ++t) {
            double total = 0.0;
            size_t far = 0;
            for (size_t i = 0; i < cpu[t].size(); ++i) {
                const int delta = std::abs(int(cpu[t][i]) - int(generated[t][i]));
                total += delta;
                far += delta > 8;
            }
            std::fprintf(stderr, "[Kine] Cloud noise %zu: CPU vs GPU mean |delta| %.3f, %zu of %zu bytes off by more than 8\n",
                    t, total / double(cpu[t].size()), far, cpu[t].size());
        }
    }
                                                                           
    if (!gpuGenerated) kine_cloud_cpu::generate(generated);
    ctx->cloudNoiseSource = gpuGenerated ? 1 : 0;
    ctx->cloudVolumeTextures[0] = kine_cloud_lut_create(ctx->engine, 64, true, generated[0].data());
    ctx->cloudVolumeTextures[1] = kine_cloud_lut_create(ctx->engine, 32, true, generated[1].data());
    ctx->cloudVolumeTextures[2] = kine_cloud_lut_create(ctx->engine, 128, false, generated[2].data());
    if (!ctx->cloudVolumeTextures[0] || !ctx->cloudVolumeTextures[1] ||
            !ctx->cloudVolumeTextures[2]) {
        kine_cloud_release_luts(ctx);
        return false;
    }
    return true;
}

static void kine_cloud_bind_luts(KineFilamentContext* ctx, MaterialInstance* instance) {
    TextureSampler sampler(TextureSampler::MinFilter::LINEAR_MIPMAP_LINEAR, TextureSampler::MagFilter::LINEAR,
            TextureSampler::WrapMode::REPEAT);
    instance->setParameter("shapeNoise", ctx->cloudVolumeTextures[0], sampler);
    instance->setParameter("detailNoise", ctx->cloudVolumeTextures[1], sampler);
    instance->setParameter("curlNoise", ctx->cloudVolumeTextures[2], sampler);
}
