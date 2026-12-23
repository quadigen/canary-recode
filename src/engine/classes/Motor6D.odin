package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"

Motor6D_Class := Class_Info {
	name   = "Motor6D",
	parent = &JointInstance_Class,
}

MOTOR6D_STEPS_PER_SECOND :: 60

Motor6D :: struct {
	using joint:   JointInstance,
	transform:     datatypes.CFrame,
	current_angle: f64,
	desired_angle: f64,
	max_velocity:  f64,
}

Motor6D_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	motor := new(Motor6D)
	motor.joint = JointInstance_Init(&Motor6D_Class, "Motor6D")
	motor.name = "Motor6D"
	motor.transform = datatypes.CFrame_Identity
	return &motor.object
}

Motor6D_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	if object == nil {return}
	motor := cast(^Motor6D)object
	Weld_release(&motor.joint)
	motor.part0 = nil
	motor.part1 = nil
	Object_Destroy(object)
	free(motor)
}

Motor6D_clone :: proc(source: ^Object, destination: ^Object) {
	JointInstance_clone(source, destination)
	src, dst := cast(^Motor6D)source, cast(^Motor6D)destination
	dst.transform = src.transform
	dst.current_angle = src.current_angle
	dst.desired_angle = src.desired_angle
	dst.max_velocity = src.max_velocity
}

Motor6D_Advance :: proc(motor: ^Motor6D, delta_time: f64) {
	remaining := motor.desired_angle - motor.current_angle
	if remaining == 0 || motor.max_velocity <= 0 {return}
	limit := motor.max_velocity * MOTOR6D_STEPS_PER_SECOND * delta_time
	if abs(remaining) <= limit {
		motor.current_angle = motor.desired_angle
	} else {
		motor.current_angle += math.sign(remaining) * limit
	}
}

motor6d_finite_argument :: proc(L: ^vm.State, index: int, message: string) -> (f64, bool) {
	value := vm.ArgNumber(L, index)
	if math.is_nan(value) || math.is_inf(value) {
		_ = vm.RaiseError(L, message)
		return 0, false
	}
	return value, true
}

Motor6D_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	motor := cast(^Motor6D)object
	switch key {
	case "Transform":
		datatypes.Push_CFrame(L, datatype_registry, motor.transform)
	case "CurrentAngle":
		vm.PushNumber(L, motor.current_angle)
	case "DesiredAngle":
		vm.PushNumber(L, motor.desired_angle)
	case "MaxVelocity":
		vm.PushNumber(L, motor.max_velocity)
	case "SetDesiredAngle":
		vm.PushUserdataMethod(L, key)
	case:
		return JointInstance_get(L, object, datatype_registry, enum_registry, key)
	}
	return true
}

Motor6D_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	motor := cast(^Motor6D)object
	switch key {
	case "Transform":
		transform := datatypes.Arg_CFrame(L, value_index, datatype_registry)
		if !joint_valid_cframe(transform) {
			_ = vm.RaiseError(L, "Transform must be a finite CFrame")
			return true
		}
		motor.transform = transform
	case "CurrentAngle":
		motor.current_angle = motor6d_finite_argument(
			L,
			value_index,
			"CurrentAngle must be a finite number",
		) or_return
	case "DesiredAngle":
		motor.desired_angle = motor6d_finite_argument(
			L,
			value_index,
			"DesiredAngle must be a finite number",
		) or_return
	case "MaxVelocity":
		velocity := motor6d_finite_argument(
			L,
			value_index,
			"MaxVelocity must be a finite number",
		) or_return
		if velocity < 0 {
			_ = vm.RaiseError(L, "MaxVelocity can't be negative")
			return true
		}
		motor.max_velocity = velocity
	case:
		return JointInstance_set(
			L,
			object,
			datatype_registry,
			enum_registry,
			key,
			value_index,
		)
	}
	return true
}

Motor6D_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if method != "SetDesiredAngle" {return 0, false}
	motor := cast(^Motor6D)object
	if angle, ok := motor6d_finite_argument(L, 2, "SetDesiredAngle requires a finite number"); ok {
		motor.desired_angle = angle
	}
	return 0, true
}

Register_Motor6D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Motor6D_Class,
		Motor6D_construct,
		Motor6D_destroy,
		get = Motor6D_get,
		set = Motor6D_set,
		clone = Motor6D_clone,
		namecall = Motor6D_namecall,
		properties = []string{"Transform", "CurrentAngle", "DesiredAngle", "MaxVelocity"},
		methods = []string{"SetDesiredAngle"},
	)
}
