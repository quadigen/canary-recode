package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:fmt"
import "core:strings"

POST_PROCESS_2D_PASSES :: 8

PostProcess2D_Class := Class_Info {
	name   = "PostProcess2D",
	parent = &Instance_Class,
}

PostProcess2D :: struct {
	using object:   Object,
	enabled:        bool,
	priority:       i32,
	source:         string,
	last_error:     string,
	uniform_error:  string,
	compiled:       ^kineffi.KineSkiaRuntimeShader,
	source_dirty:   bool,
	uniforms_dirty: bool,
	uniforms:       [dynamic]Runtime_Shader_Uniform,
	inputs:         [dynamic]string,
	textures:       [dynamic]PostProcess_Texture,
}

PostProcess2D_View :: struct {
	position, size:  [2]f32,
	camera_position: [2]f32,
	camera_zoom:     f32,
	camera_rotation: f32,
	time, delta:     f32,
}

post_process2d_pass_index :: proc(name: string) -> int {
	if len(name) == len("pass0Texture") &&
	   strings.has_prefix(name, "pass") &&
	   strings.has_suffix(name, "Texture") &&
	   name[4] >= '0' &&
	   name[4] < '0' + POST_PROCESS_2D_PASSES {
		return int(name[4] - '0')
	}
	return -1
}

post_process2d_reserved :: proc(name: string) -> bool {
	switch name {
	case "",
	     "inputTexture",
	     "sceneTexture",
	     "time",
	     "deltaTime",
	     "resolution",
	     "texelSize",
	     "cameraPosition",
	     "cameraZoom",
	     "cameraRotation":
		return true
	}
	return post_process2d_pass_index(name) >= 0 || strings.contains(name, "\x00")
}

PostProcess2D_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	process := new(PostProcess2D)
	process.object = Object_Init(&PostProcess2D_Class, "PostProcess2D")
	process.enabled = true
	return &process.object
}

post_process2d_reset :: proc(process: ^PostProcess2D) {
	if process.compiled != nil {kineffi.Kine_Skia_RuntimeShader_Destroy(process.compiled)}
	process.compiled = nil
	for name in process.inputs {delete(name)}
	clear(&process.inputs)
	process.source_dirty = true
	process.uniforms_dirty = true
}

post_process2d_error :: proc(process: ^PostProcess2D, message: string) {
	if process.last_error == message {return}
	delete(process.last_error)
	process.last_error = strings.clone(message)
}

PostProcess2D_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	process := cast(^PostProcess2D)object
	post_process2d_reset(process)
	delete(process.inputs)
	for texture in process.textures {
		if texture.image != nil {kineffi.Kine_Skia_Image_Destroy(texture.image)}
		delete(texture.name)
		delete(texture.pixels)
	}
	delete(process.textures)
	for uniform in process.uniforms {delete(uniform.name)}
	delete(process.uniforms)
	delete(process.source)
	delete(process.last_error)
	delete(process.uniform_error)
	Object_Destroy(object)
	free(process)
}

PostProcess2D_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	process := cast(^PostProcess2D)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, process.enabled)
	case "Priority":
		vm.PushNumber(L, f64(process.priority))
	case "Source":
		vm.PushString(L, process.source)
	case "Compiled":
		vm.PushBoolean(L, process.compiled != nil)
	case "LastError":
		vm.PushString(L, process.last_error)
	case:
		return false
	}
	return true
}

PostProcess2D_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	process := cast(^PostProcess2D)object
	switch key {
	case "Enabled":
		process.enabled = vm.ArgBoolean(L, index)
	case "Priority":
		post_process_set_priority(L, index, &process.priority)
	case "Source":
		source := vm.ArgString(L, index)
		if source == process.source {return true}
		if strings.contains(source, "\x00") {
			_ = vm.RaiseError(L, "PostProcess2D source cannot contain NUL bytes")
			return true
		}
		copy := strings.clone(source)
		delete(process.source)
		process.source = copy
		post_process2d_reset(process)
		post_process2d_error(process, "")
	case "Compiled", "LastError":
		_ = vm.RaiseError(L, "Shader status properties are read-only")
	case:
		return false
	}
	return true
}

PostProcess2D_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	process := cast(^PostProcess2D)object
	switch method {
	case "SetTexture":
		if post_process2d_reserved(vm.ArgString(L, 2)) {
			return vm.RaiseError(L, "Invalid or reserved post-process texture name"), true
		}
		return post_process_set_texture(L, &process.textures, "PostProcess2D"), true
	case "SetUniform":
		if post_process2d_reserved(vm.ArgString(L, 2)) {
			return vm.RaiseError(L, "Invalid or reserved post-process uniform name"), true
		}
		shader_uniform_unpack_datatype(L, datatype_registry)
		process.uniforms_dirty = true
	case "RemoveUniform":
		result, handled := Shader_Uniform_Namecall(
			L,
			&process.uniforms,
			method,
			allow_matrices = true,
		)
		if result == 1 && vm.ArgBoolean(L, -1) {post_process2d_reset(process)}
		return result, handled
	}
	return Shader_Uniform_Namecall(L, &process.uniforms, method, allow_matrices = true)
}

PostProcess2D_clone :: proc(source, destination: ^Object) {
	src, dst := cast(^PostProcess2D)source, cast(^PostProcess2D)destination
	dst.enabled = src.enabled
	dst.priority = src.priority
	dst.source = strings.clone(src.source)
	dst.source_dirty = true
	for uniform in src.uniforms {
		copy := uniform
		copy.name = strings.clone(uniform.name)
		append(&dst.uniforms, copy)
	}
	post_process_clone_textures(&src.textures, &dst.textures)
}

PostProcess2D_Prepare :: proc(process: ^PostProcess2D) -> bool {
	if process.source_dirty {
		process.source_dirty = false
		source := strings.clone_to_cstring(process.source)
		defer delete(source)
		process.compiled = kineffi.Kine_Skia_ShaderPass_Create(source)
		if process.compiled == nil {
			post_process2d_error(
				process,
				string(kineffi.Kine_Skia_RuntimeShader_GetLastError()),
			)
			return false
		}
		for index: i32 = 0;; index += 1 {
			name := kineffi.Kine_Skia_ShaderPass_GetInputName(process.compiled, index)
			if name == nil {break}
			append(&process.inputs, strings.clone(string(name)))
		}
		process.uniforms_dirty = true
	}
	if process.compiled == nil {return false}
	if process.uniforms_dirty {
		process.uniforms_dirty = false
		message := ""
		for &uniform in process.uniforms {
			if !post_process2d_uniform(process, uniform.name, uniform.values[:uniform.count]) &&
			   message == "" {
				message = fmt.tprintf(
					"Uniform is missing or has an incompatible type: %s",
					uniform.name,
				)
			}
		}
		delete(process.uniform_error)
		process.uniform_error = strings.clone(message)
	}
	return true
}

post_process2d_uniform :: proc(process: ^PostProcess2D, name: string, values: []f32) -> bool {
	key := strings.clone_to_cstring(name)
	defer delete(key)
	return kineffi.Kine_Skia_RuntimeShader_SetUniform(
		process.compiled,
		key,
		raw_data(values),
		i32(len(values)),
	)
}

post_process2d_texture :: proc(process: ^PostProcess2D, name: string) -> ^kineffi.KineSkiaImage {
	for &texture in process.textures {
		if texture.name != name {continue}
		if texture.dirty {
			texture.dirty = false
			if texture.image != nil {kineffi.Kine_Skia_Image_Destroy(texture.image)}
			texture.image = kineffi.Kine_Skia_Image_CreateFromPixels(
				raw_data(texture.pixels),
				texture.width,
				texture.height,
			)
		}
		return texture.image
	}
	return nil
}

PostProcess2D_Draw :: proc(
	process: ^PostProcess2D,
	surface: ^kineffi.KineSkiaSurface,
	view: PostProcess2D_View,
	pass: int,
	last: bool,
) -> bool {
	view := view
	texel := [2]f32{1 / view.size[0], 1 / view.size[1]}
	post_process2d_uniform(process, "time", {view.time})
	post_process2d_uniform(process, "deltaTime", {view.delta})
	post_process2d_uniform(process, "resolution", view.size[:])
	post_process2d_uniform(process, "texelSize", texel[:])
	post_process2d_uniform(process, "cameraPosition", view.camera_position[:])
	post_process2d_uniform(process, "cameraZoom", {view.camera_zoom})
	post_process2d_uniform(process, "cameraRotation", {view.camera_rotation})

	message := process.uniform_error
	count := len(process.inputs)
	sources := make([]i32, count, context.temp_allocator)
	images := make([]^kineffi.KineSkiaImage, count, context.temp_allocator)
	for name, index in process.inputs {
		sources[index] = -1
		if name == "inputTexture" {
			sources[index] = i32(pass)
		} else if name == "sceneTexture" {
			sources[index] = 0
		} else if earlier := post_process2d_pass_index(name); earlier >= 0 {
			if earlier < pass {
				sources[index] = i32(earlier + 1)
			} else {
				message = fmt.tprintf("%s is not an earlier pass", name)
			}
		} else {
			images[index] = post_process2d_texture(process, name)
			if images[index] == nil {
				message = fmt.tprintf("Texture was not set: %s", name)
			}
		}
	}
	drawn := kineffi.Kine_Skia_Surface_DrawShaderPass2D(
		surface,
		process.compiled,
		raw_data(sources),
		raw_data(images),
		i32(count),
		view.position[0],
		view.position[1],
		last,
	)
	if !drawn {message = "The effect could not be drawn"}
	post_process2d_error(process, message)
	return drawn
}

Register_PostProcess2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&PostProcess2D_Class,
		PostProcess2D_construct,
		PostProcess2D_destroy,
		get = PostProcess2D_get,
		set = PostProcess2D_set,
		clone = PostProcess2D_clone,
		namecall = PostProcess2D_namecall,
		properties = {"Source", "Enabled", "Priority", "LastError", "Compiled"},
		methods = {"SetUniform", "GetUniform", "GetUniforms", "RemoveUniform", "SetTexture"},
	)
}
