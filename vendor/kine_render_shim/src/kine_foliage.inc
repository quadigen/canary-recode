














static constexpr const char *KINE_FOLIAGE_MATERIAL_SOURCE = R"KINE_FOLIAGE_MAT(
material {
    name : "kine_foliage",
    shadingModel : subsurface,
    blending : masked,
    maskThreshold : 0.5,
    doubleSided : false,
    culling : none,
    instanced : true,
    flipUV : false,
    requires : [uv0, color],
    parameters : [
        { type : float4[64], name : instanceColors },
        { type : float4, name : baseColorFactor },
        { type : float, name : windStrength },
        { type : float2, name : windDirection },
        { type : float, name : hasTexture },
        { type : float, name : translucency },
        { type : sampler2d, name : baseColorMap }
    ]
}

vertex {
    void materialVertex(inout MaterialVertexInputs material) {
        mat4 model = getWorldFromModelMatrix();
        highp vec3 origin = model[3].xyz;
        highp vec3 up = normalize(model[1].xyz);
        highp float height = max(dot(material.worldPosition.xyz - origin, up), 0.0);
        highp vec3 userOrigin = (getUserWorldFromWorldMatrix() * vec4(origin, 1.0)).xyz;
        highp vec3 userPosition = (getUserWorldFromWorldMatrix() * vec4(material.worldPosition.xyz, 1.0)).xyz;
        highp float t = getUserTime().x;
        highp vec2 dir = normalize(materialParams.windDirection + vec2(0.0001, 0.0));
        highp float phase = dot(userOrigin.xz, vec2(0.13, 0.21));
        highp float wind = materialParams.windStrength;
        // Whole-plant sway: slow main bend plus a faster secondary wobble.
        highp float sway = (0.35 + 0.6 * sin(t * 0.9 + phase) + 0.25 * sin(t * 1.7 + phase * 1.3)) * wind;
        material.worldPosition.xz += dir * (sway * 0.022 * pow(height, 1.5));
        // Leaf flutter along the leaf normal, stronger higher up the plant.
        highp float flutter = sin(t * 6.3 + dot(userPosition, vec3(2.1, 1.7, 2.9))) +
                              0.5 * sin(t * 10.1 + dot(userPosition, vec3(-3.3, 2.3, 1.1)));
        material.worldPosition.xyz += normalize(material.worldNormal) *
            (flutter * 0.05 * wind * clamp(height * 0.3, 0.0, 1.0));
    }
}

fragment {
    void material(inout MaterialInputs material) {
        prepareMaterial(material);
        vec4 texel = materialParams.hasTexture > 0.5
            ? texture(materialParams_baseColorMap, getUV0()) : vec4(1.0);
        vec4 tint = materialParams.instanceColors[getInstanceIndex()] * materialParams.baseColorFactor * getColor();
        vec3 color = texel.rgb * tint.rgb;
        material.baseColor = vec4(color, texel.a * tint.a);
        material.roughness = 0.78;
        material.metallic = 0.0;
        material.reflectance = 0.2;
        // Transmitted light is warmer and more saturated than reflected light.
        material.subsurfaceColor = clamp(color * vec3(1.3, 1.6, 0.7), 0.0, 1.0) * materialParams.translucency;
        material.thickness = 0.45;
        material.subsurfacePower = 5.0;
    }
}
)KINE_FOLIAGE_MAT";

static void kine_foliage_apply_uniforms(KineFilamentContext *ctx) {
    if (!ctx || !ctx->foliageShader) return;
    auto &u = ctx->foliageShader->uniforms;
    u["windStrength"] = {ctx->grassWind};
    u["windDirection"] = {ctx->grassWindDirection.x, ctx->grassWindDirection.y};
    u["translucency"] = {0.55f};
    u["baseColorFactor"] = {1.0f, 1.0f, 1.0f, 1.0f};
    ctx->foliageShader->boundsPadding = 0.5f + ctx->grassWind * 2.0f;
}
