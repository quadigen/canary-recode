package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"
import "core:strings"

Material_Look :: struct {
	clear_coat, clear_coat_roughness:      f32,
	sheen_color:                           datatypes.Color3,
	sheen_roughness, anisotropy:           f32,
	iridescence, iridescence_thickness:    f32,
	subsurface:                            f32,
	subsurface_color:                      datatypes.Color3,
	shading:                               enums.MaterialShading,
	iris_radius, iris_depth:               f32,
}

Material_Look_Feature :: enum u8 {
	Clear_Coat,
	Sheen,
	Anisotropy,
	Iridescence,
	Subsurface,
	Hair,
	Eye,
}

Material_Look_Features_Set :: bit_set[Material_Look_Feature;u8]

MATERIAL_LOOK_PARAMETER_ANCHOR :: "{ type : float, name : emissiveStrength }"
MATERIAL_LOOK_SHADING_ANCHOR :: "shadingModel : lit,"
MATERIAL_LOOK_UV_ANCHOR :: "vec2 uv = getUV0();"

MATERIAL_LOOK_EYE_UV :: `vec2 uv = getUV0();
        vec2 eyeOffset = uv - 0.5;
        float eyeRadius = length(eyeOffset) / materialParams.irisRadius;
        float eyeIris = 1.0 - smoothstep(0.96, 1.04, eyeRadius);
        vec3 eyeView = normalize(transpose(getWorldTangentFrame()) * getWorldViewVector());
        vec3 eyeRay = refract(-eyeView, vec3(0.0, 0.0, 1.0), 0.7267);
        float eyeDepth = materialParams.irisDepth * materialParams.irisRadius * sqrt(max(1.0 - eyeRadius * eyeRadius, 0.0));
        uv += eyeRay.xy / max(-eyeRay.z, 0.2) * eyeDepth * eyeIris;`

Material_Look_Default :: proc() -> Material_Look {
	return {
		clear_coat_roughness = 0.1,
		sheen_roughness = 0.5,
		iridescence_thickness = 400,
		subsurface_color = {1, 0.35, 0.2},
		iris_radius = 0.18,
		iris_depth = 0.4,
	}
}

Material_Look_Features :: proc(look: ^Material_Look) -> Material_Look_Features_Set {
	features: Material_Look_Features_Set
	if look.subsurface > 0 {
		features += {.Subsurface}
	} else {
		if look.clear_coat > 0 {features += {.Clear_Coat}}
		if look.sheen_color.R > 0 || look.sheen_color.G > 0 || look.sheen_color.B > 0 {
			features += {.Sheen}
		}
		if look.anisotropy != 0 {features += {.Anisotropy}}
		if look.shading == .Hair {features += {.Hair}}
		if look.shading == .Eye {features += {.Eye}}
	}
	if look.iridescence > 0 {features += {.Iridescence}}
	return features
}

Material_Look_Source :: proc(
	source: string,
	features: Material_Look_Features_Set,
	hook: string,
) -> (
	string,
	bool,
) {
	if features == {} ||
	   !strings.contains(source, MATERIAL_LOOK_PARAMETER_ANCHOR) ||
	   !strings.contains(source, hook) ||
	   (.Subsurface in features && !strings.contains(source, MATERIAL_LOOK_SHADING_ANCHOR)) {
		return "", false
	}
	parameters := strings.builder_make(context.temp_allocator)
	code := strings.builder_make(context.temp_allocator)
	parameter :: proc(builder: ^strings.Builder, type, name: string) {
		strings.write_string(builder, ",\n        { type : ")
		strings.write_string(builder, type)
		strings.write_string(builder, ", name : ")
		strings.write_string(builder, name)
		strings.write_string(builder, " }")
	}
	line :: proc(builder: ^strings.Builder, text: string) {
		strings.write_string(builder, text)
		strings.write_string(builder, "\n        ")
	}
	strings.write_string(&parameters, MATERIAL_LOOK_PARAMETER_ANCHOR)
	shading := "shadingModel : lit,"
	if .Clear_Coat in features {
		parameter(&parameters, "float", "clearCoat")
		parameter(&parameters, "float", "clearCoatRoughness")
		line(&code, "material.clearCoat = materialParams.clearCoat;")
		line(&code, "material.clearCoatRoughness = materialParams.clearCoatRoughness;")
	}
	if .Hair in features && .Sheen not_in features {
		line(&code, "material.sheenColor = material.baseColor.rgb * 0.35;")
		line(&code, "material.sheenRoughness = 0.4;")
	}
	if .Sheen in features {
		parameter(&parameters, "float3", "sheenColor")
		parameter(&parameters, "float", "sheenRoughness")
		line(&code, "material.sheenColor = materialParams.sheenColor;")
		line(&code, "material.sheenRoughness = materialParams.sheenRoughness;")
	}
	if .Hair in features {
		shading = "apiLevel : 2,\n    shadingModel : lit,"
		line(&code, "material.anisotropyDirection = vec3(0.0, 1.0, 0.0);")
		line(&code, "material.secondRoughness = max(material.roughness * 0.45, 0.08);")
		line(&code, "material.secondRoughnessWeight = 0.35;")
	}
	if .Anisotropy in features {
		parameter(&parameters, "float", "anisotropy")
		line(&code, "material.anisotropy = materialParams.anisotropy;")
	} else if .Hair in features {
		line(&code, "material.anisotropy = 0.85;")
	}
	if .Iridescence in features {
		parameter(&parameters, "float", "iridescence")
		parameter(&parameters, "float", "iridescenceThickness")
		line(&code, "material.iridescence = materialParams.iridescence;")
		line(&code, "material.iridescenceThickness = materialParams.iridescenceThickness;")
	}
	if .Subsurface in features {
		shading = "shadingModel : subsurface,"
		parameter(&parameters, "float", "subsurfaceAmount")
		parameter(&parameters, "float3", "subsurfaceTint")
		line(&code, "material.thickness = 1.0 - materialParams.subsurfaceAmount * 0.6;")
		line(&code, "material.subsurfacePower = 8.0;")
		line(&code, "material.subsurfaceColor = materialParams.subsurfaceTint * mix(vec3(1.0), material.baseColor.rgb, 0.5);")
	}
	eye_uv := .Eye in features && strings.contains(source, MATERIAL_LOOK_UV_ANCHOR)
	if eye_uv {
		parameter(&parameters, "float", "irisRadius")
		parameter(&parameters, "float", "irisDepth")
		line(&code, "material.baseColor.rgb *= 1.0 - 0.75 * smoothstep(0.75, 1.0, eyeRadius) * (1.0 - smoothstep(1.0, 1.2, eyeRadius));")
	}
	if .Eye in features && .Clear_Coat not_in features {
		line(&code, eye_uv ? "material.clearCoat = mix(0.6, 1.0, eyeIris);" : "material.clearCoat = 1.0;")
		line(&code, "material.clearCoatRoughness = 0.03;")
	}
	strings.write_string(&code, hook)
	result, _ := strings.replace(
		source,
		MATERIAL_LOOK_PARAMETER_ANCHOR,
		strings.to_string(parameters),
		1,
		context.temp_allocator,
	)
	result, _ = strings.replace(result, MATERIAL_LOOK_SHADING_ANCHOR, shading, 1, context.temp_allocator)
	if eye_uv {
		result, _ = strings.replace(result, MATERIAL_LOOK_UV_ANCHOR, MATERIAL_LOOK_EYE_UV, 1, context.temp_allocator)
	}
	result, _ = strings.replace(result, hook, strings.to_string(code), 1, context.temp_allocator)
	return strings.clone(result), true
}

material_look_number :: proc(look: ^Material_Look, key: string) -> (field: ^f32, low, high: f32) {
	switch key {
	case "ClearCoat":
		return &look.clear_coat, 0, 1
	case "ClearCoatRoughness":
		return &look.clear_coat_roughness, 0, 1
	case "SheenRoughness":
		return &look.sheen_roughness, 0, 1
	case "Anisotropy":
		return &look.anisotropy, -1, 1
	case "Iridescence":
		return &look.iridescence, 0, 1
	case "IridescenceThickness":
		return &look.iridescence_thickness, 0, 2000
	case "Subsurface":
		return &look.subsurface, 0, 1
	case "IrisRadius":
		return &look.iris_radius, 0.01, 0.5
	case "IrisDepth":
		return &look.iris_depth, 0, 1
	}
	return nil, 0, 0
}

material_look_color :: proc(look: ^Material_Look, key: string) -> ^datatypes.Color3 {
	switch key {
	case "SheenColor":
		return &look.sheen_color
	case "SubsurfaceColor":
		return &look.subsurface_color
	}
	return nil
}

Material_Look_Get :: proc(
	L: ^vm.State,
	look: ^Material_Look,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	if field, _, _ := material_look_number(look, key); field != nil {
		vm.PushNumber(L, f64(field^))
		return true
	}
	if color := material_look_color(look, key); color != nil {
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, color^)
		return true
	}
	if key == "Shading" {
		if enum_registry == nil {return false}
		_ = enums.Push_Item_By_Value(L, enum_registry, "MaterialShading", i64(look.shading))
		return true
	}
	return false
}

Material_Look_Set :: proc(
	L: ^vm.State,
	look: ^Material_Look,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> (
	handled, changed: bool,
) {
	if field, low, high := material_look_number(look, key); field != nil {
		value := f32(vm.ArgNumber(L, index))
		if math.is_nan(value) || math.is_inf(value) {
			_ = vm.RaiseError(L, "Material controls require a finite number")
			return true, false
		}
		field^ = clamp(value, low, high)
		return true, true
	}
	if field := material_look_color(look, key); field != nil {
		if datatype_registry == nil {return false, false}
		color := datatypes.Arg_Color3(L, index, datatype_registry)
		field^ = {max(color.R, 0), max(color.G, 0), max(color.B, 0)}
		return true, true
	}
	if key == "Shading" {
		if enum_registry == nil {return false, false}
		item := enums.Arg_Item(L, index, enum_registry, "MaterialShading")
		look.shading = enums.MaterialShading(item.value)
		return true, true
	}
	return false, false
}

Material_Look_Push :: proc(shader: ^kineffi.KineFilamentShader, look: ^Material_Look) {
	push :: proc(shader: ^kineffi.KineFilamentShader, name: cstring, value: ^f32, count: i32 = 1) {
		kineffi.Kine_Filament_Shader_SetUniform(shader, name, value, count)
	}
	sheen := [3]f32{look.sheen_color.R, look.sheen_color.G, look.sheen_color.B}
	subsurface := [3]f32{look.subsurface_color.R, look.subsurface_color.G, look.subsurface_color.B}
	push(shader, "clearCoat", &look.clear_coat)
	push(shader, "clearCoatRoughness", &look.clear_coat_roughness)
	push(shader, "sheenColor", &sheen[0], 3)
	push(shader, "sheenRoughness", &look.sheen_roughness)
	push(shader, "anisotropy", &look.anisotropy)
	push(shader, "iridescence", &look.iridescence)
	push(shader, "iridescenceThickness", &look.iridescence_thickness)
	push(shader, "subsurfaceAmount", &look.subsurface)
	push(shader, "subsurfaceTint", &subsurface[0], 3)
	push(shader, "irisRadius", &look.iris_radius)
	push(shader, "irisDepth", &look.iris_depth)
}
