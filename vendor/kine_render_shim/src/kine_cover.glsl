    highp vec2 coverUV(highp vec3 offset) {
        highp vec2 uv = vec2(dot(offset, materialParams.coverRight), dot(offset, materialParams.coverUp)) +
                materialParams.coverShift + 0.5;
        return uvToRenderTargetUV(uv);
    }
    highp float coverDistance(highp vec3 offset) {
        highp float depth = materialParams.coverDepthRange.x +
                dot(offset, materialParams.coverDirection) * materialParams.coverDepthRange.y;
        highp float blocker = textureLod(materialParams_cover, coverUV(offset), 0.0).r;
        return blocker <= 0.0 ? 1.0e6 : (depth - blocker) / materialParams.coverDepthRange.y;
    }
