package main

import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"

run :: proc(script_vm: ^vm.VM, script: string) {
	ok, err := vm.RunInternal(script_vm, script, "particle_shader_smoke")
	assert(ok, err)
}

source_problem :: proc(source: string, expected: string) {
	generated, _, problem := classes.Particle_Shader_Source(source, false)
	defer delete(generated)
	assert(strings.contains(problem, expected), problem)
}

main :: proc() {
	generated, scene, problem := classes.Particle_Shader_Source(
		"// uniform float ghost;\nuniform float glow; uniform vec3 tintA, tintB;\nvec4 particle(Particle p) { return p.color * glow; } // sceneColor(vec2(0))",
		true,
	)
	assert(problem == "" && !scene)
	assert(strings.contains(generated, "type : float, name : glow"))
	assert(strings.contains(generated, "type : float3, name : tintB"))
	assert(!strings.contains(generated, "ghost") && strings.contains(generated, "shadingModel : lit"))
	delete(generated)
	generated, scene, problem = classes.Particle_Shader_Source(
		"vec4 particle(Particle p) { return vec4(sceneColor(vec2(0.1)), 1.0); }",
		false,
	)
	assert(problem == "" && scene && strings.contains(generated, "refractionMode"))
	delete(generated)
	source_problem("uniform float age;\nvec4 particle(Particle p) { return p.color; }", "used by the engine")
	source_problem("uniform sampler2D noise;\nvec4 particle(Particle p) { return p.color; }", "isn't supported")
	source_problem("uniform float x", "semicolon")
	source_problem("vec4 other() { return vec4(1.0); }", "vec4 particle(Particle p)")

	script_vm := vm.New()
	environment: runtime.Environment
	renderer_object: renderer.RendererObject
	runtime.Environment_Init(&environment, &script_vm, &renderer_object, .Editor)
	defer runtime.Environment_Destroy(&environment)
	defer vm.Close(&script_vm)
	run(
		&script_vm,
		`
for _, class in {"ParticleEmitter", "ParticleEmitter2D"} do
    local emitter = Instance.new(class)
    assert(emitter.Shader == "" and not emitter.ShaderCompiled and emitter.ShaderError == "")
    emitter.Shader = "uniform float glow; vec4 particle(Particle p) { return p.color * glow; }"
    emitter:SetUniform("glow", 0.5)
    assert(emitter:GetUniform("glow") == 0.5)
    assert(not pcall(function() emitter:SetUniform("time", 1) end))
    assert(not pcall(function() emitter:SetUniform("kineColor", 1) end))
    assert(not pcall(function() emitter.ShaderCompiled = true end))
    assert(not pcall(function() emitter.ShaderError = "x" end))
    local clone = emitter:Clone()
    assert(clone.Shader == emitter.Shader and clone:GetUniform("glow") == 0.5)
    clone:SetUniform("glow", 2)
    assert(emitter:GetUniform("glow") == 0.5)
    assert(emitter:RemoveUniform("glow") and emitter:GetUniform("glow") == nil)
    emitter:Destroy()
    assert(clone:GetUniform("glow") == 2)
    clone:Destroy()
end

local emitter = Instance.new("ParticleEmitter")
assert(emitter.Softness == 0 and emitter.LightInfluence == 0 and emitter.Distortion == 0)
emitter.Softness = 1.5
emitter.LightInfluence = 4
emitter.Distortion = -1
assert(emitter.Softness == 1.5 and emitter.LightInfluence == 1 and emitter.Distortion == 0)
local clone = emitter:Clone()
assert(clone.Softness == 1.5 and clone.LightInfluence == 1)

local mirror = Instance.new("Mirror")
assert(mirror.Enabled and mirror.Face == Enum.NormalId.Front and not mirror.Shadows)
mirror.Shadows = true
mirror.Face = Enum.NormalId.Top
mirror.Resolution = 5
mirror.Reflectivity = 0.5
mirror.Color = Color3.new(1, 0, 0)
mirror.MaxDistance = 20
local other = mirror:Clone()
assert(other.Face == Enum.NormalId.Top and other.Resolution == 1 and other.Reflectivity == 0.5)
assert(other.Shadows)
assert(other.Color == Color3.new(1, 0, 0) and other.MaxDistance == 20)
assert(not pcall(function() mirror.Resolution = 0/0 end))

local distortion = Instance.new("Distortion")
distortion.Strength = 0.75
distortion.Scale = 2
distortion.Speed = 3
distortion.EdgeFade = 7
distortion.Transparency = 0.25
local copy = distortion:Clone()
assert(copy.Strength == 0.75 and copy.Scale == 2 and copy.Speed == 3)
assert(copy.EdgeFade == 1 and copy.Transparency == 0.25)
`,
	)
	run(
		&script_vm,
		`
local folder = Instance.new("Folder", workspace); folder.Name = "SurfaceRoundTrip"
local emitter = Instance.new("ParticleEmitter", folder)
emitter.Shader = "vec4 particle(Particle p) { return p.color; }"
emitter.Softness = 2; emitter.LightInfluence = 0.5; emitter.Distortion = 0.25
local flat = Instance.new("ParticleEmitter2D", folder); flat.Shader = emitter.Shader
local mirror = Instance.new("Mirror", folder); mirror.Face = Enum.NormalId.Left; mirror.Resolution = 0.5
local haze = Instance.new("Distortion", folder); haze.Strength = 0.75
`,
	)
	path := "build/particle-shader-smoke.kine"
	saved := serializer.Serialize_To_File(
		&environment.classes,
		script_vm.L,
		&environment.services.data_model.object,
		path,
	)
	assert(serializer.Error_Is_None(saved), serializer.Error_String(saved))
	serializer.Error_Delete(&saved)
	defer os.remove(path)
	loaded_vm := vm.New()
	loaded: runtime.Environment
	runtime.Environment_Init(&loaded, &loaded_vm)
	defer {vm.Close(&loaded_vm); runtime.Environment_Destroy(&loaded)}
	assert(runtime.Load_Map(&loaded, &loaded_vm, path))
	run(
		&loaded_vm,
		`
local folder = workspace.SurfaceRoundTrip
assert(folder.ParticleEmitter.Shader:find("particle") and folder.ParticleEmitter2D.Shader ~= "")
assert(folder.ParticleEmitter.Softness == 2 and folder.ParticleEmitter.LightInfluence == 0.5)
assert(folder.ParticleEmitter.Distortion == 0.25)
assert(folder.Mirror.Face == Enum.NormalId.Left and folder.Mirror.Resolution == 0.5)
assert(folder.Distortion.Strength == 0.75)
`,
	)
	part: classes.Part
	part.cframe.r00, part.cframe.r11, part.cframe.r22 = 1, 1, 1
	part.size = {2, 4, 6}
	mirror: classes.Mirror
	for face in ([?]int{0, 1, 2, 3, 4, 5}) {
		mirror.face = auto_cast face
		item := classes.Mirror_Face_Item(&part, &mirror)
		cross := [3]f32 {
			item.right[1] * item.up[2] - item.right[2] * item.up[1],
			item.right[2] * item.up[0] - item.right[0] * item.up[2],
			item.right[0] * item.up[1] - item.right[1] * item.up[0],
		}
		assert(cross == item.normal, "mirror axes must be right-handed")
		reach := f64(0)
		for axis in 0 ..< 3 {reach += item.position[axis] * f64(item.normal[axis])}
		volume := f32(reach) * 2 * item.size[0] * item.size[1]
		assert(volume == 48, "mirror size must match its face")
	}
	fmt.println("PARTICLE_SHADER_SMOKE_PASSED")
}
