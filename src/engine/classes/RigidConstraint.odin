package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"

RigidConstraint_Class := Class_Info {
	name   = "RigidConstraint",
	parent = &Constraint_Class,
}

RigidConstraint :: struct {
	using constraint: Constraint,
	system:           kineffi.JPH_PhysicsSystemRef,
	joint:            kineffi.JPH_ConstraintRef,
	frames:           [2]Constraint_Frame,
}

RigidConstraint_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	rc := new(RigidConstraint)
	rc.constraint = Constraint_Init()
	rc.object.class = &RigidConstraint_Class
	rc.name = "RigidConstraint"
	rc.active = false
	return &rc.object
}

RigidConstraint_release :: proc(rc: ^RigidConstraint) {
	if rc == nil {return}
	if rc.joint != nil {
		if rc.system != nil {
			Joint_Wake_Bodies(rc.system, rc.frames[0].body, rc.frames[1].body)
			kineffi.JPH_PhysicsSystem_RemoveConstraint(rc.system, rc.joint)
		}
		kineffi.JPH_Constraint_Destroy(rc.joint)
		rc.joint = nil
	}
	rc.system = nil
	rc.active = false
}

RigidConstraint_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	if object == nil {return}
	rc := cast(^RigidConstraint)object
	RigidConstraint_release(rc)
	rc.attachment0 = nil
	rc.attachment1 = nil
	Object_Destroy(object)
	free(rc)
}

RigidConstraint_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	return Constraint_get(L, object, datatype_registry, enum_registry, key)
}

RigidConstraint_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	rc := cast(^RigidConstraint)object
	switch key {
	case "Active":
		return false
	case "Attachment0", "Attachment1":
		value := object_from_argument(L, value_index)
		if !vm.IsNil(L, value_index) &&
		   (value == nil || value.destroyed || !Is_A_Class(value, &Attachment_Class)) {
			return false
		}
		slot := &rc.attachment0 if key == "Attachment0" else &rc.attachment1
		if slot^ != value {
			slot^ = value
			RigidConstraint_release(rc)
		}
	case "Enabled":
		enabled := vm.ArgBoolean(L, value_index)
		if rc.enabled != enabled {
			rc.enabled = enabled
			RigidConstraint_release(rc)
		}
	case:
		return Constraint_set(L, object, datatype_registry, enum_registry, key, value_index)
	}
	return true
}

RigidConstraint_clone :: proc(source: ^Object, destination: ^Object) {
	Constraint_clone(source, destination)
	dst := cast(^RigidConstraint)destination
	dst.active = false
	dst.system = nil
	dst.joint = nil
}

RigidConstraint_step :: proc(
	object: ^Object,
	system: kineffi.JPH_PhysicsSystemRef,
	body_ids: []kineffi.JPH_BodyID,
	delta_time: f32,
) {
	rc := cast(^RigidConstraint)object
	if rc == nil {return}
	defer {
		if !rc.active {RigidConstraint_release(rc)}
	}
	rc.active = false
	if !rc.enabled || system == nil {return}

	attachments := [2]^Object{rc.attachment0, rc.attachment1}
	frames: [2]Constraint_Frame
	points: [2]kineffi.JPH_RVec3
	ids: [2]kineffi.JPH_BodyID

	for attachment, i in attachments {
		id, local, world, ok := resolve_attachment(attachment, system, body_ids)
		if !ok ||
		   math.is_nan(world.x) ||
		   math.is_inf(world.x) ||
		   math.is_nan(world.y) ||
		   math.is_inf(world.y) ||
		   math.is_nan(world.z) ||
		   math.is_inf(world.z) {return}
		ids[i], points[i] = id, world
		frames[i], ok = constraint_frame(attachment, id, local)
		if !ok {return}
	}
	if ids[0] == ids[1] {return}

	bi := kineffi.JPH_PhysicsSystem_GetBodyInterface(system)
	if bi == nil {return}
	dynamic0 := kineffi.JPH_BodyInterface_GetMotionType(bi, ids[0]) == .Dynamic
	dynamic1 := kineffi.JPH_BodyInterface_GetMotionType(bi, ids[1]) == .Dynamic
	if !dynamic0 && !dynamic1 {return}

	if rc.joint != nil && rc.system == system && rc.frames == frames {
		rc.active = true
		return
	}

	RigidConstraint_release(rc)

	axes: [2]kineffi.JPH_Vec3
	normals: [2]kineffi.JPH_Vec3
	for frame, i in frames {
		rotation: kineffi.JPH_Quat
		kineffi.JPH_BodyInterface_GetRotation(bi, frame.body, &rotation)
		axes[i] = constraint_world_vector(rotation, frame.axis)
		normals[i] = constraint_world_vector(rotation, frame.normal)
	}

	settings: kineffi.JPH_SixDOFConstraintSettings
	kineffi.JPH_SixDOFConstraintSettings_Init(&settings)
	settings.space = .WorldSpace
	settings.position1, settings.position2 = points[0], points[1]
	settings.axisX1, settings.axisX2 = axes[0], axes[1]
	settings.axisY1, settings.axisY2 = normals[0], normals[1]
	for axis in 0 ..< 6 {
		kineffi.JPH_SixDOFConstraintSettings_MakeFixedAxis(&settings, kineffi.JPH_SixDOFAxis(axis))
	}

	handle := kineffi.JPH_SixDOFConstraint_CreateFromIDs(system, &settings, ids[0], ids[1])
	if handle == nil {return}

	settings.base.numVelocityStepsOverride = 24
	settings.base.numPositionStepsOverride = 12
	kineffi.JPH_Constraint_ApplyBaseSettings(handle, &settings.base)
	kineffi.JPH_Constraint_AddRef(handle)
	kineffi.JPH_PhysicsSystem_AddConstraint(system, handle)

	rc.system = system
	rc.joint = handle
	rc.frames = frames
	rc.active = true
	if dynamic0 {kineffi.JPH_BodyInterface_ActivateBody(bi, ids[0])}
	if dynamic1 {kineffi.JPH_BodyInterface_ActivateBody(bi, ids[1])}
}

Register_RigidConstraint :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&RigidConstraint_Class,
		RigidConstraint_construct,
		RigidConstraint_destroy,
		get = RigidConstraint_get,
		set = RigidConstraint_set,
		clone = RigidConstraint_clone,
	)
}
