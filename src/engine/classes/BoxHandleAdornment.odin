package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

adornment_cube: ^kineffi.KineFilamentMesh

BoxHandleAdornment_Class := Class_Info {
	name   = "BoxHandleAdornment",
	parent = &ValueBase_Class,
}

BoxHandleAdornment :: struct {
	using object: Object,
	adornee:      ^Object,
	color:        datatypes.Color3,
	enabled:      bool,
}

BoxHandleAdornment_Init :: proc() -> BoxHandleAdornment {
	return BoxHandleAdornment {
		object = Object_Init(&BoxHandleAdornment_Class),
		color = datatypes.Color3{0, 1, 0},
	}
}

BoxHandleAdornment_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	value := new(BoxHandleAdornment)
	value^ = BoxHandleAdornment_Init()
	value.name = "BoxHandleAdornment"
	return &value.object
}

BoxHandleAdornment_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Object_Destroy(object)
	free(cast(^BoxHandleAdornment)object)
}

BoxHandleAdornment_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	adornment := cast(^BoxHandleAdornment)object
	switch key {
	case "Adornee":
		Push_Object(L, adornment.adornee)
	case "Enabled":
		vm.PushBoolean(L, adornment.enabled)
	case "Color3", "Color":
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, adornment.color)
	case:
		return false
	}
	return true
}

BoxHandleAdornment_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	adornment := cast(^BoxHandleAdornment)object
	switch key {
	case "Adornee":
		adornment.adornee = object_from_argument(L, value_index)
	case "Color3", "Color":
		if datatype_registry == nil {return false}
		adornment.color = datatypes.Arg_Color3(L, value_index, datatype_registry)
	case "Enabled":
		adornment.enabled = vm.ArgBoolean(L, value_index)
	case:
		return false
	}
	return true
}

BoxHandleAdornment_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^BoxHandleAdornment)source
	dst := cast(^BoxHandleAdornment)destination

	dst.adornee = src.adornee
	dst.color = src.color
	dst.enabled = src.enabled
}

BoxHandleAdornment_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	if ctx == nil || ctx.renderer == nil || ctx.renderer.Filament == nil {return}
	adornment := cast(^BoxHandleAdornment)object

	target := adornment.adornee
	if target == nil {target = adornment.parent}
	if target == nil || !Is_A(target, "Part") {return}
	if adornment.enabled != true {return}
	part := cast(^Part)target

	if adornment_cube == nil {
		adornment_cube = kineffi.Kine_Filament_CreateMesh(
			ctx.renderer.Filament,
			kineffi.KINE_MESH_CUBE,
		)
	}

	// The outline follows the part's full CFrame, including orientation.
	pad: f64 = 0.05
	cframe := part.cframe
	sx := part.size.x + pad
	sy := part.size.y + pad
	sz := part.size.z + pad
	xf := [16]f64 {
		cframe.r00 * sx,
		cframe.r01 * sy,
		cframe.r02 * sz,
		cframe.x,
		cframe.r10 * sx,
		cframe.r11 * sy,
		cframe.r12 * sz,
		cframe.y,
		cframe.r20 * sx,
		cframe.r21 * sy,
		cframe.r22 * sz,
		cframe.z,
		0,
		0,
		0,
		1,
	}

	kineffi.Kine_Filament_DrawGizmoWireMesh(
		ctx.renderer.Filament,
		adornment_cube,
		&xf[0],
		adornment.color.R,
		adornment.color.G,
		adornment.color.B,
		0.03,
		30,
	)
}

Register_BoxHandleAdornment :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&BoxHandleAdornment_Class,
		BoxHandleAdornment_construct,
		BoxHandleAdornment_destroy,
		get = BoxHandleAdornment_get,
		set = BoxHandleAdornment_set,
		clone = BoxHandleAdornment_clone,
		_step = BoxHandleAdornment_step,
		_step_phase = .Render_3D,
		properties = []string{"Adornee", "Color3", "Color", "Enabled"},
	)
}
