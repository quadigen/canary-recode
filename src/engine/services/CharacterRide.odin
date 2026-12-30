package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import "core:math"

CHARACTER_RIDE_UPRIGHT_RATE :: 12.0
CHARACTER_RIDE_MIN_UP :: 0.17
CHARACTER_RIDE_TELEPORT_DISTANCE :: 4.0
CHARACTER_AIR_SPEED_WATER_DAMPING :: 3.0
CHARACTER_RIDE_REACH :: 12.0

Character_Sweep_Filter :: enum u8 {
	All,
	Solid,
	Carry,
}

character_riding :: proc(cc: ^classes.CharacterController) -> bool {
	return cc != nil && cc.ride.body != kineffi.JPH_BODY_ID_INVALID
}

physics_same_assembly :: proc(service: ^Physics, a, b: kineffi.JPH_BodyID) -> bool {
	if a == b {return true}
	group_a, found_a := service.weld_groups[a]
	group_b, found_b := service.weld_groups[b]
	return found_a && found_b && group_a == group_b
}

physics_part_body_id :: proc(service: ^Physics, part: ^classes.Part) -> kineffi.JPH_BodyID {
	if part == nil || part.part_index < 0 || part.part_index >= len(service.body_ids) {
		return kineffi.JPH_BODY_ID_INVALID
	}
	return service.body_ids[part.part_index]
}

character_ride_part :: proc(cc: ^classes.CharacterController, physics: ^Physics) -> ^classes.Part {
	if !character_riding(cc) {return nil}
	part := physics_part_for_body(physics, cc.ride.body)
	if part == nil || part.destroyed || !physics_valid_cframe(part.cframe) {return nil}
	return part
}

character_ride_release :: proc(cc: ^classes.CharacterController, keep_speed: bool) {
	if keep_speed && character_riding(cc) {
		cc.air_velocity = {cc.ride.velocity.x, 0, cc.ride.velocity.z}
		cc.vertical_speed += f32(cc.ride.velocity.y)
	}
	cc.ride = {
		body = kineffi.JPH_BODY_ID_INVALID,
	}
}

character_ride_attach :: proc(
	cc: ^classes.CharacterController,
	physics: ^Physics,
	body_id: kineffi.JPH_BodyID,
	seated := false,
) {
	if character_riding(cc) && cc.ride.body == body_id && cc.ride.seated == seated {return}
	part := physics_part_for_body(physics, body_id)
	if part == nil || part.destroyed || !physics_valid_cframe(part.cframe) {
		character_ride_release(cc, false)
		return
	}
	velocity := character_riding(cc) ? cc.ride.velocity : cc.air_velocity
	cc.ride = {
		body     = body_id,
		frame    = part.cframe,
		velocity = velocity,
		seated   = seated,
	}

	largest := part
	largest_volume := part.size.x * part.size.y * part.size.z
	anchored := part.anchored || part.assembly_anchored
	for body in physics.bodies {
		if body.body_id == body_id || !physics_same_assembly(physics, body.body_id, body_id) {
			continue
		}
		member := cast(^classes.Part)body.object
		if member == nil || member.destroyed {continue}
		anchored |= member.anchored
		volume := member.size.x * member.size.y * member.size.z
		if volume > largest_volume {largest, largest_volume = member, volume}
	}
	if anchored || largest.shape == .Ball || largest.shape == .Cylinder {return}
	up: datatypes.Vector3
	for axis in ([3]datatypes.Vector3{datatypes.CFrame_XVector(largest.cframe), datatypes.CFrame_YVector(largest.cframe), datatypes.CFrame_ZVector(largest.cframe)}) {
		if abs(axis.y) > abs(up.y) {
			up = axis.y < 0 ? datatypes.Vec3_Negate(axis) : axis
		}
	}
	cc.ride.tilts = true
	cc.ride.up = datatypes.CFrame_VectorToObjectSpace(part.cframe, up)
}

character_frame :: proc(
	position: datatypes.Vector3,
	yaw: f64,
	up: datatypes.Vector3,
) -> datatypes.CFrame {
	frame := datatypes.CFrame_FromEulerAnglesYXZ(0, yaw, 0)
	if up != {0, 1, 0} {
		look := datatypes.CFrame_LookVector(frame)
		look.y -= datatypes.Vec3_Dot(look, up) / up.y
		back := datatypes.Vec3_Negate(datatypes.Vec3_Unit(look))
		right := datatypes.Vec3_Cross(up, back)
		frame = {
			r00 = right.x,
			r01 = up.x,
			r02 = back.x,
			r10 = right.y,
			r11 = up.y,
			r12 = back.y,
			r20 = right.z,
			r21 = up.z,
			r22 = back.z,
		}
	}
	frame.x, frame.y, frame.z = position.x, position.y, position.z
	return frame
}

character_set_up :: proc(
	cc: ^classes.CharacterController,
	collision: ^classes.CollisionController,
	up: datatypes.Vector3,
) {
	cc.up = up.y < CHARACTER_RIDE_MIN_UP ? datatypes.Vector3{0, 1, 0} : up
	if collision == nil {return}
	collision.tilt =
		cc.up == {0, 1, 0} ? kineffi.JPH_Quat{0, 0, 0, 1} : physics_quaternion_from_cframe(datatypes.CFrame_FromRotationBetweenVectors({0, 1, 0}, cc.up))
}

character_ride_settle_up :: proc(
	cc: ^classes.CharacterController,
	physics: ^Physics,
	collision: ^classes.CollisionController,
	position: datatypes.Vector3,
	dt: f32,
) -> datatypes.Vector3 {
	target := datatypes.Vector3{0, 1, 0}
	if part := character_ride_part(cc, physics); part != nil && cc.ride.tilts {
		target = datatypes.CFrame_VectorToWorldSpace(part.cframe, cc.ride.up)
	}
	if cc.up == target {return position}
	previous := cc.up
	next := target
	if datatypes.Vec3_Magnitude_Squared(datatypes.Vec3_Subtract(target, previous)) > 1e-10 {
		blend := 1 - math.exp(-CHARACTER_RIDE_UPRIGHT_RATE * f64(dt))
		next = datatypes.Vec3_Unit(
			datatypes.Vec3_Add(
				previous,
				datatypes.Vec3_Multiply(datatypes.Vec3_Subtract(target, previous), blend),
			),
		)
	}
	character_set_up(cc, collision, next)
	if collision == nil {return position}
	return datatypes.Vec3_Add(
		position,
		datatypes.Vec3_Multiply(
			datatypes.Vec3_Subtract(cc.up, previous),
			f64(collision.half_height),
		),
	)
}

character_ride_follow :: proc(cc: ^classes.CharacterController, physics: ^Physics, dt: f32) {
	if !character_riding(cc) {return}
	root := classes.CharacterController_Root(cc)
	if root == nil {return}
	part := character_ride_part(cc, physics)
	if part == nil {
		character_ride_release(cc, true)
		return
	}
	if part.cframe == cc.ride.frame {return}
	delta := datatypes.CFrame_Mul_CFrame(part.cframe, datatypes.CFrame_Inverse(cc.ride.frame))
	cc.ride.frame = part.cframe

	collision := cast(^classes.CollisionController)classes.CharacterController_Find(
		cc,
		"CollisionController",
	)
	position := datatypes.CFrame_Position(root.cframe)
	limit := f64(CHARACTER_CAPSULE_MAX_SPEED * dt)
	carried := datatypes.Vec3_Subtract(
		datatypes.CFrame_PointToWorldSpace(delta, position),
		position,
	)
	if datatypes.Vec3_Magnitude_Squared(carried) > limit * limit {
		character_ride_release(cc, false)
		return
	}
	frame: datatypes.CFrame
	if cc.ride.seated {
		frame = datatypes.CFrame_Orthonormalize(datatypes.CFrame_Mul_CFrame(delta, root.cframe))
		character_set_up(cc, collision, datatypes.CFrame_UpVector(frame))
	} else {
		up := cc.up
		if cc.ride.tilts {
			up = datatypes.Vec3_Unit(datatypes.CFrame_VectorToWorldSpace(delta, up))
			if up.y < CHARACTER_RIDE_MIN_UP {
				character_ride_release(cc, true)
				return
			}
		}
		height := collision != nil ? f64(collision.half_height + collision.radius) : 0
		foot := datatypes.Vec3_Subtract(position, datatypes.Vec3_Multiply(cc.up, height))
		target := datatypes.Vec3_Add(
			datatypes.CFrame_PointToWorldSpace(delta, foot),
			datatypes.Vec3_Multiply(up, height),
		)
		look := datatypes.CFrame_LookVector(root.cframe)
		turned := datatypes.CFrame_VectorToWorldSpace(delta, look)
		turn := math.atan2(-turned.x, -turned.z) - math.atan2(-look.x, -look.z)
		yaw := math.atan2(-turned.x, -turned.z)
		if rotation := cast(^classes.RotationController)classes.CharacterController_Find(
			   cc,
			   "RotationController",
		   ); rotation != nil {
			rotation.target_yaw = classes.wrap_angle_180(
				rotation.target_yaw + f32(math.to_degrees(turn)),
			)
		}
		character_set_up(cc, collision, up)
		carried = datatypes.Vec3_Subtract(target, position)
		if collision != nil && collision.body_created && !collision.deformable_only {
			origin := position
			origin.y += f64(collision.skin_width)
			carried = CharacterController_Sweep(
				physics,
				collision,
				root,
				origin,
				carried,
				cc.max_slope_angle,
				nil,
				.Carry,
				cc.ride.body,
			)
		}
		frame = character_frame(datatypes.Vec3_Add(position, carried), yaw, cc.up)
	}
	moved := datatypes.Vec3_Subtract(datatypes.CFrame_Position(frame), position)
	cc.ride.moved = datatypes.Vec3_Add(cc.ride.moved, moved)
	character_set_root_frame(root, frame)
	cc.last_position = root.position
	character_ride_shift_solver(cc, moved)
}

character_ride_shift_solver :: proc(
	cc: ^classes.CharacterController,
	moved: datatypes.Vector3,
) {
	for child in cc.children {
		if child == nil || child.destroyed {continue}
		if classes.Is_A_Class(child, &classes.CharacterPhysicsSolver_Class) {
			solver := cast(^classes.CharacterPhysicsSolver)child
			solver.last_root = datatypes.Vec3_Add(solver.last_root, moved)
		}
	}
}

character_ride_begin_frame :: proc(
	cc: ^classes.CharacterController,
	physics: ^Physics,
	root: ^classes.Part,
	dt: f32,
) {
	position := datatypes.CFrame_Position(root.cframe)
	if cc.last_position_valid &&
	   datatypes.Vec3_Magnitude(datatypes.Vec3_Subtract(position, cc.last_position)) >
		   CHARACTER_RIDE_TELEPORT_DISTANCE {
		character_ride_release(cc, false)
		cc.air_velocity = {}
		collision := cast(^classes.CollisionController)classes.CharacterController_Find(
			cc,
			"CollisionController",
		)
		character_set_up(cc, collision, {0, 1, 0})
	}
	character_ride_follow(cc, physics, dt)
	if character_riding(cc) {
		cc.ride.velocity = datatypes.Vec3_Divide(cc.ride.moved, f64(dt))
		cc.ride.moved = {}
	}
}

character_ride_observe :: proc(
	data_model: ^DataModel,
	cc: ^classes.CharacterController,
	physics: ^Physics,
) {
	if classes.CharacterController_Find(cc, "CharacterAnimator") == nil {return}
	root := classes.CharacterController_Root(cc)
	workspace := DataModel_Get_Service(data_model, "Workspace")
	if root == nil || workspace == nil {return}
	position := datatypes.CFrame_Position(root.cframe)
	if part := character_ride_part(cc, physics); part != nil && part.cframe != cc.ride.frame {
		delta := datatypes.CFrame_Mul_CFrame(part.cframe, datatypes.CFrame_Inverse(cc.ride.frame))
		cc.ride.frame = part.cframe
		character_ride_shift_solver(
			cc,
			datatypes.Vec3_Subtract(
				datatypes.CFrame_PointToWorldSpace(delta, cc.last_position),
				cc.last_position,
			),
		)
	}
	if cc.last_position_valid && cc.last_position == position {return}
	cc.last_position, cc.last_position_valid = position, true
	params := datatypes.RaycastParams {
		RespectCanCollide = true,
		ExcludeFilterSet  = true,
	}
	append(
		&params.ExcludeInstances,
		datatypes.Raycast_Instance_Reference{object = root.object.parent},
	)
	defer delete(params.ExcludeInstances)
	reach := datatypes.Vec3_Multiply(
		datatypes.CFrame_UpVector(root.cframe),
		-(root.size.y * 0.5 + 1.5),
	)
	result, hit := Physics_Raycast(
		physics,
		workspace,
		position,
		reach,
		&params,
		synchronize = false,
	)
	object := hit ? cast(^classes.Object)result.ObjectRef : nil
	if object == nil || !classes.Is_A_Class(object, &classes.Part_Class) {
		character_ride_release(cc, false)
		return
	}
	ground := cast(^classes.Part)object
	body := physics_part_body_id(physics, ground)
	if cc.ride.body == body {return}
	cc.ride = {
		body  = body,
		frame = ground.cframe,
	}
}

Character_Rides_Step :: proc(registry: ^Registry, dt: f32) {
	if registry == nil || registry.data_model == nil || dt <= 0 {return}
	descriptor := classes.Find_Class(registry.classes, "CharacterController")
	if descriptor == nil || len(descriptor.instances) == 0 {return}
	entry := Find_Service(registry, "Physics")
	if entry == nil || entry.object == nil {return}
	physics := cast(^Physics)entry.object
	if !physics.initialized {return}
	players := cast(^Players)DataModel_Get_Service(registry.data_model, "Players")
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		cc := cast(^classes.CharacterController)object
		if cc.ragdoll {continue}
		remote :=
			registry.mode == .Client &&
			(players == nil ||
					players.local_player == nil ||
					players.local_player.character == nil ||
					object.parent != &players.local_player.character.object)
		if !remote {character_ride_follow(cc, physics, dt)}
	}
}

// Notices which part each remote character stands on. Runs every frame, because
// their poses arrive between steps.
Character_Rides_Observe :: proc(registry: ^Registry) {
	if registry == nil || registry.data_model == nil || registry.mode != .Client {return}
	descriptor := classes.Find_Class(registry.classes, "CharacterController")
	if descriptor == nil || len(descriptor.instances) == 0 {return}
	entry := Find_Service(registry, "Physics")
	if entry == nil || entry.object == nil {return}
	physics := cast(^Physics)entry.object
	if !physics.initialized {return}
	players := cast(^Players)DataModel_Get_Service(registry.data_model, "Players")
	local_character: ^classes.Object
	if players != nil && players.local_player != nil && players.local_player.character != nil {
		local_character = &players.local_player.character.object
	}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		cc := cast(^classes.CharacterController)object
		if cc.ragdoll || (local_character != nil && object.parent == local_character) {continue}
		character_ride_observe(registry.data_model, cc, physics)
	}
}

// Walk animations follow the distance covered on screen. Take out what the
// ground covered, so standing on a moving platform isn't walking.
Character_Rides_Carry_Animation :: proc(registry: ^Registry) {
	if registry == nil || registry.data_model == nil {return}
	descriptor := classes.Find_Class(registry.classes, "CharacterAnimator")
	if descriptor == nil || len(descriptor.instances) == 0 {return}
	entry := Find_Service(registry, "Physics")
	if entry == nil || entry.object == nil {return}
	physics := cast(^Physics)entry.object
	for object in descriptor.instances {
		if object == nil ||
		   object.destroyed ||
		   object.parent == nil ||
		   !classes.Is_A_Class(object.parent, &classes.CharacterController_Class) {continue}
		animator := cast(^classes.CharacterAnimator)object
		cc := cast(^classes.CharacterController)object.parent
		part := character_ride_part(cc, physics)
		if part == nil {continue}
		if cc.ride.shown_valid && cc.ride.shown != part.cframe {
			delta := datatypes.CFrame_Mul_CFrame(
				part.cframe,
				datatypes.CFrame_Inverse(cc.ride.shown),
			)
			animator.last_position = datatypes.CFrame_PointToWorldSpace(
				delta,
				animator.last_position,
			)
		}
		cc.ride.shown = part.cframe
		cc.ride.shown_valid = true
	}
}

physics_append_ride_pairs :: proc(service: ^Physics, pairs: ^[dynamic]kineffi.JPH_BodyID) {
	descriptor := classes.Find_Class(service.signal_registry, "CharacterController")
	if descriptor == nil {return}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		cc := cast(^classes.CharacterController)object
		if cc.ragdoll || !character_riding(cc) {continue}
		collision := cast(^classes.CollisionController)classes.CharacterController_Find(
			cc,
			"CollisionController",
		)
		if collision == nil || !collision.body_created {continue}
		ground := character_ride_part(cc, service)
		if ground == nil ||
		   ground.part_index < 0 ||
		   ground.part_index >= len(service.bodies) {continue}
		ridden := service.bodies[ground.part_index]
		if ridden.anchored || ridden.assembly_anchored || ridden.remote {continue}
		append(pairs, collision.body_id, ridden.body_id)
		if ridden.assembly == 0 {continue}
		for body in service.bodies {
			if body.assembly == ridden.assembly && body.body_id != ridden.body_id {
				append(pairs, collision.body_id, body.body_id)
			}
		}
	}
}

character_send_ride :: proc(
	service: ^ReplicatorService,
	entity: ^Replication_Entity,
	part: ^classes.Part,
) {
	if (service.client_capabilities &
			   service.server_capabilities &
			   Replication_Capability_Compact_Physics) ==
		   0 ||
	   part.parent == nil ||
	   !classes.Is_A(part.parent, "CharacterModel") {return}
	cc := classes.CharacterController_From_Model(cast(^classes.CharacterModel)part.parent)
	physics := cast(^Physics)DataModel_Get_Service(service.data_model, "Physics")
	if cc == nil || physics == nil {return}
	ground := character_ride_part(cc, physics)
	if ground == nil {return}
	platform := replication_entity(service, ground)
	if platform == nil {return}
	relative, shown := simulation_shown_on_ground(
		simulation_of(service.data_model),
		part,
		cc.ride.body,
	)
	if !shown {
		relative = datatypes.CFrame_Mul_CFrame(
			datatypes.CFrame_Inverse(cc.ride.frame),
			part.cframe,
		)
	}
	bytes: [dynamic]u8
	defer delete(bytes)
	replication_put_u32(&bytes, entity.id)
	replication_put_u32(&bytes, service.tick)
	replication_put_u32(&bytes, platform.id)
	values := [12]f64 {
		relative.x,
		relative.y,
		relative.z,
		relative.r00,
		relative.r01,
		relative.r02,
		relative.r10,
		relative.r11,
		relative.r12,
		relative.r20,
		relative.r21,
		relative.r22,
	}
	replication_put_compact_f64s(&bytes, values[:])
	_ = replication_send(service, service.remote, Replication_Kind_Character_Ride, bytes[:], false)
}

character_rides :: proc(part: ^classes.Part) -> bool {
	if part.parent == nil || !classes.Is_A(part.parent, "CharacterModel") {return false}
	return character_riding(
		classes.CharacterController_From_Model(cast(^classes.CharacterModel)part.parent),
	)
}

// Whether character_keeps_ride would ignore the next plain position.
character_stays_on_ride :: proc(part: ^classes.Part) -> bool {
	if part.parent == nil || !classes.Is_A(part.parent, "CharacterModel") {return false}
	cc := classes.CharacterController_From_Model(cast(^classes.CharacterModel)part.parent)
	return character_riding(cc) &&
		(classes.CharacterController_Root(cc) != part || !cc.ride.unconfirmed)
}

character_keeps_ride :: proc(part: ^classes.Part) -> bool {
	if part.parent == nil || !classes.Is_A(part.parent, "CharacterModel") {return false}
	cc := classes.CharacterController_From_Model(cast(^classes.CharacterModel)part.parent)
	if !character_riding(cc) {return false}
	if classes.CharacterController_Root(cc) != part {return true}
	if cc.ride.unconfirmed {
		character_ride_release(cc, false)
		return false
	}
	cc.ride.unconfirmed = true
	return true
}

character_receive_ride :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Server {return}
	id := replication_read_u32(reader)
	upload_tick := replication_read_u32(reader)
	platform_id := replication_read_u32(reader)
	if !reader.valid || (reader.capabilities & Replication_Capability_Compact_Physics) == 0 {
		reader.valid = false
		return
	}
	values: [12]f64
	replication_read_compact_f64s(reader, values[:])
	if !reader.valid || reader.offset != len(reader.data) {
		reader.valid = false
		return
	}
	relative := replication_frame_from_values(values[:])
	entity := replication_entity_by_id(service, id)
	platform := replication_entity_by_id(service, platform_id)
	connection := replication_peer_of(service, peer)
	if entity == nil ||
	   platform == nil ||
	   connection == nil ||
	   connection.player == nil ||
	   connection.player.character == nil ||
	   entity.object == nil ||
	   platform.object == nil ||
	   entity.object.destroyed ||
	   platform.object.destroyed ||
	   entity.owner_id != connection.player.user_id ||
	   entity.last_upload_owner != entity.owner_id ||
	   entity.last_upload_tick != upload_tick ||
	   entity.object.parent != &connection.player.character.object ||
	   classes.Is_Descendant_Of(platform.object, entity.object.parent) ||
	   !classes.Is_A(entity.object, "Part") ||
	   !classes.Is_A(platform.object, "Part") ||
	   !replication_frame_finite(relative) ||
	   !replication_frame_rotation_valid(relative) {return}
	part := cast(^classes.Part)entity.object
	ground := cast(^classes.Part)platform.object
	frame := datatypes.CFrame_Mul_CFrame(ground.cframe, relative)
	offset := datatypes.Vec3_Subtract(
		datatypes.CFrame_Position(frame),
		datatypes.CFrame_Position(part.cframe),
	)
	if !replication_frame_finite(frame) ||
	   datatypes.Vec3_Magnitude(offset) > f64(service.owned_teleport_tolerance) {return}
	cc := classes.CharacterController_From_Model(connection.player.character)
	physics := cast(^Physics)DataModel_Get_Service(service.data_model, "Physics")
	if cc == nil || physics == nil {return}
	if part != classes.CharacterController_Root(cc) {
		if character_riding(cc) {character_set_root_frame(part, frame)}
		return
	}
	body := physics_part_body_id(physics, ground)
	accepted_ms := transport_time_get()
	if character_riding(cc) && cc.ride.body == body {
		elapsed := min(f64(accepted_ms - cc.ride.accepted_ms) / 1000, 1)
		if datatypes.Vec3_Magnitude(offset) > f64(service.owned_max_speed) * elapsed + 2 {return}
	} else {
		point := datatypes.CFrame_Position(frame)
		if datatypes.Vec3_Magnitude(
			   datatypes.Vec3_Subtract(physics_closest_point_on_part(ground, point), point),
		   ) >
		   part.size.y * 0.5 + CHARACTER_RIDE_REACH {return}
	}
	position := datatypes.CFrame_Position(frame)
	if !character_speed_seated_on(part, ground) &&
	   !character_speed_allowed(service, entity, part, position, accepted_ms, riding = true) {
		service.owned_states_rejected += 1
		replication_send_owned_correction(service, connection, id, part.cframe)
		return
	}
	character_speed_note_ride(entity, position, accepted_ms)
	character_set_root_frame(part, frame)
	character_ride_attach(cc, physics, body)
	cc.ride.accepted_ms = accepted_ms
	cc.ride.frame = ground.cframe
	cc.ride.unconfirmed = false
	cc.up = datatypes.CFrame_UpVector(frame)
	if cc.up.y < CHARACTER_RIDE_MIN_UP {cc.ride.seated = true}
}
