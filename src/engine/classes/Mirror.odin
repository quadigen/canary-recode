package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"

Mirror_Class := Class_Info {
	name   = "Mirror",
	parent = &Instance_Class,
}

Mirror :: struct {
	using object: Object,
	enabled:      bool,
	face:         enums.NormalId,
	color:        datatypes.Color3,
	reflectivity: f32,
	resolution:   f32,
	shadows:      bool,
	max_distance: f32,
}

mirror_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	mirror := new(Mirror)
	mirror.object = Object_Init(&Mirror_Class, "Mirror")
	mirror.enabled = true
	mirror.face = .Front
	mirror.color = {1, 1, 1}
	mirror.reflectivity = 0.95
	mirror.resolution = 0.75
	mirror.max_distance = 200
	return &mirror.object
}

mirror_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Object_Destroy(object)
	free(cast(^Mirror)object)
}

mirror_clone :: proc(source, destination: ^Object) {
	src, dst := cast(^Mirror)source, cast(^Mirror)destination
	dst.enabled = src.enabled
	dst.face = src.face
	dst.color = src.color
	dst.reflectivity = src.reflectivity
	dst.resolution = src.resolution
	dst.shadows = src.shadows
	dst.max_distance = src.max_distance
}

Surface_Effect_Number :: proc(L: ^vm.State, index: int, minimum, maximum: f32) -> f32 {
	value := f32(vm.ArgNumber(L, index))
	if math.is_nan(value) {
		_ = vm.RaiseError(L, "Expected a number, not NaN")
		return minimum
	}
	return clamp(value, minimum, maximum)
}

Surface_Effect_Part :: proc(object: ^Object) -> ^Part {
	parent := object.parent
	if parent == nil || parent.destroyed || !Is_A(parent, "Part") {return nil}
	for ancestor := parent.parent; ancestor != nil; ancestor = ancestor.parent {
		if Is_A(ancestor, "Workspace") {return cast(^Part)parent}
		if Is_A_Class(ancestor, &ViewportFrame_Class) {return nil}
	}
	return nil
}

mirror_get :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	mirror := cast(^Mirror)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, mirror.enabled)
	case "Face":
		_ = enums.Push_Item_By_Value(L, enum_registry, "NormalId", i64(mirror.face))
	case "Color":
		datatypes.Push_Color3(L, types, mirror.color)
	case "Reflectivity":
		vm.PushNumber(L, f64(mirror.reflectivity))
	case "Resolution":
		vm.PushNumber(L, f64(mirror.resolution))
	case "Shadows":
		vm.PushBoolean(L, mirror.shadows)
	case "MaxDistance":
		vm.PushNumber(L, f64(mirror.max_distance))
	case:
		return false
	}
	return true
}

mirror_set :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	mirror := cast(^Mirror)object
	switch key {
	case "Enabled":
		mirror.enabled = vm.ArgBoolean(L, index)
	case "Face":
		item := enums.Arg_Item(L, index, enum_registry, "NormalId")
		mirror.face = enums.NormalId(item.value)
	case "Color":
		mirror.color = datatypes.Arg_Color3(L, index, types)
	case "Reflectivity":
		mirror.reflectivity = Surface_Effect_Number(L, index, 0, 1)
	case "Resolution":
		mirror.resolution = Surface_Effect_Number(L, index, 0.1, 1)
	case "Shadows":
		mirror.shadows = vm.ArgBoolean(L, index)
	case "MaxDistance":
		mirror.max_distance = Surface_Effect_Number(L, index, 0, 100000)
	case:
		return false
	}
	Render_3D_Mark_Dirty()
	return true
}

Mirror_Face_Item :: proc(part: ^Part, mirror: ^Mirror) -> kineffi.KineFilamentMirrorItem {
	c := part.cframe
	x := datatypes.Vector3{c.r00, c.r10, c.r20}
	y := datatypes.Vector3{c.r01, c.r11, c.r21}
	z := datatypes.Vector3{c.r02, c.r12, c.r22}
	right, up, normal: datatypes.Vector3
	width, height, depth: f64
	switch mirror.face {
	case .Right:
		right, up, normal = datatypes.Vec3_Multiply(z, -1), y, x
		width, height, depth = part.size.z, part.size.y, part.size.x
	case .Left:
		right, up, normal = z, y, datatypes.Vec3_Multiply(x, -1)
		width, height, depth = part.size.z, part.size.y, part.size.x
	case .Top:
		right, up, normal = x, datatypes.Vec3_Multiply(z, -1), y
		width, height, depth = part.size.x, part.size.z, part.size.y
	case .Bottom:
		right, up, normal = x, z, datatypes.Vec3_Multiply(y, -1)
		width, height, depth = part.size.x, part.size.z, part.size.y
	case .Back:
		right, up, normal = x, y, z
		width, height, depth = part.size.x, part.size.y, part.size.z
	case .Front:
		right, up, normal = datatypes.Vec3_Multiply(x, -1), y, datatypes.Vec3_Multiply(z, -1)
		width, height, depth = part.size.x, part.size.y, part.size.z
	}
	center := datatypes.Vec3_Add(
		datatypes.Vector3{c.x, c.y, c.z},
		datatypes.Vec3_Multiply(normal, depth * 0.5),
	)
	return {
		id = u64(uintptr(mirror)),
		position = {center.x, center.y, center.z},
		right = {f32(right.x), f32(right.y), f32(right.z)},
		up = {f32(up.x), f32(up.y), f32(up.z)},
		normal = {f32(normal.x), f32(normal.y), f32(normal.z)},
		size = {f32(width), f32(height)},
		tint = {mirror.color.R, mirror.color.G, mirror.color.B},
		reflectivity = mirror.reflectivity,
		resolution = mirror.resolution,
		shadows = u32(mirror.shadows),
	}
}

Mirror_Render :: proc(registry: ^Registry, renderer: ^Renderer_Object) {
	if renderer == nil || renderer.Filament == nil {return}
	descriptor := Find_Class(registry, "Mirror")
	if descriptor == nil {return}
	items := make([dynamic]kineffi.KineFilamentMirrorItem, context.temp_allocator)
	camera := cast(^Camera)renderer.ActiveCamera
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		mirror := cast(^Mirror)object
		if !mirror.enabled || mirror.reflectivity <= 0 {continue}
		part := Surface_Effect_Part(object)
		if part == nil {continue}
		item := Mirror_Face_Item(part, mirror)
		if camera != nil && mirror.max_distance > 0 {
			offset := datatypes.Vec3_Subtract(
				datatypes.CFrame_Position(camera.CFrame),
				datatypes.Vector3{item.position[0], item.position[1], item.position[2]},
			)
			reach := f64(mirror.max_distance + max(item.size[0], item.size[1]) * 0.5)
			if datatypes.Vec3_Magnitude(offset) > reach {continue}
		}
		append(&items, item)
	}
	kineffi.Kine_Filament_SetMirrors(renderer.Filament, raw_data(items), u32(len(items)))
}

Register_Mirror :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Mirror_Class,
		mirror_construct,
		mirror_destroy,
		get = mirror_get,
		set = mirror_set,
		clone = mirror_clone,
		properties = []string {
			"Enabled",
			"Face",
			"Color",
			"Reflectivity",
			"Resolution",
			"Shadows",
			"MaxDistance",
		},
	)
}
