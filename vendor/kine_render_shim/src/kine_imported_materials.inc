static constexpr uint8_t KINE_WATER_CONTACT_LAYER = 4;

static constexpr uint8_t KINE_SUN_RAYS_CASTER_LAYER = 8;






static constexpr uint8_t KINE_REFRACTIVE_LAYER = 16;

static uint8_t kine_scene_geometry_layer(int kind, bool castsShadows) {


    const bool overlay=kind==KINE_MAT_GIZMO || kind==KINE_MAT_OUTLINE ||
        kind==KINE_MAT_OUTLINE_MASK || (kind>=KINE_MAT_HIGHLIGHT_OUTLINE && kind<=KINE_MAT_HIGHLIGHT_FILL_TOP);
    if (overlay) return 2;
    if (kind == KINE_MAT_WATER || kind == KINE_MAT_GLASS || kind == KINE_MAT_PARTICLE_DISTORT ||
        kind == KINE_MAT_DISTORTION) return KINE_REFRACTIVE_LAYER;
    if (kind == KINE_MAT_FORCEFIELD ||
        kind == KINE_MAT_FADE || kind == KINE_MAT_NEON_FADE ||
        kind == KINE_MAT_PARTICLE || kind == KINE_MAT_PARTICLE_FX ||
        kind == KINE_MAT_PARTICLE_LIT) return 1;
    return 1 | KINE_WATER_CONTACT_LAYER | (castsShadows ? KINE_SUN_RAYS_CASTER_LAYER : 0);
}


static bool kine_uses_imported_materials(KineFilamentContext *ctx, const KineBatchKey &key, bool inheritGlobalShader = true) {
    return key.mesh && key.mesh->useImportedMaterials && !key.mesh->primitives.empty() && !key.mesh->materials.empty() &&
        key.materialKind == KINE_MAT_DEFAULT && !key.shader && (!inheritGlobalShader || !ctx->globalShader) &&
        (!key.texture || key.texture == key.mesh->ownedTex);
}

static size_t kine_mesh_primitive_count(KineFilamentContext *ctx, const KineBatchKey &key, bool inherit = true) {
    return kine_uses_imported_materials(ctx,key,inherit) ? key.mesh->primitives.size() : 1;
}

static void kine_bind_mesh_geometry(KineFilamentContext *ctx, RenderableManager::Builder &builder,
    const KineBatchKey &key, Material *base, MaterialInstance *primary,
    std::vector<MaterialInstance *> &extra, const math::float4 *colors, const float *uvs,
    size_t count, bool inherit = true) {
    auto *mesh = key.mesh;
    if (!kine_uses_imported_materials(ctx,key,inherit)) {
        const auto *geometry = kine_render_geometry(ctx, mesh, base);
        builder.material(0,primary).geometry(0,RenderableManager::PrimitiveType::TRIANGLES,
            geometry->vb, geometry->ib, 0, geometry->indexCount);
        return;
    }
    for (size_t i = 0; i < mesh->primitives.size(); ++i) {
        const auto &primitive = mesh->primitives[i];



        const bool foliage = ctx->foliageShader && ctx->foliageShader->material &&
            primitive.material < mesh->materials.size() &&
            mesh->materials[primitive.material].alphaCutoff > 0.0f &&
            mesh->materials[primitive.material].doubleSided;
        auto *mi = foliage ? ctx->foliageShader->material->createInstance()
                           : (i == 0 ? primary : base->createInstance());
        if (foliage || i != 0) extra.push_back(mi);
        KineBatchKey materialKey = key;
        if (foliage) {
            const auto &material = mesh->materials[primitive.material];
            static const bool debug = [] { const char *e = std::getenv("KINE_GRASS_DEBUG"); return e && *e && *e != '0'; }();
            if (debug)
                fprintf(stderr, "[Kine Foliage] imported material %u of mesh=%p uses the foliage shader\n",
                    primitive.material, (void *)mesh);
            materialKey.texture = material.texture;
            materialKey.shader = ctx->foliageShader;
            kine_apply_material_params(ctx,mi,materialKey,inherit);
            mi->setParameter("baseColorFactor",material.baseColor);
            mi->setCullingMode(MaterialInstance::CullingMode::NONE);
        } else if (primitive.material < mesh->materials.size()) {
            const auto &material = mesh->materials[primitive.material];
            materialKey.texture = material.texture;
            materialKey.param1 = material.roughness;
            materialKey.param2 = material.metallic;
            kine_apply_material_params(ctx,mi,materialKey,inherit);
            mi->setParameter("baseColorFactor",material.baseColor);
            mi->setParameter("alphaCutoff",material.alphaCutoff);
            mi->setDoubleSided(material.doubleSided);
            mi->setCullingMode(material.doubleSided ? MaterialInstance::CullingMode::NONE : MaterialInstance::CullingMode::BACK);
        } else {
            kine_apply_material_params(ctx,mi,materialKey,inherit);
        }
        kine_set_chunk_colors(mi,colors,count);

        std::vector<float> units(count,1.0f);
        kine_set_chunk_uvs(mi,units.data(),count);
        builder.material(i,mi).geometry(i,RenderableManager::PrimitiveType::TRIANGLES,mesh->vb,mesh->ib,primitive.offset,primitive.count);
    }
}

static void kine_destroy_extra_materials(KineFilamentContext *ctx, std::vector<MaterialInstance *> &extra) {
    for (auto *mi : extra) ctx->engine->destroy(mi);
    extra.clear();
}
