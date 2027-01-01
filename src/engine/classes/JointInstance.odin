package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"

JointInstance_Class := Class_Info {
	name   = "JointInstance",
	parent = &Instance_Class,
}

Weld_Class := Class_Info {
	name   = "Weld",
	parent = &JointInstance_Class,
}

JOINT_CLASS_NAMES :: [2]string{"Weld", "Motor6D"}

JointInstance :: struct {
	using object:    Object,
	c0:              datatypes.CFrame,
	c1:              datatypes.CFrame,
	enabled:         bool,
	active:          bool,
	part0:           ^Object,
	part1:           ^Object,
	jolt_system:     kineffi.JPH_PhysicsSystemRef,
	jolt_constraint: kineffi.JPH_ConstraintRef,
	jolt_body0:      kineffi.JPH_BodyID,
	jolt_body1:      kineffi.JPH_BodyID,
	relative:        datatypes.CFrame,
	in_assembly:     bool,
}

Weld :: struct {
	using joint: JointInstance,
}

JointInstance_Init :: proc(class: ^Class_Info, name: string) -> JointInstance {
	return JointInstance {
		object = Object_Init(class),
		c0 = datatypes.CFrame_Identity,
		c1 = datatypes.CFrame_Identity,
		enabled = true,
		active = false,
		jolt_body0 = kineffi.JPH_BODY_ID_INVALID,
		jolt_body1 = kineffi.JPH_BODY_ID_INVALID,
		relative = datatypes.CFrame_Identity,
	}
}

JointInstance_Relative :: proc(joint: ^JointInstance) -> datatypes.CFrame {
	frame := joint.c0
	if joint.class == &Motor6D_Class {
		motor := cast(^Motor6D)joint
		if motor.current_angle != 0 {
			frame = datatypes.CFrame_Mul_CFrame(
				frame,
				datatypes.CFrame_Angles(0, 0, motor.current_angle),
			)
		}
		if motor.transform != datatypes.CFrame_Identity {
			frame = datatypes.CFrame_Mul_CFrame(frame, motor.transform)
		}
	}
	return datatypes.CFrame_Mul_CFrame(frame, datatypes.CFrame_Inverse(joint.c1))
}

joint_valid_cframe :: proc(cf: datatypes.CFrame) -> bool {
	return(
		!math.is_nan(cf.x) &&
		!math.is_inf(cf.x) &&
		!math.is_nan(cf.y) &&
		!math.is_inf(cf.y) &&
		!math.is_nan(cf.z) &&
		!math.is_inf(cf.z) \
	)
}

joint_quat_from_cframe :: proc(cf: datatypes.CFrame) -> kineffi.JPH_Quat {
	trace := cf.r00 + cf.r11 + cf.r22
	if trace > 0 {
		s := math.sqrt(trace + 1.0) * 2.0
		return kineffi.JPH_Quat {
			f32((cf.r21 - cf.r12) / s),
			f32((cf.r02 - cf.r20) / s),
			f32((cf.r10 - cf.r01) / s),
			f32(0.25 * s),
		}
	} else if cf.r00 > cf.r11 && cf.r00 > cf.r22 {
		s := math.sqrt(1.0 + cf.r00 - cf.r11 - cf.r22) * 2.0
		return kineffi.JPH_Quat {
			f32(0.25 * s),
			f32((cf.r01 + cf.r10) / s),
			f32((cf.r02 + cf.r20) / s),
			f32((cf.r21 - cf.r12) / s),
		}
	} else if cf.r11 > cf.r22 {
		s := math.sqrt(1.0 + cf.r11 - cf.r00 - cf.r22) * 2.0
		return kineffi.JPH_Quat {
			f32((cf.r01 + cf.r10) / s),
			f32(0.25 * s),
			f32((cf.r12 + cf.r21) / s),
			f32((cf.r02 - cf.r20) / s),
		}
	}
	s := math.sqrt(1.0 + cf.r22 - cf.r00 - cf.r11) * 2.0
	return kineffi.JPH_Quat {
		f32((cf.r02 + cf.r20) / s),
		f32((cf.r12 + cf.r21) / s),
		f32(0.25 * s),
		f32((cf.r10 - cf.r01) / s),
	}
}

Joint_Wake_Bodies :: proc(system: kineffi.JPH_PhysicsSystemRef, bodies: ..kineffi.JPH_BodyID) {
	if system == nil {return}
	bi := kineffi.JPH_PhysicsSystem_GetBodyInterface(system)
	if bi == nil {return}
	for body in bodies {
		if body == kineffi.JPH_BODY_ID_INVALID ||
		   kineffi.JPH_BodyInterface_IsAdded(bi, body) == 0 ||
		   kineffi.JPH_BodyInterface_GetMotionType(bi, body) != .Dynamic {continue}
		kineffi.JPH_BodyInterface_ActivateBody(bi, body)
	}
}

Weld_release :: proc(joint: ^JointInstance) {
	if joint == nil {return}
	if joint.jolt_constraint != nil {
		Weld_Revision += 1
		if joint.jolt_system != nil {
			Joint_Wake_Bodies(joint.jolt_system, joint.jolt_body0, joint.jolt_body1)
			kineffi.JPH_PhysicsSystem_RemoveConstraint(joint.jolt_system, joint.jolt_constraint)
		}
		kineffi.JPH_Constraint_Destroy(joint.jolt_constraint)
	}
	joint.jolt_constraint = nil
	joint.jolt_system = nil
	joint.in_assembly = false
	joint.jolt_body0 = kineffi.JPH_BODY_ID_INVALID
	joint.jolt_body1 = kineffi.JPH_BODY_ID_INVALID
	joint.active = false
}

JointInstance_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	if object == nil {return}
	joint := cast(^JointInstance)object
	Weld_release(joint)
	joint.part0 = nil
	joint.part1 = nil
	Object_Destroy(object)
	free(joint)
}

Weld_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	weld := new(Weld)
	weld.joint = JointInstance_Init(&Weld_Class, "Weld")
	weld.name = "Weld"
	return &weld.object
}

Weld_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	if object == nil {return}
	weld := cast(^Weld)object
	Weld_release(&weld.joint)
	weld.part0 = nil
	weld.part1 = nil
	Object_Destroy(object)
	free(weld)
}

JointInstance_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	joint := cast(^JointInstance)object
	switch key {
	case "Active":
		vm.PushBoolean(L, joint.active)
	case "C0":
		datatypes.Push_CFrame(L, datatype_registry, joint.c0)
	case "C1":
		datatypes.Push_CFrame(L, datatype_registry, joint.c1)
	case "Enabled":
		vm.PushBoolean(L, joint.enabled)
	case "Part0":
		Push_Object(L, joint.part0)
	case "Part1", "part1":
		Push_Object(L, joint.part1)
	case:
		return false
	}
	return true
}

JointInstance_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	joint := cast(^JointInstance)object
	switch key {
	case "Active":
		return false
	case "C0":
		joint.c0 = datatypes.Arg_CFrame(L, value_index, datatype_registry)
	case "C1":
		joint.c1 = datatypes.Arg_CFrame(L, value_index, datatype_registry)
	case "Enabled":
		enabled := vm.ArgBoolean(L, value_index)
		if joint.enabled != enabled {
			joint.enabled = enabled
			Joint_Revision += 1
			Weld_release(joint)
			Hierarchy_Touched()
		}
	case "Part0", "Part1", "part1":
		value := object_from_argument(L, value_index)
		if !vm.IsNil(L, value_index) &&
		   (value == nil || value.destroyed || !Is_A_Class(value, &Part_Class)) {
			return false
		}
		if key == "Part0" {
			joint.part0 = value
		} else {
			joint.part1 = value
		}
		Joint_Revision += 1
		Weld_release(joint)
		Hierarchy_Touched()
	case:
		return false
	}
	return true
}

JointInstance_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^JointInstance)source
	dst := cast(^JointInstance)destination
	dst.c0 = src.c0
	dst.c1 = src.c1
	dst.enabled = src.enabled
	dst.active = false
	dst.part0 = src.part0
	dst.part1 = src.part1
	dst.relative = src.relative
}

weld_part_movable :: proc(
	interface: kineffi.JPH_BodyInterfaceRef,
	part: ^Object,
	id: kineffi.JPH_BodyID,
) -> bool {
	return(
		(cast(^Part)part).assembly_anchored ||
		kineffi.JPH_BodyInterface_GetMotionType(interface, id) == .Dynamic \
	)
}

Weld_step :: proc(
	object: ^Object,
	system: kineffi.JPH_PhysicsSystemRef,
	body_ids: []kineffi.JPH_BodyID,
	delta_time: f32,
) {
	joint := cast(^JointInstance)object
	if joint == nil {return}

	if joint.part0 != nil && joint.part0.destroyed {joint.part0 = nil}
	if joint.part1 != nil && joint.part1.destroyed {joint.part1 = nil}

	if !joint.enabled || system == nil {
		Weld_release(joint)
		return
	}

	id0, ok0 := get_body_id(joint.part0, body_ids)
	id1, ok1 := get_body_id(joint.part1, body_ids)
	if !ok0 || !ok1 || id0 == id1 {
		Weld_release(joint)
		return
	}

	relative := JointInstance_Relative(joint)
	if joint.jolt_constraint != nil &&
	   joint.jolt_system == system &&
	   joint.jolt_body0 == id0 &&
	   joint.jolt_body1 == id1 &&
	   (joint.in_assembly || joint.relative == relative) {
		joint.relative = relative
		joint.active = true
		return
	}

	Weld_release(joint)

	bi := kineffi.JPH_PhysicsSystem_GetBodyInterface(system)
	if bi == nil {return}

	dynamic0 := weld_part_movable(bi, joint.part0, id0)
	dynamic1 := weld_part_movable(bi, joint.part1, id1)
	if !dynamic0 && !dynamic1 {return}

	p0 := cast(^Part)joint.part0
	p1 := cast(^Part)joint.part1
	zero: kineffi.JPH_Vec3
	joint.relative = relative

	if dynamic1 && !dynamic0 {
		target := datatypes.CFrame_Mul_CFrame(p0.cframe, joint.relative)
		if joint_valid_cframe(target) {
			pos := kineffi.JPH_RVec3{target.x, target.y, target.z}
			rot := joint_quat_from_cframe(target)
			kineffi.JPH_BodyInterface_SetPositionRotationAndVelocity(
				bi,
				id1,
				&pos,
				&rot,
				&zero,
				&zero,
			)
			p1.cframe = target
			p1.position = datatypes.Vector3{target.x, target.y, target.z}
		}
	} else if dynamic0 && !dynamic1 {
		target := datatypes.CFrame_Mul_CFrame(
			p1.cframe,
			datatypes.CFrame_Inverse(joint.relative),
		)
		if joint_valid_cframe(target) {
			pos := kineffi.JPH_RVec3{target.x, target.y, target.z}
			rot := joint_quat_from_cframe(target)
			kineffi.JPH_BodyInterface_SetPositionRotationAndVelocity(
				bi,
				id0,
				&pos,
				&rot,
				&zero,
				&zero,
			)
			p0.cframe = target
			p0.position = datatypes.Vector3{target.x, target.y, target.z}
		}
	} else {
		target := datatypes.CFrame_Mul_CFrame(p0.cframe, joint.relative)
		if joint_valid_cframe(target) {
			pos := kineffi.JPH_RVec3{target.x, target.y, target.z}
			rot := joint_quat_from_cframe(target)
			kineffi.JPH_BodyInterface_SetPositionAndRotation(bi, id1, &pos, &rot, .Activate)
			p1.cframe = target
			p1.position = datatypes.Vector3{target.x, target.y, target.z}
		}
	}

	settings: kineffi.JPH_FixedConstraintSettings
	kineffi.JPH_FixedConstraintSettings_Init(&settings)
	settings.space = .WorldSpace
	settings.autoDetectPoint = 1

	constraint := kineffi.JPH_FixedConstraint_CreateFromIDs(system, &settings, id0, id1)
	if constraint == nil {return}

	settings.base.numVelocityStepsOverride = 24
	settings.base.numPositionStepsOverride = 12
	kineffi.JPH_Constraint_ApplyBaseSettings(constraint, &settings.base)
	kineffi.JPH_Constraint_AddRef(constraint)
	kineffi.JPH_PhysicsSystem_AddConstraint(system, constraint)

	Weld_Revision += 1
	joint.jolt_system = system
	joint.jolt_constraint = constraint
	joint.jolt_body0 = id0
	joint.jolt_body1 = id1
	joint.active = true
	if dynamic0 {kineffi.JPH_BodyInterface_ActivateBody(bi, id0)}
	if dynamic1 {kineffi.JPH_BodyInterface_ActivateBody(bi, id1)}
}

JointInstance_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	joint := new(JointInstance)
	joint^ = JointInstance_Init(&JointInstance_Class, "JointInstance")
	joint.name = "JointInstance"
	return &joint.object
}

Register_JointInstance :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&JointInstance_Class,
		JointInstance_construct,
		JointInstance_destroy,
		creatable = false,
		get = JointInstance_get,
		set = JointInstance_set,
		clone = JointInstance_clone,
		properties = []string{"Active", "C0", "C1", "Enabled", "Part0", "Part1"},
	)
}

Register_Weld :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Weld_Class,
		Weld_construct,
		Weld_destroy,
		get = JointInstance_get,
		set = JointInstance_set,
		clone = JointInstance_clone,
	)
}
