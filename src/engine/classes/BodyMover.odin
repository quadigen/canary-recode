package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"
import "core:math"

BodyMover_Class := Class_Info {
	name   = "BodyMover",
	parent = &Instance_Class,
}

BodyGyro_Class := Class_Info {
	name   = "BodyGyro",
	parent = &BodyMover_Class,
}

BodyPosition_Class := Class_Info {
	name   = "BodyPosition",
	parent = &BodyMover_Class,
}

BodyMover :: struct {
	using object: Object,
}

BodyGyro :: struct {
	using body_mover: BodyMover,
	cframe:           datatypes.CFrame,
	d:                f64,
	max_torque:       datatypes.Vector3,
	p:                f64,
}

BodyPosition :: struct {
	using body_mover:      BodyMover,
	d:                     f64,
	max_force:             datatypes.Vector3,
	p:                     f64,
	position:              datatypes.Vector3,
	last_force:            datatypes.Vector3,
	reached_target:        bool,
	reached_target_signal: ^signals.Signal,
}

BodyMover_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	if object == nil {return}
	Object_Destroy(object)
	free(cast(^BodyMover)object)
}

BodyGyro_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	bg := new(BodyGyro)
	bg.object = Object_Init(&BodyGyro_Class)
	bg.name = "BodyGyro"
	bg.cframe = datatypes.CFrame_Identity
	bg.d = 500
	bg.max_torque = {400000, 0, 400000}
	bg.p = 3000
	return &bg.object
}

BodyGyro_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	if object == nil {return}
	Object_Destroy(object)
	free(cast(^BodyGyro)object)
}

BodyGyro_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	bg := cast(^BodyGyro)object
	switch key {
	case "CFrame", "cframe":
		datatypes.Push_CFrame(L, datatype_registry, bg.cframe)
	case "D":
		vm.PushNumber(L, bg.d)
	case "MaxTorque", "maxTorque":
		datatypes.Push_Vector3(L, bg.max_torque)
	case "P":
		vm.PushNumber(L, bg.p)
	case:
		return false
	}
	return true
}

BodyGyro_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	bg := cast(^BodyGyro)object
	switch key {
	case "CFrame", "cframe":
		bg.cframe = datatypes.Arg_CFrame(L, value_index, datatype_registry)
	case "D":
		bg.d = vm.ArgNumber(L, value_index)
	case "MaxTorque", "maxTorque":
		bg.max_torque = datatypes.Arg_Vector3(L, value_index)
	case "P":
		bg.p = vm.ArgNumber(L, value_index)
	case:
		return false
	}
	return true
}

BodyGyro_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^BodyGyro)source
	dst := cast(^BodyGyro)destination
	dst.cframe = src.cframe
	dst.d = src.d
	dst.max_torque = src.max_torque
	dst.p = src.p
}

body_mover_finite_vec3 :: proc(v: datatypes.Vector3) -> bool {
	return(
		!math.is_nan(v.x) &&
		!math.is_inf(v.x) &&
		!math.is_nan(v.y) &&
		!math.is_inf(v.y) &&
		!math.is_nan(v.z) &&
		!math.is_inf(v.z) \
	)
}

BodyGyro_step :: proc(
	object: ^Object,
	system: kineffi.JPH_PhysicsSystemRef,
	body_ids: []kineffi.JPH_BodyID,
	delta_time: f32,
) {
	bg := cast(^BodyGyro)object
	if bg == nil || system == nil || delta_time <= 0 {return}
	id, ok := get_body_id(bg.parent, body_ids)
	if !ok {return}
	bi := kineffi.JPH_PhysicsSystem_GetBodyInterface(system)
	if bi == nil || kineffi.JPH_BodyInterface_GetMotionType(bi, id) != .Dynamic {return}

	rot: kineffi.JPH_Quat
	kineffi.JPH_BodyInterface_GetRotation(bi, id, &rot)
	av: kineffi.JPH_Vec3
	kineffi.JPH_BodyInterface_GetAngularVelocity(bi, id, &av)

	tq := joint_quat_from_cframe(bg.cframe)
	tx, ty, tz, tw := f64(tq.x), f64(tq.y), f64(tq.z), f64(tq.w)
	cx, cy, cz, cw := f64(rot.x), f64(rot.y), f64(rot.z), f64(rot.w)

	ex := tw * (-cx) + tx * cw + ty * (-cz) - tz * (-cy)
	ey := tw * (-cy) - tx * (-cz) + ty * cw + tz * (-cx)
	ez := tw * (-cz) + tx * (-cy) - ty * (-cx) + tz * cw
	ew := tw * cw - tx * (-cx) - ty * (-cy) - tz * (-cz)
	if ew < 0 {
		ex, ey, ez, ew = -ex, -ey, -ez, -ew
	}
	vlen := math.sqrt(ex * ex + ey * ey + ez * ez)
	err := datatypes.Vector3{}
	if vlen > 1e-8 {
		angle := 2.0 * math.atan2(vlen, ew)
		scale := angle / vlen
		err = {ex * scale, ey * scale, ez * scale}
	}

	reg := object.signal_registry
	mass := f64(1)
	if reg != nil && reg.part_body.get_mass != nil {
		mass = max(0.0001, reg.part_body.get_mass(reg.part_body_ctx, bg.parent))
	}
	dt := f64(delta_time)
	denom := mass + bg.d * dt + bg.p * dt * dt
	gain := mass / denom if denom > 0 else 0

	torque := datatypes.Vector3 {
		(err.x * bg.p - f64(av.x) * bg.d) * gain,
		(err.y * bg.p - f64(av.y) * bg.d) * gain,
		(err.z * bg.p - f64(av.z) * bg.d) * gain,
	}
	if !body_mover_finite_vec3(torque) {return}
	lx := abs(bg.max_torque.x)
	ly := abs(bg.max_torque.y)
	lz := abs(bg.max_torque.z)
	if math.is_nan(lx) {lx = 0}
	if math.is_nan(ly) {ly = 0}
	if math.is_nan(lz) {lz = 0}
	torque.x = clamp(torque.x, -lx, lx)
	torque.y = clamp(torque.y, -ly, ly)
	torque.z = clamp(torque.z, -lz, lz)
	if torque.x == 0 && torque.y == 0 && torque.z == 0 {return}

	native := kineffi.JPH_Vec3{f32(torque.x), f32(torque.y), f32(torque.z)}
	kineffi.JPH_BodyInterface_AddTorque(bi, id, &native)
	kineffi.JPH_BodyInterface_ActivateBody(bi, id)
}

BodyPosition_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	bp := new(BodyPosition)
	bp.object = Object_Init(&BodyPosition_Class)
	bp.name = "BodyPosition"
	bp.d = 1250
	bp.max_force = {4000, 4000, 4000}
	bp.p = 10000
	bp.position = {0, 50, 0}
	return &bp.object
}

BodyPosition_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	if object == nil {return}
	bp := cast(^BodyPosition)object
	if bp.reached_target_signal != nil {
		signals.Destroy(bp.reached_target_signal)
		bp.reached_target_signal = nil
	}
	Object_Destroy(object)
	free(bp)
}

BodyPosition_ensure_signal :: proc(bp: ^BodyPosition) {
	if bp.reached_target_signal == nil &&
	   bp.signal_registry != nil &&
	   bp.signal_registry.signal_registry != nil {
		bp.reached_target_signal = signals.Create(bp.signal_registry.signal_registry)
	}
}

BodyPosition_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	bp := cast(^BodyPosition)object
	switch key {
	case "D":
		vm.PushNumber(L, bp.d)
	case "MaxForce", "maxForce":
		datatypes.Push_Vector3(L, bp.max_force)
	case "P":
		vm.PushNumber(L, bp.p)
	case "Position", "position":
		datatypes.Push_Vector3(L, bp.position)
	case "ReachedTarget":
		BodyPosition_ensure_signal(bp)
		signals.Push(L, bp.reached_target_signal)
	case "GetLastForce", "lastForce":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

BodyPosition_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	bp := cast(^BodyPosition)object
	switch key {
	case "D":
		bp.d = vm.ArgNumber(L, value_index)
	case "MaxForce", "maxForce":
		bp.max_force = datatypes.Arg_Vector3(L, value_index)
	case "P":
		bp.p = vm.ArgNumber(L, value_index)
	case "Position", "position":
		bp.position = datatypes.Arg_Vector3(L, value_index)
		bp.reached_target = false
	case:
		return false
	}
	return true
}

BodyPosition_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	bp := cast(^BodyPosition)object
	switch method {
	case "GetLastForce", "lastForce":
		datatypes.Push_Vector3(L, bp.last_force)
		return 1, true
	}
	return 0, false
}

BodyPosition_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^BodyPosition)source
	dst := cast(^BodyPosition)destination
	dst.d = src.d
	dst.max_force = src.max_force
	dst.p = src.p
	dst.position = src.position
	dst.last_force = {}
	dst.reached_target = false
	dst.reached_target_signal = nil
}

BodyPosition_step :: proc(
	object: ^Object,
	system: kineffi.JPH_PhysicsSystemRef,
	body_ids: []kineffi.JPH_BodyID,
	delta_time: f32,
) {
	bp := cast(^BodyPosition)object
	if bp == nil || system == nil || delta_time <= 0 {return}
	id, ok := get_body_id(bp.parent, body_ids)
	if !ok {return}
	bi := kineffi.JPH_PhysicsSystem_GetBodyInterface(system)
	if bi == nil || kineffi.JPH_BodyInterface_GetMotionType(bi, id) != .Dynamic {return}

	pos: kineffi.JPH_RVec3
	kineffi.JPH_BodyInterface_GetCenterOfMassPosition(bi, id, &pos)
	vel: kineffi.JPH_Vec3
	kineffi.JPH_BodyInterface_GetLinearVelocity(bi, id, &vel)

	err := datatypes.Vector3 {
		bp.position.x - pos.x,
		bp.position.y - pos.y,
		bp.position.z - pos.z,
	}
	dist := datatypes.Vec3_Magnitude(err)
	if !bp.reached_target && dist <= 0.1 {
		bp.reached_target = true
		if bp.reached_target_signal != nil &&
		   bp.signal_registry != nil &&
		   bp.signal_registry.vm_state != nil &&
		   bp.signal_registry.vm_state.L != nil {
			signals.Fire(bp.signal_registry.vm_state.L, bp.reached_target_signal, 0)
		}
	}

	reg := object.signal_registry
	mass := f64(1)
	if reg != nil && reg.part_body.get_mass != nil {
		mass = max(0.0001, reg.part_body.get_mass(reg.part_body_ctx, bp.parent))
	}
	dt := f64(delta_time)
	denom := mass + bp.d * dt + bp.p * dt * dt
	gain := mass / denom if denom > 0 else 0

	force := datatypes.Vector3 {
		(err.x * bp.p - f64(vel.x) * bp.d) * gain,
		(err.y * bp.p - f64(vel.y) * bp.d) * gain,
		(err.z * bp.p - f64(vel.z) * bp.d) * gain,
	}
	if !body_mover_finite_vec3(force) {return}
	lx := abs(bp.max_force.x)
	ly := abs(bp.max_force.y)
	lz := abs(bp.max_force.z)
	if math.is_nan(lx) {lx = 0}
	if math.is_nan(ly) {ly = 0}
	if math.is_nan(lz) {lz = 0}
	force.x = clamp(force.x, -lx, lx)
	force.y = clamp(force.y, -ly, ly)
	force.z = clamp(force.z, -lz, lz)
	bp.last_force = force
	if force.x == 0 && force.y == 0 && force.z == 0 {return}

	native := kineffi.JPH_Vec3{f32(force.x), f32(force.y), f32(force.z)}
	kineffi.JPH_BodyInterface_AddForce(bi, id, &native)
	kineffi.JPH_BodyInterface_ActivateBody(bi, id)
}

BodyMover_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	bm := new(BodyMover)
	bm.object = Object_Init(&BodyMover_Class)
	bm.name = "BodyMover"
	return &bm.object
}

Register_BodyMover :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&BodyMover_Class,
		BodyMover_construct,
		BodyMover_destroy,
		creatable = false,
	)
}

Register_BodyGyro :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&BodyGyro_Class,
		BodyGyro_construct,
		BodyGyro_destroy,
		get = BodyGyro_get,
		set = BodyGyro_set,
		clone = BodyGyro_clone,
		properties = []string{"CFrame", "D", "MaxTorque", "P"},
	)
}

Register_BodyPosition :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&BodyPosition_Class,
		BodyPosition_construct,
		BodyPosition_destroy,
		get = BodyPosition_get,
		set = BodyPosition_set,
		namecall = BodyPosition_namecall,
		clone = BodyPosition_clone,
		properties = []string{"D", "MaxForce", "P", "Position"},
		methods = []string{"GetLastForce"},
		events = []string{"ReachedTarget"},
	)
}
