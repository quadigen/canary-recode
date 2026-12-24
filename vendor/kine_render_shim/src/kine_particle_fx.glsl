    vec2 rotateUv(vec2 uv, float angle) {
        float s = sin(angle);
        float c = cos(angle);
        return vec2(c * uv.x - s * uv.y, s * uv.x + c * uv.y);
    }

    vec2 particleWarpField(int instance, vec2 uv) {
        if (materialParams.hasWarp <= 0.5) return vec2(0.0);
        vec4 warpParams = materialParams.instanceWarp[instance];
        vec4 warpMotion = materialParams.instanceWarpMotion[instance];
        vec2 warpScale = vec2(
            max(warpMotion.x, 0.0001) * max(0.001, 1.0 - warpMotion.y),
            max(warpMotion.x, 0.0001) * max(0.001, 1.0 + warpMotion.y)
        );
        vec2 warpUv = rotateUv((uv - 0.5) * warpScale, warpParams.x) + 0.5 + warpParams.zw;
        return texture(materialParams_warpMap, warpUv).rg - 0.5;
    }

    vec4 particleSurface(int instance, vec2 frameUv, vec4 color) {
        vec2 uv = frameUv * materialParams.uvScale + materialParams.uvOffset;
        vec4 detailParams = materialParams.instanceDetail[instance];
        vec4 detailMotion = materialParams.instanceDetailMotion[instance];
        vec4 warpParams = materialParams.instanceWarp[instance];
        vec4 warpMotion = materialParams.instanceWarpMotion[instance];
        vec2 warpVector = particleWarpField(instance, uv) * 0.2;

        vec2 baseUv = uv + warpVector * warpParams.y;
        vec4 baseColor = vec4(1.0);
        if (materialParams.hasTexture > 0.5) {
            baseColor = texture(materialParams_baseColorMap, baseUv);
        }

        float erosion = clamp(detailParams.w, 0.0, 1.0);
        float erosionEdge = max(fwidth(baseColor.a) * 1.5, 0.003);
        float erosionMask = 1.0;
        if (erosion > 0.0001) {
            erosionMask = smoothstep(erosion - erosionEdge, erosion + erosionEdge, baseColor.a);
        }
        float erosionFinish = 1.0 - smoothstep(0.95, 1.0, erosion);
        float particleAlpha = baseColor.a * erosionMask * erosionFinish;

        if (materialParams.hasDetail > 0.5) {
            vec2 detailScale = vec2(
                max(detailParams.x, 0.0001) * max(0.001, 1.0 - detailParams.y),
                max(detailParams.x, 0.0001) * max(0.001, 1.0 + detailParams.y)
            );
            vec2 detailUv = rotateUv((uv - 0.5) * detailScale, detailParams.z) + 0.5 + detailMotion.xy;
            detailUv += warpVector * warpMotion.z;
            vec4 detailColor = texture(materialParams_detailMap, detailUv);
            baseColor.rgb = mix(baseColor.rgb, detailColor.rgb, detailColor.a * baseColor.a);
        }

        color.rgb *= baseColor.rgb;
        color.a *= particleAlpha;
        return color;
    }
