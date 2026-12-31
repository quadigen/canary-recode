package classes

import datatypes "../datatypes"
import enums "../enum"
import guilib "../gui"
import vm "../vm"
import "core:math"


WorldObject2D_Class := Class_Info {
	name   = "WorldObject2D",
	parent = &GuiObject_Class,
}
Attachment2D_Class := Class_Info {
	name   = "Attachment2D",
	parent = &WorldObject2D_Class,
}
Camera2D_Class := Class_Info {
	name   = "Camera2D",
	parent = &WorldObject2D_Class,
}

WorldObject2D :: struct {
	using gui: GuiObject,
}
Attachment2D :: struct {
	using world_object: WorldObject2D,
}
Camera2D :: struct {
	using world_object: WorldObject2D,
	enabled:            bool,
	zoom:               f32,
	camera_subject:     ^Object,
	view_center:        [2]f32,
	view_rotation:      f32,
	view_size:          [2]f32,
}

WorldObject2D_Init :: proc(info: ^Class_Info) -> WorldObject2D {
	gui := GuiObject_Init()
	gui.object.class = info
	gui.bg_transparency = 1
	gui.size = {}
	return WorldObject2D{gui = gui}
}
WorldObject2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {
	n := new(WorldObject2D)
	n^ = WorldObject2D_Init(&WorldObject2D_Class)
	n.name = "WorldObject2D"
	return &n.object
}
Attachment2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {
	n := new(Attachment2D)
	n.world_object = WorldObject2D_Init(&Attachment2D_Class)
	n.name = "Attachment2D"
	return &n.object
}
Camera2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {
	n := new(Camera2D)
	n.world_object = WorldObject2D_Init(&Camera2D_Class)
	n.name = "Camera2D"
	n.enabled = true
	n.zoom = 1
	Physics2D_Track_References(&n.object)
	append(&cameras_2d, n)
	return &n.object
}
WorldObject2D_destroy :: proc(o: ^Object, r: ^Renderer_Object) {
	GuiObject_Free_Signals(cast(^GuiObject)o); Object_Destroy(o); free(cast(^WorldObject2D)o)
}
Attachment2D_destroy :: proc(o: ^Object, r: ^Renderer_Object) {
	GuiObject_Free_Signals(cast(^GuiObject)o); Object_Destroy(o); free(cast(^Attachment2D)o)
}
Camera2D_destroy :: proc(o: ^Object, r: ^Renderer_Object) {
	for entry, i in cameras_2d {
		if entry == cast(^Camera2D)o {
			unordered_remove(&cameras_2d, i)
			break
		}
	}
	if len(cameras_2d) == 0 {
		delete(cameras_2d)
		cameras_2d = nil
	}
	Physics2D_Untrack_References(o)
	GuiObject_Free_Signals(cast(^GuiObject)o); Object_Destroy(o); free(cast(^Camera2D)o)
}
world2d_rotate :: proc(p: [2]f32, degrees: f32) -> [2]f32 {
	r := degrees * (math.PI / 180)
	c, s := math.cos(r), math.sin(r)
	return {p[0] * c - p[1] * s, p[0] * s + p[1] * c}
}

WorldObject2D_World_Point :: proc(
	o: ^Object,
	ctx: ^Class_Step_Context,
	local: [2]f32,
) -> (
	point: [2]f32,
	angle: f32,
) {
	x, y, _, _ := GuiObject_get_absolute_transform(o, ctx)
	point = {x + local[0], y + local[1]}
	for p := o; p != nil; p = p.parent {
		if !Is_A_Class(p, &GuiObject_Class) {continue}
		g := cast(^GuiObject)p
		rotation := f32(g.rotation)
		if rotation == 0 {continue}
		px, py, w, h := GuiObject_get_absolute_transform(p, ctx)
		center := [2]f32{px + w * 0.5, py + h * 0.5}
		point = center + world2d_rotate(point - center, rotation)
		angle += rotation
	}
	return
}
Camera2D_get :: proc(
	L: ^vm.State,
	o: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
) -> bool {
	n := cast(^Camera2D)o
	switch key {
	case "Enabled":
		vm.PushBoolean(L, n.enabled)
	case "Zoom":
		vm.PushNumber(L, f64(n.zoom))
	case "CameraSubject":
		Push_Object(L, n.camera_subject)
	case "WorldToScreenPoint", "ScreenToWorldPoint":
		vm.PushUserdataMethod(L, key)
	case:
		return GuiObject_get(L, o, dr, er, key)
	}
	return true
}
Camera2D_set :: proc(
	L: ^vm.State,
	o: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	n := cast(^Camera2D)o
	switch key {
	case "Enabled":
		n.enabled = vm.ArgBoolean(L, index)
	case "Zoom":
		v := f32(vm.ArgNumber(L, index))
		if !part2d_finite(v) ||
		   v <= 0 {_ = vm.RaiseError(L, "Camera2D.Zoom must be positive and finite"); return true}
		n.zoom = clamp(v, 0.01, 100)
	case "CameraSubject":
		if vm.IsNil(L, index) {
			n.camera_subject = nil
		} else {
			subject := object_from_argument(L, index)
			if subject == nil ||
			   !(Is_A_Class(subject, &GuiObject_Class) || Is_A_Class(subject, &Model2D_Class)) {
				_ = vm.RaiseError(L, "CameraSubject must be a 2D object or Model2D")
				return true
			}
			n.camera_subject = subject
		}
	case:
		return GuiObject_set(L, o, dr, er, key, index)
	}
	Gui_Render_Mark_Dirty()
	return true
}
Camera2D_clone :: proc(src, dst: ^Object) {
	a, b := cast(^Camera2D)src, cast(^Camera2D)dst
	b.enabled, b.zoom, b.camera_subject = a.enabled, a.zoom, a.camera_subject
}

Camera2D_Focus :: proc(n: ^Camera2D, ctx: ^Class_Step_Context) -> (point: [2]f32, rotation: f32) {
	point, rotation = WorldObject2D_World_Point(&n.object, ctx, {})
	subject := n.camera_subject
	if subject == nil || subject.destroyed {return}
	if Is_A_Class(subject, &Model2D_Class) {
		pivot := Model2D_Get_Pivot(cast(^Model2D)subject, ctx)
		return {f32(pivot.x), f32(pivot.y)}, rotation
	}
	if Is_A_Class(subject, &GuiObject_Class) {
		_, _, w, h := GuiObject_get_absolute_transform(subject, ctx)
		center, _ := WorldObject2D_World_Point(subject, ctx, {w * 0.5, h * 0.5})
		return center, rotation
	}
	return
}

Camera2D_World_To_Screen :: proc(n: ^Camera2D, world: [2]f32) -> [2]f32 {
	local := world2d_rotate(world - n.view_center, -n.view_rotation) * n.zoom
	return local + n.view_size * 0.5
}

Camera2D_Screen_To_World :: proc(n: ^Camera2D, screen: [2]f32) -> [2]f32 {
	local := (screen - n.view_size * 0.5) / max(n.zoom, 0.01)
	return world2d_rotate(local, n.view_rotation) + n.view_center
}

Camera2D_Update_View :: proc(n: ^Camera2D, ctx: ^Class_Step_Context) {
	point, rotation := Camera2D_Focus(n, ctx)
	if !part2d_finite(point[0]) || !part2d_finite(point[1]) || !part2d_finite(rotation) {return}
	n.view_center, n.view_rotation = point, rotation
	n.view_size = {f32(ctx.viewport_width), f32(ctx.viewport_height)}
}

Camera2D_namecall :: proc(
	L: ^vm.State,
	o: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if dr == nil ||
	   (method != "WorldToScreenPoint" && method != "ScreenToWorldPoint") {return 0, false}
	n := cast(^Camera2D)o
	p := datatypes.Arg_Vector2(L, 2, dr)
	result: [2]f32
	switch method {
	case "WorldToScreenPoint":
		result = Camera2D_World_To_Screen(n, {p.X, p.Y})
	case "ScreenToWorldPoint":
		result = Camera2D_Screen_To_World(n, {p.X, p.Y})
	case:
		return 0, false
	}
	datatypes.Push_Vector2(L, dr, {result[0], result[1]})
	return 1, true
}
Camera2D_Apply :: proc(n: ^Camera2D, ctx: ^Class_Step_Context) -> bool {
	point, rotation := Camera2D_Focus(n, ctx)
	if !part2d_finite(point[0]) || !part2d_finite(point[1]) || !part2d_finite(rotation) {return false}
	n.view_center, n.view_rotation = point, rotation
	n.view_size = {f32(ctx.viewport_width), f32(ctx.viewport_height)}
	surface := ctx.renderer.SkiaSurface
	guilib.translate(surface, f32(ctx.viewport_width) * 0.5, f32(ctx.viewport_height) * 0.5)
	guilib.scale(surface, n.zoom, n.zoom)
	guilib.rotate(surface, -rotation)
	guilib.translate(surface, -point[0], -point[1])
	return true
}
Register_WorldObject2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&WorldObject2D_Class,
		WorldObject2D_construct,
		WorldObject2D_destroy,
		creatable = false,
		get = GuiObject_get,
		set = GuiObject_set,
	)
}
Register_Attachment2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Attachment2D_Class,
		Attachment2D_construct,
		Attachment2D_destroy,
		get = GuiObject_get,
		set = GuiObject_set,
	)
}
Register_Camera2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Camera2D_Class,
		Camera2D_construct,
		Camera2D_destroy,
		get = Camera2D_get,
		set = Camera2D_set,
		namecall = Camera2D_namecall,
		clone = Camera2D_clone,
		properties = []string{"Enabled", "Zoom", "CameraSubject"},
		methods = []string{"WorldToScreenPoint", "ScreenToWorldPoint"},
	)
}
