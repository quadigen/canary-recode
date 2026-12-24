    highp float particleViewDistance(highp float depth) {
        highp vec4 view = getViewFromClipMatrix() * vec4(getNormalizedViewportCoord().xy * 2.0 - 1.0, depth, 1.0);
        return -view.z / view.w;
    }

    float particleSoftFade() {
        if (materialParams.softness <= 0.0) return 1.0;
        highp vec3 eye = (getUserWorldFromWorldMatrix() * vec4(getWorldCameraPosition(), 1.0)).xyz;
        if (distance(eye, materialParams.softEye) > 0.25) return 1.0;
        highp float depth = textureLod(materialParams_sceneDepth,
                uvToRenderTargetUV(getNormalizedViewportCoord().xy), 0.0).r;
        if (depth <= 0.0) return 1.0;
        return clamp((particleViewDistance(depth) - particleViewDistance(gl_FragCoord.z)) /
                materialParams.softness, 0.0, 1.0);
    }
