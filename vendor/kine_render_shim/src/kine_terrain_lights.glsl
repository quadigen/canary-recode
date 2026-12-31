float kineCookieTexel(int map, ivec2 p) {
    p = clamp(p, ivec2(0), ivec2(63));
    int index = p.y * 64 + p.x;
    int texel = index >> 2;
    return texelFetch(materialParams_kineAreaLights, ivec2(texel & 63, 64 + map * 16 + (texel >> 6)), 0)[index & 3];
}
float kineLightCookie(highp vec3 toLight) {
#if !defined(VARIANT_DEPTH) && !defined(VARIANT_HAS_SSR)
    int count = int(getMaterialGlobal3().w - 0.5);
    if (count <= 0) return 1.0;
    highp vec3 offset = mat3(getUserWorldFromWorldMatrix()) * toLight;
    highp vec3 position = getUserWorldPosition() + offset;
    vec3 d = -normalize(offset);
    for (int i = 0; i < 32; ++i) {
        if (i >= count) break;
        highp vec4 c0 = texelFetch(materialParams_kineAreaLights, ivec2(0, 32 + i), 0);
        highp vec3 gap = abs(position - c0.xyz);
        if (max(gap.x, max(gap.y, gap.z)) > c0.w) continue;
        vec4 c1 = texelFetch(materialParams_kineAreaLights, ivec2(1, 32 + i), 0);
        vec4 c2 = texelFetch(materialParams_kineAreaLights, ivec2(2, 32 + i), 0);
        vec4 c3 = texelFetch(materialParams_kineAreaLights, ivec2(3, 32 + i), 0);
        float along = dot(d, c3.xyz);
        vec2 side = vec2(dot(d, c1.xyz), dot(d, c2.xyz));
        vec2 uv;
        if (c3.w < 0.5) {
            if (along <= 0.0) return 0.0;
            uv = vec2(side.x, -side.y) / (along * c2.w) * 0.5 + 0.5;
            if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return 0.0;
        } else {
            uv = vec2(fract(atan(side.y, side.x) * 0.15915494 + 1.0), acos(clamp(along, -1.0, 1.0)) * 0.31830989);
        }
        int map = int(c1.w + 0.5);
        vec2 p = uv * 64.0 - 0.5;
        ivec2 base = ivec2(floor(p));
        vec2 f = p - vec2(base);
        int left = base.x;
        int right = base.x + 1;
        if (c3.w > 0.5) {
            left = (left + 64) & 63;
            right &= 63;
        }
        return mix(
            mix(kineCookieTexel(map, ivec2(left, base.y)), kineCookieTexel(map, ivec2(right, base.y)), f.x),
            mix(kineCookieTexel(map, ivec2(left, base.y + 1)), kineCookieTexel(map, ivec2(right, base.y + 1)), f.x), f.y);
    }
#endif
    return 1.0;
}
#define computePreExposedIntensity(value, exposure) (kineLightCookie(posToLight) * computePreExposedIntensity(value, exposure))
float kineAreaEdge(vec3 a, vec3 b, vec3 n) {
    vec3 x = cross(a, b);
    float l = length(x);
    return l > 1e-6 ? acos(clamp(dot(a, b), -0.9999, 0.9999)) * dot(x, n) / l : 0.0;
}
vec3 kineAreaLights(vec3 baseColor, float metallic, float perceptualRoughness) {
#if !defined(VARIANT_DEPTH) && !defined(VARIANT_HAS_SSR)
    int count = int(getMaterialGlobal3().y + 0.5);
    if (count <= 0) return vec3(0.0);
    highp vec3 p = getUserWorldPosition();
    mat3 userFromWorld = mat3(getUserWorldFromWorldMatrix());
    vec3 n = normalize(userFromWorld * shading_normal);
    vec3 v = normalize(userFromWorld * shading_view);
    vec3 r = normalize(userFromWorld * shading_reflected);
    float NoV = max(dot(n, v), 1e-4);
    float pr = clamp(perceptualRoughness, 0.045, 1.0);
    float a = pr * pr;
    vec3 diffuseColor = baseColor * (1.0 - metallic);
    vec3 f0 = mix(vec3(0.04), baseColor, metallic);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 32; ++i) {
        if (i >= count) break;
        highp vec4 t0 = texelFetch(materialParams_kineAreaLights, ivec2(0, i), 0);
        highp vec4 t1 = texelFetch(materialParams_kineAreaLights, ivec2(1, i), 0);
        highp vec4 t2 = texelFetch(materialParams_kineAreaLights, ivec2(2, i), 0);
        vec4 t3 = texelFetch(materialParams_kineAreaLights, ivec2(3, i), 0);
        highp vec3 c = t0.xyz - p;
        float d2 = dot(c, c);
        float fall = saturate(1.0 - (d2 * d2) / max(t0.w * t0.w * t0.w * t0.w, 1e-8));
        fall *= fall;
        vec3 ln = normalize(cross(t1.xyz, t2.xyz));
        float facing = -dot(c, ln);
        if (fall <= 0.0 || facing <= 0.0) continue;
        float cone = saturate((facing * inversesqrt(max(d2, 1e-8)) - t1.w) / max(t2.w - t1.w, 1e-4));
        cone *= cone;
        if (cone <= 0.0) continue;
        vec3 v0 = normalize(c - t1.xyz - t2.xyz);
        vec3 v1 = normalize(c + t1.xyz - t2.xyz);
        vec3 v2 = normalize(c + t1.xyz + t2.xyz);
        vec3 v3 = normalize(c - t1.xyz + t2.xyz);
        float ff = -(kineAreaEdge(v0, v1, n) + kineAreaEdge(v1, v2, n) + kineAreaEdge(v2, v3, n) + kineAreaEdge(v3, v0, n)) * 0.15915494;
        vec3 color = diffuseColor * max(ff, 0.0);
        float hx = length(t1.xyz);
        float hy = length(t2.xyz);
        vec3 ax = t1.xyz / max(hx, 1e-6);
        vec3 ay = t2.xyz / max(hy, 1e-6);
        float rn = dot(r, ln);
        float dist = sqrt(d2);
        float t = rn < -1e-4 ? min(-facing / rn, 1e4) : dist;
        vec3 local = r * t - c;
        vec3 rep = c + ax * clamp(dot(local, ax), -hx, hx) + ay * clamp(dot(local, ay), -hy, hy);
        float l2 = max(dot(rep, rep), 1e-6);
        vec3 l = rep * inversesqrt(l2);
        float NoL = saturate(dot(n, l));
        if (NoL > 0.0) {
            vec3 h = normalize(v + l);
            float NoH = saturate(dot(n, h));
            float LoH = saturate(dot(l, h));
            float ap = saturate(a + sqrt(4.0 * hx * hy * 0.31830989) / (2.0 * sqrt(l2)));
            float ap2 = ap * ap;
            float dd = NoH * NoH * (ap2 - 1.0) + 1.0;
            float D = ap2 / max(3.14159265 * dd * dd, 1e-8);
            float a2 = a * a;
            float vis = 0.5 / max(NoL * sqrt(NoV * NoV * (1.0 - a2) + a2) + NoV * sqrt(NoL * NoL * (1.0 - a2) + a2), 1e-5);
            vec3 F = f0 + (1.0 - f0) * pow(1.0 - LoH, 5.0);
            float omega = min(4.0 * hx * hy * saturate(-dot(l, ln)) / l2, 6.2831853);
            color += D * vis * F * omega * NoL;
        }
        sum += color * t3.rgb * (fall * cone);
    }
    return sum * frameUniforms.exposure;
#else
    return vec3(0.0);
#endif
}
vec3 kineProbeRotate(vec4 q, vec3 v) {
    vec3 t = 2.0 * cross(q.xyz, v);
    return v + q.w * t + cross(q.xyz, t);
}
vec3 kineLocalProbe(vec3 baseColor, float metallic, float perceptualRoughness, float occlusion) {
#if !defined(VARIANT_DEPTH) && !defined(VARIANT_HAS_SSR)
    highp vec4 g0 = getMaterialGlobal0();
    if (g0.w < 1.5 || getMaterialGlobal3().x < 0.5) return vec3(0.0);
    highp vec4 g1 = getMaterialGlobal1();
    vec4 q = getMaterialGlobal2();
    vec4 qi = vec4(-q.xyz, q.w);
    mat3 userFromWorld = mat3(getUserWorldFromWorldMatrix());
    highp vec3 local = kineProbeRotate(qi, getUserWorldPosition() - g0.xyz);
    float blend = max(g1.w, 0.05);
    vec3 inside = g1.xyz + blend - abs(local);
    float edge = min(min(inside.x, inside.y), inside.z);
    if (edge <= 0.0) return vec3(0.0);
    float weight = saturate(edge / blend);
    float pr = clamp(perceptualRoughness, 0.045, 1.0);
    float a = pr * pr;
    vec3 n = shading_normal;
    vec3 r = normalize(mix(shading_reflected, n, a * a));
    vec3 rl = kineProbeRotate(qi, userFromWorld * r);
    vec3 safe = mix(vec3(1e-5), sign(rl) * max(abs(rl), vec3(1e-5)), notEqual(rl, vec3(0.0)));
    vec3 far = (sign(safe) * g1.xyz - local) / safe;
    float t = max(min(min(far.x, far.y), far.z), 0.0);
    vec3 corrected = transpose(userFromWorld) * kineProbeRotate(q, local + rl * t);
    float lod = frameUniforms.iblRoughnessOneLevel * pr * (2.0 - pr);
    vec3 original = textureLod(sampler0_iblSpecular, r, lod).rgb;
    vec3 projected = textureLod(sampler0_iblSpecular, corrected, lod).rgb;
    float NoV = max(dot(n, shading_view), 1e-4);
    vec2 dfg = textureLod(sampler0_iblDFG, vec2(NoV, pr), 0.0).xy;
    vec3 f0 = mix(vec3(0.04), baseColor, metallic);
    vec3 E = mix(dfg.xxx, dfg.yyy, f0);
    vec3 energy = 1.0 + f0 * (1.0 / max(dfg.y, 1e-4) - 1.0);
    float ao = saturate(occlusion);
    float specularAO = saturate(pow(NoV + ao, exp2(-16.0 * a - 1.0)) - 1.0 + ao);
    return E * energy * (projected - original) * specularAO * frameUniforms.iblLuminance * weight;
#else
    return vec3(0.0);
#endif
}
