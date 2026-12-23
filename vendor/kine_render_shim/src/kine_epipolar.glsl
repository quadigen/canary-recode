    float epipolarAverage(vec3 ray, float distance) {
        float steps = float(materialParams.epipolarSteps);
        float extinction = materialParams.epipolarDensity;
        float lit = 0.0, total = 0.0, before = 1.0;
        for (int i = 0; i < 128; ++i) {
            if (i >= materialParams.epipolarSteps) break;
            float middle = (float(i) + 0.5) / steps, end = float(i + 1) / steps;
            float after = exp(-extinction * distance * mix(end, end * end, 0.5));
            vec3 offset = ray * (distance * mix(middle, middle * middle, 0.5));
            vec2 map = vec2(dot(offset, materialParams.sunRight), dot(offset, materialParams.sunUp));
            float visibility = max(abs(map.x), abs(map.y)) > 0.5 ? 1.0 : sunVisibility(offset);
            lit += (before - after) * visibility;
            total += before - after;
            before = after;
        }
        return lit / max(total, 1e-6);
    }
