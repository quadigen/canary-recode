float kineCloudVolumeDensity(vec3 p, vec3 q, float threshold,
        float detailWeight, float inverseHeight, float noiseMip) {
    float height = abs(p.y - materialParams.slabCentre.y) * inverseHeight;
    if (height >= 1.0) return 0.0;
    vec2 curl = textureLod(materialParams_curlNoise, fract(q.xz * 0.27), noiseMip).xy * 2.0 - 1.0;
    vec3 position = q + vec3(curl.x, 0.0, curl.y) * (0.08 * detailWeight);
    vec4 shape = textureLod(materialParams_shapeNoise, fract(position), noiseMip);
    float weather = textureLod(materialParams_shapeNoise,
            fract(position * vec3(0.21, 0.10, 0.21) + vec3(0.11, 0.35, 0.17)),
            min(noiseMip + 1.0, 5.0)).r;
    float base = mix(shape.r, weather, 0.38);
    float rise = clamp((p.y - materialParams.slabCentre.y) * inverseHeight * 0.5 + 0.5, 0.0, 1.0);
    float billow = materialParams.billow;
    threshold += billow * 0.17 * rise;
    if (base <= threshold) return 0.0;
    vec4 detail = textureLod(materialParams_detailNoise,
            fract(position * 2.0 + vec3(0.05)), min(noiseMip, 4.0));
    float erosion = dot(detail.rgb, vec3(0.5, 0.3, 0.2));
    if (materialParams.billow > 0.0) {
        vec3 fine = textureLod(materialParams_detailNoise,
                fract(position * 5.3 + vec3(0.31, 0.07, 0.62)), min(noiseMip, 3.0)).rgb;
        erosion = mix(erosion, dot(fine, vec3(0.5, 0.3, 0.2)), 0.45 * materialParams.billow);
    }
    float vertical = 1.0 - smoothstep(0.84, 1.0, height);
    vertical *= mix(1.0, smoothstep(0.0, 0.10, rise), billow);
    float body = smoothstep(threshold, threshold + mix(0.18, 0.09, billow), base);
    float rough = mix(1.0, erosion, 0.16 * detailWeight);
    if (billow <= 0.0) return body * rough * vertical;
    float carved = clamp((body - (1.0 - erosion) * 0.95) / max(1.0 - (1.0 - erosion) * 0.95, 0.001), 0.0, 1.0);
    return mix(body * rough, carved, billow) * vertical;
}

float kineCloudVolumeShadow(vec3 p, vec3 q, vec3 sun, float threshold,
        float detailWeight, float inverseHeight, float noiseMip) {
    float extinction = 0.0;
    vec3 stepNoise = sun * materialParams.halfThickness *
            (0.23 / max(materialParams.noiseScale, 1.0));
    for (int step = 0; step < 2; ++step) {
        vec3 nextPosition = p + sun * materialParams.halfThickness * (0.23 * float(step + 1));
        float height = abs(nextPosition.y - materialParams.slabCentre.y) * inverseHeight;
        if (height >= 1.0) continue;
        vec3 nextNoise = fract(q + stepNoise * float(step + 1));
        vec4 shape = textureLod(materialParams_shapeNoise, nextNoise, noiseMip);
        float base = mix(shape.r, dot(shape.gba, vec3(0.5, 0.3, 0.2)), 0.15);
        extinction += smoothstep(threshold, threshold + 0.32, base) *
                (1.0 - smoothstep(0.84, 1.0, height)) * (1.0 - 0.25 * float(step));
    }
    return 1.0 - exp(-extinction * materialParams.absorption * 0.85);
}
