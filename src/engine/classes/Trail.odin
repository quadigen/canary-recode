package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"
import "core:strings"

Trail_Class := Class_Info {
	name   = "Trail",
	parent = &Instance_Class,
}

TRAIL_MAX_SAMPLES :: 128

Trail_Sample :: struct {
	a, b: datatypes.Vector3,
	time: f64,
}

Trail :: struct {
	using object:                Object,
	attachment0:                 ^Object,
	attachment1:                 ^Object,
	brightness:                  f32,
	color:                       datatypes.ColorSequence,
	enabled:                     bool,
	face_camera:                 bool,
	lifetime:                    f32,
	light_emission:              f32,
	light_influence:             f32,
	local_transparency_modifier: f32,
	max_length:                  f32,
	min_length:                  f32,
	texture:                     string,
	texture_length:              f32,
	texture_mode:                enums.TextureMode,
	transparency:                datatypes.NumberSequence,
	width_scale:                 datatypes.NumberSequence,
	samples:                     [dynamic]Trail_Sample,
	clear_requested:             bool,
	native_texture:              ^kineffi.KineFilamentTex,
	texture_context:             ^kineffi.KineFilamentContext,
	mesh:                        ^kineffi.KineFilamentMesh,
	mesh_context:                ^kineffi.KineFilamentContext,
	mesh_revision:               u64,
}

Trail_Init :: proc() -> Trail {
	return Trail {
		object = Object_Init(&Trail_Class, "Trail"),
		brightness = 1,
		color = datatypes.ColorSequence_New({1, 1, 1}),
		enabled = true,
		lifetime = 2,
		light_influence = 1,
		min_length = 0.1,
		texture_length = 1,
		texture_mode = .Stretch,
		transparency = datatypes.NumberSequence_New(0.5),
		width_scale = datatypes.NumberSequence_New(1),
	}
}

Trail_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	trail := new(Trail)
	trail^ = Trail_Init()
	return &trail.object
}

Trail_Release_Mesh :: proc(trail: ^Trail) {
	if trail == nil {return}
	if trail.mesh != nil && trail.mesh_context != nil {
		kineffi.Kine_Filament_DestroyMesh(trail.mesh_context, trail.mesh)
	}
	trail.mesh = nil
	trail.mesh_context = nil
}

Trail_Release_Texture :: proc(trail: ^Trail) {
	if trail == nil {return}
	if trail.native_texture != nil && trail.texture_context != nil {
		kineffi.Kine_Filament_DestroyTex(trail.texture_context, trail.native_texture)
	}
	trail.native_texture = nil
	trail.texture_context = nil
}

Trail_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	if object == nil {return}
	trail := cast(^Trail)object
	Trail_Release_Texture(trail)
	Trail_Release_Mesh(trail)
	datatypes.ColorSequence_Destroy(trail.color)
	datatypes.NumberSequence_Destroy(trail.transparency)
	datatypes.NumberSequence_Destroy(trail.width_scale)
	delete(trail.samples)
	delete(trail.texture)
	Object_Destroy(object)
	free(trail)
}

Trail_Forget_Attachment :: proc(attachment: ^Object) {
	if attachment == nil || attachment.signal_registry == nil {return}
	descriptor := Find_Class(attachment.signal_registry, "Trail")
	if descriptor == nil {return}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		trail := cast(^Trail)object
		if trail.attachment0 == attachment {trail.attachment0 = nil}
		if trail.attachment1 == attachment {trail.attachment1 = nil}
	}
}

trail_number :: proc(L: ^vm.State, index: int, minimum, maximum: f32) -> f32 {
	value := f32(vm.ArgNumber(L, index))
	if math.is_nan(value) || math.is_inf(value) {
		_ = vm.RaiseError(L, "Trail expects a finite number")
		return minimum
	}
	return clamp(value, minimum, maximum)
}

Trail_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	trail := cast(^Trail)object
	switch key {
	case "Attachment0":
		Push_Object(L, trail.attachment0)
	case "Attachment1":
		Push_Object(L, trail.attachment1)
	case "Brightness":
		vm.PushNumber(L, f64(trail.brightness))
	case "Color":
		datatypes.Push_ColorSequence(L, datatype_registry, trail.color)
	case "Enabled":
		vm.PushBoolean(L, trail.enabled)
	case "FaceCamera":
		vm.PushBoolean(L, trail.face_camera)
	case "Lifetime":
		vm.PushNumber(L, f64(trail.lifetime))
	case "LightEmission":
		vm.PushNumber(L, f64(trail.light_emission))
	case "LightInfluence":
		vm.PushNumber(L, f64(trail.light_influence))
	case "LocalTransparencyModifier":
		vm.PushNumber(L, f64(trail.local_transparency_modifier))
	case "MaxLength":
		vm.PushNumber(L, f64(trail.max_length))
	case "MinLength":
		vm.PushNumber(L, f64(trail.min_length))
	case "Texture", "TextureContent":
		vm.PushString(L, trail.texture)
	case "TextureLength":
		vm.PushNumber(L, f64(trail.texture_length))
	case "TextureMode":
		_ = enums.Push_Item_By_Value(L, enum_registry, "TextureMode", i64(trail.texture_mode))
	case "Transparency":
		datatypes.Push_NumberSequence(L, datatype_registry, trail.transparency)
	case "WidthScale":
		datatypes.Push_NumberSequence(L, datatype_registry, trail.width_scale)
	case "Clear":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

Trail_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	trail := cast(^Trail)object
	switch key {
	case "Attachment0", "Attachment1":
		value := object_from_argument(L, value_index)
		if !vm.IsNil(L, value_index) &&
		   (value == nil || value.destroyed || !Is_A_Class(value, &Attachment_Class)) {
			return false
		}
		if key == "Attachment0" {trail.attachment0 = value} else {trail.attachment1 = value}
		clear(&trail.samples)
	case "Brightness":
		trail.brightness = trail_number(L, value_index, 0, 10000)
	case "Color":
		value := datatypes.ColorSequence_Clone(
			datatypes.Arg_ColorSequence(L, value_index, datatype_registry),
		)
		datatypes.ColorSequence_Destroy(trail.color)
		trail.color = value
	case "Enabled":
		trail.enabled = vm.ArgBoolean(L, value_index)
	case "FaceCamera":
		trail.face_camera = vm.ArgBoolean(L, value_index)
	case "Lifetime":
		trail.lifetime = trail_number(L, value_index, 0, 20)
	case "LightEmission":
		trail.light_emission = trail_number(L, value_index, 0, 1)
	case "LightInfluence":
		trail.light_influence = trail_number(L, value_index, 0, 1)
	case "LocalTransparencyModifier":
		trail.local_transparency_modifier = trail_number(L, value_index, 0, 1)
	case "MaxLength":
		trail.max_length = trail_number(L, value_index, 0, 100000)
	case "MinLength":
		trail.min_length = trail_number(L, value_index, 0, 100000)
	case "Texture", "TextureContent":
		texture := vm.ArgString(L, value_index)
		if texture != trail.texture {
			Trail_Release_Texture(trail)
			delete(trail.texture)
			trail.texture = strings.clone(texture)
		}
	case "TextureLength":
		trail.texture_length = trail_number(L, value_index, 0.001, 100000)
	case "TextureMode":
		item := enums.Arg_Item(L, value_index, enum_registry, "TextureMode")
		trail.texture_mode = enums.TextureMode(item.value)
	case "Transparency":
		value := datatypes.NumberSequence_Clone(
			datatypes.Arg_NumberSequence(L, value_index, datatype_registry),
		)
		datatypes.NumberSequence_Destroy(trail.transparency)
		trail.transparency = value
	case "WidthScale":
		value := datatypes.NumberSequence_Clone(
			datatypes.Arg_NumberSequence(L, value_index, datatype_registry),
		)
		datatypes.NumberSequence_Destroy(trail.width_scale)
		trail.width_scale = value
	case:
		return false
	}
	return true
}

Trail_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if method != "Clear" {return 0, false}
	trail := cast(^Trail)object
	trail.clear_requested = true
	return 0, true
}

Trail_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^Trail)source
	dst := cast(^Trail)destination
	dst.attachment0 = src.attachment0
	dst.attachment1 = src.attachment1
	dst.brightness = src.brightness
	dst.enabled = src.enabled
	dst.face_camera = src.face_camera
	dst.lifetime = src.lifetime
	dst.light_emission = src.light_emission
	dst.light_influence = src.light_influence
	dst.local_transparency_modifier = src.local_transparency_modifier
	dst.max_length = src.max_length
	dst.min_length = src.min_length
	delete(dst.texture)
	dst.texture = strings.clone(src.texture)
	dst.texture_length = src.texture_length
	dst.texture_mode = src.texture_mode
	datatypes.ColorSequence_Destroy(dst.color)
	dst.color = datatypes.ColorSequence_Clone(src.color)
	datatypes.NumberSequence_Destroy(dst.transparency)
	dst.transparency = datatypes.NumberSequence_Clone(src.transparency)
	datatypes.NumberSequence_Destroy(dst.width_scale)
	dst.width_scale = datatypes.NumberSequence_Clone(src.width_scale)
}

trail_attachment_point :: proc(attachment: ^Object) -> datatypes.Vector3 {
	return datatypes.CFrame_Position(Attachment_World_Frame(cast(^Attachment)attachment))
}

trail_update_samples :: proc(trail: ^Trail, time: f64, active: bool) -> bool {
	changed := false
	if trail.clear_requested {
		clear(&trail.samples)
		trail.clear_requested = false
		changed = true
	}
	lifetime := f64(max(trail.lifetime, 0))
	first_live := 0
	for first_live < len(trail.samples) && time - trail.samples[first_live].time > lifetime {
		first_live += 1
	}
	if first_live > 0 {
		remove_range(&trail.samples, 0, first_live)
		changed = true
	}
	if !active {return changed || len(trail.samples) > 0}
	a := trail_attachment_point(trail.attachment0)
	b := trail_attachment_point(trail.attachment1)
	if !beam_finite_vector(a) || !beam_finite_vector(b) {return changed}
	center := datatypes.Vec3_Multiply(datatypes.Vec3_Add(a, b), 0.5)
	count := len(trail.samples)
	if count >= 2 {
		previous := trail.samples[count - 2]
		previous_center := datatypes.Vec3_Multiply(datatypes.Vec3_Add(previous.a, previous.b), 0.5)
		moved := datatypes.Vec3_Magnitude(datatypes.Vec3_Subtract(center, previous_center))
		if moved < f64(trail.min_length) {
			trail.samples[count - 1] = Trail_Sample{a, b, time}
			return true
		}
	}
	if count >= TRAIL_MAX_SAMPLES {
		ordered_remove(&trail.samples, 0)
	}
	append(&trail.samples, Trail_Sample{a, b, time})
	if trail.max_length > 0 {
		total: f64
		for index := len(trail.samples) - 1; index > 0; index -= 1 {
			left := trail.samples[index]
			right := trail.samples[index - 1]
			total += datatypes.Vec3_Magnitude(
				datatypes.Vec3_Subtract(
					datatypes.Vec3_Multiply(datatypes.Vec3_Add(left.a, left.b), 0.5),
					datatypes.Vec3_Multiply(datatypes.Vec3_Add(right.a, right.b), 0.5),
				),
			)
			if total > f64(trail.max_length) {
				remove_range(&trail.samples, 0, index - 1)
				break
			}
		}
	}
	return true
}

trail_load_texture :: proc(trail: ^Trail, ctx: ^kineffi.KineFilamentContext) {
	if trail == nil || ctx == nil || trail.texture == "" {return}
	if trail.texture_context != ctx {
		Trail_Release_Texture(trail)
		trail.texture_context = ctx
	}
	if trail.native_texture != nil {return}
	renderer := Renderer_Object {
		Filament = ctx,
	}
	trail.native_texture = Decal_Load_Native_Texture(trail.texture, &renderer, "Trail texture")
}

Trail_Draw_Item :: proc(
	trail: ^Trail,
	root: ^Object,
	ctx: ^kineffi.KineFilamentContext,
	time: f64,
) -> (
	kineffi.KineFilamentDrawItem,
	bool,
) {
	if trail == nil || root == nil || ctx == nil {return {}, false}
	active :=
		trail.enabled &&
		trail.attachment0 != nil &&
		trail.attachment1 != nil &&
		!trail.attachment0.destroyed &&
		!trail.attachment1.destroyed &&
		Is_A_Class(trail.attachment0, &Attachment_Class) &&
		Is_A_Class(trail.attachment1, &Attachment_Class) &&
		Is_Descendant_Of(trail.attachment0, root) &&
		Is_Descendant_Of(trail.attachment1, root)
	if !trail_update_samples(trail, time, active) {
		Trail_Release_Mesh(trail)
		return {}, false
	}
	count := len(trail.samples)
	if count < 2 {
		Trail_Release_Mesh(trail)
		return {}, false
	}

	vertices: [2 * TRAIL_MAX_SAMPLES][8]f32
	colors: [2 * TRAIL_MAX_SAMPLES][4]f32
	indices: [(TRAIL_MAX_SAMPLES - 1) * 6]u32
	origin := trail.samples[count - 1].a
	lifetime := f64(max(trail.lifetime, 0.0001))
	length: f64
	for index in 1 ..< count {
		length += datatypes.Vec3_Magnitude(
			datatypes.Vec3_Subtract(trail.samples[index].a, trail.samples[index - 1].a),
		)
	}
	distance: f64
	for offset in 0 ..< count {
		sample := trail.samples[count - 1 - offset]
		if offset > 0 {
			newer := trail.samples[count - offset]
			distance += datatypes.Vec3_Magnitude(datatypes.Vec3_Subtract(sample.a, newer.a))
		}
		age := f32(clamp((time - sample.time) / lifetime, 0, 1))
		width, _ := datatypes.NumberSequence_At(trail.width_scale, age)
		center := datatypes.Vec3_Multiply(datatypes.Vec3_Add(sample.a, sample.b), 0.5)
		half := datatypes.Vec3_Multiply(datatypes.Vec3_Subtract(sample.b, sample.a), 0.5 * f64(width))
		ends := [2]datatypes.Vector3 {
			datatypes.Vec3_Subtract(center, half),
			datatypes.Vec3_Add(center, half),
		}
		along := f32(age)
		if trail.texture_mode == .Wrap || trail.texture_mode == .Static {
			along = f32(distance / f64(max(trail.texture_length, 0.001)))
		} else if length > 0.000001 {
			along = f32(distance / length)
		}
		transparency, _ := datatypes.NumberSequence_At(trail.transparency, age)
		alpha := f32(clamp((1 - transparency) * (1 - trail.local_transparency_modifier), 0, 1))
		tint := datatypes.ColorSequence_At(trail.color, age)
		for side in 0 ..< 2 {
			position := ends[side]
			vertex := offset * 2 + side
			vertices[vertex] = {
				f32(position.x - origin.x),
				f32(position.y - origin.y),
				f32(position.z - origin.z),
				0,
				1,
				0,
				f32(side),
				along,
			}
			colors[vertex] = {tint.R, tint.G, tint.B, alpha}
		}
	}
	for segment in 0 ..< count - 1 {
		a := u32(segment * 2)
		base := segment * 6
		indices[base + 0] = a
		indices[base + 1] = a + 2
		indices[base + 2] = a + 1
		indices[base + 3] = a + 1
		indices[base + 4] = a + 2
		indices[base + 5] = a + 3
	}

	Trail_Release_Mesh(trail)
	trail.mesh = kineffi.Kine_Filament_CreateCustomMeshEx32(
		ctx,
		&vertices[0][0],
		&colors[0][0],
		i32(count * 2),
		&indices[0],
		i32((count - 1) * 6),
	)
	if trail.mesh == nil {return {}, false}
	kineffi.Kine_Filament_SetMeshDoubleSided(trail.mesh)
	trail.mesh_context = ctx
	trail.mesh_revision += 1
	trail_load_texture(trail, ctx)

	return kineffi.KineFilamentDrawItem {
			mesh = trail.mesh,
			tex = trail.native_texture,
			transform = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1},
			r = trail.brightness,
			g = trail.brightness,
			b = trail.brightness,
			transmission = 1.0,
			materialKind = kineffi.KINE_MAT_FADE,
			flags = kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
			worldPosition = {origin.x, origin.y, origin.z},
		},
		true
}

Register_Trail :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Trail_Class,
		Trail_construct,
		Trail_destroy,
		get = Trail_get,
		set = Trail_set,
		namecall = Trail_namecall,
		clone = Trail_clone,
		properties = []string {
			"Attachment0",
			"Attachment1",
			"Brightness",
			"Color",
			"Enabled",
			"FaceCamera",
			"Lifetime",
			"LightEmission",
			"LightInfluence",
			"LocalTransparencyModifier",
			"MaxLength",
			"MinLength",
			"Texture",
			"TextureContent",
			"TextureLength",
			"TextureMode",
			"Transparency",
			"WidthScale",
		},
		methods = []string{"Clear"},
	)
}
