namespace {
static void kine_apply_particle_params(KineFilamentContext *ctx, MaterialInstance *mi, const KineBatchKey &key) {
    const Material *material = mi->getMaterial();
    TextureSampler baseSampler(TextureSampler::MinFilter::LINEAR, TextureSampler::MagFilter::LINEAR,
            TextureSampler::WrapMode::CLAMP_TO_EDGE);
    Texture *base = key.texture && key.texture->tex ? key.texture->tex : nullptr;
    mi->setParameter("uvScale", math::float2{key.param1, key.param2});
    mi->setParameter("uvOffset", math::float2{key.param3, key.particleUvOffsetY});
    mi->setParameter("hasTexture", base ? 1.0f : 0.0f);
    mi->setParameter("baseColorMap", base ? base : ctx->whiteTex, baseSampler);
    if (key.particleEffects) {
        mi->setCullingMode(key.mesh == ctx->particleQuadMesh ? MaterialInstance::CullingMode::NONE
                                                             : MaterialInstance::CullingMode::BACK);
        TextureSampler layerSampler(TextureSampler::MinFilter::LINEAR, TextureSampler::MagFilter::LINEAR,
                TextureSampler::WrapMode::REPEAT);
        Texture *detail = key.detailTexture && key.detailTexture->tex ? key.detailTexture->tex : nullptr;
        Texture *warp = key.warpTexture && key.warpTexture->tex ? key.warpTexture->tex : nullptr;
        mi->setParameter("hasDetail", detail ? 1.0f : 0.0f);
        mi->setParameter("hasWarp", warp ? 1.0f : 0.0f);
        mi->setParameter("detailMap", detail ? detail : ctx->whiteTex, layerSampler);
        mi->setParameter("warpMap", warp ? warp : ctx->whiteTex, layerSampler);
        if (material->hasParameter("lightInfluence")) mi->setParameter("lightInfluence", key.lightInfluence);
        if (material->hasParameter("distortion")) mi->setParameter("distortion", key.distortion);
    }
    TextureSampler depthSampler(TextureSampler::MinFilter::NEAREST, TextureSampler::MagFilter::NEAREST,
            TextureSampler::WrapMode::CLAMP_TO_EDGE);
    mi->setParameter("softness", 0.0f);
    mi->setParameter("softEye", math::float3{0.0f});
    mi->setParameter("sceneDepth", ctx->whiteTex, depthSampler);
}
}

static bool kine_water_contact_active(const KineFilamentContext *ctx) {
    if (ctx->water.foamAmount <= 0.0f) return false;
    for (const auto &[key, batch] : ctx->builtBatches)
        if (key.materialKind == KINE_MAT_WATER && !key.shader && !ctx->globalShader &&
                batch.lastUsedFrame == ctx->batchFrame && !batch.chunks.empty()) return true;
    for (const auto *batch : ctx->instanceBatches)
        if (batch->key.materialKind == KINE_MAT_WATER && !batch->key.shader && !ctx->globalShader &&
                !batch->chunks.empty()) return true;
    return false;
}

static void kine_prepare_soft_particles(KineFilamentContext *ctx, Texture *sharedDepth) {
    ctx->softParticleDepth = false;
    if (!ctx->renderWorld || !ctx->camera) return;
    Texture *depth = sharedDepth;
    const auto eye = math::float3(ctx->camera->getModelMatrix()[3].xyz);
    TextureSampler sampler(TextureSampler::MinFilter::NEAREST, TextureSampler::MagFilter::NEAREST,
            TextureSampler::WrapMode::CLAMP_TO_EDGE);
    for (auto &[key, batch] : ctx->builtBatches) {
        if (key.softness <= 0.0f || batch.lastUsedFrame != ctx->batchFrame) continue;
        if (!depth) {
            depth = kine_prepare_water_contact(ctx, ctx->waterContact);
            if (!depth) return;
            ctx->softParticleDepth = !kine_water_contact_active(ctx);
        }
        for (auto &chunk : batch.chunks) {
            if (!chunk.materialInstance) continue;
            chunk.materialInstance->setParameter("softness", key.softness);
            chunk.materialInstance->setParameter("softEye", eye);
            chunk.materialInstance->setParameter("sceneDepth", depth, sampler);
        }
    }
}

static void kine_destroy_shader_batches(KineFilamentContext *ctx, const KineFilamentShader *shader) {
    for (auto it = ctx->builtBatches.begin(); it != ctx->builtBatches.end();) {
        if (it->first.shader == shader) {
            kine_destroy_persistent_batch(ctx, it->first, it->second);
            it = ctx->builtBatches.erase(it);
        } else ++it;
    }
    std::erase_if(ctx->pendingBatches, [shader](const auto &entry) { return entry.first.shader == shader; });
}
