package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

World2D_Class := Class_Info {
	name   = "World2D",
	parent = &Instance_Class,
}

World2D :: struct {
	using object: Object,
	enabled:      bool,
	ambient:      datatypes.Color3,
}

WORLD2D_DEFAULT_AMBIENT :: datatypes.Color3{0.3, 0.3, 0.3}

World2D_Ambient_For :: proc(object: ^Object) -> [4]f32 {
	ambient := WORLD2D_DEFAULT_AMBIENT
	for p := object; p != nil; p = p.parent {
		if Is_A_Class(p, &World2D_Class) {
			ambient = (cast(^World2D)p).ambient
			break
		}
	}
	return {f32(ambient.R), f32(ambient.G), f32(ambient.B), 0}
}

World2D_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	world := new(World2D)
	world.object = Object_Init(&World2D_Class)
	world.name = "World2D"
	world.enabled = true
	world.ambient = WORLD2D_DEFAULT_AMBIENT
	return &world.object
}

World2D_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Object_Destroy(object)
	free(cast(^World2D)object)
}

World2D_get :: proc(
	L: ^vm.State,
	object: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
) -> bool {
	if key == "Ambient" && dr != nil {
		datatypes.Push_Color3(L, dr, (cast(^World2D)object).ambient)
		return true
	}
	if key != "Enabled" {return false}
	vm.PushBoolean(L, (cast(^World2D)object).enabled)
	return true
}
World2D_set :: proc(
	L: ^vm.State,
	object: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	if key == "Ambient" && dr != nil {
		(cast(^World2D)object).ambient = datatypes.Arg_Color3(L, index, dr)
		return true
	}
	if key != "Enabled" {return false}
	(cast(^World2D)object).enabled = vm.ArgBoolean(L, index)
	return true
}
World2D_clone :: proc(src, dst: ^Object) {
	(cast(^World2D)dst).enabled = (cast(^World2D)src).enabled
	(cast(^World2D)dst).ambient = (cast(^World2D)src).ambient
}
Register_World2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&World2D_Class,
		World2D_construct,
		World2D_destroy,
		get = World2D_get,
		set = World2D_set,
		clone = World2D_clone,
		properties = []string{"Enabled", "Ambient"},
	)
}
