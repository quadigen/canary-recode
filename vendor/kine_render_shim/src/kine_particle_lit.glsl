    void particleLighting(inout MaterialInputs material, vec4 color) {
        float influence = materialParams.lightInfluence;
        material.baseColor = vec4(color.rgb * color.a * influence, color.a);
        material.roughness = 1.0;
        material.metallic = 0.0;
        material.reflectance = 0.0;
        material.emissive = vec4(color.rgb * (1.0 - influence), 0.0);
    }

    vec3 surfaceShading(const MaterialInputs materialInputs, const ShadingData shadingData,
            const LightData lightData) {
        float wrap = 0.5 + 0.5 * lightData.NdotL;
        return shadingData.diffuseColor * lightData.colorIntensity.rgb *
                (lightData.colorIntensity.w * lightData.attenuation * lightData.visibility * wrap / PI);
    }
