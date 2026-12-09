package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"


adornment_cone: ^kineffi.KineFilamentMesh

ConeHandleAdornment_Class := Class_Info {
	name   = "ConeHandleAdornment",
	parent = &ValueBase_Class,
}

ConeHandleAdornment :: struct {
	using object:       Object,
	adornee:            ^Object,
	color:              datatypes.Color3,
	transparency:       f32,
	height:             f32,
	radius:             f32,
	cframe:             datatypes.CFrame,
	shading:            enums.AdornShading,
	z_index:            i32,
	always_on_top:      bool,
	adorn_culling_mode: enums.AdornCullingMode,
}

ConeHandleAdornment_Init :: proc() -> ConeHandleAdornment {
	return ConeHandleAdornment {
		object = Object_Init(&ConeHandleAdornment_Class),
		color = datatypes.Color3{0, 1, 0},
		height = 1,
		radius = 0.5,
		cframe = datatypes.CFrame_Identity,
		shading = .Default,
		adorn_culling_mode = .Automatic,
	}
}

ConeHandleAdornment_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	value := new(ConeHandleAdornment)
	value^ = ConeHandleAdornment_Init()
	value.name = "ConeHandleAdornment"
	return &value.object
}

ConeHandleAdornment_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Object_Destroy(object)
	free(cast(^ConeHandleAdornment)object)
}

ConeHandleAdornment_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	adornment := cast(^ConeHandleAdornment)object
	switch key {
	case "Adornee":
		Push_Object(L, adornment.adornee)
	case "Color3":
		datatypes.Push_Color3(L, datatype_registry, adornment.color)
	case "Transparency":
		vm.PushNumber(L, f64(adornment.transparency))
	case "Height":
		vm.PushNumber(L, f64(adornment.height))
	case "Radius":
		vm.PushNumber(L, f64(adornment.radius))
	case "CFrame":
		datatypes.Push_CFrame(L, datatype_registry, adornment.cframe)
	case "Shading":
		return enums.Push_Item_By_Value(L, enum_registry, "AdornShading", i64(adornment.shading))
	case "ZIndex":
		vm.PushNumber(L, f64(adornment.z_index))
	case "AlwaysOnTop":
		vm.PushBoolean(L, adornment.always_on_top)
	case "AdornCullingMode":
		return enums.Push_Item_By_Value(
			L,
			enum_registry,
			"AdornCullingMode",
			i64(adornment.adorn_culling_mode),
		)
	case:
		return false
	}
	return true
}

ConeHandleAdornment_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	adornment := cast(^ConeHandleAdornment)object
	switch key {
	case "Adornee":
		adornment.adornee = object_from_argument(L, value_index)
	case "Color3":
		adornment.color = datatypes.Arg_Color3(L, value_index, datatype_registry)
	case "Transparency":
		adornment.transparency = clamp(f32(vm.ArgNumber(L, value_index)), 0, 1)
	case "Height":
		adornment.height = f32(vm.ArgNumber(L, value_index))
	case "Radius":
		adornment.radius = f32(vm.ArgNumber(L, value_index))
	case "CFrame":
		adornment.cframe = datatypes.Arg_CFrame(L, value_index, datatype_registry)
	case "Shading":
		adornment.shading = enums.AdornShading(
			enums.Arg_Item(L, value_index, enum_registry, "AdornShading").value,
		)
	case "ZIndex":
		adornment.z_index = i32(clamp(vm.ArgNumber(L, value_index), -100000, 100000))
	case "AlwaysOnTop":
		adornment.always_on_top = vm.ArgBoolean(L, value_index)
	case "AdornCullingMode":
		adornment.adorn_culling_mode = enums.AdornCullingMode(
			enums.Arg_Item(L, value_index, enum_registry, "AdornCullingMode").value,
		)
	case:
		return false
	}
	return true
}

ConeHandleAdornment_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^ConeHandleAdornment)source
	dst := cast(^ConeHandleAdornment)destination
	dst.adornee = src.adornee
	dst.color = src.color
	dst.transparency = src.transparency
	dst.height = src.height
	dst.radius = src.radius
	dst.cframe = src.cframe
	dst.shading = src.shading
	dst.z_index = src.z_index
	dst.always_on_top = src.always_on_top
	dst.adorn_culling_mode = src.adorn_culling_mode
}


cone_adornment_matrix :: proc(
	part: ^Part,
	local_cf: datatypes.CFrame,
	height, radius: f32,
) -> [16]f64 {
	world := local_cf
	if part != nil {world = datatypes.CFrame_Mul_CFrame(part.cframe, local_cf)}
	d := radius * 2
	return [16]f64 {
		f64(world.r00 * f64(d)),
		f64(world.r01 * f64(height)),
		f64(world.r02 * f64(d)),
		f64(world.x),
		f64(world.r10 * f64(d)),
		f64(world.r11 * f64(height)),
		f64(world.r12 * f64(d)),
		f64(world.y),
		f64(world.r20 * f64(d)),
		f64(world.r21 * f64(height)),
		f64(world.r22 * f64(d)),
		f64(world.z),
		0,
		0,
		0,
		1,
	}
}

ConeHandleAdornment_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	adornment := cast(^ConeHandleAdornment)object
	if ctx == nil || ctx.renderer == nil || ctx.renderer.Filament == nil {return}

	if adornment.transparency >= 1 || adornment.radius <= 0 || adornment.height <= 0 {return}
	target := adornment.adornee
	if target == nil {target = adornment.parent}
	if target == nil {return}
	part: ^Part
	if Is_A(target, "Part") {
		part = cast(^Part)target
	} else if !Is_A(target, "Terrain") {
		return
	}

	if adornment_cone == nil {
		adornment_cone = kineffi.Kine_Filament_CreateMesh(
			ctx.renderer.Filament,
			kineffi.KINE_MESH_PYRAMID,
		)
	}

	xf := cone_adornment_matrix(part, adornment.cframe, adornment.height, adornment.radius)
	kineffi.Kine_Filament_DrawGizmoWireMesh(
		ctx.renderer.Filament,
		adornment_cone,
		&xf[0],
		adornment.color.R,
		adornment.color.G,
		adornment.color.B,
		0.03,
		30,
	)
}

Register_ConeHandleAdornment :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ConeHandleAdornment_Class,
		ConeHandleAdornment_construct,
		ConeHandleAdornment_destroy,
		get = ConeHandleAdornment_get,
		set = ConeHandleAdornment_set,
		clone = ConeHandleAdornment_clone,
		_step = ConeHandleAdornment_step,
		_step_phase = .Render_3D,
		properties = []string {
			"Adornee",
			"Color3",
			"Transparency",
			"Height",
			"Radius",
			"CFrame",
			"Shading",
			"ZIndex",
			"AlwaysOnTop",
			"AdornCullingMode",
		},
	)
}
