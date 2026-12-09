package classes

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"

// Part2D is the 2D BasePart. Workspace2D owns its Box2D body; the fields
// below are the script-facing state that Workspace2D reads and writes back.

Part2D_Class := Class_Info {
	name   = "Part2D",
	parent = &WorldObject2D_Class,
}

PART2D_DEFAULT_DENSITY :: f32(1.0)
PART2D_DEFAULT_FRICTION :: f32(0.3)
PART2D_DEFAULT_ELASTICITY :: f32(0.0)

Part2D :: struct {
	using gui_object:        GuiObject,
	anchored:                bool,
	can_collide:             bool,
	can_touch:               bool,
	can_query:               bool,
	is_ball:                 bool,
	collision_group:         string,
	density:                 f32,
	friction:                f32,
	elasticity:              f32,
	custom_physical:         bool,
	velocity:                [2]f32,
	angular_velocity:        f32,
	angular_dirty:           bool,
	pending_impulse:         [2]f32,
	pending_impulse_point:   [2]f32,
	pending_impulse_at:      bool,
	pending_angular_impulse: f32,
	velocity_dirty:          bool,
	shape_dirty:             bool,
	filter_dirty:            bool,
	mass:                    f32,
	assembly_mass:           f32,
	touched, touch_ended:    ^signals.Signal,
	touching:                map[datatypes.UniqueId]i32,
	physics_owner:           rawptr,
	physics_release:         proc(owner: rawptr, part: ^Part2D),
}

Part2D_Init :: proc() -> Part2D {
	gui := GuiObject_Init()
	gui.object.class = &Part2D_Class

	return Part2D {
		gui_object = gui,
		anchored = true,
		can_collide = true,
		can_touch = true,
		can_query = true,
		density = PART2D_DEFAULT_DENSITY,
		friction = PART2D_DEFAULT_FRICTION,
		elasticity = PART2D_DEFAULT_ELASTICITY,
	}
}

Part2D_Get_Transform :: proc(part: ^Part2D) -> (center: [2]f32, size: [2]f32, rotation_deg: f32) {
	size = {f32(part.absolute_size.X), f32(part.absolute_size.Y)}
	center = {
		f32(part.absolute_position.X) + size[0] * 0.5,
		f32(part.absolute_position.Y) + size[1] * 0.5,
	}
	rotation_deg = f32(part.rotation)
	return
}


Part2D_Move :: proc(part: ^Part2D, displacement: [2]f32, rotation_deg: f32) {
	if displacement == ([2]f32{}) && part.rotation == f64(rotation_deg) {return}
	part.position.X_Offset += displacement[0]
	part.position.Y_Offset += displacement[1]
	part.absolute_position.X += displacement[0]
	part.absolute_position.Y += displacement[1]
	part.rotation = f64(rotation_deg)
	part.rotation_cache_valid = false
	gui_mark_layout_for(&part.object, false)
}

Part2D_Set_Transform :: proc(part: ^Part2D, center: [2]f32, rotation_deg: f32) {
	old, _, _ := Part2D_Get_Transform(part)
	Part2D_Move(part, center - old, rotation_deg)
}

Part2D_Resolve_Transform :: proc(
	part: ^Part2D,
	ctx: ^Class_Step_Context,
) -> (
	center, size: [2]f32,
	angle: f32,
) {
	x, y, w, h := GuiObject_get_absolute_transform(&part.object, ctx)
	return {x + w * 0.5, y + h * 0.5}, {w, h}, f32(part.rotation)
}

part2d_finite :: proc(value: f32) -> bool {
	return !math.is_nan(value) && !math.is_inf(value)
}

Part2D_Wants_Touch_Events :: proc(part: ^Part2D) -> bool {
	return part.can_touch && (part.touched != nil || part.touch_ended != nil)
}

Part2D_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	part := new(Part2D)
	part^ = Part2D_Init()
	part.name = "Part2D"

	return &part.object
}

// Shared by every Part2D subclass's destroy.
Part2D_Release :: proc(part: ^Part2D) {
	if part.physics_release != nil && part.physics_owner != nil {
		part.physics_release(part.physics_owner, part)
	}
	registry := part.signal_registry
	if registry != nil && registry.vm_state != nil && registry.vm_state.L != nil && !vm.Is_Closing() {
		for _, ref in part.touching {vm.ReleaseValue(registry.vm_state.L, ref)}
	}
	delete(part.touching)
	part.touching = nil
	signals.Destroy(part.touched)
	signals.Destroy(part.touch_ended)
	part.touched, part.touch_ended = nil, nil
	delete(part.collision_group)
	part.collision_group = ""
}

Part2D_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	part := cast(^Part2D)object
	Part2D_Release(part)
	GuiObject_Free_Signals(cast(^GuiObject)object)
	Object_Destroy(object)
	free(part)
}

part2d_signal :: proc(L: ^vm.State, object: ^Object, slot: ^^signals.Signal) -> bool {
	if slot^ == nil && object.signal_registry != nil && object.signal_registry.signal_registry != nil {
		slot^ = signals.Create(object.signal_registry.signal_registry)
	}
	if slot^ == nil {return false}
	signals.Push(L, slot^)
	return true
}

Part2D_Collision_Group :: proc(part: ^Part2D) -> string {
	return part.collision_group if part.collision_group != "" else "Default"
}

Part2D_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	part := cast(^Part2D)object
	switch key {
	case "ApplyImpulse", "ApplyAngularImpulse", "ApplyImpulseAtPosition", "GetMass", "GetTouchingParts":
		vm.PushUserdataMethod(L, key)
		return true
	case "Touched":
		return part2d_signal(L, object, &part.touched)
	case "TouchEnded":
		return part2d_signal(L, object, &part.touch_ended)
	case "Anchored":
		vm.PushBoolean(L, part.anchored)
		return true
	case "CanCollide":
		vm.PushBoolean(L, part.can_collide)
		return true
	case "CanTouch":
		vm.PushBoolean(L, part.can_touch)
		return true
	case "CanQuery":
		vm.PushBoolean(L, part.can_query)
		return true
	case "CollisionGroup":
		vm.PushString(L, Part2D_Collision_Group(part))
		return true
	case "IsBall":
		vm.PushBoolean(L, part.is_ball)
		return true
	case "Shape":
		if enum_registry == nil {return false}
		value := enums.PartType.Ball if part.is_ball else enums.PartType.Block
		return enums.Push_Item_By_Value(L, enum_registry, "PartType", i64(value))
	case "Density":
		vm.PushNumber(L, f64(part.density))
		return true
	case "Friction":
		vm.PushNumber(L, f64(part.friction))
		return true
	case "Elasticity":
		vm.PushNumber(L, f64(part.elasticity))
		return true
	case "CustomPhysicalProperties":
		if !part.custom_physical || datatype_registry == nil {
			vm.PushNil(L)
			return true
		}
		props := datatypes.PhysicalProperties_Default
		props.Density, props.Friction, props.Elasticity = part.density, part.friction, part.elasticity
		datatypes.Push_PhysicalProperties(L, datatype_registry, props)
		return true
	case "Velocity", "AssemblyLinearVelocity":
		if datatype_registry == nil {return false}
		datatypes.Push_Vector2(L, datatype_registry, {part.velocity[0], part.velocity[1]})
		return true
	case "AngularVelocity", "AssemblyAngularVelocity":
		vm.PushNumber(L, f64(part.angular_velocity))
		return true
	case "VelocityX":
		vm.PushNumber(L, f64(part.velocity[0]))
		return true
	case "VelocityY":
		vm.PushNumber(L, f64(part.velocity[1]))
		return true
	case "Mass":
		vm.PushNumber(L, f64(part.mass))
		return true
	case "AssemblyMass":
		vm.PushNumber(L, f64(part.assembly_mass))
		return true
	}
	return GuiObject_get(L, object, datatype_registry, enum_registry, key)
}

part2d_set_material :: proc(L: ^vm.State, part: ^Part2D, key: string, value: f32) {
	if !part2d_finite(value) {
		_ = vm.RaiseError(L, fmt.tprintf("%s must be finite", key))
		return
	}
	switch key {
	case "Density":
		part.density = max(value, 0)
	case "Friction":
		part.friction = max(value, 0)
	case "Elasticity":
		part.elasticity = clamp(value, 0, 1)
	}
	part.custom_physical = true
	part.shape_dirty = true
}

Part2D_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	part := cast(^Part2D)object
	switch key {
	case "Anchored":
		part.anchored = vm.ArgBoolean(L, value_index)
		return true
	case "CanCollide":
		part.can_collide = vm.ArgBoolean(L, value_index)
		part.filter_dirty = true
		return true
	case "CanTouch":
		part.can_touch = vm.ArgBoolean(L, value_index)
		part.filter_dirty = true
		return true
	case "CanQuery":
		part.can_query = vm.ArgBoolean(L, value_index)
		part.filter_dirty = true
		return true
	case "CollisionGroup":
		name := vm.ArgString(L, value_index)
		delete(part.collision_group)
		part.collision_group = "" if name == "Default" else strings.clone(name)
		part.filter_dirty = true
		return true
	case "IsBall":
		part.is_ball = vm.ArgBoolean(L, value_index)
		part.shape_dirty = true
		gui_invalidate_draw(object)
		return true
	case "Shape":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, value_index, enum_registry, "PartType")
		switch enums.PartType(item.value) {
		case .Ball:
			part.is_ball = true
		case .Block:
			part.is_ball = false
		case .Cylinder, .Wedge, .CornerWedge, .Cone, .Pyramid, .Truss, .Torus, .TriangleWedge, .Capsule:
			_ = vm.RaiseError(L, "Part2D.Shape supports Block and Ball")
			return true
		}
		part.shape_dirty = true
		gui_invalidate_draw(object)
		return true
	case "Density", "Friction", "Elasticity":
		part2d_set_material(L, part, key, f32(vm.ArgNumber(L, value_index)))
		return true
	case "CustomPhysicalProperties":
		if vm.IsNil(L, value_index) {
			part.density = PART2D_DEFAULT_DENSITY
			part.friction = PART2D_DEFAULT_FRICTION
			part.elasticity = PART2D_DEFAULT_ELASTICITY
			part.custom_physical = false
			part.shape_dirty = true
			return true
		}
		if datatype_registry == nil {return false}
		props := datatypes.Arg_PhysicalProperties(L, value_index, datatype_registry)
		part2d_set_material(L, part, "Density", props.Density)
		part2d_set_material(L, part, "Friction", props.Friction)
		part2d_set_material(L, part, "Elasticity", props.Elasticity)
		return true
	case "Velocity", "AssemblyLinearVelocity":
		if datatype_registry == nil {return false}
		value := datatypes.Arg_Vector2(L, value_index, datatype_registry)
		if !part2d_finite(value.X) || !part2d_finite(value.Y) {
			_ = vm.RaiseError(L, fmt.tprintf("%s must be finite", key))
			return true
		}
		part.velocity = {value.X, value.Y}
		part.velocity_dirty = true
		return true
	case "AngularVelocity", "AssemblyAngularVelocity":
		value := f32(vm.ArgNumber(L, value_index))
		if !part2d_finite(value) {_ = vm.RaiseError(L, fmt.tprintf("%s must be finite", key)); return true}
		part.angular_velocity = value
		part.angular_dirty = true
		return true
	case "VelocityX", "VelocityY":
		value := f32(vm.ArgNumber(L, value_index))
		if !part2d_finite(value) {_ = vm.RaiseError(L, fmt.tprintf("%s must be finite", key)); return true}
		part.velocity[0 if key == "VelocityX" else 1] = value
		part.velocity_dirty = true
		return true
	case "Mass", "AssemblyMass":
		_ = vm.RaiseError(L, fmt.tprintf("%s is read-only", key))
		return true
	}
	handled := GuiObject_set(L, object, datatype_registry, enum_registry, key, value_index)
	if handled && (key == "Size" || key == "AutomaticSize") {
		part.resolved_size_valid = false
		part.shape_dirty = true
	}
	return handled
}

part2d_add_impulse :: proc(L: ^vm.State, part: ^Part2D, impulse: [2]f32) -> bool {
	total := part.pending_impulse + impulse
	if !part2d_finite(total[0]) || !part2d_finite(total[1]) || abs(total[0]) > 1.0e8 || abs(total[1]) > 1.0e8 {
		_ = vm.RaiseError(L, "Impulse exceeds safe physics limits")
		return false
	}
	part.pending_impulse = total
	return true
}

Part2D_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	part := cast(^Part2D)object
	switch method {
	case "ApplyImpulse":
		if dr == nil {return 0, false}
		impulse := datatypes.Arg_Vector2(L, 2, dr)
		if !part.anchored {part2d_add_impulse(L, part, {impulse.X, impulse.Y})}
	case "ApplyImpulseAtPosition":
		if dr == nil {return 0, false}
		impulse := datatypes.Arg_Vector2(L, 2, dr)
		position := datatypes.Arg_Vector2(L, 3, dr)
		if !part2d_finite(position.X) || !part2d_finite(position.Y) {
			return vm.RaiseError(L, "Impulse position must be finite"), true
		}
		if part.anchored {return 0, true}
		// Off-center impulses also spin the part: torque = r x J.
		center, _, _ := Part2D_Get_Transform(part)
		r := [2]f32{position.X, position.Y} - center
		if !part2d_add_impulse(L, part, {impulse.X, impulse.Y}) {return 0, true}
		part.pending_angular_impulse += r[0] * impulse.Y - r[1] * impulse.X
	case "ApplyAngularImpulse":
		total := part.pending_angular_impulse + f32(vm.ArgNumber(L, 2))
		if !part2d_finite(total) || abs(total) > 1.0e12 {
			return vm.RaiseError(L, "Angular impulse exceeds safe physics limits"), true
		}
		if !part.anchored {part.pending_angular_impulse = total}
	case "GetMass":
		vm.PushNumber(L, f64(part.mass))
		return 1, true
	case "GetTouchingParts":
		return Part2D_Push_Touching(L, part), true
	case:
		return 0, false
	}
	return 0, true
}

// Fills by Workspace2D; nil when the part is outside any 2D world.
part2d_touching_query: proc(part: ^Part2D, results: ^[dynamic]^Part2D)

Part2D_Push_Touching :: proc(L: ^vm.State, part: ^Part2D) -> i32 {
	results: [dynamic]^Part2D
	defer delete(results)
	if part2d_touching_query != nil {part2d_touching_query(part, &results)}
	vm.NewTable(L, len(results), 0)
	i := 1
	for other in results {
		if !Object_Is_Accessible(L, &other.object) {continue}
		Push_Object(L, &other.object)
		vm.RawSetIndex(L, -2, i)
		i += 1
	}
	return 1
}

// Fires Touched/TouchEnded by diffing the current touching set against the
// previous one. `current` holds parts touching `part` this step.
Part2D_Update_Touches :: proc(L: ^vm.State, part: ^Part2D, current: []^Part2D) {
	if L == nil || vm.Is_Closing() {return}
	next := make(map[datatypes.UniqueId]i32)
	for other in current {
		if !Object_Is_Accessible(L, &other.object) {continue}
		id := other.unique_id
		if id in next {continue}
		if ref, found := part.touching[id]; found {
			next[id] = ref
			delete_key(&part.touching, id)
			continue
		}
		Push_Object(L, &other.object)
		if vm.IsNil(L, -1) {vm.Pop(L, 1); continue}
		next[id] = vm.RetainValue(L)
		if part.touched != nil {signals.Signal_Fire_Deferred(L, part.touched, vm.StackTop(L), 1)}
		vm.Pop(L, 1)
	}
	for _, ref in part.touching {
		if part.touch_ended != nil {
			vm.PushRegistryReference(L, ref)
			other := object_from_argument(L, -1)
			if other == nil || other.destroyed {vm.Pop(L, 1); vm.PushNil(L)}
			signals.Signal_Fire_Deferred(L, part.touch_ended, vm.StackTop(L), 1)
			vm.Pop(L, 1)
		}
		vm.ReleaseValue(L, ref)
	}
	delete(part.touching)
	part.touching = next
}

Part2D_render :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	GuiObject_render(object, ctx)
}

Part2D_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^Part2D)source
	dst := cast(^Part2D)destination
	dst.anchored = src.anchored
	dst.can_collide = src.can_collide
	dst.can_touch = src.can_touch
	dst.can_query = src.can_query
	dst.collision_group = strings.clone(src.collision_group) if src.collision_group != "" else ""
	dst.is_ball = src.is_ball
	dst.density = src.density
	dst.friction = src.friction
	dst.elasticity = src.elasticity
	dst.custom_physical = src.custom_physical
	dst.velocity = src.velocity
	dst.angular_velocity = src.angular_velocity
	dst.velocity_dirty = true
	dst.angular_dirty = true
	dst.shape_dirty = true
	dst.filter_dirty = true
	// Runtime state is not copied: a clone starts with no body and no touches.
	dst.touched, dst.touch_ended, dst.touching = nil, nil, nil
	dst.physics_owner, dst.physics_release = nil, nil
	dst.mass, dst.assembly_mass = 0, 0
	dst.pending_impulse, dst.pending_angular_impulse = {}, 0
}

PART2D_PROPERTIES :: []string {
	"Anchored",
	"CanCollide",
	"CanTouch",
	"CanQuery",
	"CollisionGroup",
	"Shape",
	"CustomPhysicalProperties",
	"AssemblyLinearVelocity",
	"AssemblyAngularVelocity",
	"Mass",
	"AssemblyMass",
	"IsBall",
	"Density",
	"Friction",
	"Elasticity",
	"Velocity",
	"AngularVelocity",
	"VelocityX",
	"VelocityY",
}
PART2D_METHODS :: []string {
	"ApplyImpulse",
	"ApplyImpulseAtPosition",
	"ApplyAngularImpulse",
	"GetMass",
	"GetTouchingParts",
}

// Aliases and runtime values that must not be written to .kine files.
Part2D_Property_Is_Derived :: proc(property: string) -> bool {
	switch property {
	case "Mass", "AssemblyMass", "AssemblyLinearVelocity", "AssemblyAngularVelocity", "VelocityX", "VelocityY", "IsBall", "Density", "Friction", "Elasticity":
		return true
	}
	return false
}

Register_Part2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Part2D_Class,
		Part2D_construct,
		Part2D_destroy,
		get = Part2D_get,
		set = Part2D_set,
		namecall = Part2D_namecall,
		methods = PART2D_METHODS,
		properties = PART2D_PROPERTIES,
		events = []string{"Touched", "TouchEnded"},
		clone = Part2D_clone,
	)
}
