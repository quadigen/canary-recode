package classes

import kineffi "../bindings"
import vm "../vm"
import "core:fmt"
import "core:strings"

PARTICLE_SHADER_SOFT :: #load("../../../vendor/kine_render_shim/src/kine_particle_soft.glsl", string)
PARTICLE_SHADER_SURFACE :: #load("../../../vendor/kine_render_shim/src/kine_particle_fx.glsl", string)
PARTICLE_SHADER_LIT :: #load("../../../vendor/kine_render_shim/src/kine_particle_lit.glsl", string)
PARTICLE_SHADER_SCENE :: #load("../../../vendor/kine_render_shim/src/kine_scene_color.glsl", string)

PARTICLE_SHADER_AVAILABLE :: ODIN_OS != .JS && !#config(KINE_ANDROID, false)
PARTICLE_SHADER_2D_AVAILABLE :: !#config(KINE_ANDROID, false)
PARTICLE_SHADER_UNAVAILABLE :: "Particle shaders aren't available on this platform, so the standard look is used"

PARTICLE_SHADER_PARAMETERS :: `        { type : float4[64], name : instanceColors },
        { type : float4[64], name : instanceDetail },
        { type : float4[64], name : instanceDetailMotion },
        { type : float4[64], name : instanceWarp },
        { type : float4[64], name : instanceWarpMotion },
        { type : float, name : hasTexture },
        { type : float, name : hasDetail },
        { type : float, name : hasWarp },
        { type : sampler2d, name : baseColorMap },
        { type : sampler2d, name : detailMap },
        { type : sampler2d, name : warpMap },
        { type : float2, name : uvScale },
        { type : float2, name : uvOffset },
        { type : float, name : lightInfluence },
        { type : float, name : distortion },
        { type : float, name : softness },
        { type : float3, name : softEye, precision : high },
        { type : sampler2d, name : sceneDepth, precision : high }`

PARTICLE_SHADER_RESERVED := [?]string {
	"instanceColors",
	"instanceDetail",
	"instanceDetailMotion",
	"instanceWarp",
	"instanceWarpMotion",
	"hasTexture",
	"hasDetail",
	"hasWarp",
	"baseColorMap",
	"detailMap",
	"warpMap",
	"uvScale",
	"uvOffset",
	"lightInfluence",
	"distortion",
	"softness",
	"softEye",
	"sceneDepth",
	"uv",
	"color",
	"age",
	"lifetime",
	"seed",
	"time",
	"p",
	"particle",
	"particleColor",
	"sampleTexture",
	"sceneColor",
	"material",
	"kineSource",
	"kineColor",
	"kineState",
	"kineHalfSize",
	"kineTextured",
	"kineTexture",
}

PARTICLE_SHADER_API :: `
    struct Particle {
        vec2 uv;
        vec4 color;
        float age;
        float lifetime;
        float seed;
        highp float time;
    };

    vec4 sampleTexture(vec2 uv) {
        if (materialParams.hasTexture <= 0.5) return vec4(1.0);
        return texture(materialParams_baseColorMap,
                clamp(uv, 0.0, 1.0) * materialParams.uvScale + materialParams.uvOffset);
    }

    vec4 particleColor(Particle p) {
        return particleSurface(getInstanceIndex(), p.uv, p.color);
    }
`

PARTICLE_SHADER_MAIN :: `
    void material(inout MaterialInputs material) {
        prepareMaterial(material);
        int instance = getInstanceIndex();
        Particle state;
        state.uv = getUV0();
        state.color = materialParams.instanceColors[instance];
        state.age = materialParams.instanceDetailMotion[instance].z;
        state.lifetime = materialParams.instanceDetailMotion[instance].w;
        state.seed = materialParams.instanceWarpMotion[instance].w;
        state.time = getUserTime().x;
        vec4 result = particle(state);
        result.a = clamp(result.a, 0.0, 1.0) * particleSoftFade();
`

PARTICLE_SHADER_2D_HEAD :: `uniform shader kineTexture;
uniform float4 kineSource;
uniform float4 kineColor;
uniform float4 kineState;
uniform float kineHalfSize;
uniform float kineTextured;
struct Particle { vec2 uv; vec4 color; float age; float lifetime; float seed; float time; };
vec4 sampleTexture(vec2 uv) {
    if (kineTextured < 0.5) { return vec4(1.0); }
    vec2 inset = min(vec2(0.5), kineSource.zw * 0.5);
    vec4 value = kineTexture.eval(kineSource.xy + clamp(uv * kineSource.zw, inset, kineSource.zw - inset));
    return value.a > 0.0 ? vec4(value.rgb / value.a, value.a) : vec4(0.0);
}
vec4 particleColor(Particle p) { return sampleTexture(p.uv) * p.color; }
`

PARTICLE_SHADER_2D_MAIN :: `
vec4 main(vec2 position) {
    Particle state;
    state.uv = position / (2.0 * kineHalfSize) + 0.5;
    state.color = kineColor;
    state.age = kineState.x;
    state.lifetime = kineState.y;
    state.seed = kineState.z;
    state.time = kineState.w;
    vec4 result = particle(state);
    float alpha = clamp(result.a, 0.0, 1.0);
    return vec4(clamp(result.rgb, 0.0, 1.0) * alpha, alpha);
}
`

particle_shader_name_reserved :: proc(name: string) -> bool {
	for reserved in PARTICLE_SHADER_RESERVED {
		if reserved == name {return true}
	}
	return strings.has_prefix(name, "kine")
}

particle_shader_strip_comments :: proc(source: string, allocator := context.allocator) -> string {
	out := make([]u8, len(source), allocator)
	copy(out, source)
	i := 0
	for i + 1 < len(out) {
		if out[i] != '/' || (out[i + 1] != '/' && out[i + 1] != '*') {
			i += 1
			continue
		}
		block := out[i + 1] == '*'
		first := i
		for i < len(out) {
			if !block && out[i] == '\n' {break}
			if block && i >= first + 2 && out[i] == '*' && i + 1 < len(out) && out[i + 1] == '/' {
				out[i] = ' '
				out[i + 1] = ' '
				i += 2
				break
			}
			if out[i] != '\n' {out[i] = ' '}
			i += 1
		}
	}
	return string(out)
}

particle_shader_word :: proc(source: string, word: string, from: int) -> int {
	identifier :: proc(c: u8) -> bool {
		return c == '_' || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
	}
	at := from
	for at < len(source) {
		found := strings.index(source[at:], word)
		if found < 0 {return -1}
		start := at + found
		end := start + len(word)
		if (start == 0 || !identifier(source[start - 1])) &&
		   (end >= len(source) || !identifier(source[end])) {return start}
		at = end
	}
	return -1
}

Particle_Shader_Uniform :: struct {
	name, type: string,
}

particle_shader_split_uniforms :: proc(
	source: string,
	uniforms: ^[dynamic]Particle_Shader_Uniform,
) -> (
	body: string,
	problem: string,
) {
	out := transmute([]u8)strings.clone(source, context.temp_allocator)
	at := 0
	for {
		start := particle_shader_word(source, "uniform", at)
		if start < 0 {break}
		length := strings.index_byte(source[start:], ';')
		if length < 0 {return "", "A uniform line is missing its semicolon"}
		end := start + length
		declaration, _ := strings.replace_all(source[start + 7:end], ",", " ", context.temp_allocator)
		fields := strings.fields(declaration, context.temp_allocator)
		if len(fields) < 2 {return "", "A uniform needs a type and a name"}
		type: string
		switch fields[0] {
		case "float":
			type = "float"
		case "vec2", "float2":
			type = "float2"
		case "vec3", "float3":
			type = "float3"
		case "vec4", "float4":
			type = "float4"
		case:
			return "", fmt.tprintf("Uniform type %s isn't supported. Use float, vec2, vec3 or vec4", fields[0])
		}
		for name in fields[1:] {
			if particle_shader_name_reserved(name) {
				return "", fmt.tprintf("Uniform name %s is used by the engine. Choose another name", name)
			}
			append(uniforms, Particle_Shader_Uniform{name, type})
		}
		for &c in out[start:end + 1] {if c != '\n' {c = ' '}}
		at = end + 1
	}
	return string(out), ""
}

Particle_Shader_Source :: proc(
	source: string,
	lit: bool,
) -> (
	generated: string,
	uses_scene: bool,
	problem: string,
) {
	clean := particle_shader_strip_comments(source, context.temp_allocator)
	uniforms := make([dynamic]Particle_Shader_Uniform, context.temp_allocator)
	body: string
	body, problem = particle_shader_split_uniforms(clean, &uniforms)
	if problem != "" {return "", false, problem}
	if particle_shader_word(body, "particle", 0) < 0 {
		return "", false, "Shader needs a function: vec4 particle(Particle p)"
	}
	uses_scene = particle_shader_word(body, "sceneColor", 0) >= 0
	b := strings.builder_make()
	fmt.sbprintf(
		&b,
		"material {{\n    name : \"ParticleShader\",\n    shadingModel : %s,\n",
		lit ? "lit" : "unlit",
	)
	if lit {strings.write_string(&b, "    customSurfaceShading : true,\n")}
	if uses_scene {
		strings.write_string(&b, "    refractionMode : screenspace,\n    refractionType : solid,\n")
	}
	strings.write_string(
		&b,
		"    blending : transparent,\n    depthWrite : false,\n    doubleSided : true,\n    instanced : true,\n    requires : [ uv0 ],\n    parameters : [\n",
	)
	strings.write_string(&b, PARTICLE_SHADER_PARAMETERS)
	for uniform in uniforms {
		fmt.sbprintf(&b, ",\n        {{ type : %s, name : %s }}", uniform.type, uniform.name)
	}
	strings.write_string(&b, "\n    ]\n}\n")
	if lit {
		strings.write_string(
			&b,
			`vertex {
    void materialVertex(inout MaterialVertexInputs material) {
        material.worldNormal = normalize(material.worldNormal * 0.35 + vec3(0.0, 0.5, 0.0) +
                frameUniforms.lightDirection);
    }
}
`,
		)
	}
	strings.write_string(&b, "fragment {\n")
	strings.write_string(&b, PARTICLE_SHADER_SOFT)
	strings.write_string(&b, PARTICLE_SHADER_SURFACE)
	if uses_scene {strings.write_string(&b, PARTICLE_SHADER_SCENE)}
	if lit {strings.write_string(&b, PARTICLE_SHADER_LIT)}
	strings.write_string(&b, PARTICLE_SHADER_API)
	for uniform in uniforms {
		fmt.sbprintf(&b, "#define %s materialParams.%s\n", uniform.name, uniform.name)
	}
	strings.write_string(&b, body)
	strings.write_string(&b, "\n")
	for uniform in uniforms {fmt.sbprintf(&b, "#undef %s\n", uniform.name)}
	strings.write_string(&b, PARTICLE_SHADER_MAIN)
	strings.write_string(
		&b,
		lit \
		? "        particleLighting(material, result);\n    }\n}\n" \
		: "        material.baseColor = vec4(result.rgb * result.a, result.a);\n    }\n}\n",
	)
	return strings.to_string(b), uses_scene, ""
}

particle_shader_set :: proc(L: ^vm.State, shader: ^Runtime_Shader, index: int) -> bool {
	source := vm.ArgString(L, index)
	if source == shader.source {return false}
	if strings.contains(source, "\x00") {
		_ = vm.RaiseError(L, "Shader cannot contain NUL bytes")
		return false
	}
	Runtime_Shader_Set_Source(shader, source)
	return true
}

particle_shader_namecall :: proc(
	L: ^vm.State,
	shader: ^Runtime_Shader,
	method: string,
) -> (
	i32,
	bool,
) {
	if method == "SetUniform" {
		name := vm.ArgString(L, 2)
		if strings.contains(name, "\x00") || particle_shader_name_reserved(name) {
			return vm.RaiseError(L, "Invalid or reserved particle shader uniform name"), true
		}
	}
	return Runtime_Shader_Namecall(L, shader, method)
}

particle_emitter_update_shader :: proc(
	emitter: ^ParticleEmitter,
	renderer: ^Renderer_Object,
	instances: []^Object,
) {
	shader := &emitter.shader
	if shader.source == "" && shader.filament_shader == nil {return}
	when !PARTICLE_SHADER_AVAILABLE {
		if shader.dirty {
			shader.dirty = false
			shader.source_failed = true
			Runtime_Shader_Error(shader, PARTICLE_SHADER_UNAVAILABLE)
		}
	} else {
		lit := emitter.light_influence > 0
		if shader.source != "" && emitter.shader_lit != lit && !shader.dirty {
			shader.dirty = true
			shader.source_failed = false
		}
		if !shader.dirty {
			Runtime_Shader_Prepare(shader, renderer.Filament)
			return
		}
		emitter.shader_lit = lit
		if shader.source == "" {
			Runtime_Shader_Prepare(shader, renderer.Filament)
			return
		}
		generated, uses_scene, problem := Particle_Shader_Source(shader.source, lit)
		defer delete(generated)
		if problem != "" {
			runtime_shader_release_compile(shader)
			shader.dirty = false
			shader.source_failed = true
			Runtime_Shader_Error(shader, problem)
			return
		}
		for object in instances {
			if object == nil || object.destroyed || object == &emitter.object {continue}
			other := cast(^ParticleEmitter)object
			if other.shader.source != shader.source ||
			   other.shader_lit != lit ||
			   other.shader.dirty ||
			   other.shader.source_failed {continue}
			if other.shader.compile_job != nil {
				Runtime_Shader_Prepare(&other.shader, renderer.Filament)
				if other.shader.compile_job != nil {return}
			}
			if other.shader.filament_shader == nil {continue}
			shared := kineffi.Kine_Filament_Shader_Share(other.shader.filament_shader)
			if shared == nil {continue}
			runtime_shader_release_compile(shader)
			if shader.filament_shader != nil {
				kineffi.Kine_Filament_Shader_Destroy(shader.filament_shader)
			}
			shader.filament_shader = shared
			emitter.shader_scene = uses_scene
			shader.dirty = false
			shader.source_failed = false
			shader.uniforms_dirty = true
			shader.revision += 1
			Runtime_Shader_Error(shader, "")
			Runtime_Shader_Prepare(shader, renderer.Filament)
			return
		}
		emitter.shader_scene = uses_scene
		Runtime_Shader_Prepare(shader, renderer.Filament, generated)
	}
}

particle_emitter2d_update_shader :: proc(emitter: ^ParticleEmitter2D) -> bool {
	shader := &emitter.shader
	if shader.source == "" && emitter.compiled_shader == nil {return false}
	when !PARTICLE_SHADER_2D_AVAILABLE {
		if shader.dirty {
			shader.dirty = false
			Runtime_Shader_Error(shader, PARTICLE_SHADER_UNAVAILABLE)
		}
		return false
	} else {
		if shader.dirty {
			shader.dirty = false
			shader.uniforms_dirty = true
			Runtime_Shader_Error(shader, "")
			if shader.source == "" {
				kineffi.Kine_Skia_RuntimeShader_Destroy(emitter.compiled_shader)
				emitter.compiled_shader = nil
				return false
			}
			clean := particle_shader_strip_comments(shader.source, context.temp_allocator)
			uniforms := make([dynamic]Particle_Shader_Uniform, context.temp_allocator)
			body, problem := particle_shader_split_uniforms(clean, &uniforms)
			if problem == "" && particle_shader_word(body, "particle", 0) < 0 {
				problem = "Shader needs a function: vec4 particle(Particle p)"
			}
			if problem == "" && particle_shader_word(body, "sceneColor", 0) >= 0 {
				problem = "sceneColor is only available in ParticleEmitter.Shader"
			}
			if problem != "" {
				Runtime_Shader_Error(shader, problem)
			} else {
				source := strings.concatenate(
					{PARTICLE_SHADER_2D_HEAD, clean, PARTICLE_SHADER_2D_MAIN, "\x00"},
				)
				defer delete(source)
				compiled := kineffi.Kine_Skia_RuntimeShader_Create(cstring(raw_data(source)))
				if compiled == nil {
					Runtime_Shader_Error(
						shader,
						string(kineffi.Kine_Skia_RuntimeShader_GetLastError()),
					)
				} else {
					if emitter.compiled_shader != nil {
						kineffi.Kine_Skia_RuntimeShader_Destroy(emitter.compiled_shader)
					}
					emitter.compiled_shader = compiled
				}
			}
		}
		if emitter.compiled_shader == nil {return false}
		if shader.uniforms_dirty {
			shader.uniforms_dirty = false
			for &uniform in shader.uniforms {
				name := strings.clone_to_cstring(uniform.name, context.temp_allocator)
				if !kineffi.Kine_Skia_RuntimeShader_SetUniform(
					emitter.compiled_shader,
					name,
					&uniform.values[0],
					uniform.count,
				) {
					Runtime_Shader_Error(
						shader,
						fmt.tprintf(
							"Uniform is missing or has an incompatible type: %s",
							uniform.name,
						),
					)
				}
			}
		}
		return true
	}
}
