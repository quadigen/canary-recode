package services

// Workspace2D's Roblox-style layer over Box2D: collision groups, touch
// events, assemblies, constraints and filtered spatial queries.

import classes "../classes"
import datatypes "../datatypes"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:math"
import box2d "vendor:box2d"

// The Workspace2D that serves GetTouchingParts; set when one is constructed.
workspace2d_active: ^Workspace2D

// ---- collision groups -------------------------------------------------------

workspace2d_refresh_groups :: proc(ws: ^Workspace2D) {
	groups := physics_service_groups_for(ws.data_model)
	for &mask, i in ws.group_masks {
		mask = 0
		for j in 0 ..< classes.PHYSICS2D_GROUP_COUNT {
			if groups == nil || !groups.noncolliding[i][j] {mask |= u64(1) << u64(j)}
		}
	}
}

workspace2d_group_id :: proc(ws: ^Workspace2D, name: string) -> int {
	if name == "" || name == "Default" {return 0}
	return max(physics_service_group_id(physics_service_groups_for(ws.data_model), name), 0)
}

workspace2d_part_filter :: proc(ws: ^Workspace2D, part: ^classes.Part2D, group_index: i32) -> box2d.Filter {
	id := workspace2d_group_id(ws, part.collision_group)
	mask: u64
	if part.can_collide {mask |= ws.group_masks[id] | classes.PHYSICS2D_BOUNDS_BIT}
	if part.can_query {mask |= classes.PHYSICS2D_QUERY_BIT}
	if part.can_touch {mask |= classes.PHYSICS2D_TOUCH_BIT}
	return {categoryBits = u64(1) << u64(id), maskBits = mask, groupIndex = group_index}
}

// Finds shapes that would physically collide with `part`.
workspace2d_collide_filter :: proc(ws: ^Workspace2D, part: ^classes.Part2D) -> box2d.QueryFilter {
	id := workspace2d_group_id(ws, part.collision_group)
	return {categoryBits = u64(1) << u64(id), maskBits = ws.group_masks[id] | classes.PHYSICS2D_BOUNDS_BIT}
}

// ---- viewport border --------------------------------------------------------

WORLD2D_BOUNDS_THICKNESS :: f32(512)

// Keeps a static body of four walls around the world rectangle from (0, 0)
// to ViewportSize, rebuilt when the viewport is resized.
workspace2d_sync_bounds :: proc(ws: ^Workspace2D) {
	size := [2]i32{ws.width, ws.height}
	if box2d.Body_IsValid(ws.bounds_body) {
		if ws.bounds_enabled && ws.bounds_size == size {return}
		box2d.DestroyBody(ws.bounds_body)
		ws.bounds_body = {}
	}
	if !ws.bounds_enabled || !box2d.World_IsValid(ws.world) {return}
	ws.bounds_size = size
	body_def := box2d.DefaultBodyDef()
	body_def.type = .staticBody
	ws.bounds_body = box2d.CreateBody(ws.world, body_def)
	shape_def := box2d.DefaultShapeDef()
	shape_def.filter = {
		categoryBits = classes.PHYSICS2D_BOUNDS_BIT,
		maskBits     = classes.PHYSICS2D_ALL_GROUPS,
	}
	shape_def.material.friction = 0.3
	w, h, t := f32(size[0]), f32(size[1]), WORLD2D_BOUNDS_THICKNESS
	walls := [4][4]f32 {
		// center x, center y, half width, half height (pixels)
		{-t * 0.5, h * 0.5, t * 0.5, h * 0.5 + t},
		{w + t * 0.5, h * 0.5, t * 0.5, h * 0.5 + t},
		{w * 0.5, -t * 0.5, w * 0.5 + t, t * 0.5},
		{w * 0.5, h + t * 0.5, w * 0.5 + t, t * 0.5},
	}
	for wall in walls {
		polygon := box2d.MakeOffsetBox(
			wall[2] / WORLD2D_PIXELS_PER_METER,
			wall[3] / WORLD2D_PIXELS_PER_METER,
			{wall[0], wall[1]} / WORLD2D_PIXELS_PER_METER,
			box2d.Rot_identity,
		)
		_ = box2d.CreatePolygonShape(ws.bounds_body, shape_def, polygon)
	}
}

workspace2d_is_bounds_shape :: proc "contextless" (id: box2d.ShapeId) -> bool {
	return box2d.Shape_GetFilter(id).categoryBits == classes.PHYSICS2D_BOUNDS_BIT
}

// Groups a query in `group_name` may hit: those that collide with it.
workspace2d_query_groups :: proc(ws: ^Workspace2D, group_name: string) -> u64 {
	if group_name == "" {return classes.PHYSICS2D_ALL_GROUPS}
	return ws.group_masks[workspace2d_group_id(ws, group_name)]
}

// ---- shared geometry --------------------------------------------------------

// The part's shape in meters around its center, grown by `inflate` pixels.
workspace2d_part_proxy :: proc(part: ^classes.Part2D, size: [2]f32, angle, inflate: f32) -> box2d.ShapeProxy {
	points: [4]box2d.Vec2
	if part.is_ball {
		radius := (min(size[0], size[1]) * 0.5 + inflate) / WORLD2D_PIXELS_PER_METER
		return box2d.MakeProxy(points[:1], radius)
	}
	hw, hh := size[0] * 0.5, size[1] * 0.5
	points = {{-hw, -hh}, {hw, -hh}, {hw, hh}, {-hw, hh}}
	for &p in points {p = classes.world2d_rotate(p, angle) / WORLD2D_PIXELS_PER_METER}
	return box2d.MakeProxy(points[:], inflate / WORLD2D_PIXELS_PER_METER)
}

// ---- assemblies and mass ----------------------------------------------------

workspace2d_part_mass :: proc(part: ^classes.Part2D, size: [2]f32) -> f32 {
	w, h := size[0] / WORLD2D_PIXELS_PER_METER, size[1] / WORLD2D_PIXELS_PER_METER
	area := w * h
	if part.is_ball {
		r := min(w, h) * 0.5
		area = math.PI * r * r
	}
	return part.density * area
}

workspace2d_find :: proc(parent: []int, i: int) -> int {
	root := i
	for parent[root] != root {root = parent[root]}
	return root
}

// Parts joined by a RigidBody2D or an active WeldConstraint2D form one
// assembly: they share AssemblyMass and never touch each other.
workspace2d_compute_assemblies :: proc(ws: ^Workspace2D) {
	clear(&ws.assembly_of)
	count := len(ws.parts)
	if count == 0 {return}
	parent := make([]int, count, context.temp_allocator)
	index := make(map[^classes.Part2D]int, count, context.temp_allocator)
	for part, i in ws.parts {parent[i] = i; index[part] = i}
	join :: proc(parent: []int, a, b: int) {
		ra, rb := workspace2d_find(parent, a), workspace2d_find(parent, b)
		if ra != rb {parent[ra] = rb}
	}
	group_first := make(map[i32]int, 8, context.temp_allocator)
	for part, i in ws.parts {
		group := ws.part_groups[i]
		if group >= 0 {continue}
		if first, found := group_first[group]; found {join(parent, i, first)} else {group_first[group] = i}
	}
	for c in ws.constraints {
		if c.kind != .Weld || !c.active {continue}
		a, b := classes.Constraint2D_Endpoint_Part(c, 0), classes.Constraint2D_Endpoint_Part(c, 1)
		ia, found_a := index[a]
		ib, found_b := index[b]
		if found_a && found_b {join(parent, ia, ib)}
	}
	totals := make([]f32, count, context.temp_allocator)
	for part, i in ws.parts {
		body, found := ws.body_map[part]
		part.mass = workspace2d_part_mass(part, body.size) if found else 0
		totals[workspace2d_find(parent, i)] += part.mass
	}
	for part, i in ws.parts {
		root := workspace2d_find(parent, i)
		part.assembly_mass = totals[root]
		ws.assembly_of[part] = root
	}
}

// ---- touch events -----------------------------------------------------------

Workspace2D_Touch_Query :: struct {
	ws:       ^Workspace2D,
	self:     ^classes.Part2D,
	assembly: int,
	results:  ^[dynamic]^classes.Part2D,
}

workspace2d_touch_callback :: proc "c" (id: box2d.ShapeId, data: rawptr) -> bool {
	context = tracy.DefaultContext()
	q := cast(^Workspace2D_Touch_Query)data
	other := cast(^classes.Part2D)box2d.Shape_GetUserData(id)
	if other == nil || other == q.self || other.destroyed {return true}
	// Anchored parts only report touches with something that can move.
	if other.anchored && q.self.anchored {return true}
	if assembly, found := q.ws.assembly_of[other]; found && assembly == q.assembly {return true}
	for existing in q.results {if existing == other {return true}}
	append(q.results, other)
	return true
}

// Parts whose shapes overlap or rest against `part` (within one pixel).
workspace2d_touching :: proc(ws: ^Workspace2D, part: ^classes.Part2D, results: ^[dynamic]^classes.Part2D) {
	if !part.can_touch {return}
	body, found := ws.body_map[part]
	if !found || !box2d.Body_IsValid(body.id) {return}
	proxy := workspace2d_part_proxy(part, body.size, body.angle, 1)
	q := Workspace2D_Touch_Query {
		ws       = ws,
		self     = part,
		assembly = ws.assembly_of[part] or_else -1,
		results  = results,
	}
	id := workspace2d_group_id(ws, part.collision_group)
	_ = box2d.World_OverlapShape(
		ws.world,
		body.center / WORLD2D_PIXELS_PER_METER,
		proxy,
		classes.Physics2D_Touch_Filter(ws.group_masks[id]),
		workspace2d_touch_callback,
		&q,
	)
}

workspace2d_touching_query :: proc(part: ^classes.Part2D, results: ^[dynamic]^classes.Part2D) {
	ws := cast(^Workspace2D)part.physics_owner
	if ws == nil {return}
	workspace2d_compute_assemblies(ws)
	workspace2d_touching(ws, part, results)
}

workspace2d_update_touches :: proc(ws: ^Workspace2D, L: ^vm.State) {
	if L == nil {return}
	for part in ws.parts {
		if !classes.Part2D_Wants_Touch_Events(part) {continue}
		clear(&ws.touch_scratch)
		workspace2d_touching(ws, part, &ws.touch_scratch)
		classes.Part2D_Update_Touches(L, part, ws.touch_scratch[:])
	}
}

// ---- constraints ------------------------------------------------------------

// An attachment's center and rotation in world pixels/degrees.
workspace2d_attachment_frame :: proc(
	attachment: ^classes.Object,
	ctx: ^classes.Class_Step_Context,
) -> (
	point: [2]f32,
	angle: f32,
) {
	_, _, w, h := classes.GuiObject_get_absolute_transform(attachment, ctx)
	return classes.WorldObject2D_World_Point(attachment, ctx, {w * 0.5, h * 0.5})
}

workspace2d_local_frame :: proc(body: box2d.BodyId, point: [2]f32, angle: f32) -> box2d.Transform {
	world_rot := box2d.MakeRot(angle * (math.PI / 180))
	return {
		p = box2d.Body_GetLocalPoint(body, point / WORLD2D_PIXELS_PER_METER),
		q = box2d.InvMulRot(box2d.Body_GetRotation(body), world_rot),
	}
}

// Box2D springs take a frequency and damping ratio; Roblox-style springs
// take stiffness and damping. Convert using the pair's effective mass.
workspace2d_spring_params :: proc(c: ^classes.Constraint2D, a, b: box2d.BodyId) -> (hertz, ratio: f32) {
	ma, mb := box2d.Body_GetMass(a), box2d.Body_GetMass(b)
	m: f32
	switch {
	case ma > 0 && mb > 0:
		m = ma * mb / (ma + mb)
	case ma > 0:
		m = ma
	case:
		m = mb
	}
	if m <= 0 || c.stiffness <= 0 {return 0, 0}
	omega := math.sqrt(c.stiffness / m)
	return omega / (2 * math.PI), c.damping / (2 * math.sqrt(c.stiffness * m))
}

workspace2d_create_joint :: proc(
	ws: ^Workspace2D,
	c: ^classes.Constraint2D,
	a, b: ^classes.Part2D,
	body_a, body_b: box2d.BodyId,
	ctx: ^classes.Class_Step_Context,
) -> box2d.JointId {
	frame_a, frame_b := box2d.Transform_identity, box2d.Transform_identity
	if c.kind == .Weld {
		frame_a = box2d.InvMulTransforms(box2d.Body_GetTransform(body_a), box2d.Body_GetTransform(body_b))
	} else {
		pa, angle_a := workspace2d_attachment_frame(c.attachment0, ctx)
		pb, angle_b := workspace2d_attachment_frame(c.attachment1, ctx)
		frame_a = workspace2d_local_frame(body_a, pa, angle_a)
		frame_b = workspace2d_local_frame(body_b, pb, angle_b)
	}
	base := box2d.JointDef {
		bodyIdA          = body_a,
		bodyIdB          = body_b,
		localFrameA      = frame_a,
		localFrameB      = frame_b,
		collideConnected = c.kind == .Rope || c.kind == .Spring,
	}
	ppm := WORLD2D_PIXELS_PER_METER
	#partial switch c.kind {
	case .Weld:
		def := box2d.DefaultWeldJointDef()
		def.base = base
		return box2d.CreateWeldJoint(ws.world, def)
	case .Hinge:
		def := box2d.DefaultRevoluteJointDef()
		def.base = base
		def.enableLimit = c.limits_enabled
		def.lowerAngle = min(c.lower, c.upper) * (math.PI / 180)
		def.upperAngle = max(c.lower, c.upper) * (math.PI / 180)
		def.enableMotor = c.actuator_type != .None
		return box2d.CreateRevoluteJoint(ws.world, def)
	case .Prismatic:
		def := box2d.DefaultPrismaticJointDef()
		def.base = base
		def.enableLimit = c.limits_enabled
		def.lowerTranslation = min(c.lower, c.upper) / ppm
		def.upperTranslation = max(c.lower, c.upper) / ppm
		def.enableMotor = c.actuator_type != .None
		return box2d.CreatePrismaticJoint(ws.world, def)
	case .Rope:
		def := box2d.DefaultDistanceJointDef()
		def.base = base
		def.length = max(c.length, 0.5) / ppm
		// A free distance joint with a max length behaves like a rope.
		def.enableSpring = true
		def.hertz = 0
		def.enableLimit = true
		def.minLength = 0
		def.maxLength = def.length
		return box2d.CreateDistanceJoint(ws.world, def)
	case .Spring:
		def := box2d.DefaultDistanceJointDef()
		def.base = base
		def.length = max(c.length, 0.5) / ppm
		def.enableSpring = true
		def.hertz, def.dampingRatio = workspace2d_spring_params(c, body_a, body_b)
		def.enableLimit = c.limits_enabled
		def.minLength = min(c.min_length, c.max_length) / ppm
		def.maxLength = max(max(c.min_length, c.max_length) / ppm, def.minLength + 0.001)
		return box2d.CreateDistanceJoint(ws.world, def)
	}
	return {}
}

workspace2d_sync_constraints :: proc(ws: ^Workspace2D, ctx: ^classes.Class_Step_Context) {
	clear(&ws.movers)
	for c in ws.constraints {
		if classes.Constraint2D_Is_Mover(c) {
			workspace2d_prepare_mover(ws, c, ctx)
			continue
		}
		a, b := classes.Constraint2D_Endpoint_Part(c, 0), classes.Constraint2D_Endpoint_Part(c, 1)
		body_a, found_a := ws.body_map[a]
		body_b, found_b := ws.body_map[b]
		valid := c.enabled && a != nil && b != nil && a != b && found_a && found_b
		joint, exists := ws.joints[c]
		if exists && (!valid || joint.revision != c.revision || joint.body_a != body_a.id || joint.body_b != body_b.id) {
			if box2d.Joint_IsValid(joint.id) {box2d.DestroyJoint(joint.id)}
			delete_key(&ws.joints, c)
			exists = false
		}
		c.active = valid
		if !valid {continue}
		c.joint_owner, c.joint_release = ws, workspace2d_release_joint
		if !exists {
			joint = {
				revision = c.revision,
				body_a   = body_a.id,
				body_b   = body_b.id,
			}
			// Two anchored parts need no joint; the constraint is still active.
			if !(a.anchored && b.anchored) {
				joint.id = workspace2d_create_joint(ws, c, a, b, body_a.id, body_b.id, ctx)
			}
		}
		joint.epoch = ws.epoch
		ws.joints[c] = joint
	}
	// Constraints that left the world this step.
	stale := make([dynamic]^classes.Constraint2D, context.temp_allocator)
	for c, joint in ws.joints {if joint.epoch != ws.epoch {append(&stale, c)}}
	for c in stale {workspace2d_release_joint(ws, c)}
}

workspace2d_servo_speed :: proc(error, max_speed: f32) -> f32 {
	// Close the remaining error within a few steps, capped at the servo speed.
	return clamp(error * 20, -max_speed, max_speed)
}

// Box2D limits are soft, so an unbounded motor can push straight through
// them. Stop driving outward once the joint sits at a limit.
workspace2d_limit_speed :: proc(c: ^classes.Constraint2D, current, speed, scale: f32) -> f32 {
	if !c.limits_enabled {return speed}
	lower, upper := min(c.lower, c.upper) * scale, max(c.lower, c.upper) * scale
	if speed > 0 && current >= upper {return 0}
	if speed < 0 && current <= lower {return 0}
	return speed
}

workspace2d_drive_servos :: proc(ws: ^Workspace2D) {
	ppm := WORLD2D_PIXELS_PER_METER
	for c, joint in ws.joints {
		if !box2d.Joint_IsValid(joint.id) {continue}
		#partial switch c.kind {
		case .Hinge:
			switch c.actuator_type {
			case .None:
			case .Motor:
				current := box2d.RevoluteJoint_GetCurrentAngle(joint.id)
				speed := workspace2d_limit_speed(c, current, c.motor_velocity, math.PI / 180)
				box2d.RevoluteJoint_SetTargetMotorSpeed(joint.id, speed)
				box2d.RevoluteJoint_SetMaxMotorTorque(joint.id, c.motor_max / (ppm * ppm))
			case .Servo:
				error := c.target * (math.PI / 180) - box2d.RevoluteJoint_GetCurrentAngle(joint.id)
				box2d.RevoluteJoint_SetTargetMotorSpeed(joint.id, workspace2d_servo_speed(error, c.servo_speed))
				box2d.RevoluteJoint_SetMaxMotorTorque(joint.id, c.servo_max / (ppm * ppm))
			}
		case .Prismatic:
			switch c.actuator_type {
			case .None:
			case .Motor:
				current := box2d.PrismaticJoint_GetCurrentTranslation(joint.id)
				speed := workspace2d_limit_speed(c, current, c.motor_velocity / ppm, 1 / ppm)
				box2d.PrismaticJoint_SetTargetMotorSpeed(joint.id, speed)
				box2d.PrismaticJoint_SetMaxMotorForce(joint.id, c.motor_max / ppm)
			case .Servo:
				error := c.target / ppm - box2d.PrismaticJoint_GetCurrentTranslation(joint.id)
				box2d.PrismaticJoint_SetTargetMotorSpeed(joint.id, workspace2d_servo_speed(error, c.servo_speed / ppm))
				box2d.PrismaticJoint_SetMaxMotorForce(joint.id, c.servo_max / ppm)
			}
		}
		if c.actuator_type != .None {box2d.Joint_WakeBodies(joint.id)}
	}
}

// ---- movers -----------------------------------------------------------------
//
// VectorForce2D, LineForce2D, Torque2D, LinearVelocity2D, AngularVelocity2D,
// AlignPosition2D and AlignOrientation2D act on Attachment0's part. Each frame
// the attachments are pinned to their bodies; every physics step then reads
// them back from the bodies' current transforms and applies a force or a
// force-limited impulse. Forces are in mass * pixels / s^2, torques in
// mass * pixels^2 / s^2, angles in degrees and angular speeds in rad/s.

World2D_Mover :: struct {
	c:            ^classes.Constraint2D,
	body:         box2d.BodyId,
	local:        box2d.Vec2,
	local_angle:  f32,
	// Attachment1: on a body when it has one, otherwise fixed in the world.
	has_target:   bool,
	target_body:  box2d.BodyId,
	target_local: box2d.Vec2,
	target_angle: f32,
}

workspace2d_mover_body :: proc(ws: ^Workspace2D, attachment: ^classes.Object) -> (box2d.BodyId, bool) {
	if attachment == nil || attachment.parent == nil || !classes.Is_A_Class(attachment.parent, &classes.Part2D_Class) {
		return {}, false
	}
	body, found := ws.body_map[cast(^classes.Part2D)attachment.parent]
	if !found || !box2d.Body_IsValid(body.id) {return {}, false}
	return body.id, true
}

workspace2d_mover_needs_target :: proc(c: ^classes.Constraint2D) -> bool {
	#partial switch c.kind {
	case .LineForce:
		return true
	case .AlignPosition, .AlignOrientation:
		return c.two_attachment
	case .VectorForce, .LinearVelocity:
		return c.relative_to == .Attachment1
	}
	return false
}

workspace2d_prepare_mover :: proc(ws: ^Workspace2D, c: ^classes.Constraint2D, ctx: ^classes.Class_Step_Context) {
	c.active = false
	part := classes.Constraint2D_Endpoint_Part(c, 0)
	if !c.enabled || part == nil || part.anchored {return}
	body, ok := workspace2d_mover_body(ws, c.attachment0)
	if !ok || box2d.Body_GetType(body) != .dynamicBody {return}
	m := World2D_Mover{c = c, body = body}
	point, angle := workspace2d_attachment_frame(c.attachment0, ctx)
	m.local = box2d.Body_GetLocalPoint(body, point / WORLD2D_PIXELS_PER_METER)
	m.local_angle = angle * (math.PI / 180) - box2d.Rot_GetAngle(box2d.Body_GetRotation(body))
	if workspace2d_mover_needs_target(c) {
		a1 := c.attachment1
		if a1 == nil || a1.destroyed || a1.parent == nil {return}
		tp, ta := workspace2d_attachment_frame(a1, ctx)
		m.has_target = true
		m.target_local, m.target_angle = tp / WORLD2D_PIXELS_PER_METER, ta * (math.PI / 180)
		if tb, found := workspace2d_mover_body(ws, a1); found {
			m.target_body = tb
			m.target_local = box2d.Body_GetLocalPoint(tb, m.target_local)
			m.target_angle -= box2d.Rot_GetAngle(box2d.Body_GetRotation(tb))
		}
	}
	c.active = true
	append(&ws.movers, m)
}

// Attachment1's world point (meters) and angle (radians) right now.
workspace2d_mover_target :: proc(m: ^World2D_Mover) -> (box2d.Vec2, f32) {
	if box2d.Body_IsValid(m.target_body) {
		return box2d.Body_GetWorldPoint(m.target_body, m.target_local),
			box2d.Rot_GetAngle(box2d.Body_GetRotation(m.target_body)) + m.target_angle
	}
	return m.target_local, m.target_angle
}

workspace2d_rotate :: proc(v: box2d.Vec2, angle: f32) -> box2d.Vec2 {
	c, s := math.cos(angle), math.sin(angle)
	return {v[0] * c - v[1] * s, v[0] * s + v[1] * c}
}

workspace2d_clamp_length :: proc(v: box2d.Vec2, limit: f32) -> box2d.Vec2 {
	length := math.sqrt(v[0] * v[0] + v[1] * v[1])
	if length > limit && length > 0 {return v * (limit / length)}
	return v
}

workspace2d_wrap_angle :: proc(a: f32) -> f32 {
	return math.mod(math.mod(a + math.PI, 2 * math.PI) + 2 * math.PI, 2 * math.PI) - math.PI
}

workspace2d_drive_movers :: proc(ws: ^Workspace2D, dt: f32) {
	ppm := WORLD2D_PIXELS_PER_METER
	for &m in ws.movers {
		c := m.c
		if c.destroyed || !box2d.Body_IsValid(m.body) {continue}
		body := m.body
		body_angle := box2d.Rot_GetAngle(box2d.Body_GetRotation(body))
		point := box2d.Body_GetWorldPoint(body, m.local)
		angle := body_angle + m.local_angle
		target_point: box2d.Vec2
		target_angle: f32
		if m.has_target {target_point, target_angle = workspace2d_mover_target(&m)}
		frame: f32
		switch c.relative_to {
		case .World:
		case .Attachment0:
			frame = angle
		case .Attachment1:
			frame = target_angle
		}
		mass := box2d.Body_GetMass(body)
		inertia := box2d.Body_GetRotationalInertia(body)
		// Responsiveness is a rate; above 1/dt it would overshoot every step.
		gain := min(c.responsiveness, 1 / dt)
		#partial switch c.kind {
		case .VectorForce:
			force := workspace2d_rotate(c.vector, frame) / ppm
			if force == {} {continue}
			if c.apply_at_com {
				box2d.Body_ApplyForceToCenter(body, force, true)
			} else {
				box2d.Body_ApplyForce(body, force, point, true)
			}
		case .LineForce:
			delta := target_point - point
			distance := math.sqrt(delta[0] * delta[0] + delta[1] * delta[1])
			if distance < 1e-6 {continue}
			magnitude := c.amount
			if c.inverse_square {
				pixels := distance * ppm
				magnitude /= max(pixels * pixels, 1)
			}
			magnitude = clamp(magnitude, -c.max_force, c.max_force)
			force := delta * (magnitude / (distance * ppm))
			if c.apply_at_com {
				box2d.Body_ApplyForceToCenter(body, force, true)
			} else {
				box2d.Body_ApplyForce(body, force, point, true)
			}
			if c.reaction && box2d.Body_IsValid(m.target_body) && box2d.Body_GetType(m.target_body) == .dynamicBody {
				box2d.Body_ApplyForce(m.target_body, -force, target_point, true)
			}
		case .Torque:
			if c.amount == 0 {continue}
			box2d.Body_ApplyTorque(body, c.amount / (ppm * ppm), true)
		case .LinearVelocity:
			goal := workspace2d_rotate(c.vector, frame) / ppm
			impulse := (goal - box2d.Body_GetLinearVelocity(body)) * mass
			impulse = workspace2d_clamp_length(impulse, c.max_force / ppm * dt)
			box2d.Body_ApplyLinearImpulseToCenter(body, impulse, true)
		case .AngularVelocity:
			impulse := (c.motor_velocity - box2d.Body_GetAngularVelocity(body)) * inertia
			limit := c.max_force / (ppm * ppm) * dt
			box2d.Body_ApplyAngularImpulse(body, clamp(impulse, -limit, limit), true)
		case .AlignPosition:
			goal_point := target_point if c.two_attachment else c.vector / ppm
			error := goal_point - point
			goal: box2d.Vec2
			if c.rigidity {
				goal = error / dt
			} else {
				goal = workspace2d_clamp_length(error * gain, c.max_speed / ppm)
			}
			impulse := (goal - box2d.Body_GetLinearVelocity(body)) * mass
			if !c.rigidity {impulse = workspace2d_clamp_length(impulse, c.max_force / ppm * dt)}
			box2d.Body_ApplyLinearImpulseToCenter(body, impulse, true)
		case .AlignOrientation:
			goal_angle := target_angle if c.two_attachment else c.target * (math.PI / 180)
			error := workspace2d_wrap_angle(goal_angle - angle)
			goal: f32
			if c.rigidity {
				goal = error / dt
			} else {
				goal = clamp(error * gain, -c.max_speed, c.max_speed)
			}
			impulse := (goal - box2d.Body_GetAngularVelocity(body)) * inertia
			if !c.rigidity {
				limit := c.max_force / (ppm * ppm) * dt
				impulse = clamp(impulse, -limit, limit)
			}
			box2d.Body_ApplyAngularImpulse(body, impulse, true)
		}
	}
}

workspace2d_read_constraints :: proc(ws: ^Workspace2D) {
	ppm := WORLD2D_PIXELS_PER_METER
	for c, joint in ws.joints {
		if !box2d.Joint_IsValid(joint.id) {continue}
		#partial switch c.kind {
		case .Weld:
		case .Hinge:
			c.current = box2d.RevoluteJoint_GetCurrentAngle(joint.id) * (180 / math.PI)
		case .Prismatic:
			c.current = box2d.PrismaticJoint_GetCurrentTranslation(joint.id) * ppm
		case .Rope, .Spring:
			c.current = box2d.DistanceJoint_GetCurrentLength(joint.id) * ppm
		}
	}
}

// ---- camera -----------------------------------------------------------------

workspace2d_camera_valid :: proc(object: ^classes.Object) -> bool {
	return object != nil && !object.destroyed && classes.Is_A_Class(object, &classes.Camera2D_Class) &&
		(cast(^classes.Camera2D)object).enabled
}

workspace2d_active_camera :: proc(ws: ^Workspace2D, workspace: ^Workspace) -> ^classes.Camera2D {
	camera: ^classes.Camera2D
	workspace2d_find_camera(&workspace.object, &camera)
	workspace2d_find_camera(&ws.object, &camera)
	// An editor helper camera overrides the game's camera in Studio.
	if camera != nil && camera.editor_scene_helper {return camera}
	if workspace2d_camera_valid(ws.current_camera) {return cast(^classes.Camera2D)ws.current_camera}
	return camera
}

// CurrentCamera as scripts see it: the assigned camera, else the one in use.
workspace2d_current_camera_object :: proc(ws: ^Workspace2D) -> ^classes.Object {
	if workspace2d_camera_valid(ws.current_camera) {return ws.current_camera}
	if ws.data_model == nil || ws.data_model.registry == nil {return nil}
	w := Find_Service(ws.data_model.registry, "Workspace")
	if w == nil || w.object == nil {return nil}
	camera := workspace2d_active_camera(ws, cast(^Workspace)w.object)
	if camera == nil {return nil}
	return &camera.object
}

// ---- spatial queries --------------------------------------------------------

Workspace2D_Query_Params :: struct {
	raycast: ^datatypes.RaycastParams,
	overlap: ^datatypes.OverlapParams,
}

workspace2d_query_candidate :: proc(part: ^classes.Part2D, params: Workspace2D_Query_Params) -> bool {
	if params.raycast != nil {return workspace2d_candidate(part, params.raycast)}
	if params.overlap != nil {return workspace2d_candidate(part, params.overlap)}
	return part.can_query
}

// Same rules as the 3D physics_is_query_candidate, for Part2D.
workspace2d_candidate :: proc(part: ^classes.Part2D, params: ^$Params) -> bool {
	if !params.BruteForceAllSlow {
		if params.RespectCanCollide {
			if !part.can_collide {return false}
		} else if !part.can_query {return false}
	}
	object := &part.object
	if params.ExcludeFilterSet && physics_filter_matches(object, params.ExcludeInstances[:]) {return false}
	if params.IncludeFilterSet && !physics_filter_matches(object, params.IncludeInstances[:]) {return false}
	if params.LegacyFilterSet {
		matches := physics_filter_matches(object, params.FilterDescendantsInstances[:])
		if params.FilterType == .Exclude && matches {return false}
		if params.FilterType == .Include && !matches {return false}
	}
	return true
}

workspace2d_params_filter :: proc(ws: ^Workspace2D, params: Workspace2D_Query_Params) -> box2d.QueryFilter {
	group := ""
	brute := false
	if params.raycast != nil {group, brute = params.raycast.CollisionGroup, params.raycast.BruteForceAllSlow}
	if params.overlap != nil {group, brute = params.overlap.CollisionGroup, params.overlap.BruteForceAllSlow}
	filter := classes.Physics2D_Query_Filter(workspace2d_query_groups(ws, group))
	// CanQuery=false parts lack the QUERY bit; BruteForceAllSlow still sees
	// them, so accept any shape and filter in the callback instead.
	if brute {filter.categoryBits = ~u64(0)}
	return filter
}

Workspace2D_Cast :: struct {
	params:   Workspace2D_Query_Params,
	hit:      bool,
	part:     ^classes.Part2D,
	point:    [2]f32,
	normal:   [2]f32,
	fraction: f32,
}

workspace2d_cast_callback :: proc "c" (id: box2d.ShapeId, point: box2d.Pos, normal: box2d.Vec2, fraction: f32, data: rawptr) -> f32 {
	context = tracy.DefaultContext()
	q := cast(^Workspace2D_Cast)data
	part := cast(^classes.Part2D)box2d.Shape_GetUserData(id)
	if part == nil || part.destroyed || !workspace2d_query_candidate(part, q.params) {return -1}
	if !q.hit || fraction < q.fraction {
		q.hit, q.part, q.point, q.normal, q.fraction = true, part, point, normal, fraction
	}
	return fraction
}

Workspace2D_Overlap :: struct {
	params:  Workspace2D_Query_Params,
	limit:   int,
	results: [dynamic]^classes.Part2D,
}

workspace2d_overlap_callback :: proc "c" (id: box2d.ShapeId, data: rawptr) -> bool {
	context = tracy.DefaultContext()
	q := cast(^Workspace2D_Overlap)data
	part := cast(^classes.Part2D)box2d.Shape_GetUserData(id)
	if part == nil || part.destroyed || !workspace2d_query_candidate(part, q.params) {return true}
	for existing in q.results {if existing == part {return true}}
	append(&q.results, part)
	return q.limit <= 0 || len(q.results) < q.limit
}

workspace2d_push_hit :: proc(L: ^vm.State, dr: ^datatypes.Registry, q: ^Workspace2D_Cast, distance: f32) {
	vm.NewTable(L, 0, 4)
	classes.Push_Object(L, &q.part.object)
	vm.SetField(L, -2, "Instance")
	datatypes.Push_Vector2(L, dr, {q.point[0] * WORLD2D_PIXELS_PER_METER, q.point[1] * WORLD2D_PIXELS_PER_METER})
	vm.SetField(L, -2, "Position")
	datatypes.Push_Vector2(L, dr, {q.normal[0], q.normal[1]})
	vm.SetField(L, -2, "Normal")
	vm.PushNumber(L, f64(distance))
	vm.SetField(L, -2, "Distance")
	vm.SetReadOnly(L, -1)
}

workspace2d_push_parts :: proc(L: ^vm.State, parts: []^classes.Part2D) {
	vm.NewTable(L, len(parts), 0)
	i := 1
	for part in parts {
		if !classes.Object_Is_Accessible(L, &part.object) {continue}
		classes.Push_Object(L, &part.object)
		vm.RawSetIndex(L, -2, i)
		i += 1
	}
}

workspace2d_arg_params :: proc(L: ^vm.State, index: int, dr: ^datatypes.Registry, raycast: bool) -> Workspace2D_Query_Params {
	if vm.IsNoneOrNil(L, index) {return {}}
	if raycast {return {raycast = datatypes.Arg_RaycastParams(L, index, dr)}}
	return {overlap = datatypes.Arg_OverlapParams(L, index, dr)}
}

workspace2d_overlap_limit :: proc(params: Workspace2D_Query_Params) -> int {
	return int(params.overlap.MaxParts) if params.overlap != nil else 0
}

// Raycast, Spherecast, GetPartsInPart, GetPartBoundsInBox, GetPartBoundsInRadius.
Workspace2D_Query :: proc(
	L: ^vm.State,
	ws: ^Workspace2D,
	dr: ^datatypes.Registry,
	method: string,
) -> i32 {
	ppm := WORLD2D_PIXELS_PER_METER
	world_ready := box2d.World_IsValid(ws.world)
	switch method {
	case "Raycast", "Spherecast":
		origin := datatypes.Arg_Vector2(L, 2, dr)
		radius: f32
		next := 3
		if method == "Spherecast" {
			radius = f32(vm.ArgNumber(L, 3))
			if !world2d_finite(radius) || radius <= 0 {return vm.RaiseError(L, "Spherecast radius must be positive")}
			next = 4
		}
		direction := datatypes.Arg_Vector2(L, next, dr)
		params := workspace2d_arg_params(L, next + 1, dr, true)
		if !world2d_finite(origin.X) || !world2d_finite(origin.Y) || !world2d_finite(direction.X) || !world2d_finite(direction.Y) {
			return vm.RaiseError(L, "Raycast origin and direction must be finite")
		}
		if !world_ready || (direction.X == 0 && direction.Y == 0) {vm.PushNil(L); return 1}
		q := Workspace2D_Cast{params = params}
		translation := [2]f32{direction.X, direction.Y} / ppm
		start := [2]f32{origin.X, origin.Y} / ppm
		filter := workspace2d_params_filter(ws, params)
		if method == "Raycast" {
			_ = box2d.World_CastRay(ws.world, start, translation, filter, workspace2d_cast_callback, &q)
		} else {
			points: [1]box2d.Vec2
			proxy := box2d.MakeProxy(points[:], radius / ppm)
			_ = box2d.World_CastShape(ws.world, start, proxy, translation, filter, workspace2d_cast_callback, &q)
		}
		if !q.hit || q.part == nil {vm.PushNil(L); return 1}
		workspace2d_push_hit(L, dr, &q, datatypes.Vec2_Magnitude(direction) * q.fraction)
		return 1
	case "GetPartsInPart", "GetPartBoundsInBox", "GetPartBoundsInRadius":
		q: Workspace2D_Overlap
		defer delete(q.results)
		center: [2]f32
		proxy: box2d.ShapeProxy
		points: [4]box2d.Vec2
		ignore: ^classes.Part2D
		switch method {
		case "GetPartsInPart":
			target := classes.object_from_argument(L, 2)
			if target == nil || !classes.Is_A_Class(target, &classes.Part2D_Class) {
				return vm.RaiseError(L, "GetPartsInPart expects a Part2D")
			}
			ignore = cast(^classes.Part2D)target
			q.params = workspace2d_arg_params(L, 3, dr, false)
			ctx := classes.Class_Step_Context{viewport_width = ws.width, viewport_height = ws.height}
			c, size, angle := classes.Part2D_Resolve_Transform(ignore, &ctx)
			center = c
			proxy = workspace2d_part_proxy(ignore, size, angle, 0)
		case "GetPartBoundsInBox":
			box := datatypes.Arg_CFrame(L, 2, dr)
			size := datatypes.Arg_Vector2(L, 3, dr)
			q.params = workspace2d_arg_params(L, 4, dr, false)
			_, _, rz := datatypes.CFrame_ToEulerAnglesXYZ(box)
			center = {f32(box.x), f32(box.y)}
			hw, hh := abs(size.X) * 0.5, abs(size.Y) * 0.5
			points = {{-hw, -hh}, {hw, -hh}, {hw, hh}, {-hw, hh}}
			for &p in points {p = classes.world2d_rotate(p, f32(rz) * (180 / math.PI)) / ppm}
			proxy = box2d.MakeProxy(points[:], 0)
		case "GetPartBoundsInRadius":
			p := datatypes.Arg_Vector2(L, 2, dr)
			radius := f32(vm.ArgNumber(L, 3))
			q.params = workspace2d_arg_params(L, 4, dr, false)
			center = {p.X, p.Y}
			proxy = box2d.MakeProxy(points[:1], max(radius, 0) / ppm)
		}
		if !world2d_finite(center[0]) || !world2d_finite(center[1]) {return vm.RaiseError(L, "Query position must be finite")}
		q.limit = workspace2d_overlap_limit(q.params)
		// The queried part itself is removed afterwards; leave room for it.
		if ignore != nil && q.limit > 0 {q.limit += 1}
		if world_ready {
			_ = box2d.World_OverlapShape(ws.world, center / ppm, proxy, workspace2d_params_filter(ws, q.params), workspace2d_overlap_callback, &q)
		}
		if ignore != nil {
			for part, i in q.results {if part == ignore {ordered_remove(&q.results, i); break}}
		}
		workspace2d_push_parts(L, q.results[:])
		return 1
	}
	return 0
}
