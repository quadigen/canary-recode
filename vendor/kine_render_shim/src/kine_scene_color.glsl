    vec3 sceneColor(vec2 offset) {
#if defined(VARIANT_DEPTH) || defined(VARIANT_HAS_SSR)
        return vec3(0.0);
#else
        highp vec4 view = getViewFromWorldMatrix() * vec4(getWorldPosition(), 1.0);
        highp mat4 clipFromView = getClipFromViewMatrix();
        vec2 scale = 0.5 * vec2(clipFromView[0][0], clipFromView[1][1]) / max(-view.z, 0.05);
        vec2 uv = clamp(getNormalizedPhysicalViewportCoord().xy + offset * scale, 0.001, 0.999);
        return textureLod(sampler0_ssr, vec3(uvToRenderTargetUV(uv), 0.0), 0.0).rgb;
#endif
    }
