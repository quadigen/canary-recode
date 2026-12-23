    float sunVisibility(vec3 offset) {
        vec2 uv = vec2(dot(offset, materialParams.sunRight), dot(offset, materialParams.sunUp)) + 0.5;
        float depth = materialParams.sunDepthRange.x
            + dot(offset, materialParams.sunDirection) * materialParams.sunDepthRange.y;
        float blocker = texture(materialParams_sunOcclusion, uvToRenderTargetUV(uv)).r;
        float margin = (depth - blocker) / materialParams.sunDepthRange.y;
        return smoothstep(-0.12, 0.06, margin);
    }
