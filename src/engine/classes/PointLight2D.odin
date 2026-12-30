package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

PointLight2D_Class := Class_Info {
	name   = "PointLight2D",
	parent = &WorldObject2D_Class,
}

PointLight2D :: struct {
	using world_object: WorldObject2D,
	enabled:            bool,
	color:              datatypes.Color3,
	brightness:         f32,
	range:              f32,
	height:             f32,
}

World2D_Light :: struct {
	position: [2]f32,
	height:   f32,
	range:    f32,
	color:    [3]f32,
}

point_lights_2d: [dynamic]^PointLight2D

PointLight2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {
	n := new(PointLight2D)
	n.world_object = WorldObject2D_Init(&PointLight2D_Class)
	n.name = "PointLight2D"
	n.enabled = true
	n.color = {1, 1, 1}
	n.brightness = 1
	n.range = 200
	n.height = 60
	append(&point_lights_2d, n)
	return &n.object
}

PointLight2D_destroy :: proc(o: ^Object, r: ^Renderer_Object) {
	light := cast(^PointLight2D)o
	for entry, i in point_lights_2d {
		if entry == light {
			unordered_remove(&point_lights_2d, i)
			break
		}
	}
	if len(point_lights_2d) == 0 {
		delete(point_lights_2d)
		point_lights_2d = nil
	}
	GuiObject_Free_Signals(&light.gui)
	Object_Destroy(o)
	free(light)
}

PointLight2D_get :: proc(
	L: ^vm.State,
	o: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
) -> bool {
	n := cast(^PointLight2D)o
	switch key {
	case "Enabled":
		vm.PushBoolean(L, n.enabled)
	case "Color":
		if dr == nil {return false}
		datatypes.Push_Color3(L, dr, n.color)
	case "Brightness":
		vm.PushNumber(L, f64(n.brightness))
	case "Range":
		vm.PushNumber(L, f64(n.range))
	case "Height":
		vm.PushNumber(L, f64(n.height))
	case:
		return GuiObject_get(L, o, dr, er, key)
	}
	return true
}

PointLight2D_set :: proc(
	L: ^vm.State,
	o: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	n := cast(^PointLight2D)o
	switch key {
	case "Enabled":
		n.enabled = vm.ArgBoolean(L, index)
	case "Color":
		if dr == nil {return false}
		n.color = datatypes.Arg_Color3(L, index, dr)
	case "Brightness", "Range", "Height":
		value := f32(vm.ArgNumber(L, index))
		if !part2d_finite(value) || (key != "Height" && value < 0) {
			_ = vm.RaiseError(
				L,
				"Height must be finite" if key == "Height" else "Brightness and Range must be finite and not negative",
			)
			return true
		}
		switch key {
		case "Brightness":
			n.brightness = value
		case "Range":
			n.range = value
		case "Height":
			n.height = value
		}
	case:
		return GuiObject_set(L, o, dr, er, key, index)
	}
	Gui_Render_Mark_Dirty()
	return true
}

PointLight2D_clone :: proc(src, dst: ^Object) {
	a, b := cast(^PointLight2D)src, cast(^PointLight2D)dst
	b.enabled, b.color, b.brightness, b.range, b.height =
		a.enabled, a.color, a.brightness, a.range, a.height
}

PointLight2D_active :: proc(light: ^PointLight2D, workspace: ^Object) -> bool {
	if !light.enabled || light.destroyed || light.brightness <= 0 || light.range <= 0 {return false}
	for p := &light.object; p != nil; p = p.parent {
		if p == workspace {return true}
		if Is_A_Class(p, &World2D_Class) && !(cast(^World2D)p).enabled {return false}
		if Is_A_Class(p, &GuiObject_Class) && !(cast(^GuiObject)p).visible {return false}
	}
	return false
}

PointLights2D_Collect :: proc(
	workspace, legacy: ^Object,
	ctx: ^Class_Step_Context,
	lights: ^[dynamic]World2D_Light,
) {
	for light in point_lights_2d {
		if !PointLight2D_active(light, workspace) &&
		   (legacy == nil || !PointLight2D_active(light, legacy)) {continue}
		position, _ := WorldObject2D_World_Point(&light.object, ctx, {})
		if !part2d_finite(position[0]) || !part2d_finite(position[1]) {continue}
		append(
			lights,
			World2D_Light {
				position = position,
				height = light.height,
				range = light.range,
				color = [3]f32{f32(light.color.R), f32(light.color.G), f32(light.color.B)} *
				light.brightness,
			},
		)
	}
}

Register_PointLight2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&PointLight2D_Class,
		PointLight2D_construct,
		PointLight2D_destroy,
		get = PointLight2D_get,
		set = PointLight2D_set,
		clone = PointLight2D_clone,
		properties = []string{"Enabled", "Color", "Brightness", "Range", "Height"},
	)
}
