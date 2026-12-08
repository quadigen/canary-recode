package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"
import "core:strings"

Beam_Class := Class_Info {
	name   = "Beam",
	parent = &Instance_Class,
}

Beam :: struct {
	using object:                Object,
	attachment0:                 ^Object,
	attachment1:                 ^Object,
	brightness:                  f32,
	color:                       datatypes.ColorSequence,
	curve_size0:                 f32,
	curve_size1:                 f32,
	enabled:                     bool,
	face_camera:                 bool,
	light_emission:              f32,
	light_influence:             f32,
	local_transparency_modifier: f32,
	segments:                    i32,
	texture:                     string,
	texture_length:              f32,
	texture_mode:                enums.TextureMode,
	texture_speed:               f32,
	texture_offset:              f32,
	transparency:                datatypes.NumberSequence,
	width0:                      f32,
	width1:                      f32,
	z_offset:                    f32,
	native_texture:              ^kineffi.KineFilamentTex,
	texture_context:             ^kineffi.KineFilamentContext,
	mesh:                        ^kineffi.KineFilamentMesh,
	mesh_context:                ^kineffi.KineFilamentContext,
	mesh_segments:               i32,
	mesh_revision:               u64,
}

Beam_Init :: proc() -> Beam {
	return Beam {
		object = Object_Init(&Beam_Class, "Beam"),
		brightness = 1,
		color = datatypes.ColorSequence_New({1, 1, 1}),
		enabled = true,
		face_camera = false,
		light_influence = 0,
		segments = 10,
		texture_length = 1,
		texture_mode = .Stretch,
		texture_speed = 1,
		transparency = datatypes.NumberSequence_New(0.5),
		width0 = 1,
		width1 = 1,
	}
}

Beam_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	beam := new(Beam)
	beam^ = Beam_Init()
	return &beam.object
}

Beam_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	if object == nil {return}
	beam := cast(^Beam)object
	Beam_Release_Texture(beam)
	Beam_Release_Mesh(beam)
	datatypes.ColorSequence_Destroy(beam.color)
	datatypes.NumberSequence_Destroy(beam.transparency)
	delete(beam.texture)
	Object_Destroy(object)
	free(beam)
}

beam_number :: proc(L: ^vm.State, index: int, minimum, maximum: f32) -> f32 {
	value := f32(vm.ArgNumber(L, index))
	if math.is_nan(value) || math.is_inf(value) {
		_ = vm.RaiseError(L, "Beam expects a finite number")
		return minimum
	}
	return clamp(value, minimum, maximum)
}

Beam_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	beam := cast(^Beam)object
	switch key {
	case "Attachment0":
		Push_Object(L, beam.attachment0)
	case "Attachment1":
		Push_Object(L, beam.attachment1)
	case "Brightness":
		vm.PushNumber(L, f64(beam.brightness))
	case "Color":
		datatypes.Push_ColorSequence(L, datatype_registry, beam.color)
	case "CurveSize0":
		vm.PushNumber(L, f64(beam.curve_size0))
	case "CurveSize1":
		vm.PushNumber(L, f64(beam.curve_size1))
	case "Enabled":
		vm.PushBoolean(L, beam.enabled)
	case "FaceCamera":
		vm.PushBoolean(L, beam.face_camera)
	case "LightEmission":
		vm.PushNumber(L, f64(beam.light_emission))
	case "LightInfluence":
		vm.PushNumber(L, f64(beam.light_influence))
	case "LocalTransparencyModifier":
		vm.PushNumber(L, f64(beam.local_transparency_modifier))
	case "Segments":
		vm.PushNumber(L, f64(beam.segments))
	case "Texture", "TextureContent":
		vm.PushString(L, beam.texture)
	case "TextureLength":
		vm.PushNumber(L, f64(beam.texture_length))
	case "TextureMode":
		_ = enums.Push_Item_By_Value(L, enum_registry, "TextureMode", i64(beam.texture_mode))
	case "TextureSpeed":
		vm.PushNumber(L, f64(beam.texture_speed))
	case "Transparency":
		datatypes.Push_NumberSequence(L, datatype_registry, beam.transparency)
	case "Width0":
		vm.PushNumber(L, f64(beam.width0))
	case "Width1":
		vm.PushNumber(L, f64(beam.width1))
	case "ZOffset":
		vm.PushNumber(L, f64(beam.z_offset))
	case "SetTextureOffset":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

Beam_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	beam := cast(^Beam)object
	switch key {
	case "Attachment0", "Attachment1":
		value := object_from_argument(L, value_index)
		if !vm.IsNil(L, value_index) &&
		   (value == nil || value.destroyed || !Is_A_Class(value, &Attachment_Class)) {
			return false
		}
		if key == "Attachment0" {beam.attachment0 = value} else {beam.attachment1 = value}
	case "Brightness":
		beam.brightness = beam_number(L, value_index, 0, 10000)
	case "Color":
		value := datatypes.ColorSequence_Clone(
			datatypes.Arg_ColorSequence(L, value_index, datatype_registry),
		)
		datatypes.ColorSequence_Destroy(beam.color)
		beam.color = value
		Beam_Release_Mesh(beam)
	case "CurveSize0":
		beam.curve_size0 = beam_number(L, value_index, -10000, 10000)
	case "CurveSize1":
		beam.curve_size1 = beam_number(L, value_index, -10000, 10000)
	case "Enabled":
		beam.enabled = vm.ArgBoolean(L, value_index)
	case "FaceCamera":
		beam.face_camera = vm.ArgBoolean(L, value_index)
	case "LightEmission":
		beam.light_emission = beam_number(L, value_index, 0, 1)
	case "LightInfluence":
		beam.light_influence = beam_number(L, value_index, 0, 1)
	case "LocalTransparencyModifier":
		beam.local_transparency_modifier = beam_number(L, value_index, 0, 1)
		Beam_Release_Mesh(beam)
	case "Segments":
		beam.segments = i32(beam_number(L, value_index, 1, 100))
		Beam_Release_Mesh(beam)
	case "Texture", "TextureContent":
		texture := vm.ArgString(L, value_index)
		if texture != beam.texture {
			Beam_Release_Texture(beam)
			delete(beam.texture)
			beam.texture = strings.clone(texture)
		}
	case "TextureLength":
		beam.texture_length = beam_number(L, value_index, 0.001, 100000)
	case "TextureMode":
		item := enums.Arg_Item(L, value_index, enum_registry, "TextureMode")
		beam.texture_mode = enums.TextureMode(item.value)
	case "TextureSpeed":
		beam.texture_speed = beam_number(L, value_index, -10000, 10000)
	case "Transparency":
		value := datatypes.NumberSequence_Clone(
			datatypes.Arg_NumberSequence(L, value_index, datatype_registry),
		)
		datatypes.NumberSequence_Destroy(beam.transparency)
		beam.transparency = value
		Beam_Release_Mesh(beam)
	case "Width0":
		beam.width0 = beam_number(L, value_index, 0, 10000)
	case "Width1":
		beam.width1 = beam_number(L, value_index, 0, 10000)
	case "ZOffset":
		beam.z_offset = beam_number(L, value_index, -10000, 10000)
	case:
		return false
	}
	return true
}

Beam_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if method != "SetTextureOffset" {return 0, false}
	beam := cast(^Beam)object
	offset := f32(vm.ArgNumber(L, 2))
	if math.is_nan(offset) || math.is_inf(offset) {
		return vm.RaiseError(L, "SetTextureOffset expects a finite number"), true
	}
	beam.texture_offset = offset
	return 0, true
}

Beam_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^Beam)source
	dst := cast(^Beam)destination
	dst.attachment0 = src.attachment0
	dst.attachment1 = src.attachment1
	dst.brightness = src.brightness
	dst.curve_size0 = src.curve_size0
	dst.curve_size1 = src.curve_size1
	dst.enabled = src.enabled
	dst.face_camera = src.face_camera
	dst.light_emission = src.light_emission
	dst.light_influence = src.light_influence
	dst.local_transparency_modifier = src.local_transparency_modifier
	dst.segments = src.segments
	delete(dst.texture)
	dst.texture = strings.clone(src.texture)
	dst.texture_length = src.texture_length
	dst.texture_mode = src.texture_mode
	dst.texture_speed = src.texture_speed
	dst.texture_offset = src.texture_offset
	dst.width0 = src.width0
	dst.width1 = src.width1
	dst.z_offset = src.z_offset
	datatypes.ColorSequence_Destroy(dst.color)
	dst.color = datatypes.ColorSequence_Clone(src.color)
	datatypes.NumberSequence_Destroy(dst.transparency)
	dst.transparency = datatypes.NumberSequence_Clone(src.transparency)
}

Register_Beam :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Beam_Class,
		Beam_construct,
		Beam_destroy,
		get = Beam_get,
		set = Beam_set,
		namecall = Beam_namecall,
		clone = Beam_clone,
		properties = []string {
			"Attachment0",
			"Attachment1",
			"Brightness",
			"Color",
			"CurveSize0",
			"CurveSize1",
			"Enabled",
			"FaceCamera",
			"LightEmission",
			"LightInfluence",
			"LocalTransparencyModifier",
			"Segments",
			"Texture",
			"TextureContent",
			"TextureLength",
			"TextureMode",
			"TextureSpeed",
			"Transparency",
			"Width0",
			"Width1",
			"ZOffset",
		},
		methods = []string{"SetTextureOffset"},
	)
}
