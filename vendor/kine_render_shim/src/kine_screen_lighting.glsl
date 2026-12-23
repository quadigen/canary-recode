    vec2 uvToNdc(vec2 uv) { return uvToRenderTargetUV(uv) * 2.0 - 1.0; }
    vec2 ndcToUv(vec2 ndc) { return uvToRenderTargetUV(ndc * 0.5 + 0.5); }
    vec3 viewPosition(vec2 uv) {
        float z = materialParams.nearPlane / max(texture(materialParams_depthTexture, uv).r, 0.000001);
        return vec3(uvToNdc(uv) / materialParams.focal, -1.0) * z;
    }
    vec3 surfaceNormal(vec2 uv, vec3 p) {
        vec2 t = materialParams.texel;
        vec3 a = viewPosition(uv + vec2(t.x,0.0)) - p;
        vec3 b = p - viewPosition(uv - vec2(t.x,0.0));
        vec3 c = viewPosition(uv + vec2(0.0,t.y)) - p;
        vec3 d = p - viewPosition(uv - vec2(0.0,t.y));
        vec3 n = normalize(cross(dot(a,a) < dot(b,b) ? a : b, dot(c,c) < dot(d,d) ? c : d));
        return dot(n,-p) < 0.0 ? -n : n;
    }
    float fogHash(vec3 p) {
        p = fract(p * 0.1031);
        p += dot(p, p.yzx + 33.33);
        return fract((p.x + p.y) * p.z);
    }
    float fogNoiseAt(vec3 p) {
        vec3 i=floor(p), f=fract(p);
        f=f*f*(3.0-2.0*f);
        return mix(mix(mix(fogHash(i),fogHash(i+vec3(1,0,0)),f.x),
                       mix(fogHash(i+vec3(0,1,0)),fogHash(i+vec3(1,1,0)),f.x),f.y),
                   mix(mix(fogHash(i+vec3(0,0,1)),fogHash(i+vec3(1,0,1)),f.x),
                       mix(fogHash(i+vec3(0,1,1)),fogHash(i+vec3(1,1,1)),f.x),f.y),f.z);
    }
    vec3 viewToWorldDirection(vec3 d) {
        return materialParams.cameraRight * d.x + materialParams.cameraUp * d.y
            - materialParams.cameraForward * d.z;
    }
    float sunAir(vec3 viewPoint) {
        vec3 ray = viewToWorldDirection(normalize(viewPoint));
        float distance = min(length(viewPoint), materialParams.rayDistance);
        float stepLength = distance / float(materialParams.raySteps);
        float integrated = 0.0;
        for (int i=0; i<48; ++i) {
            if (i >= materialParams.raySteps) break;
            vec3 offset = ray * (float(i) + 0.5) * stepLength;
            float visibility = sunVisibility(offset);
            if (visibility <= 0.0) continue;
            float density = 1.0;
            if (materialParams.dustAmount > 0.0) {
                vec3 world = materialParams.cameraPosition + offset;
                float noise = fogNoiseAt(world * 0.65 + vec3(0.06, 0.035, 0.02) * materialParams.effectTime);
                density = mix(1.0, 0.42 + 1.16 * noise, materialParams.dustAmount);
            }
            integrated += visibility * density * stepLength;
        }
        return 1.0 - exp(-integrated * 0.035);
    }
    vec4 screenLighting(vec2 uv, vec3 p) {
        vec3 bounce = vec3(0.0);
        if (materialParams.intensity > 0.0 && -p.z < materialParams.maxDistance &&
                texture(materialParams_depthTexture, uv).r > 0.00001) {
            vec3 normal = surfaceNormal(uv,p);
            vec2 projectedRadius = materialParams.radius * materialParams.focal / max(-p.z,0.1) * 0.5;
            for (int i=0;i<64;i++) {
                if (i >= materialParams.sampleCount) break;
                float a = float(i) * 2.39996323;
                float r = sqrt((float(i)+0.5)/float(materialParams.sampleCount));
                vec2 qUV = uv + vec2(cos(a),sin(a)) * projectedRadius * r;
                if (any(lessThan(qUV,materialParams.texel*2.0)) || any(greaterThan(qUV,vec2(1.0)-materialParams.texel*2.0))) continue;
                vec3 q = viewPosition(qUV), delta = q-p;
                float distance2 = dot(delta,delta);
                if (distance2 > materialParams.radius*materialParams.radius || distance2 < materialParams.bias*materialParams.bias) continue;
                vec3 direction = normalize(delta);
                float receiver = max(dot(normal,direction),0.0);
                if (receiver <= 0.0) continue;
                vec3 sourceNormal = surfaceNormal(qUV,q);
                float form = receiver * max(dot(sourceNormal,-direction),0.0);
                if (form < 0.001) continue;
                float visibility = 1.0;
                for (int j=1;j<=6;j++) {
                    if (j > materialParams.giVisibilitySteps) break;
                    float t = float(j) / float(materialParams.giVisibilitySteps + 1);
                    vec3 ray = mix(p,q,t);
                    vec2 rayUV = ndcToUv(ray.xy / max(-ray.z,0.001) * materialParams.focal);
                    float sceneZ = -viewPosition(rayUV).z;
                    if (sceneZ + materialParams.bias < -ray.z) { visibility = 0.0; break; }
                }
                if (visibility == 0.0) continue;
                float falloff = 1.0-sqrt(distance2)/materialParams.radius;
                vec3 sourceRadiance = texture(materialParams_inputTexture, qUV).rgb;
                float luminance = dot(sourceRadiance, vec3(0.2126, 0.7152, 0.0722));
                sourceRadiance = mix(vec3(luminance), sourceRadiance,
                        materialParams.giColorBleeding);
                bounce += max(sourceRadiance, vec3(0.0)) * form * falloff * visibility;
            }
            bounce *= 6.2831853 * materialParams.intensity / float(materialParams.sampleCount);
        }
        return vec4(bounce, materialParams.rayIntensity > 0.0 ? sunAir(p) : 0.0);
    }
