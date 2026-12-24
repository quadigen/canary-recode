package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

Distortion_Class := Class_Info {
	name   = "Distortion",
	parent = &Instance_Class,
}

Distortion :: struct {
	using object: Object,
	enabled:      bool,
	color:        datatypes.Color3,
	transparency: f32,
	strength:     f32,
	scale:        f32,
	speed:        f32,
	edge_fade:    f32,
}

distortion_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	distortion := new(Distortion)
	distortion.object = Object_Init(&Distortion_Class, "Distortion")
	distortion.enabled = true
	distortion.color = {1, 1, 1}
	distortion.strength = 0.3
	distortion.scale = 1
	distortion.speed = 1
	distortion.edge_fade = 0.5
	return &distortion.object
}

distortion_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Object_Destroy(object)
	free(cast(^Distortion)object)
}

distortion_clone :: proc(source, destination: ^Object) {
	src, dst := cast(^Distortion)source, cast(^Distortion)destination
	dst.enabled = src.enabled
	dst.color = src.color
	dst.transparency = src.transparency
	dst.strength = src.strength
	dst.scale = src.scale
	dst.speed = src.speed
	dst.edge_fade = src.edge_fade
}

distortion_get :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	distortion := cast(^Distortion)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, distortion.enabled)
	case "Color":
		datatypes.Push_Color3(L, types, distortion.color)
	case "Transparency":
		vm.PushNumber(L, f64(distortion.transparency))
	case "Strength":
		vm.PushNumber(L, f64(distortion.strength))
	case "Scale":
		vm.PushNumber(L, f64(distortion.scale))
	case "Speed":
		vm.PushNumber(L, f64(distortion.speed))
	case "EdgeFade":
		vm.PushNumber(L, f64(distortion.edge_fade))
	case:
		return false
	}
	return true
}

distortion_set :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	distortion := cast(^Distortion)object
	switch key {
	case "Enabled":
		distortion.enabled = vm.ArgBoolean(L, index)
	case "Color":
		distortion.color = datatypes.Arg_Color3(L, index, types)
	case "Transparency":
		distortion.transparency = Surface_Effect_Number(L, index, 0, 1)
	case "Strength":
		distortion.strength = Surface_Effect_Number(L, index, 0, 10)
	case "Scale":
		distortion.scale = Surface_Effect_Number(L, index, 0.01, 100)
	case "Speed":
		distortion.speed = Surface_Effect_Number(L, index, 0, 100)
	case "EdgeFade":
		distortion.edge_fade = Surface_Effect_Number(L, index, 0, 1)
	case:
		return false
	}
	Render_3D_Mark_Dirty()
	return true
}

distortion_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	distortion := cast(^Distortion)object
	if ctx == nil || ctx.renderer == nil || ctx.renderer.Filament == nil {return}
	if !distortion.enabled || distortion.transparency >= 1 {return}
	part := Surface_Effect_Part(object)
	if part == nil || Highlight_Part_Mesh_Provider == nil {return}
	rounded := part.shape == .Ball && !Is_A(&part.object, "MeshPart")
	mesh := Highlight_Part_Mesh_Provider(
		ctx.data_model,
		ctx.renderer.Filament,
		rounded ? .Ball : .Block,
	)
	if mesh == nil {return}
	transform := highlight_transform(part)
	position := [3]f64{part.cframe.x, part.cframe.y, part.cframe.z}
	tint := [3]f32{distortion.color.R, distortion.color.G, distortion.color.B}
	kineffi.Kine_Filament_DrawDistortion(
		ctx.renderer.Filament,
		mesh,
		&transform[0],
		&position[0],
		&tint[0],
		1 - distortion.transparency,
		distortion.strength,
		1 / distortion.scale,
		distortion.speed,
		distortion.edge_fade,
		rounded,
	)
}

Register_Distortion :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Distortion_Class,
		distortion_construct,
		distortion_destroy,
		get = distortion_get,
		set = distortion_set,
		clone = distortion_clone,
		_step = distortion_step,
		_step_phase = .Render_3D,
		properties = []string {
			"Enabled",
			"Color",
			"Transparency",
			"Strength",
			"Scale",
			"Speed",
			"EdgeFade",
		},
	)
}
