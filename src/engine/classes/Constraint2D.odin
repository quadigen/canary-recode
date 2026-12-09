package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:fmt"
import "core:math"
import box2d "vendor:box2d"

// 2D constraints mirror the 3D ones: Attachment2D endpoints (or Part0/Part1
// for welds) and the same property names. Workspace2D turns each enabled
// constraint into a Box2D joint every step and writes the Current* values
// back. Lengths are in pixels, angles in degrees, angular speeds in rad/s.

Constraint2D_Class := Class_Info {
	name   = "Constraint2D",
	parent = &Instance_Class,
}
WeldConstraint2D_Class := Class_Info {
	name   = "WeldConstraint2D",
	parent = &Constraint2D_Class,
}
HingeConstraint2D_Class := Class_Info {
	name   = "HingeConstraint2D",
	parent = &Constraint2D_Class,
}
RopeConstraint2D_Class := Class_Info {
	name   = "RopeConstraint2D",
	parent = &Constraint2D_Class,
}
SpringConstraint2D_Class := Class_Info {
	name   = "SpringConstraint2D",
	parent = &Constraint2D_Class,
}
PrismaticConstraint2D_Class := Class_Info {
	name   = "PrismaticConstraint2D",
	parent = &Constraint2D_Class,
}
// Movers: force and velocity actuators acting on Attachment0's part.
VectorForce2D_Class := Class_Info {
	name   = "VectorForce2D",
	parent = &Constraint2D_Class,
}
LineForce2D_Class := Class_Info {
	name   = "LineForce2D",
	parent = &Constraint2D_Class,
}
Torque2D_Class := Class_Info {
	name   = "Torque2D",
	parent = &Constraint2D_Class,
}
LinearVelocity2D_Class := Class_Info {
	name   = "LinearVelocity2D",
	parent = &Constraint2D_Class,
}
AngularVelocity2D_Class := Class_Info {
	name   = "AngularVelocity2D",
	parent = &Constraint2D_Class,
}
AlignPosition2D_Class := Class_Info {
	name   = "AlignPosition2D",
	parent = &Constraint2D_Class,
}
AlignOrientation2D_Class := Class_Info {
	name   = "AlignOrientation2D",
	parent = &Constraint2D_Class,
}

Constraint2D_Kind :: enum {
	Weld,
	Hinge,
	Rope,
	Spring,
	Prismatic,
	VectorForce,
	LineForce,
	Torque,
	LinearVelocity,
	AngularVelocity,
	AlignPosition,
	AlignOrientation,
}

Constraint2D_Is_Mover :: proc(c: ^Constraint2D) -> bool {
	return c.kind >= .VectorForce
}

Constraint2D :: struct {
	using object:      Object,
	kind:              Constraint2D_Kind,
	enabled:           bool,
	attachment0:       ^Object,
	attachment1:       ^Object,
	part0, part1:      ^Object,
	// Changing any structural setting rebuilds the Box2D joint.
	revision:          u64,
	active:            bool,
	// Hinge / Prismatic
	actuator_type:     enums.ActuatorType,
	limits_enabled:    bool,
	lower, upper:      f32,
	motor_velocity:    f32,
	motor_max:         f32,
	servo_max:         f32,
	servo_speed:       f32,
	target:            f32,
	// Rope / Spring
	length:            f32,
	stiffness:         f32,
	damping:           f32,
	min_length:        f32,
	max_length:        f32,
	// Movers. `vector` is Force, VectorVelocity or Position; `amount` is
	// LineForce Magnitude or Torque; `max_force` doubles as MaxTorque and
	// `max_speed` as MaxAngularVelocity. AngularVelocity uses motor_velocity,
	// AlignOrientation's Rotation uses target.
	vector:            [2]f32,
	amount:            f32,
	max_force:         f32,
	max_speed:         f32,
	responsiveness:    f32,
	relative_to:       enums.ActuatorRelativeTo,
	apply_at_com:      bool,
	inverse_square:    bool,
	reaction:          bool,
	rigidity:          bool,
	two_attachment:    bool,
	// Written back by Workspace2D.
	current:           f32,
	joint_owner:       rawptr,
	joint_release:     proc(owner: rawptr, c: ^Constraint2D),
}

constraint2d_info :: proc(kind: Constraint2D_Kind) -> ^Class_Info {
	switch kind {
	case .Weld:
		return &WeldConstraint2D_Class
	case .Hinge:
		return &HingeConstraint2D_Class
	case .Rope:
		return &RopeConstraint2D_Class
	case .Spring:
		return &SpringConstraint2D_Class
	case .Prismatic:
		return &PrismaticConstraint2D_Class
	case .VectorForce:
		return &VectorForce2D_Class
	case .LineForce:
		return &LineForce2D_Class
	case .Torque:
		return &Torque2D_Class
	case .LinearVelocity:
		return &LinearVelocity2D_Class
	case .AngularVelocity:
		return &AngularVelocity2D_Class
	case .AlignPosition:
		return &AlignPosition2D_Class
	case .AlignOrientation:
		return &AlignOrientation2D_Class
	}
	return &Constraint2D_Class
}

constraint2d_new :: proc(kind: Constraint2D_Kind) -> ^Object {
	c := new(Constraint2D)
	info := constraint2d_info(kind)
	c.object = Object_Init(info)
	c.name = info.name
	c.kind = kind
	c.enabled = true
	switch kind {
	case .Weld:
	case .Hinge:
		c.lower, c.upper = -45, 45
		c.servo_speed = 10
	case .Rope:
		c.length = 100
	case .Spring:
		c.length = 100
		c.stiffness = 100
		c.damping = 5
		c.max_length = 1000
	case .Prismatic:
		c.lower, c.upper = -100, 100
		c.servo_speed = 100
	case .VectorForce:
		c.vector = {1000, 0}
		c.relative_to = .Attachment0
	case .LineForce:
		c.amount = 1000
		c.max_force = CONSTRAINT2D_UNLIMITED
	case .Torque:
	case .LinearVelocity:
		c.max_force = 1000
		c.relative_to = .World
	case .AngularVelocity:
		c.max_force = 1000
	case .AlignPosition, .AlignOrientation:
		c.max_force = 10000
		c.max_speed = CONSTRAINT2D_UNLIMITED
		c.responsiveness = 10
	}
	Physics2D_Track_References(&c.object)
	return &c.object
}

WeldConstraint2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.Weld)}
HingeConstraint2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.Hinge)}
RopeConstraint2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.Rope)}
SpringConstraint2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.Spring)}
PrismaticConstraint2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.Prismatic)}
VectorForce2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.VectorForce)}
LineForce2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.LineForce)}
Torque2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.Torque)}
LinearVelocity2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.LinearVelocity)}
AngularVelocity2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.AngularVelocity)}
AlignPosition2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.AlignPosition)}
AlignOrientation2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.AlignOrientation)}

// math.huge clamps to this; movers treat it as "no limit".
CONSTRAINT2D_UNLIMITED :: f32(1.0e12)
Constraint2D_construct :: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object {return constraint2d_new(.Weld)}

Constraint2D_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	c := cast(^Constraint2D)object
	if c.joint_owner != nil && c.joint_release != nil {c.joint_release(c.joint_owner, c)}
	Physics2D_Untrack_References(object)
	Object_Destroy(object)
	free(c)
}

Constraint2D_clone :: proc(source, destination: ^Object) {
	src, dst := cast(^Constraint2D)source, cast(^Constraint2D)destination
	object := dst.object
	dst^ = src^
	dst.object = object
	dst.active, dst.current, dst.revision = false, 0, 0
	dst.joint_owner, dst.joint_release = nil, nil
}

constraint2d_uses_attachments :: proc(c: ^Constraint2D) -> bool {return c.kind != .Weld}

Constraint2D_Endpoint_Part :: proc(c: ^Constraint2D, index: int) -> ^Part2D {
	endpoint: ^Object
	if constraint2d_uses_attachments(c) {
		attachment := c.attachment0 if index == 0 else c.attachment1
		if attachment != nil {endpoint = attachment.parent}
	} else {
		endpoint = c.part0 if index == 0 else c.part1
	}
	if endpoint == nil || endpoint.destroyed || !Is_A_Class(endpoint, &Part2D_Class) {return nil}
	return cast(^Part2D)endpoint
}

constraint2d_number :: proc(c: ^Constraint2D, key: string) -> (^f32, bool) {
	switch c.kind {
	case .Weld:
	case .Hinge:
		switch key {
		case "LowerAngle":
			return &c.lower, true
		case "UpperAngle":
			return &c.upper, true
		case "AngularVelocity":
			return &c.motor_velocity, true
		case "MotorMaxTorque":
			return &c.motor_max, true
		case "ServoMaxTorque":
			return &c.servo_max, true
		case "AngularSpeed":
			return &c.servo_speed, true
		case "TargetAngle":
			return &c.target, true
		}
	case .Prismatic:
		switch key {
		case "LowerLimit":
			return &c.lower, true
		case "UpperLimit":
			return &c.upper, true
		case "Velocity":
			return &c.motor_velocity, true
		case "MotorMaxForce":
			return &c.motor_max, true
		case "ServoMaxForce":
			return &c.servo_max, true
		case "Speed":
			return &c.servo_speed, true
		case "TargetPosition":
			return &c.target, true
		}
	case .Rope:
		if key == "Length" {return &c.length, true}
	case .Spring:
		switch key {
		case "FreeLength":
			return &c.length, true
		case "Stiffness":
			return &c.stiffness, true
		case "Damping":
			return &c.damping, true
		case "MinLength":
			return &c.min_length, true
		case "MaxLength":
			return &c.max_length, true
		}
	case .VectorForce:
	case .LineForce:
		switch key {
		case "Magnitude":
			return &c.amount, true
		case "MaxForce":
			return &c.max_force, true
		}
	case .Torque:
		if key == "Torque" {return &c.amount, true}
	case .LinearVelocity:
		if key == "MaxForce" {return &c.max_force, true}
	case .AngularVelocity:
		switch key {
		case "AngularVelocity":
			return &c.motor_velocity, true
		case "MaxTorque":
			return &c.max_force, true
		}
	case .AlignPosition:
		switch key {
		case "MaxForce":
			return &c.max_force, true
		case "MaxVelocity":
			return &c.max_speed, true
		case "Responsiveness":
			return &c.responsiveness, true
		}
	case .AlignOrientation:
		switch key {
		case "Rotation":
			return &c.target, true
		case "MaxTorque":
			return &c.max_force, true
		case "MaxAngularVelocity":
			return &c.max_speed, true
		case "Responsiveness":
			return &c.responsiveness, true
		}
	}
	return nil, false
}

constraint2d_current_name :: proc(kind: Constraint2D_Kind) -> string {
	switch kind {
	case .Hinge:
		return "CurrentAngle"
	case .Prismatic:
		return "CurrentPosition"
	case .Rope:
		return "CurrentDistance"
	case .Spring:
		return "CurrentLength"
	case .Weld, .VectorForce, .LineForce, .Torque, .LinearVelocity, .AngularVelocity, .AlignPosition, .AlignOrientation:
	}
	return ""
}

// Motor and servo targets are read every step; only these may change
// without rebuilding the joint.
constraint2d_live_property :: proc(key: string) -> bool {
	switch key {
	case "AngularVelocity", "Velocity", "TargetAngle", "TargetPosition", "AngularSpeed", "Speed", "MotorMaxTorque", "MotorMaxForce", "ServoMaxTorque", "ServoMaxForce":
		return true
	}
	return false
}

// Key of the mover's Vector2 property, or "".
constraint2d_vector_name :: proc(kind: Constraint2D_Kind) -> string {
	#partial switch kind {
	case .VectorForce:
		return "Force"
	case .LinearVelocity:
		return "VectorVelocity"
	case .AlignPosition:
		return "Position"
	}
	return ""
}

constraint2d_flag :: proc(c: ^Constraint2D, key: string) -> (^bool, bool) {
	#partial switch c.kind {
	case .VectorForce:
		if key == "ApplyAtCenterOfMass" {return &c.apply_at_com, true}
	case .LineForce:
		switch key {
		case "ApplyAtCenterOfMass":
			return &c.apply_at_com, true
		case "InverseSquareLaw":
			return &c.inverse_square, true
		case "ReactionForceEnabled":
			return &c.reaction, true
		}
	case .AlignPosition, .AlignOrientation:
		if key == "RigidityEnabled" {return &c.rigidity, true}
	}
	return nil, false
}

constraint2d_mode_enum :: proc(kind: Constraint2D_Kind) -> string {
	#partial switch kind {
	case .AlignPosition:
		return "PositionAlignmentMode"
	case .AlignOrientation:
		return "OrientationAlignmentMode"
	}
	return ""
}

constraint2d_has_relative_to :: proc(kind: Constraint2D_Kind) -> bool {
	return kind == .VectorForce || kind == .LinearVelocity
}

constraint2d_mover_get :: proc(L: ^vm.State, c: ^Constraint2D, dr: ^datatypes.Registry, er: ^enums.Registry, key: string) -> bool {
	if name := constraint2d_vector_name(c.kind); name != "" && key == name {
		if dr == nil {return false}
		datatypes.Push_Vector2(L, dr, {c.vector[0], c.vector[1]})
		return true
	}
	if flag, ok := constraint2d_flag(c, key); ok {
		vm.PushBoolean(L, flag^)
		return true
	}
	if key == "RelativeTo" && constraint2d_has_relative_to(c.kind) {
		return er != nil && enums.Push_Item_By_Value(L, er, "ActuatorRelativeTo", i64(c.relative_to))
	}
	if mode := constraint2d_mode_enum(c.kind); mode != "" && key == "Mode" {
		return er != nil && enums.Push_Item_By_Value(L, er, mode, i64(1 if c.two_attachment else 0))
	}
	return false
}

constraint2d_mover_set :: proc(L: ^vm.State, c: ^Constraint2D, dr: ^datatypes.Registry, er: ^enums.Registry, key: string, index: int) -> bool {
	if name := constraint2d_vector_name(c.kind); name != "" && key == name {
		if dr == nil {return false}
		v := datatypes.Arg_Vector2(L, index, dr)
		if math.is_nan(v.X) || math.is_nan(v.Y) || math.is_inf(v.X) || math.is_inf(v.Y) {
			_ = vm.RaiseError(L, fmt.tprintf("%s must be finite", key))
			return true
		}
		c.vector = {v.X, v.Y}
		return true
	}
	if flag, ok := constraint2d_flag(c, key); ok {
		flag^ = vm.ArgBoolean(L, index)
		return true
	}
	if key == "RelativeTo" && constraint2d_has_relative_to(c.kind) {
		if er == nil {return false}
		c.relative_to = enums.ActuatorRelativeTo(enums.Arg_Item(L, index, er, "ActuatorRelativeTo").value)
		return true
	}
	if mode := constraint2d_mode_enum(c.kind); mode != "" && key == "Mode" {
		if er == nil {return false}
		c.two_attachment = enums.Arg_Item(L, index, er, mode).value == 1
		return true
	}
	return false
}

Constraint2D_get :: proc(
	L: ^vm.State,
	object: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
) -> bool {
	c := cast(^Constraint2D)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, c.enabled)
		return true
	case "Active":
		vm.PushBoolean(L, c.active)
		return true
	}
	if constraint2d_uses_attachments(c) {
		switch key {
		case "Attachment0":
			Push_Object(L, c.attachment0)
			return true
		case "Attachment1":
			Push_Object(L, c.attachment1)
			return true
		}
	} else {
		switch key {
		case "Part0":
			Push_Object(L, c.part0)
			return true
		case "Part1":
			Push_Object(L, c.part1)
			return true
		}
	}
	if Constraint2D_Is_Mover(c) && constraint2d_mover_get(L, c, dr, er, key) {return true}
	if c.kind == .Hinge || c.kind == .Prismatic {
		switch key {
		case "ActuatorType":
			return er != nil && enums.Push_Item_By_Value(L, er, "ActuatorType", i64(c.actuator_type))
		case "LimitsEnabled":
			vm.PushBoolean(L, c.limits_enabled)
			return true
		}
	}
	if c.kind == .Spring && key == "LimitsEnabled" {
		vm.PushBoolean(L, c.limits_enabled)
		return true
	}
	if name := constraint2d_current_name(c.kind); name != "" && key == name {
		vm.PushNumber(L, f64(c.current))
		return true
	}
	if field, ok := constraint2d_number(c, key); ok {
		vm.PushNumber(L, f64(field^))
		return true
	}
	return false
}

constraint2d_set_endpoint :: proc(
	L: ^vm.State,
	c: ^Constraint2D,
	slot: ^^Object,
	index: int,
	required: ^Class_Info,
	key: string,
) {
	if vm.IsNil(L, index) {
		slot^ = nil
	} else {
		value := object_from_argument(L, index)
		if value == nil || !Is_A_Class(value, required) {
			_ = vm.RaiseError(L, fmt.tprintf("%s must be a %s", key, required.name))
			return
		}
		slot^ = value
	}
	c.revision += 1
}

Constraint2D_set :: proc(
	L: ^vm.State,
	object: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	c := cast(^Constraint2D)object
	switch key {
	case "Enabled":
		c.enabled = vm.ArgBoolean(L, index)
		c.revision += 1
		return true
	case "Active":
		_ = vm.RaiseError(L, "Active is read-only")
		return true
	}
	if constraint2d_uses_attachments(c) {
		switch key {
		case "Attachment0":
			constraint2d_set_endpoint(L, c, &c.attachment0, index, &Attachment2D_Class, key)
			return true
		case "Attachment1":
			constraint2d_set_endpoint(L, c, &c.attachment1, index, &Attachment2D_Class, key)
			return true
		}
	} else {
		switch key {
		case "Part0":
			constraint2d_set_endpoint(L, c, &c.part0, index, &Part2D_Class, key)
			return true
		case "Part1":
			constraint2d_set_endpoint(L, c, &c.part1, index, &Part2D_Class, key)
			return true
		}
	}
	if Constraint2D_Is_Mover(c) && constraint2d_mover_set(L, c, dr, er, key, index) {return true}
	if c.kind == .Hinge || c.kind == .Prismatic {
		switch key {
		case "ActuatorType":
			if er == nil {return false}
			item := enums.Arg_Item(L, index, er, "ActuatorType")
			c.actuator_type = enums.ActuatorType(item.value)
			c.revision += 1
			return true
		case "LimitsEnabled":
			c.limits_enabled = vm.ArgBoolean(L, index)
			c.revision += 1
			return true
		}
	}
	if c.kind == .Spring && key == "LimitsEnabled" {
		c.limits_enabled = vm.ArgBoolean(L, index)
		c.revision += 1
		return true
	}
	if name := constraint2d_current_name(c.kind); name != "" && key == name {
		_ = vm.RaiseError(L, fmt.tprintf("%s is read-only", key))
		return true
	}
	if field, ok := constraint2d_number(c, key); ok {
		value := vm.ArgNumber(L, index)
		if math.is_nan(value) {
			_ = vm.RaiseError(L, fmt.tprintf("%s must be a number", key))
			return true
		}
		// math.huge is a common "unlimited" value for motor limits.
		field^ = f32(clamp(value, -1.0e12, 1.0e12))
		switch key {
		case "Length", "FreeLength", "MinLength", "MaxLength", "Stiffness", "Damping", "MotorMaxTorque", "MotorMaxForce", "ServoMaxTorque", "ServoMaxForce", "AngularSpeed", "Speed":
			field^ = max(field^, 0)
		case "MaxForce", "MaxTorque", "MaxVelocity", "MaxAngularVelocity", "Responsiveness":
			if Constraint2D_Is_Mover(c) {field^ = max(field^, 0)}
		}
		if !Constraint2D_Is_Mover(c) && !constraint2d_live_property(key) {c.revision += 1}
		return true
	}
	return false
}

CONSTRAINT2D_WELD_PROPERTIES := [?]string{"Enabled", "Active", "Part0", "Part1"}
CONSTRAINT2D_HINGE_PROPERTIES := [?]string {
	"Enabled",
	"Active",
	"Attachment0",
	"Attachment1",
	"ActuatorType",
	"AngularVelocity",
	"MotorMaxTorque",
	"ServoMaxTorque",
	"AngularSpeed",
	"TargetAngle",
	"LimitsEnabled",
	"LowerAngle",
	"UpperAngle",
	"CurrentAngle",
}
CONSTRAINT2D_ROPE_PROPERTIES := [?]string{"Enabled", "Active", "Attachment0", "Attachment1", "Length", "CurrentDistance"}
CONSTRAINT2D_SPRING_PROPERTIES := [?]string {
	"Enabled",
	"Active",
	"Attachment0",
	"Attachment1",
	"FreeLength",
	"Stiffness",
	"Damping",
	"LimitsEnabled",
	"MinLength",
	"MaxLength",
	"CurrentLength",
}
CONSTRAINT2D_PRISMATIC_PROPERTIES := [?]string {
	"Enabled",
	"Active",
	"Attachment0",
	"Attachment1",
	"ActuatorType",
	"Velocity",
	"MotorMaxForce",
	"ServoMaxForce",
	"Speed",
	"TargetPosition",
	"LimitsEnabled",
	"LowerLimit",
	"UpperLimit",
	"CurrentPosition",
}

CONSTRAINT2D_VECTOR_FORCE_PROPERTIES := [?]string {
	"Enabled", "Active", "Attachment0", "Attachment1", "Force", "RelativeTo", "ApplyAtCenterOfMass",
}
CONSTRAINT2D_LINE_FORCE_PROPERTIES := [?]string {
	"Enabled", "Active", "Attachment0", "Attachment1", "Magnitude", "MaxForce",
	"InverseSquareLaw", "ApplyAtCenterOfMass", "ReactionForceEnabled",
}
CONSTRAINT2D_TORQUE_PROPERTIES := [?]string{"Enabled", "Active", "Attachment0", "Torque"}
CONSTRAINT2D_LINEAR_VELOCITY_PROPERTIES := [?]string {
	"Enabled", "Active", "Attachment0", "Attachment1", "VectorVelocity", "MaxForce", "RelativeTo",
}
CONSTRAINT2D_ANGULAR_VELOCITY_PROPERTIES := [?]string{"Enabled", "Active", "Attachment0", "AngularVelocity", "MaxTorque"}
CONSTRAINT2D_ALIGN_POSITION_PROPERTIES := [?]string {
	"Enabled", "Active", "Attachment0", "Attachment1", "Mode", "Position",
	"MaxForce", "MaxVelocity", "Responsiveness", "RigidityEnabled",
}
CONSTRAINT2D_ALIGN_ORIENTATION_PROPERTIES := [?]string {
	"Enabled", "Active", "Attachment0", "Attachment1", "Mode", "Rotation",
	"MaxTorque", "MaxAngularVelocity", "Responsiveness", "RigidityEnabled",
}

Constraint2D_Properties :: proc(kind: Constraint2D_Kind) -> []string {
	switch kind {
	case .Weld:
		return CONSTRAINT2D_WELD_PROPERTIES[:]
	case .Hinge:
		return CONSTRAINT2D_HINGE_PROPERTIES[:]
	case .Rope:
		return CONSTRAINT2D_ROPE_PROPERTIES[:]
	case .Spring:
		return CONSTRAINT2D_SPRING_PROPERTIES[:]
	case .Prismatic:
		return CONSTRAINT2D_PRISMATIC_PROPERTIES[:]
	case .VectorForce:
		return CONSTRAINT2D_VECTOR_FORCE_PROPERTIES[:]
	case .LineForce:
		return CONSTRAINT2D_LINE_FORCE_PROPERTIES[:]
	case .Torque:
		return CONSTRAINT2D_TORQUE_PROPERTIES[:]
	case .LinearVelocity:
		return CONSTRAINT2D_LINEAR_VELOCITY_PROPERTIES[:]
	case .AngularVelocity:
		return CONSTRAINT2D_ANGULAR_VELOCITY_PROPERTIES[:]
	case .AlignPosition:
		return CONSTRAINT2D_ALIGN_POSITION_PROPERTIES[:]
	case .AlignOrientation:
		return CONSTRAINT2D_ALIGN_ORIENTATION_PROPERTIES[:]
	}
	return nil
}

constraint2d_register :: proc(
	registry: ^Registry,
	info: ^Class_Info,
	construct: proc(r: ^Renderer_Object, dm: rawptr) -> ^Object,
	kind: Constraint2D_Kind,
	creatable := true,
) {
	Register_Class(
		registry,
		info,
		construct,
		Constraint2D_destroy,
		creatable = creatable,
		get = Constraint2D_get,
		set = Constraint2D_set,
		clone = Constraint2D_clone,
		properties = Constraint2D_Properties(kind),
	)
}

Register_Constraint2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &Constraint2D_Class, Constraint2D_construct, .Weld, creatable = false)
}
Register_WeldConstraint2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &WeldConstraint2D_Class, WeldConstraint2D_construct, .Weld)
}
Register_HingeConstraint2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &HingeConstraint2D_Class, HingeConstraint2D_construct, .Hinge)
}
Register_RopeConstraint2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &RopeConstraint2D_Class, RopeConstraint2D_construct, .Rope)
}
Register_SpringConstraint2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &SpringConstraint2D_Class, SpringConstraint2D_construct, .Spring)
}
Register_PrismaticConstraint2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &PrismaticConstraint2D_Class, PrismaticConstraint2D_construct, .Prismatic)
}
Register_VectorForce2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &VectorForce2D_Class, VectorForce2D_construct, .VectorForce)
}
Register_LineForce2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &LineForce2D_Class, LineForce2D_construct, .LineForce)
}
Register_Torque2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &Torque2D_Class, Torque2D_construct, .Torque)
}
Register_LinearVelocity2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &LinearVelocity2D_Class, LinearVelocity2D_construct, .LinearVelocity)
}
Register_AngularVelocity2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &AngularVelocity2D_Class, AngularVelocity2D_construct, .AngularVelocity)
}
Register_AlignPosition2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &AlignPosition2D_Class, AlignPosition2D_construct, .AlignPosition)
}
Register_AlignOrientation2D :: proc(registry: ^Registry) {
	constraint2d_register(registry, &AlignOrientation2D_Class, AlignOrientation2D_construct, .AlignOrientation)
}

// ---- references held by 2D objects ----------------------------------------
//
// Constraints, models, cameras and Workspace2D point at other instances
// through raw pointers. Physics2D_Object_Released runs when any object is
// destroyed and clears every pointer to it, so none of them dangle.

Physics2D_Clear_Proc :: proc(holder, target: ^Object)

physics2d_ref_holders: map[^Object]Physics2D_Clear_Proc

physics2d_clear_default :: proc(holder, target: ^Object) {
	switch {
	case Is_A_Class(holder, &Constraint2D_Class):
		c := cast(^Constraint2D)holder
		hit := false
		for slot in ([]^^Object{&c.attachment0, &c.attachment1, &c.part0, &c.part1}) {
			if slot^ == target {slot^ = nil; hit = true}
		}
		if hit {c.revision += 1}
	case Is_A_Class(holder, &Model2D_Class):
		m := cast(^Model2D)holder
		if m.primary_part == target {m.primary_part = nil}
	case Is_A_Class(holder, &Camera2D_Class):
		cam := cast(^Camera2D)holder
		if cam.camera_subject == target {cam.camera_subject = nil}
	}
}

Physics2D_Track_References :: proc(object: ^Object, clear: Physics2D_Clear_Proc = physics2d_clear_default) {
	physics2d_ref_holders[object] = clear
}

Physics2D_Untrack_References :: proc(object: ^Object) {
	delete_key(&physics2d_ref_holders, object)
}

Physics2D_Object_Released :: proc(object: ^Object) {
	if len(physics2d_ref_holders) == 0 {return}
	for holder, clear in physics2d_ref_holders {
		if holder != object {clear(holder, object)}
	}
}

// Clones copy pointers verbatim; retarget the ones inside the cloned subtree.
Physics2D_Remap_Cloned :: proc(original, copy: ^Object, clones: map[^Object]^Object) {
	switch {
	case Is_A_Class(original, &Constraint2D_Class):
		c := cast(^Constraint2D)copy
		for slot in ([]^^Object{&c.attachment0, &c.attachment1, &c.part0, &c.part1}) {
			if mapped := clones[slot^]; mapped != nil {slot^ = mapped}
		}
	case Is_A_Class(original, &Model2D_Class):
		m := cast(^Model2D)copy
		if mapped := clones[m.primary_part]; mapped != nil {m.primary_part = mapped}
	case Is_A_Class(original, &Camera2D_Class):
		cam := cast(^Camera2D)copy
		if mapped := clones[cam.camera_subject]; mapped != nil {cam.camera_subject = mapped}
	}
}

Physics2D_Property_Is_Instance_Reference :: proc(object: ^Object, property: string) -> bool {
	switch property {
	case "Attachment0", "Attachment1", "Part0", "Part1":
		return Is_A_Class(object, &Constraint2D_Class)
	case "PrimaryPart":
		return Is_A_Class(object, &Model2D_Class)
	case "CameraSubject":
		return Is_A_Class(object, &Camera2D_Class)
	case "CurrentCamera":
		return object.class.name == "Workspace2D"
	}
	return false
}

// Runtime-only values that must not be saved.
Physics2D_Property_Is_Derived :: proc(object: ^Object, property: string) -> bool {
	if Is_A_Class(object, &Part2D_Class) {return Part2D_Property_Is_Derived(property)}
	if Is_A_Class(object, &Constraint2D_Class) {
		c := cast(^Constraint2D)object
		return property == "Active" || property == constraint2d_current_name(c.kind)
	}
	return false
}

// ---- collision filtering ----------------------------------------------------
//
// A shape's category bit is its collision group (PhysicsService, 32 groups).
// Its mask holds the groups it collides with, plus QUERY when CanQuery and
// TOUCH when CanTouch. No shape has those two categories, so they never
// affect collisions; spatial queries and touch queries use them as their
// own category, which makes CanCollide, CanQuery and CanTouch independent.

PHYSICS2D_GROUP_COUNT :: 32
PHYSICS2D_ALL_GROUPS :: u64(1 << PHYSICS2D_GROUP_COUNT) - 1
PHYSICS2D_QUERY_BIT :: u64(1) << 62
PHYSICS2D_TOUCH_BIT :: u64(1) << 61
// Category of the Workspace2D viewport border. Colliding parts include it in
// their mask; queries and touch checks never do, so the border is invisible
// to Raycast, overlap queries and Touched.
PHYSICS2D_BOUNDS_BIT :: u64(1) << 60

Physics2D_Query_Filter :: proc(groups: u64 = PHYSICS2D_ALL_GROUPS) -> box2d.QueryFilter {
	return {categoryBits = PHYSICS2D_QUERY_BIT, maskBits = groups}
}

Physics2D_Touch_Filter :: proc(groups: u64 = PHYSICS2D_ALL_GROUPS) -> box2d.QueryFilter {
	return {categoryBits = PHYSICS2D_TOUCH_BIT, maskBits = groups}
}
