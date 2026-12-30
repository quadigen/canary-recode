package classes

import assetstore "../assetstore"
import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import materials "../material"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"
import image "../imagecodec"

SurfaceAppearance_Class := Class_Info {
	name   = "SurfaceAppearance",
	parent = &Instance_Class,
}

SURFACE_APPEARANCE_SOURCE :: #load("SurfaceAppearance.mat", string)

SURFACE_APPEARANCE_BLEND_OPAQUE :: "blending : opaque,"
SURFACE_APPEARANCE_BLEND_MASKED :: "blending : masked,\n    maskThreshold : 0.5,"
SURFACE_APPEARANCE_BLEND_TRANSPARENT :: "blending : transparent,"

SURFACE_APPEARANCE_FRAGMENT_HOOK :: "// SURFACE_APPEARANCE_FRAGMENT_HOOK"

SurfaceAppearance_Blend :: enum u8 {
	Opaque,
	Masked,
	Transparent,
}

SurfaceAppearance :: struct {
	using object:             Object,
	using shader_state:       Runtime_Shader,
	alpha_mode:               enums.AlphaMode,
	color:                    datatypes.Color3,
	emissive_tint:            datatypes.Color3,
	emissive_strength:        f32,
	resample_mode:            enums.ResamplerMode,
	maps:                     [5]string,
	map_object_ids:           [5]u32,
	map_object_kinds:         [5]u8,
	maps_dirty:               [5]bool,
	maps_loaded:              [5]bool,
	texture_pack:             datatypes.Content,
	blend:                    SurfaceAppearance_Blend,
	using look:               Material_Look,
	features:                 Material_Look_Features_Set,
	cached_part_opacity:      f32,
	cached_premultiply:       f32,
	cached_roughness:         f32,
	cached_metallic:          f32,
	cached_color:             datatypes.Color3,
	cached_emissive_tint:     datatypes.Color3,
	cached_emissive_strength: f32,
	cached_alpha_mode:        enums.AlphaMode,
	cached_scalars_valid:     bool,
	map_texture:              Material_Map_Texture,
}

SURFACE_APPEARANCE_SAMPLERS := [5]cstring {
	"colorMap",
	"normalMap",
	"roughnessMap",
	"metalnessMap",
	"emissiveMask",
}

SURFACE_APPEARANCE_FLAGS := [5]cstring {
	"hasColorMap",
	"hasNormalMap",
	"hasRoughnessMap",
	"hasMetalnessMap",
	"hasEmissiveMask",
}

SurfaceAppearance_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	appearance := new(SurfaceAppearance)
	appearance.object = Object_Init(&SurfaceAppearance_Class, "SurfaceAppearance")
	appearance.alpha_mode = .Overlay
	appearance.color = {1, 1, 1}
	appearance.emissive_tint = {1, 1, 1}
	appearance.emissive_strength = 1
	appearance.resample_mode = .Default
	appearance.look = Material_Look_Default()
	appearance.source = strings.clone(SURFACE_APPEARANCE_SOURCE)
	appearance.dirty = true
	appearance.maps_dirty = {true, true, true, true, true}
	appearance.cached_part_opacity = -1
	appearance.cached_premultiply = -1
	appearance.cached_roughness = -1
	appearance.cached_metallic = -1
	appearance.cached_color = {-1, -1, -1}
	appearance.cached_emissive_tint = {-1, -1, -1}
	appearance.cached_emissive_strength = -1
	appearance.cached_alpha_mode = enums.AlphaMode(-1)
	return &appearance.object
}

SurfaceAppearance_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	appearance := cast(^SurfaceAppearance)object
	Runtime_Shader_Destroy(&appearance.shader_state)
	Material_Map_Texture_Release(&appearance.map_texture)
	for path in appearance.maps {delete(path)}
	delete(appearance.texture_pack.uri)
	Object_Destroy(object)
	free(appearance)
}

SurfaceAppearance_Map_Index :: proc(key: string) -> int {
	switch key {
	case "ColorMap":
		return 0
	case "NormalMap":
		return 1
	case "RoughnessMap":
		return 2
	case "MetalnessMap":
		return 3
	case "EmissiveMap", "EmissiveMask":
		return 4
	}
	return -1
}

SurfaceAppearance_Content_Index :: proc(key: string) -> int {
	switch key {
	case "ColorMapContent":
		return 0
	case "NormalMapContent":
		return 1
	case "RoughnessMapContent":
		return 2
	case "MetalnessMapContent":
		return 3
	case "EmissiveMaskContent":
		return 4
	}
	return -1
}

surface_appearance_set_uri :: proc(appearance: ^SurfaceAppearance, index: int, value: string) {
	copy := strings.clone(value)
	delete(appearance.maps[index])
	appearance.maps[index] = copy
	appearance.map_object_ids[index] = 0
	appearance.map_object_kinds[index] = 0
	appearance.maps_dirty[index] = true
	if !appearance.source_failed {Runtime_Shader_Error(&appearance.shader_state, "")}
}

surface_appearance_set_content :: proc(
	appearance: ^SurfaceAppearance,
	index: int,
	content: datatypes.Content,
) {
	copy := strings.clone(content.uri)
	delete(appearance.maps[index])
	appearance.maps[index] = copy
	appearance.map_object_ids[index] = content.object_id
	appearance.map_object_kinds[index] = content.object_kind
	appearance.maps_dirty[index] = true
	if !appearance.source_failed {Runtime_Shader_Error(&appearance.shader_state, "")}
}

SurfaceAppearance_Set_Map_From_Stack :: proc(
	appearance: ^SurfaceAppearance,
	L: ^vm.State,
	index: int,
	datatype_registry: ^datatypes.Registry,
	key: string,
) -> bool {
	map_index := SurfaceAppearance_Content_Index(key)
	if map_index < 0 {map_index = SurfaceAppearance_Map_Index(key)}
	if map_index < 0 {return false}
	if datatype_registry != nil && vm.IsUserdataType(L, index, &datatype_registry.content) {
		surface_appearance_set_content(
			appearance,
			map_index,
			datatypes.Arg_Content(L, index, datatype_registry),
		)
		return true
	}
	if source := object_from_argument(L, index); source != nil {
		if !Is_A_Class(source, &EditableImage_Class) {return false}
		image := cast(^EditableImage)source
		delete(appearance.maps[map_index])
		appearance.maps[map_index] = ""
		appearance.map_object_ids[map_index] = image.handle
		appearance.map_object_kinds[map_index] = 3
		appearance.maps_dirty[map_index] = true
		return true
	}
	if vm.TypeOf(L, index) == .String {
		surface_appearance_set_uri(appearance, map_index, vm.ArgString(L, index))
		return true
	}
	return false
}

SurfaceAppearance_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	appearance := cast(^SurfaceAppearance)object
	switch key {
	case "AlphaMode":
		if enum_registry == nil {return false}
		_ = enums.Push_Item_By_Value(L, enum_registry, "AlphaMode", i64(appearance.alpha_mode))
	case "Color":
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, appearance.color)
	case "EmissiveTint":
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, appearance.emissive_tint)
	case "EmissiveStrength":
		vm.PushNumber(L, f64(appearance.emissive_strength))
	case "ResampleMode":
		if enum_registry == nil {return false}
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ResamplerMode",
			i64(appearance.resample_mode),
		)
	case "TexturePackContent":
		if datatype_registry == nil {return false}
		datatypes.Push_Content(
			L,
			datatype_registry,
			datatypes.Content_Clone(appearance.texture_pack),
		)
	case:
		if index := SurfaceAppearance_Map_Index(key); index >= 0 {
			vm.PushString(L, appearance.maps[index])
			return true
		}
		if index := SurfaceAppearance_Content_Index(key); index >= 0 {
			if datatype_registry == nil {return false}
			datatypes.Push_Content(
				L,
				datatype_registry,
				datatypes.Content {
					uri = strings.clone(appearance.maps[index]),
					object_id = appearance.map_object_ids[index],
					object_kind = appearance.map_object_kinds[index],
				},
			)
			return true
		}
		if Material_Look_Get(L, &appearance.look, datatype_registry, enum_registry, key) {
			return true
		}
		return Runtime_Shader_Get(L, &appearance.shader_state, key)
	}
	return true
}

SurfaceAppearance_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	appearance := cast(^SurfaceAppearance)object
	switch key {
	case "AlphaMode":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, index, enum_registry, "AlphaMode")
		appearance.alpha_mode = enums.AlphaMode(item.value)
		appearance.uniforms_dirty = true
	case "Color":
		if datatype_registry == nil {return false}
		appearance.color = datatypes.Arg_Color3(L, index, datatype_registry)
		appearance.uniforms_dirty = true
	case "EmissiveTint":
		if datatype_registry == nil {return false}
		appearance.emissive_tint = datatypes.Arg_Color3(L, index, datatype_registry)
		appearance.uniforms_dirty = true
	case "EmissiveStrength":
		value := f32(vm.ArgNumber(L, index))
		if math.is_nan(value) || math.is_inf(value) {
			_ = vm.RaiseError(L, "EmissiveStrength must be a finite number")
			return true
		}
		appearance.emissive_strength = max(value, 0)
		appearance.uniforms_dirty = true
	case "ResampleMode":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, index, enum_registry)
		switch item.enum_type.name {
		case "ResamplerMode":
			appearance.resample_mode = enums.ResamplerMode(item.value)
		case "ResampleMode":
			if enums.ResampleMode(item.value) == .Nearest {
				appearance.resample_mode = .Pixelated
			} else {
				appearance.resample_mode = .Default
			}
		case:
			_ = vm.RaiseError(L, "expected Enum.ResamplerMode or Enum.ResampleMode")
		}
	case "TexturePackContent":
		if datatype_registry == nil {return false}
		content := datatypes.Arg_Content(L, index, datatype_registry)
		delete(appearance.texture_pack.uri)
		appearance.texture_pack = datatypes.Content_Clone(content)
	case:
		map_index := SurfaceAppearance_Map_Index(key)
		if map_index >= 0 {
			surface_appearance_set_uri(appearance, map_index, vm.ArgString(L, index))
			return true
		}
		content_index := SurfaceAppearance_Content_Index(key)
		if content_index >= 0 {
			map_index = content_index
			if datatype_registry == nil {return false}
			surface_appearance_set_content(
				appearance,
				map_index,
				datatypes.Arg_Content(L, index, datatype_registry),
			)
			return true
		}
		if handled, changed := Material_Look_Set(
			L,
			&appearance.look,
			datatype_registry,
			enum_registry,
			key,
			index,
		); handled {
			if changed {appearance.uniforms_dirty = true}
			return true
		}
		return Runtime_Shader_Set(L, &appearance.shader_state, key, index)
	}
	return true
}

SurfaceAppearance_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^SurfaceAppearance)source
	dst := cast(^SurfaceAppearance)destination
	Runtime_Shader_Clone(&src.shader_state, &dst.shader_state)
	dst.alpha_mode = src.alpha_mode
	dst.color = src.color
	dst.emissive_tint = src.emissive_tint
	dst.emissive_strength = src.emissive_strength
	dst.resample_mode = src.resample_mode
	for path, i in src.maps {
		delete(dst.maps[i])
		dst.maps[i] = strings.clone(path)
	}
	dst.map_object_ids = src.map_object_ids
	dst.map_object_kinds = src.map_object_kinds
	dst.maps_dirty = {true, true, true, true, true}
	dst.maps_loaded = {}
	delete(dst.texture_pack.uri)
	dst.texture_pack = datatypes.Content_Clone(src.texture_pack)
	dst.blend = src.blend
	dst.look = src.look
	dst.uniforms_dirty = true
	dst.cached_scalars_valid = false
}

SurfaceAppearance_Source :: proc(
	source: string,
	blend: SurfaceAppearance_Blend,
) -> (
	string,
	bool,
) {
	replacement := SURFACE_APPEARANCE_BLEND_OPAQUE
	switch blend {
	case .Opaque:
	case .Masked:
		replacement = SURFACE_APPEARANCE_BLEND_MASKED
	case .Transparent:
		replacement = SURFACE_APPEARANCE_BLEND_TRANSPARENT
	}
	if !strings.contains(source, SURFACE_APPEARANCE_BLEND_OPAQUE) {return "", false}
	result, allocated := strings.replace(source, SURFACE_APPEARANCE_BLEND_OPAQUE, replacement, 1)
	if allocated {return result, true}
	return strings.clone(result), true
}

surface_appearance_parent_part :: proc(appearance: ^SurfaceAppearance) -> ^Part {
	parent := appearance.object.parent
	if parent == nil || parent.destroyed || !Is_A_Class(parent, &MeshPart_Class) {return nil}
	return cast(^Part)parent
}

SurfaceAppearance_Blend_For :: proc(
	appearance: ^SurfaceAppearance,
	part: ^Part,
) -> SurfaceAppearance_Blend {
	if part != nil && part.transparency >= 0.02 {return .Transparent}
	if appearance.alpha_mode == .Transparency && part != nil {return .Masked}
	return .Opaque
}

SurfaceAppearance_Prepare :: proc(
	appearance: ^SurfaceAppearance,
	filament: ^kineffi.KineFilamentContext,
) {
	part := surface_appearance_parent_part(appearance)
	blend := SurfaceAppearance_Blend_For(appearance, part)
	if blend != appearance.blend {
		appearance.blend = blend
		appearance.dirty = true
	}
	features := Material_Look_Features(&appearance.look)
	if features != appearance.features {
		appearance.features = features
		appearance.dirty = true
		appearance.source_failed = false
	}
	override: string
	if appearance.dirty && len(appearance.source) > 0 {
		featured, has_features := Material_Look_Source(
			appearance.source,
			features,
			SURFACE_APPEARANCE_FRAGMENT_HOOK,
		)
		defer if has_features {delete(featured)}
		generated, ok := SurfaceAppearance_Source(
			has_features ? featured : appearance.source,
			blend,
		)
		if ok {override = generated}
	}
	defer delete(override)
	changed := Runtime_Shader_Prepare(&appearance.shader_state, filament, override)
	if appearance.filament_shader == nil {return}
	if changed {
		for &loaded, i in appearance.maps_loaded {
			loaded =
				loaded &&
				kineffi.Kine_Filament_Shader_HasTexture(
					appearance.filament_shader,
					SURFACE_APPEARANCE_SAMPLERS[i],
				)
			if !loaded {appearance.maps_dirty[i] = true}
		}
		appearance.uniforms_dirty = true
		appearance.cached_scalars_valid = false
	}
	maps_changed := changed
	for dirty, i in appearance.maps_dirty {
		if !dirty {continue}
		maps_changed = true
		appearance.maps_dirty[i] = false
		loaded := false
		present := len(appearance.maps[i]) > 0 || appearance.map_object_ids[i] != 0
		if appearance.map_object_kinds[i] == 3 && appearance.map_object_ids[i] != 0 {
			if image_object := EditableImage_Of_Handle(appearance.map_object_ids[i]);
			   image_object != nil &&
			   image_object.width > 0 &&
			   image_object.height > 0 &&
			   len(image_object.pixels) > 0 {
				loaded = kineffi.Kine_Filament_Shader_SetTextureFromPixels(
					appearance.filament_shader,
					SURFACE_APPEARANCE_SAMPLERS[i],
					i32(image_object.width),
					i32(image_object.height),
					i32(image_object.width) * 4,
					raw_data(image_object.pixels),
					i == 0,
				)
			}
		} else if len(appearance.maps[i]) > 0 {
			width, height, channels: i32
			pixels: [^]u8
			if data, found := Texture_Resolve_Bytes(appearance.maps[i]);
			   found && len(data) > 0 {
				pixels = image.load_from_memory(
					raw_data(data),
					i32(len(data)),
					&width,
					&height,
					&channels,
					4,
				)
			} else {
				resolved := assetstore.Resolve_C_Path(appearance.maps[i])
				defer delete(resolved)
				if resolved !=
				   nil {pixels = image.load(resolved, &width, &height, &channels, 4)}
			}
			if pixels != nil {
				defer image.image_free(pixels)
				loaded = kineffi.Kine_Filament_Shader_SetTextureFromPixels(
					appearance.filament_shader,
					SURFACE_APPEARANCE_SAMPLERS[i],
					width,
					height,
					width * 4,
					pixels,
					i == 0,
				)
			} else if !appearance.source_failed {
				Runtime_Shader_Error(
					&appearance.shader_state,
					fmt.tprintf(
						"Could not load surface appearance texture: %s",
						appearance.maps[i],
					),
				)
			}
		}
		if !loaded && (!present || !appearance.maps_loaded[i]) {
			pixel := [4]u8{255, 255, 255, 255}
			if i == 1 {pixel = {127, 127, 255, 255}}
			if i == 3 {pixel = {0, 0, 0, 255}}
			if i == 4 {pixel = {0, 0, 0, 255}}
			kineffi.Kine_Filament_Shader_SetTextureFromPixels(
				appearance.filament_shader,
				SURFACE_APPEARANCE_SAMPLERS[i],
				1,
				1,
				4,
				&pixel[0],
				i == 0,
			)
			appearance.maps_loaded[i] = false
		} else if loaded {appearance.maps_loaded[i] = true}
		appearance.revision += 1
	}
	if maps_changed {
		for i in 0 ..< 5 {
			flag := appearance.maps_loaded[i] ? f32(1) : f32(0)
			kineffi.Kine_Filament_Shader_SetUniform(
				appearance.filament_shader,
				SURFACE_APPEARANCE_FLAGS[i],
				&flag,
				1,
			)
		}
	}
	default_roughness: f32 = 0.5
	default_metallic: f32 = 0
	if part != nil {
		_, params := materials.Lookup(part.material)
		if params.kind == kineffi.KINE_MAT_DEFAULT {
			default_roughness = clamp(params.param1, 0, 1)
			default_metallic = clamp(params.param2, 0, 1)
		}
	}
	part_opacity: f32 = 1
	if blend == .Transparent &&
	   part != nil {part_opacity = f32(1 - clamp(part.transparency, 0, 1))}
	premultiply: f32 = blend == .Transparent ? 1 : 0
	scalars_changed :=
		appearance.uniforms_dirty ||
		!appearance.cached_scalars_valid ||
		appearance.cached_part_opacity != part_opacity ||
		appearance.cached_premultiply != premultiply ||
		appearance.cached_roughness != default_roughness ||
		appearance.cached_metallic != default_metallic ||
		appearance.cached_color != appearance.color ||
		appearance.cached_emissive_tint != appearance.emissive_tint ||
		appearance.cached_emissive_strength != appearance.emissive_strength ||
		appearance.cached_alpha_mode != appearance.alpha_mode
	if scalars_changed {
		appearance.uniforms_dirty = false
		appearance.cached_scalars_valid = true
		appearance.cached_part_opacity = part_opacity
		appearance.cached_premultiply = premultiply
		appearance.cached_roughness = default_roughness
		appearance.cached_metallic = default_metallic
		appearance.cached_color = appearance.color
		appearance.cached_emissive_tint = appearance.emissive_tint
		appearance.cached_emissive_strength = appearance.emissive_strength
		appearance.cached_alpha_mode = appearance.alpha_mode
		Material_Look_Push(appearance.filament_shader, &appearance.look)
		kineffi.Kine_Filament_Shader_SetUniform(
			appearance.filament_shader,
			"partOpacity",
			&part_opacity,
			1,
		)
		kineffi.Kine_Filament_Shader_SetUniform(
			appearance.filament_shader,
			"premultiplyAlpha",
			&premultiply,
			1,
		)
		kineffi.Kine_Filament_Shader_SetUniform(
			appearance.filament_shader,
			"defaultRoughness",
			&default_roughness,
			1,
		)
		kineffi.Kine_Filament_Shader_SetUniform(
			appearance.filament_shader,
			"defaultMetallic",
			&default_metallic,
			1,
		)
		mode := f32(i64(appearance.alpha_mode))
		kineffi.Kine_Filament_Shader_SetUniform(appearance.filament_shader, "alphaMode", &mode, 1)
		kineffi.Kine_Filament_Shader_SetUniform(
			appearance.filament_shader,
			"emissiveStrength",
			&appearance.emissive_strength,
			1,
		)
		color := [3]f32{appearance.color.R, appearance.color.G, appearance.color.B}
		kineffi.Kine_Filament_Shader_SetUniform(
			appearance.filament_shader,
			"colorTint",
			&color[0],
			3,
		)
		tint := [3]f32 {
			appearance.emissive_tint.R,
			appearance.emissive_tint.G,
			appearance.emissive_tint.B,
		}
		kineffi.Kine_Filament_Shader_SetUniform(
			appearance.filament_shader,
			"emissiveTint",
			&tint[0],
			3,
		)
		appearance.revision += 1
	}
}

SurfaceAppearance_Find :: proc(part_object: ^Object) -> ^SurfaceAppearance {
	if part_object == nil ||
	   part_object.destroyed ||
	   !Is_A_Class(part_object, &MeshPart_Class) {return nil}
	for child in part_object.children {
		if child == nil ||
		   child.destroyed ||
		   !Is_A_Class(child, &SurfaceAppearance_Class) {continue}
		return cast(^SurfaceAppearance)child
	}
	return nil
}

SurfaceAppearance_Resolve :: proc(
	part_object: ^Object,
	filament: ^kineffi.KineFilamentContext,
) -> (
	shader: ^kineffi.KineFilamentShader,
	revision: u64,
) {
	if filament == nil {return}
	appearance := SurfaceAppearance_Find(part_object)
	if appearance != nil {
		SurfaceAppearance_Prepare(appearance, filament)
		return appearance.filament_shader, appearance.revision
	}
	return
}

Register_SurfaceAppearance :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&SurfaceAppearance_Class,
		SurfaceAppearance_construct,
		SurfaceAppearance_destroy,
		get = SurfaceAppearance_get,
		set = SurfaceAppearance_set,
		clone = SurfaceAppearance_clone,
		properties = {
			"Source",
			"LastError",
			"Compiled",
			"AlphaMode",
			"Color",
			"ColorMap",
			"ColorMapContent",
			"EmissiveMap",
			"EmissiveMask",
			"EmissiveMaskContent",
			"EmissiveStrength",
			"EmissiveTint",
			"MetalnessMap",
			"MetalnessMapContent",
			"NormalMap",
			"NormalMapContent",
			"ResampleMode",
			"RoughnessMap",
			"RoughnessMapContent",
			"TexturePackContent",
			"ClearCoat",
			"ClearCoatRoughness",
			"SheenColor",
			"SheenRoughness",
			"Anisotropy",
			"Iridescence",
			"IridescenceThickness",
			"Subsurface",
			"SubsurfaceColor",
			"Shading",
			"IrisRadius",
			"IrisDepth",
		},
	)
}
