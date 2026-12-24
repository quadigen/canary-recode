    float fieldAt(highp vec2 p) {
        float height = textureLod(materialParams_field, p / 128.0 + materialParams.fieldOrigin, 0.0).r;
        return mix(height, materialParams.depth, smoothstep(58.0, 62.0, max(abs(p.x), abs(p.y))));
    }
