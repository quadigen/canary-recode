static bool kine_motion_blur_active(const KineFilamentContext *ctx) {
    return ctx->advancedEffects[22].enabled && ctx->advancedEffects[22].values[0] > 0.0f;
}

static void kine_record_instance_motion(KineFilamentContext *ctx, const KineBatchKey &key, const Box &bounds,
        KineBuiltBatch &chunk, const math::mat4f *transforms, const uint64_t *hashes, size_t count) {
    if (!kine_motion_blur_active(ctx) || key.particleEffects || kine_material_is_highlight(key.materialKind) ||
            key.materialKind == KINE_MAT_PARTICLE || key.materialKind == KINE_MAT_PARTICLE_FX ||
            key.materialKind == KINE_MAT_DISTORTION ||
            key.materialKind == KINE_MAT_WATER || key.materialKind == KINE_MAT_GIZMO ||
            kine_material_is_outline_mask(key.materialKind))
        return;
    if (chunk.instanceTransformHashes.size() != count) return;
    const math::mat4 origin = math::mat4::translation(math::double3{key.originX, key.originY, key.originZ});
    for (size_t i = 0; i < count && ctx->movingInstances.size() < 512; ++i) {
        if (chunk.instanceTransformHashes[i] == hashes[i]) continue;
        const math::mat4 previous = origin * math::mat4(chunk.instanceBuffer->getLocalTransform(i));
        const math::mat4 current = origin * math::mat4(transforms[i]);
        if (std::abs(det(current.upperLeft())) < 1e-12) continue;
        ctx->movingInstances.push_back({current, previous, bounds});
    }
}

