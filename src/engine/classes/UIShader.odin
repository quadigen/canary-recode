package classes
import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import guilib "../gui"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"
UIShader_Class := Class_Info {
	name   = "UIShader",
	parent = &Instance_Class,
}
UI_SHADER_IDENTITY_TRANSFORM :: [4]f32{1, 1, 0, 0}
UIShader :: struct {
	using object:          Object,
	enabled:               bool,
	source:                string,
	sample_radius:         f32,
	resolution_scale:      f32,
	full_content_sampling: bool,
	last_error:            string,
	compiled:              ^kineffi.KineSkiaRuntimeShader,
	samples_content:       bool,
	samples_backdrop:      bool,
	source_dirty:          bool,
	uniforms_dirty:        bool,
	uniforms:              [dynamic]Runtime_Shader_Uniform,
	gui_transform:         [4]f32,
}
UIShader_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	shader := new(UIShader)
	shader.object = Object_Init(&UIShader_Class, "UIShader")
	shader.enabled = true
	shader.resolution_scale = 1.0
	shader.gui_transform = UI_SHADER_IDENTITY_TRANSFORM
	return &shader.object
}
UIShader_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	shader := cast(^UIShader)object
	if shader.compiled != nil {
		kineffi.Kine_Skia_RuntimeShader_Destroy(shader.compiled)
	}
	delete(shader.source)
	delete(shader.last_error)
	for uniform in shader.uniforms {delete(uniform.name)}
	delete(shader.uniforms)
	Object_Destroy(object)
	free(shader)
}
UIShader_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	shader := cast(^UIShader)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, shader.enabled)
	case "Source":
		vm.PushString(L, shader.source)
	case "SampleRadius":
		vm.PushNumber(L, f64(shader.sample_radius))
	case "ResolutionScale":
		vm.PushNumber(L, f64(shader.resolution_scale))

	case "FullContentSampling":
		vm.PushBoolean(L, shader.full_content_sampling)
	case "Compiled":
		vm.PushBoolean(L, shader.compiled != nil)
	case "LastError":
		vm.PushString(L, shader.last_error)
	case:
		return false
	}
	return true
}
UIShader_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	shader := cast(^UIShader)object
	switch key {
	case "Enabled":
		value := vm.ArgBoolean(L, value_index)
		if shader.enabled != value {
			shader.enabled = value
			gui_invalidate_draw(object)
			surfacegui_mark_dirty_for(object)
		}
	case "Source":
		source := vm.ArgString(L, value_index)
		if source == shader.source {return true}
		if strings.contains(source, "\x00") {
			_ = vm.RaiseError(L, "UIShader source cannot contain NUL bytes")
			return true
		}
		copy := strings.clone(source)
		delete(shader.source)
		delete(shader.last_error)
		if shader.compiled != nil {
			kineffi.Kine_Skia_RuntimeShader_Destroy(shader.compiled)
			shader.compiled = nil
		}
		shader.source = copy
		shader.last_error = ""
		shader.source_dirty = true
		gui_invalidate_draw(object)
		surfacegui_mark_dirty_for(object)
	case "SampleRadius":
		radius := vm.ArgNumber(L, value_index)
		if math.is_nan(radius) || math.is_inf(radius) {
			_ = vm.RaiseError(L, "SampleRadius must be a finite number between 0 and 128")
			return true
		}
		value := f32(clamp(radius, 0, 128))
		if shader.sample_radius != value {
			shader.sample_radius = value
			gui_invalidate_draw(object)
			surfacegui_mark_dirty_for(object)
		}
	case "ResolutionScale":
		scale := vm.ArgNumber(L, value_index)
		if math.is_nan(scale) || math.is_inf(scale) {
			_ = vm.RaiseError(L, "ResolutionScale must be a finite number between 1 and 4")
			return true
		}
		shader.resolution_scale = f32(clamp(scale, 1.0, 4.0))
		gui_invalidate_draw(object)
		surfacegui_mark_dirty_for(object)

	case "FullContentSampling":
		value := vm.ArgBoolean(L, value_index)
		if shader.full_content_sampling != value {
			shader.full_content_sampling = value
			gui_invalidate_draw(object)
			surfacegui_mark_dirty_for(object)
		}
	case "Compiled", "LastError":
		_ = vm.RaiseError(L, "Shader status properties are read-only")
	case:
		return false
	}
	return true
}
UIShader_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	shader := cast(^UIShader)object
	if (method == "SetUniform" || method == "GetUniform") && vm.ArgString(L, 2) == "guiTransform" {
		if method == "GetUniform" {
			vm.NewTable(L, 4, 0)
			for value, i in shader.gui_transform {
				vm.PushNumber(L, f64(value))
				vm.RawSetIndex(L, -2, i + 1)
			}
			return 1, true
		}
		transform := UI_SHADER_IDENTITY_TRANSFORM
		if !vm.IsNoneOrNil(L, 3) {
			if !vm.IsTable(L, 3) || vm.RawLen(L, 3) != 4 {
				return vm.RaiseError(
						L,
						"guiTransform requires {scaleX, scaleY, offsetX, offsetY}",
					),
					true
			}
			for &value, i in transform {
				vm.RawGetIndex(L, 3, i + 1)
				value = f32(vm.ArgNumber(L, -1))
				vm.Pop(L)
				if math.is_nan(value) || math.is_inf(value) {
					return vm.RaiseError(L, "guiTransform values must be finite"), true
				}
			}
		}
		if transform != shader.gui_transform {
			shader.gui_transform = transform
			shader.uniforms_dirty = true
			gui_invalidate_draw(object)
			surfacegui_mark_dirty_for(object)
		}
		return 0, true
	}
	if method == "RemoveUniform" {
		name := vm.ArgString(L, 2)
		if name == "guiTransform" {
			return vm.RaiseError(L, "guiTransform is an automatic shader uniform"), true
		}
		result, handled := Shader_Uniform_Namecall(
			L,
			&shader.uniforms,
			method,
			allow_matrices = true,
		)
		if result == 1 && vm.ArgBoolean(L, -1) {
			if shader.compiled != nil {
				kineffi.Kine_Skia_RuntimeShader_Destroy(shader.compiled)
				shader.compiled = nil
			}
			shader.source_dirty = true
			shader.uniforms_dirty = true
			gui_invalidate_draw(object)
			surfacegui_mark_dirty_for(object)
		}
		return result, handled
	}
	if method == "SetUniform" {
		name := vm.ArgString(L, 2)
		if name == "size" || name == "backgroundColor" || strings.contains(name, "\x00") {
			return vm.RaiseError(L, "Invalid or reserved UIShader uniform name"), true
		}
		result, handled := Shader_Uniform_Namecall(
			L,
			&shader.uniforms,
			method,
			allow_matrices = true,
		)
		shader.uniforms_dirty = true
		gui_invalidate_draw(object)
		surfacegui_mark_dirty_for(object)
		return result, handled
	}
	return Shader_Uniform_Namecall(L, &shader.uniforms, method, allow_matrices = true)
}
UIShader_clone :: proc(source, destination: ^Object) {
	src, dst := cast(^UIShader)source, cast(^UIShader)destination
	dst.enabled = src.enabled
	dst.source = strings.clone(src.source)
	dst.sample_radius = src.sample_radius
	dst.resolution_scale = src.resolution_scale
	dst.full_content_sampling = src.full_content_sampling
	dst.gui_transform = src.gui_transform
	dst.source_dirty = true
	for uniform in src.uniforms {
		copy := uniform
		copy.name = strings.clone(uniform.name)
		append(&dst.uniforms, copy)
	}
}
UIShader_Find :: proc(object: ^Object) -> ^UIShader {
	if Is_A_Class(object, &GuiObject_Class) &&
	   !gui_object_modifiers(cast(^GuiObject)object).has_shader {
		return nil
	}
	for child in object.children {
		if child != nil && !child.destroyed && child.class == &UIShader_Class {
			shader := cast(^UIShader)child
			if shader.enabled && shader.source != "" {
				return shader
			}
		}
	}
	return nil
}
UIShader_Prepare :: proc(shader: ^UIShader) -> bool {
	if shader.source_dirty {
		shader.source_dirty = false
		when ODIN_OS == .JS {
			shader.last_error = strings.clone("UIShader requires a native Skia renderer")
		} else {
			source := strings.clone_to_cstring(shader.source)
			defer delete(source)
			shader.compiled = kineffi.Kine_Skia_UIShader_Create(
				source,
				&shader.samples_content,
				&shader.samples_backdrop,
			)
			if shader.compiled == nil {
				shader.last_error = strings.clone(
					string(kineffi.Kine_Skia_RuntimeShader_GetLastError()),
				)
			}
		}
		shader.uniforms_dirty = true
	}
	if shader.compiled == nil {return false}
	if shader.uniforms_dirty {
		shader.uniforms_dirty = false
		delete(shader.last_error)
		shader.last_error = ""

		_ = kineffi.Kine_Skia_RuntimeShader_SetUniform(
			shader.compiled,
			"guiTransform",
			&shader.gui_transform[0],
			4,
		)
		for &uniform in shader.uniforms {
			name := strings.clone_to_cstring(uniform.name)
			ok := kineffi.Kine_Skia_RuntimeShader_SetUniform(
				shader.compiled,
				name,
				&uniform.values[0],
				uniform.count,
			)
			delete(name)
			if !ok && shader.last_error == "" {
				shader.last_error = fmt.aprintf(
					"Uniform is missing or has an incompatible type: %s",
					uniform.name,
				)
			}
		}
	}
	return true
}

UIShader_subtree_extent :: proc(
	object: ^Object,
	ctx: ^Class_Step_Context,
	rect: guilib.Rect,
	extent: ^f32,
) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &GuiObject_Class) {
			gui := cast(^GuiObject)child
			if GuiObject_effectively_visible(gui) {
				x, y, width, height := GuiObject_get_absolute_transform(child, ctx)
				extent^ = max(
					extent^,
					rect.x - x,
					rect.y - y,
					x + width - (rect.x + rect.width),
					y + height - (rect.y + rect.height),
				)
			}
		}
		UIShader_subtree_extent(child, ctx, rect, extent)
	}
}
UIShader_Push_Transform :: proc(
	shader: ^UIShader,
	surface: ^kineffi.KineSkiaSurface,
	rect: guilib.Rect,
) -> bool {
	if shader.gui_transform == UI_SHADER_IDENTITY_TRANSFORM {return false}
	sx, sy, dx, dy :=
		shader.gui_transform[0],
		shader.gui_transform[1],
		shader.gui_transform[2],
		shader.gui_transform[3]
	guilib.save(surface)
	guilib.translate(surface, rect.x + dx, rect.y + dy)
	guilib.scale(surface, sx, sy)
	guilib.translate(surface, -rect.x, -rect.y)
	return true
}
UIShader_Apply :: proc(
	shader: ^UIShader,
	ctx: ^Class_Step_Context,
	rect: guilib.Rect,
	content_pass: bool,
) -> bool {
	when ODIN_OS == .JS {
		return false
	} else {
		color := [4]f32{rect.color.R, rect.color.G, rect.color.B, 1 - rect.bgTransparency}
		surface := ctx.renderer.SkiaSurface
		if content_pass {
			sample_radius := shader.sample_radius
			if shader.full_content_sampling {

				sx, sy := abs(shader.gui_transform[0]), abs(shader.gui_transform[1])
				sample_radius = max(
					sample_radius,
					rect.width,
					rect.height,
					rect.width * sx,
					rect.height * sy,
				)
				if shader.object.parent != nil && ctx != nil {
					UIShader_subtree_extent(shader.object.parent, ctx, rect, &sample_radius)
				}
			}
			return kineffi.Kine_Skia_Surface_BeginUIShaderScaled(
				surface,
				shader.compiled,
				rect.x,
				rect.y,
				rect.width,
				rect.height,
				&color[0],
				sample_radius,
				shader.resolution_scale,
			)
		}
		return kineffi.Kine_Skia_Surface_DrawUIShaderScaled(
			surface,
			shader.compiled,
			rect.x,
			rect.y,
			rect.width,
			rect.height,
			&color[0],
			shader.resolution_scale,
		)
	}
}
Register_UIShader :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&UIShader_Class,
		UIShader_construct,
		UIShader_destroy,
		get = UIShader_get,
		set = UIShader_set,
		clone = UIShader_clone,
		namecall = UIShader_namecall,
		properties = []string {
			"Enabled",
			"Source",
			"SampleRadius",
			"ResolutionScale",
			"FullContentSampling",
			"Compiled",
			"LastError",
		},
		methods = []string{"SetUniform", "GetUniform", "GetUniforms", "RemoveUniform"},
	)
}
