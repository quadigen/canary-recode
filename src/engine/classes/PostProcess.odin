package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"

PostProcess_Class := Class_Info {
	name   = "PostProcess",
	parent = &Instance_Class,
}

PostProcess_Texture :: struct {
	name:          string,
	pixels:        []u8,
	width, height: i32,
	srgb, dirty:   bool,
	image:         ^kineffi.KineSkiaImage,
}

POST_PROCESS_SCENE_UNIFORMS :: [?]string {
	"inputTexture",
	"sceneTexture",
	"pass0Texture",
	"pass1Texture",
	"pass2Texture",
	"pass3Texture",
	"pass4Texture",
	"pass5Texture",
	"pass6Texture",
	"pass7Texture",
	"depthTexture",
	"time",
	"deltaTime",
	"resolution",
	"texelSize",
	"focal",
	"nearPlane",
	"farPlane",
	"cameraPosition",
	"cameraRight",
	"cameraUp",
	"cameraForward",
	"sunDirection",
	"sunIntensity",
	"sunLightIntensity",
	"sunColor",
	"skyColor",
	"viewMatrix",
	"projectionMatrix",
	"inverseViewMatrix",
	"inverseProjectionMatrix",
	"viewProjectionMatrix",
	"inverseViewProjectionMatrix",
	"viewportOrigin",
}

post_process_reserved :: proc(name: string) -> bool {
	if len(name) == 0 || strings.contains(name, "\x00") {return true}
	for item in POST_PROCESS_SCENE_UNIFORMS {if item == name {return true}}
	return false
}

PostProcess :: struct {
	using object:       Object,
	using shader_state: Runtime_Shader,
	enabled:            bool,
	priority:           i32,
	textures:           [dynamic]PostProcess_Texture,
}

PostProcess_Init :: proc() -> PostProcess {
	return PostProcess{object = Object_Init(&PostProcess_Class, "PostProcess"), enabled = true}
}

PostProcess_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	process := new(PostProcess)
	process^ = PostProcess_Init()
	return &process.object
}

PostProcess_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	process := cast(^PostProcess)object

	for texture in process.textures {delete(texture.name); delete(texture.pixels)}
	delete(process.textures)
	Runtime_Shader_Destroy(&process.shader_state)
	Object_Destroy(object)
	free(process)
}

PostProcess_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	process := cast(^PostProcess)object
	if key == "Enabled" {vm.PushBoolean(L, process.enabled); return true}
	if key == "Priority" {vm.PushNumber(L, f64(process.priority)); return true}
	return Runtime_Shader_Get(L, &process.shader_state, key)
}

PostProcess_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	process := cast(^PostProcess)object
	if key == "Enabled" {process.enabled = vm.ArgBoolean(L, index); return true}
	if key == "Priority" {
		post_process_set_priority(L, index, &process.priority)
		return true
	}
	return Runtime_Shader_Set(L, &process.shader_state, key, index)
}

shader_uniform_unpack_datatype :: proc(L: ^vm.State, datatype_registry: ^datatypes.Registry) {
	if datatype_registry == nil {return}
	values: [3]f32
	count := 0
	if vm.IsUserdataType(L, 3, &datatype_registry.vector2) {
		v := datatypes.Arg_Vector2(L, 3, datatype_registry)
		values[0], values[1] = v.X, v.Y; count = 2
	} else if vm.TypeOf(L, 3) == .Vector {
		v := datatypes.Arg_Vector3(L, 3)
		values = {f32(v.x), f32(v.y), f32(v.z)}; count = 3
	} else if vm.IsUserdataType(L, 3, &datatype_registry.color3) {
		v := datatypes.Arg_Color3(L, 3, datatype_registry)
		values = {v.R, v.G, v.B}; count = 3
	}
	if count == 0 {return}
	vm.SetStackTop(L, 2)
	vm.NewTable(L, count, 0)
	for i in 0 ..< count {
		vm.PushNumber(L, f64(values[i]))
		vm.RawSetIndex(L, -2, i + 1)
	}
}

post_process_set_texture :: proc(
	L: ^vm.State,
	textures: ^[dynamic]PostProcess_Texture,
	class: string,
) -> i32 {
	name := vm.ArgString(L, 2)
	source := object_from_argument(L, 3)
	if source == nil || source.destroyed || !Is_A_Class(source, &EditableImage_Class) {
		return vm.RaiseError(L, "SetTexture expects an Image")
	}
	image := cast(^EditableImage)source
	srgb := vm.ArgOptionalBoolean(L, 4, false)
	for &entry in textures {
		if entry.name != name {continue}
		delete(entry.pixels)
		entry.pixels = make([]u8, len(image.pixels))
		copy(entry.pixels, image.pixels)
		entry.width, entry.height, entry.srgb, entry.dirty =
			i32(image.width), i32(image.height), srgb, true
		return 0
	}
	if len(textures) >= 16 {
		return vm.RaiseError(L, fmt.tprintf("%s supports at most 16 custom textures", class))
	}
	pixels := make([]u8, len(image.pixels))
	copy(pixels, image.pixels)
	append(
		textures,
		PostProcess_Texture {
			name = strings.clone(name),
			pixels = pixels,
			width = i32(image.width),
			height = i32(image.height),
			srgb = srgb,
			dirty = true,
		},
	)
	return 0
}

post_process_clone_textures :: proc(source, destination: ^[dynamic]PostProcess_Texture) {
	for texture in source {
		copy_of := texture
		copy_of.name = strings.clone(texture.name)
		copy_of.pixels = make([]u8, len(texture.pixels))
		copy(copy_of.pixels, texture.pixels)
		copy_of.image = nil
		copy_of.dirty = true
		append(destination, copy_of)
	}
}

post_process_set_priority :: proc(L: ^vm.State, index: int, priority: ^i32) {
	value := vm.ArgNumber(L, index)
	if math.is_nan(value) ||
	   math.is_inf(value) ||
	   value != math.floor(value) ||
	   value < -2147483648 ||
	   value > 2147483647 {
		_ = vm.RaiseError(L, "Priority must be a 32-bit integer")
		return
	}
	priority^ = i32(value)
}

PostProcess_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	process := cast(^PostProcess)object
	if method == "SetTexture" {
		if post_process_reserved(vm.ArgString(L, 2)) {
			return vm.RaiseError(L, "Invalid or reserved post-process sampler name"), true
		}
		return post_process_set_texture(L, &process.textures, "PostProcess"), true
	}
	if method == "SetUniform" && post_process_reserved(vm.ArgString(L, 2)) {
		return vm.RaiseError(L, "Invalid or reserved post-process uniform name"), true
	}
	if method == "SetUniform" {shader_uniform_unpack_datatype(L, datatype_registry)}
	return Runtime_Shader_Namecall(L, &process.shader_state, method)
}

PostProcess_clone :: proc(source: ^Object, destination: ^Object) {
	src, dst := cast(^PostProcess)source, cast(^PostProcess)destination
	dst.enabled = src.enabled
	dst.priority = src.priority
	Runtime_Shader_Clone(&src.shader_state, &dst.shader_state)
	post_process_clone_textures(&src.textures, &dst.textures)
}

PostProcess_Prepare :: proc(process: ^PostProcess, filament: ^kineffi.KineFilamentContext) {
	changed := Runtime_Shader_Prepare(&process.shader_state, filament)
	if process.filament_shader == nil {return}
	for &texture in process.textures {
		if !changed && !texture.dirty {continue}
		texture.dirty = false
		name := strings.clone_to_cstring(texture.name)
		ok := kineffi.Kine_Filament_Shader_SetTextureFromPixels(
			process.filament_shader,
			name,
			texture.width,
			texture.height,
			texture.width * 4,
			raw_data(texture.pixels),
			texture.srgb,
		)
		delete(name)
		if !ok && !process.source_failed {
			Runtime_Shader_Error(
				&process.shader_state,
				fmt.tprintf("Texture is missing or incompatible: %s", texture.name),
			)
		}
	}
}

PostProcess_Update_Chain :: proc(registry: ^Registry, ctx: ^Class_Step_Context) {
	if ctx == nil || ctx.renderer == nil || ctx.renderer.Filament == nil {return}
	descriptor := Find_Class(registry, "PostProcess")
	if descriptor == nil {return}
	filament := ctx.renderer.Filament
	passes: [8]^PostProcess
	count := 0
	for candidate in descriptor.instances {
		if candidate == nil || candidate.destroyed || candidate.parent == nil {continue}
		process := cast(^PostProcess)candidate
		if !process.enabled || len(process.source) == 0 {continue}
		position := count
		for position > 0 && passes[position - 1].priority > process.priority {position -= 1}
		if position >= len(passes) {continue}
		if count < len(passes) {count += 1}
		for i := count - 1; i > position; i -= 1 {passes[i] = passes[i - 1]}
		passes[position] = process
	}
	shaders: [8]^kineffi.KineFilamentShader
	ready := true
	for i in 0 ..< count {
		process := passes[i]
		PostProcess_Prepare(process, filament)
		shaders[i] = process.filament_shader
		if shaders[i] == nil {ready = false}
	}
	if !ready {
		kineffi.Kine_Filament_SetPostProcessChain(filament, nil, 0)
		return
	}
	if !kineffi.Kine_Filament_SetPostProcessChain(filament, &shaders[0], i32(count)) {
		message := string(kineffi.Kine_Filament_Shader_GetLastError())
		for i in 0 ..< count {
			if passes[i].last_error !=
			   message {Runtime_Shader_Error(&passes[i].shader_state, message)}
		}
		kineffi.Kine_Filament_SetPostProcessChain(filament, nil, 0)
	}
}

Register_PostProcess :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&PostProcess_Class,
		PostProcess_construct,
		PostProcess_destroy,
		get = PostProcess_get,
		set = PostProcess_set,
		clone = PostProcess_clone,
		namecall = PostProcess_namecall,
		properties = {"Source", "Enabled", "Priority", "LastError", "Compiled"},
		methods = {"SetUniform", "GetUniform", "GetUniforms", "RemoveUniform", "SetTexture"},
	)
}
