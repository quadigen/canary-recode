package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import sdl3 "../platform"
import vm "../vm"
import "core:math"
character_translate :: proc(model: ^classes.CharacterModel, dx, dy, dz: f32) {
	if model == nil || model.destroyed {return}
	delta := datatypes.CFrame_New_Position({f64(dx), f64(dy), f64(dz)})
	classes.Model_Transform_Children(&model.object, delta, nil)
}

character_set_root_frame :: proc(root: ^classes.Part, frame: datatypes.CFrame) {
	previous := root.cframe
	root.cframe = frame
	root.position = datatypes.CFrame_Position(frame)
	classes.Render_Static_Part_Changed(root)
	if frame != previous &&
	   root.name == "HumanoidRootPart" &&
	   root.parent != nil &&
	   classes.Is_A(root.parent, "CharacterModel") {
		delta := datatypes.CFrame_Mul_CFrame(frame, datatypes.CFrame_Inverse(previous))
		classes.Model_Transform_Children(root.parent, delta, nil, &root.object)
	}
}

character_send_input :: proc(service: ^ReplicatorService) -> bool {
	if service == nil ||
	   service.mode != .Client ||
	   !service.connected ||
	   service.remote == nil {return false}
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if players == nil ||
	   players.local_player == nil ||
	   players.local_player.character == nil {return false}
	characters := cast(^CharacterService)Ensure_Service(
		service.data_model.registry,
		"CharacterService",
	)
	if characters == nil {return false}
	characters.input_sequence += 1
	direction := characters.move_direction
	length_squared := direction.x * direction.x + direction.z * direction.z
	if length_squared > 1 {
		scale := 1 / f32(math.sqrt(length_squared))
		direction.x *= f64(scale)
		direction.z *= f64(scale)
	}
	bytes: [dynamic]u8
	defer delete(bytes)

	replication_put_u32(&bytes, characters.input_sequence)
	replication_put_f32(&bytes, f32(direction.x))
	replication_put_f32(&bytes, f32(direction.z))
	append(&bytes, characters.jump_queued ? u8(1) : u8(0))
	if replication_send(service, service.remote, 9, bytes[:], false) {
		root := classes.CharacterModel_Root(players.local_player.character)
		if root != nil {
			append(
				&characters.predictions,
				Character_Prediction {
					sequence = characters.input_sequence,
					position = datatypes.Vector3{root.cframe.x, root.cframe.y, root.cframe.z},
				},
			)
			if len(characters.predictions) > 128 {ordered_remove(&characters.predictions, 0)}
		}
		characters.jump_queued = false
		return true
	}
	return false
}

character_reconcile :: proc(
	service: ^ReplicatorService,
	entity: ^Replication_Entity,
	frame: datatypes.CFrame,
	ack: u32,
) {
	if service == nil ||
	   entity == nil ||
	   entity.object == nil ||
	   entity.object.parent == nil ||
	   !classes.Is_A(entity.object.parent, "CharacterModel") {return}
	model := cast(^classes.CharacterModel)entity.object.parent
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if players == nil ||
	   players.local_player == nil ||
	   model != players.local_player.character {return}
	characters := cast(^CharacterService)Ensure_Service(
		service.data_model.registry,
		"CharacterService",
	)
	if characters == nil {return}
	root := cast(^classes.Part)entity.object
	if !characters.authoritative_received {
		character_translate(
			model,
			f32(frame.x - root.cframe.x),
			f32(frame.y - root.cframe.y),
			f32(frame.z - root.cframe.z),
		)
		players.local_player.ground_y = f32(frame.y)
		characters.authoritative_received = true
		return
	}
	if ack == 0 || transmute(i32)(ack - characters.last_ack) <= 0 {return}
	characters.last_ack = ack
	predicted: ^Character_Prediction
	for &item in characters.predictions {
		if item.sequence == ack {predicted = &item; break}
	}
	dx, dy, dz: f32
	if predicted != nil {
		dx = f32(frame.x - predicted.position.x)
		dy = f32(frame.y - predicted.position.y)
		dz = f32(frame.z - predicted.position.z)
	} else {
		dx = f32(frame.x - root.cframe.x)
		dy = f32(frame.y - root.cframe.y)
		dz = f32(frame.z - root.cframe.z)
	}
	for len(characters.predictions) > 0 &&
	    transmute(i32)(ack - characters.predictions[0].sequence) >= 0 {
		ordered_remove(&characters.predictions, 0)
	}
	distance_squared := dx * dx + dy * dy + dz * dz
	if distance_squared <= 0.75 * 0.75 {return}
	scale: f32 = 0.15
	if distance_squared >= 8 * 8 {scale = 1}
	dx *= scale
	dy *= scale
	dz *= scale
	character_translate(model, dx, dy, dz)
	for &item in characters.predictions {
		item.position.x += f64(dx)
		item.position.y += f64(dy)
		item.position.z += f64(dz)
	}
}

character_receive_input :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service == nil || service.mode != .Server {reader.valid = false; return}
	sequence := replication_read_u32(reader)
	move_x := replication_read_f32(reader)
	move_z := replication_read_f32(reader)
	if reader.offset >= len(reader.data) {reader.valid = false; return}
	jump := reader.data[reader.offset] != 0
	reader.offset += 1
	connection: ^Replication_Peer
	for &candidate in service.peers {
		if candidate.peer == peer {connection = &candidate; break}
	}
	if !reader.valid ||
	   connection == nil ||
	   connection.player == nil ||
	   connection.player.character == nil ||
	   move_x != move_x ||
	   move_z != move_z ||
	   move_x < -1.05 ||
	   move_x > 1.05 ||
	   move_z < -1.05 ||
	   move_z > 1.05 {
		reader.valid = false
		return
	}
	player := connection.player
	if player.input_sequence != 0 && transmute(i32)(sequence - player.input_sequence) <= 0 {return}
	player.input_sequence = sequence
	length_squared := move_x * move_x + move_z * move_z
	if length_squared > 1 {
		scale := 1 / f32(math.sqrt(length_squared))
		move_x *= scale
		move_z *= scale
	}
	player.move_direction = datatypes.Vector3{f64(move_x), 0, f64(move_z)}
	if jump {player.jump_queued = true}
}

character_ground_rest_y :: proc(
	service: ^CharacterService,
	root: ^classes.Part,
) -> (
	rest_y: f32,
	found: bool,
) {
	if service == nil ||
	   service.data_model == nil ||
	   root == nil ||
	   root.destroyed {return 0, false}
	workspace := DataModel_Get_Service(service.data_model, "Workspace")
	if workspace == nil {return 0, false}
	physics := cast(^Physics)DataModel_Get_Service(service.data_model, "Physics")
	if physics == nil || !physics.initialized {return 0, false}
	params := datatypes.RaycastParams{}
	params.RespectCanCollide = true
	params.ExcludeFilterSet = true
	append(
		&params.ExcludeInstances,
		datatypes.Raycast_Instance_Reference{object = root.object.parent},
	)
	defer delete(params.ExcludeInstances)
	origin := datatypes.Vector3{root.cframe.x, root.cframe.y + 0.1, root.cframe.z}
	direction := datatypes.Vector3{0, -2048, 0}
	result, hit := Physics_Raycast(physics, workspace, origin, direction, &params)
	if !hit {return 0, false}
	return f32(result.Position.y + root.size.y * 0.5), true
}

humanoid_floor_probe :: proc(h: ^classes.Humanoid, root: ^classes.Part) -> (enums.Material, bool) {
	registry := h.signal_registry
	if registry == nil ||
	   registry.data_model == nil ||
	   root.object.parent == nil {return .Air, false}
	data_model := cast(^DataModel)registry.data_model
	workspace := DataModel_Get_Service(data_model, "Workspace")
	physics := cast(^Physics)DataModel_Get_Service(data_model, "Physics")
	if workspace == nil || physics == nil || !physics.initialized {return .Air, false}
	params := datatypes.RaycastParams{}
	params.RespectCanCollide = true
	params.ExcludeFilterSet = true
	append(
		&params.ExcludeInstances,
		datatypes.Raycast_Instance_Reference{object = root.object.parent},
	)
	defer delete(params.ExcludeInstances)
	reach := f64(root.size.y) * 0.5 + f64(max(h.hip_height, 0)) + 1.5
	origin := datatypes.Vector3{root.cframe.x, root.cframe.y, root.cframe.z}
	result, hit := Physics_Raycast(
		physics,
		workspace,
		origin,
		{0, -reach, 0},
		&params,
		synchronize = false,
	)
	if !hit {return .Air, true}
	return result.Material, true
}

character_client_authoritative :: proc(
	service: ^ReplicatorService,
	model: ^classes.CharacterModel,
) -> bool {
	if service == nil || service.mode != .Server || model == nil {return false}
	if model.owner_user_id == 0 {return false}
	root := classes.CharacterModel_Root(model)
	entity := root != nil ? replication_entity(service, root) : nil
	if entity == nil ||
	   entity.owner_id == 0 ||
	   entity.owner_id != model.owner_user_id {return false}
	for connection in service.peers {
		if connection.player != nil &&
		   connection.player.user_id == model.owner_user_id &&
		   connection.player.character == model {
			return true
		}
	}
	return false
}


CharacterController_Walkable_Cos :: proc(max_slope_angle: f32) -> f32 {
	return math.cos(math.to_radians(clamp(max_slope_angle, 0, 89.9)))
}


CharacterController_Ground_Cast :: proc(
	physics: ^Physics,
	coll: ^classes.CollisionController,
	snap_distance: f32,
	position: datatypes.Vector3,
) -> (
	rest_y: f32,
	normal: datatypes.Vector3,
	body_id: kineffi.JPH_BodyID,
	hit: bool,
) {
	rest_y = f32(position.y)
	normal = datatypes.Vector3{0, 1, 0}
	body_id = kineffi.JPH_BODY_ID_INVALID
	if physics == nil || coll == nil || !coll.body_created || coll.shape == nil {return}
	distance := max(snap_distance, 0) + coll.skin_width
	origin := datatypes.Vector3{position.x, position.y + f64(coll.skin_width), position.z}
	contact, contact_normal, contact_body, _, did_hit := physics_character_sweep(
		physics,
		coll,
		origin,
		datatypes.Vector3{0, f64(-distance), 0},
	)
	if !did_hit {return}
	length := datatypes.Vec3_Magnitude(contact_normal)
	if length <= 0.0001 {return}
	normal = datatypes.Vec3_Divide(contact_normal, length)
	rest_y = f32(contact.y)
	body_id = contact_body
	hit = true
	return
}


CharacterController_Sweep :: proc(
	physics: ^Physics,
	coll: ^classes.CollisionController,
	root: ^classes.Part,
	origin: datatypes.Vector3,
	displacement: datatypes.Vector3,
	max_slope_angle: f32,
	blocked_body: ^kineffi.JPH_BodyID,
	filter := Character_Sweep_Filter.Solid,
	ride := kineffi.JPH_BODY_ID_INVALID,
) -> datatypes.Vector3 {
	position := origin
	remaining := displacement
	walkable_cos := CharacterController_Walkable_Cos(max_slope_angle)
	for _ in 0 ..< coll.sweep_iterations {
		length := datatypes.Vec3_Magnitude(remaining)
		if length <= 0.0001 {break}
		direction := datatypes.Vec3_Divide(remaining, length)
		_, contact_normal, body_id, fraction, hit := physics_character_sweep(
			physics,
			coll,
			position,
			remaining,
			filter,
			ride,
		)
		if !hit {
			position = datatypes.Vec3_Add(position, remaining)
			break
		}
		Physics_Character_Report_Contact(physics, coll, root, body_id)
		normal_length := datatypes.Vec3_Magnitude(contact_normal)
		if normal_length <= 0.0001 {break}
		normal := datatypes.Vec3_Divide(contact_normal, normal_length)
		advance := max(f64(fraction) * length - f64(coll.skin_width), 0)
		position = datatypes.Vec3_Add(position, datatypes.Vec3_Multiply(direction, advance))
		remaining = datatypes.Vec3_Multiply(direction, length - advance)
		into := datatypes.Vec3_Dot(remaining, normal)
		if fraction <= 0.0001 && into >= -0.0001 {


			contact_progress := min(length, max(f64(coll.skin_width), 0.001))
			position = datatypes.Vec3_Add(
				position,
				datatypes.Vec3_Multiply(direction, contact_progress),
			)
			remaining = datatypes.Vec3_Multiply(direction, length - contact_progress)
			continue
		}
		if normal.y >= f64(walkable_cos) {
			if into < 0 {
				remaining = datatypes.Vec3_Subtract(
					remaining,
					datatypes.Vec3_Multiply(normal, into),
				)
			}
		} else if normal.y <= f64(-walkable_cos) {

			remaining.y = 0
		} else {

			if blocked_body != nil {blocked_body^ = body_id}
			tangent := datatypes.Vec3_Cross(datatypes.Vector3{0, 1, 0}, normal)
			tangent_length := datatypes.Vec3_Magnitude(tangent)
			if tangent_length <= 0.0001 {
				remaining = datatypes.Vector3{}
			} else {
				tangent = datatypes.Vec3_Divide(tangent, tangent_length)
				remaining = datatypes.Vec3_Multiply(
					tangent,
					datatypes.Vec3_Dot(remaining, tangent),
				)
			}
		}
	}
	return datatypes.Vec3_Subtract(position, origin)
}

CharacterController_Ground_Probe :: proc(
	physics: ^Physics,
	gd: ^classes.GroundDetector,
	coll: ^classes.CollisionController,
	position: datatypes.Vector3,
	max_slope_angle: f32,
) -> (
	grounded: bool,
	rest_y: f32,
	normal: datatypes.Vector3,
	body_id: kineffi.JPH_BodyID,
) {
	rest_y = f32(position.y)
	normal = datatypes.Vector3{0, 1, 0}
	body_id = kineffi.JPH_BODY_ID_INVALID
	if gd == nil {return}
	hit_rest, hit_normal, hit_body, hit := CharacterController_Ground_Cast(
		physics,
		coll,
		gd.snap_distance,
		position,
	)
	if hit {
		gd.slope_angle = f32(math.to_degrees(math.acos(clamp(hit_normal.y, -1, 1))))
		body_id = hit_body
	}
	grounded = hit && hit_normal.y >= f64(CharacterController_Walkable_Cos(max_slope_angle))
	if grounded {
		rest_y = hit_rest
		normal = hit_normal
		gd.rest_y = rest_y
	}
	gd.grounded = grounded
	return
}

CharacterController_Tick :: proc(
	cc: ^classes.CharacterController,
	physics: ^Physics,
	L: ^vm.State,
	dt: f32,
) {
	if cc == nil || cc.destroyed || physics == nil || L == nil || dt <= 0 {return}
	root := classes.CharacterController_Root(cc)
	if root == nil {return}
	cc.step_count += 1
	movement := cast(^classes.MovementController)classes.CharacterController_Find(
		cc,
		"MovementController",
	)
	ground := cast(^classes.GroundDetector)classes.CharacterController_Find(cc, "GroundDetector")
	rotation := cast(^classes.RotationController)classes.CharacterController_Find(
		cc,
		"RotationController",
	)
	sm := cast(^classes.StateMachine)classes.CharacterController_Find(cc, "StateMachine")
	collision := cast(^classes.CollisionController)classes.CharacterController_Find(
		cc,
		"CollisionController",
	)
	if movement != nil {
		movement.walk_speed = cc.walk_speed
	}
	if sm != nil && sm.state == "Dead" {
		cc.vertical_speed = 0
		return
	}


	if cc.object.parent != nil {
		for child in cc.object.parent.children {
			if child == nil || child.destroyed || !classes.Is_A(child, "Humanoid") {continue}
			classes.Humanoid_Sync(cast(^classes.Humanoid)child, cc, L, dt)
			break
		}
	}
	if cc.object.parent != nil {
		for child in cc.object.parent.children {
			if child == nil ||
			   child.destroyed ||
			   !classes.Is_A_Class(child, &classes.Humanoid_Class) {continue}
			h := cast(^classes.Humanoid)child
			if h.sit &&
			   h.seat_part != nil &&
			   !h.seat_part.destroyed &&
			   classes.Is_A_Class(h.seat_part, &classes.Seat_Class) {
				seat := cast(^classes.Seat)h.seat_part
				if seat.disabled || seat.occupant != child || h.health <= 0 {
					classes.Humanoid_Leave_Seat(h, L)
				} else if movement != nil && movement.jump_buffered {
					classes.Humanoid_Leave_Seat(h, L)
				} else {
					if movement != nil {
						movement.input_direction = {}
						movement.desired_velocity = {}
					}
					cc.vertical_speed = 0
					frame := seat.cframe
					frame.y += seat.size.y * 0.5 + 1.0
					character_set_root_frame(root, frame)
					character_ride_attach(cc, physics, physics_part_body_id(physics, seat), true)
					character_set_up(cc, collision, datatypes.CFrame_UpVector(frame))
					cc.air_velocity = {}
					return
				}
			}
			break
		}
	}
	position := datatypes.Vector3{root.cframe.x, root.cframe.y, root.cframe.z}
	if collision != nil {
		Physics_Ensure_Character_Capsule(physics, collision, root, position)
	}
	position = character_ride_settle_up(cc, physics, collision, position, dt)
	tracking_contacts := collision != nil && collision.body_created && collision.shape != nil
	if tracking_contacts {
		Physics_Character_Touch_Begin(collision)
	}
	grounded := false
	ground_normal := datatypes.Vector3{0, 1, 0}
	if ground != nil {
		ground_body: kineffi.JPH_BodyID
		grounded, _, ground_normal, ground_body = CharacterController_Ground_Probe(
			physics,
			ground,
			collision,
			position,
			cc.max_slope_angle,
		)
		if tracking_contacts {
			Physics_Character_Report_Contact(physics, collision, root, ground_body)
		}
		if cc.object.parent != nil {
			if h := classes.Find_Child(cc.object.parent, "Humanoid");
			   h != nil && classes.Is_A_Class(h, &classes.Humanoid_Class) {
				floor: ^classes.Part
				if grounded {floor = physics_part_for_body(physics, ground_body)}
				classes.Humanoid_Set_Floor(cast(^classes.Humanoid)h, floor)
			}
		}
	}
	if cc.vertical_speed > 0 {
		grounded = false
		if ground != nil {ground.grounded = false}
	}
	if !cc.jump_enabled && movement != nil {
		movement.jump_buffered = false
		movement.jump_buffer_time = 0
	}
	move_dir, jump := classes.MovementController_Step(movement, dt, grounded)
	was_grounded := grounded || cc.coyote_time > 0
	if grounded {
		cc.coyote_time = cc.coyote_duration
	} else if cc.coyote_time > 0 {
		cc.coyote_time -= dt
	}
	jumped := jump && was_grounded && cc.jump_enabled && cc.gravity > 0 && cc.jump_height > 0
	if jumped {
		cc.vertical_speed = math.sqrt(2 * cc.jump_height * cc.gravity)
		cc.coyote_time = 0
		if movement != nil {movement.jump_buffered = false; movement.jump_buffer_time = 0}
	}
	cc.vertical_speed -= cc.gravity * dt
	if cc.max_fall_speed > 0 {cc.vertical_speed = max(cc.vertical_speed, -cc.max_fall_speed)}
	water := Water_Context_Create(physics)
	defer Water_Context_Destroy(&water)
	half_height := collision != nil ? collision.half_height + collision.radius : f32(2.5)
	wet, wave_speed := Water_Submersion(&water, position, half_height)
	impact_vertical_speed := cc.vertical_speed
	if wet > 0 {
		cc.vertical_speed = Water_Buoyant_Velocity(
			cc.vertical_speed,
			wave_speed,
			wet,
			cc.gravity,
			dt,
		)
	}
	if collision != nil && collision.body_created && collision.shape != nil {


		move := datatypes.Vector3{move_dir.x * f64(dt), 0, move_dir.z * f64(dt)}


		move.x += cc.knockback.x * f64(dt)
		move.z += cc.knockback.z * f64(dt)
		move.x += cc.air_velocity.x * f64(dt)
		move.z += cc.air_velocity.z * f64(dt)
		if grounded && ground_normal.y > 0.0001 {
			move.y = -(move.x * ground_normal.x + move.z * ground_normal.z) / ground_normal.y
		}


		cast_origin := datatypes.Vector3 {
			position.x,
			position.y + f64(collision.skin_width),
			position.z,
		}
		blocked := kineffi.JPH_BODY_ID_INVALID
		applied := CharacterController_Sweep(
			physics,
			collision,
			root,
			cast_origin,
			move,
			cc.max_slope_angle,
			&blocked,
			ride = cc.ride.body,
		)
		if grounded && !jumped && collision.step_height > 0 {
			wanted := math.abs(move.x) + math.abs(move.z)
			gained := math.abs(applied.x) + math.abs(applied.z)
			if gained < wanted - 0.001 {
				elevated := datatypes.Vector3 {
					position.x,
					position.y + f64(collision.step_height + collision.skin_width),
					position.z,
				}
				step_blocked := kineffi.JPH_BODY_ID_INVALID
				step := CharacterController_Sweep(
					physics,
					collision,
					root,
					elevated,
					move,
					cc.max_slope_angle,
					&step_blocked,
					ride = cc.ride.body,
				)
				if math.abs(step.x) + math.abs(step.z) > gained + 0.001 {
					applied = step
					blocked = step_blocked
					position.y += f64(collision.step_height)
				}
			}
		}
		position = datatypes.Vec3_Add(position, applied)
		if blocked != kineffi.JPH_BODY_ID_INVALID {cc.air_velocity = {}}
		if wet > 0 {
			cc.air_velocity = datatypes.Vec3_Multiply(
				cc.air_velocity,
				math.exp(-CHARACTER_AIR_SPEED_WATER_DAMPING * f64(dt)),
			)
		}

		if cc.vertical_speed != 0 {
			vertical := datatypes.Vector3{0, f64(cc.vertical_speed * dt), 0}
			applied_vertical := CharacterController_Sweep(
				physics,
				collision,
				root,
				position,
				vertical,
				cc.max_slope_angle,
				nil,
				ride = cc.ride.body,
			)
			if grounded && !jumped {applied_vertical.x, applied_vertical.z = 0, 0}
			position = datatypes.Vec3_Add(position, applied_vertical)
			if (cc.vertical_speed < 0 && applied_vertical.y > vertical.y + 0.0001) ||
			   (cc.vertical_speed > 0 && applied_vertical.y < vertical.y - 0.0001) {
				cc.vertical_speed = 0
			}
		}


		settle_y, settle_normal, settle_body, settle_hit := CharacterController_Ground_Cast(
			physics,
			collision,
			ground != nil ? ground.snap_distance : 0.6,
			position,
		)
		if ground != nil {ground.grounded = false}
		settled := false
		if settle_hit {
			if tracking_contacts {
				Physics_Character_Report_Contact(physics, collision, root, settle_body)
			}
			if settle_normal.y >= f64(CharacterController_Walkable_Cos(cc.max_slope_angle)) &&
			   cc.vertical_speed <= 0 {
				position.y = f64(settle_y)
				cc.vertical_speed = 0
				settled = true
				if ground != nil {
					ground.grounded = true
					ground.rest_y = settle_y
					ground.slope_angle = f32(
						math.to_degrees(math.acos(clamp(settle_normal.y, -1, 1))),
					)
				}
			}
		}
		if settled {
			character_ride_attach(cc, physics, settle_body)
			cc.air_velocity = {}
		} else {
			character_ride_release(cc, true)
		}
	} else {
		position.x += move_dir.x * f64(dt)
		position.z += move_dir.z * f64(dt)
		position.y += f64(cc.vertical_speed * dt)
	}
	yaw: f32
	_, current_yaw, _ := datatypes.CFrame_ToEulerAnglesYXZ(root.cframe)
	yaw = f32(math.to_degrees(current_yaw))
	if rotation != nil {rotation.yaw = yaw}
	if rotation != nil && cc.auto_rotate {
		if !rotation.face_movement {rotation.target_yaw = rotation.manual_target_yaw}
		if rotation.face_movement && (move_dir.x != 0 || move_dir.z != 0) {
			classes.RotationController_Set_Target(rotation, move_dir)
		}
		yaw = classes.RotationController_Step(rotation, dt)
	}
	character_set_root_frame(root, character_frame(position, f64(math.to_radians(yaw)), cc.up))


	if collision == nil || !collision.ragdoll {
		final_fraction, final_wave_speed := Water_Submersion(&water, position, half_height)
		horizontal_x := move_dir.x + cc.knockback.x
		horizontal_z := move_dir.z + cc.knockback.z
		horizontal_speed := f32(
			math.sqrt(horizontal_x * horizontal_x + horizontal_z * horizontal_z),
		)
		water_update_character_splash(
			physics,
			cc,
			position,
			final_fraction,
			final_wave_speed,
			impact_vertical_speed,
			horizontal_speed,
			water.time,
		)
	}

	CharacterPhysicsSolver_Advance(cc, physics, root, ground_normal, dt)

	knockback_damping := math.exp(-cc.knockback_damping * dt)
	cc.knockback.x *= f64(knockback_damping)
	cc.knockback.z *= f64(knockback_damping)
	if math.abs(cc.knockback.x) < 0.0001 {cc.knockback.x = 0}
	if math.abs(cc.knockback.z) < 0.0001 {cc.knockback.z = 0}
	if sm != nil {
		next := sm.state
		moving := move_dir.x != 0 || move_dir.z != 0
		switch sm.state {
		case "Idle":
			switch {
			case jumped:
				next = "Jumping"
			case !was_grounded:
				next = "Falling"
			case moving:
				next = "Running"
			}
		case "Running":
			switch {
			case jumped:
				next = "Jumping"
			case !was_grounded:
				next = "Falling"
			case !moving:
				next = "Idle"
			}
		case "Jumping":
			if cc.vertical_speed < 0 && !was_grounded {next = "Falling"}
		case "Falling":
			if was_grounded {next = moving ? "Running" : "Idle"}
		case "GettingUp", "Landed":
			next = was_grounded ? (moving ? "Running" : "Idle") : "Falling"
		}
		classes.StateMachine_Set_State(sm, L, next)
	}
	if tracking_contacts {
		Physics_Character_Touch_End(physics, collision, root)
	}
}

CharacterMotor_Advance :: proc(
	motor: ^classes.CharacterMotor,
	cc: ^classes.CharacterController,
	physics: ^Physics,
	L: ^vm.State,
	dt: f32,
) {
	if motor == nil || cc == nil {return}
	collision := cast(^classes.CollisionController)classes.CharacterController_Find(
		cc,
		"CollisionController",
	)
	frame_dt := min(dt, motor.max_step)


	frame_start: datatypes.Vector3
	if root := classes.CharacterController_Root(cc); root != nil {
		if frame_dt > 0 && physics != nil {
			character_ride_begin_frame(cc, physics, root, frame_dt)
		}
		frame_start = datatypes.Vector3{root.cframe.x, root.cframe.y, root.cframe.z}
	}
	// Split the time evenly, so every simulation step covers the same distance.
	steps := max(int(math.ceil(frame_dt * motor.steps_per_second - 0.001)), 1)
	if frame_dt > 0 {
		for _ in 0 ..< steps {
			CharacterController_Tick(cc, physics, L, frame_dt / f32(steps))
		}
	}
	root := classes.CharacterController_Root(cc)
	if collision == nil || root == nil {return}
	frame_end := datatypes.Vector3{root.cframe.x, root.cframe.y, root.cframe.z}
	cc.last_position, cc.last_position_valid = frame_end, true
	if character_riding(cc) {
		frame_end = datatypes.Vec3_Add(
			frame_end,
			datatypes.Vec3_Multiply(cc.ride.velocity, f64(frame_dt)),
		)
	}
	Physics_Advance_Character_Capsule(
		physics,
		collision,
		frame_start,
		frame_end,
		root.cframe,
		frame_dt,
	)
}


character_simulation_suspended :: proc(
	replicator: ^ReplicatorService,
	model: ^classes.CharacterModel,
) -> bool {
	if replicator == nil || model == nil || model.destroyed {return false}
	root := classes.CharacterModel_Root(model)
	entity := root != nil ? replication_entity(replicator, root) : nil
	if entity == nil {return false}
	return entity.owner_id == 0
}

CharacterService_Server_Touch :: proc(
	service: ^CharacterService,
	model: ^classes.CharacterModel,
	physics: ^Physics,
	dt: f32,
) {
	if service == nil || model == nil || physics == nil {return}
	controller := classes.CharacterController_From_Model(model)
	if controller == nil {return}
	collision := cast(^classes.CollisionController)classes.CharacterController_Find(
		controller,
		"CollisionController",
	)
	root := classes.CharacterModel_Root(model)
	if collision == nil || root == nil || root.destroyed {return}
	position := datatypes.Vector3{root.cframe.x, root.cframe.y, root.cframe.z}
	if physics_has_deformables(physics) {
		previous, has_capsule := Physics_Get_Character_Capsule_CFrame(physics, collision)
		Physics_Ensure_Character_Capsule(
			physics,
			collision,
			root,
			position,
			deformable_only = true,
		)
		from := position
		if has_capsule {from = datatypes.CFrame_Position(previous)}
		Physics_Advance_Character_Capsule(physics, collision, from, position, root.cframe, dt)
	} else {
		if collision.deformable_only {Physics_Destroy_Character_Capsule(physics, collision)}
		Physics_Ensure_Character_Shape(physics, collision, root)
	}
	if collision.shape == nil {return}
	Physics_Character_Touch_Begin(collision)
	Physics_Character_Report_Overlaps(physics, collision, root, position)
	Physics_Character_Touch_End(physics, collision, root)
}

CharacterService_Step :: proc(service: ^CharacterService, delta_time: f32) {
	CharacterService_Read_Input(service)
	CharacterService_Advance(service, delta_time)
}

// Reads the movement keys. Runs every frame, also when no step is due.
CharacterService_Read_Input :: proc(service: ^CharacterService) {
	if service == nil || service.data_model == nil {return}
	replicator := cast(^ReplicatorService)DataModel_Get_Service(
		service.data_model,
		"ReplicatorService",
	)
	local_side :=
		character_service_singleplayer(service.data_model) ||
		(replicator != nil && replicator.mode == .Client)
	if !local_side || DataModel_Get_Service(service.data_model, "Players") == nil {return}

	if service.native_input_enabled && !service.native_input_overridden {
		focused := sdl3.GetKeyboardFocus() != nil
		keys := sdl3.GetKeyboardState(nil)
		workspace := cast(^Workspace)DataModel_Get_Service(service.data_model, "Workspace")
		direction := datatypes.Vector3{}
		if focused && keys != nil && workspace != nil && workspace.current_camera != nil {
			orientation := workspace.current_camera.CFrame
			look := datatypes.CFrame_LookVector(orientation)
			right := datatypes.CFrame_RightVector(orientation)
			if keys[int(sdl3.Scancode.W)] {
				direction.x += look.x
				direction.z += look.z
			}
			if keys[int(sdl3.Scancode.S)] {
				direction.x -= look.x
				direction.z -= look.z
			}
			if keys[int(sdl3.Scancode.D)] {
				direction.x += right.x
				direction.z += right.z
			}
			if keys[int(sdl3.Scancode.A)] {
				direction.x -= right.x
				direction.z -= right.z
			}
			if keys[int(sdl3.Scancode.SPACE)] {
				service.jump_queued = true
				service.local_jump_pending = true
			}
		}
		service.move_direction = direction
	}
}

CharacterService_Advance :: proc(service: ^CharacterService, delta_time: f32) {
	if service == nil || service.data_model == nil || delta_time <= 0 {return}
	replicator := cast(^ReplicatorService)DataModel_Get_Service(
		service.data_model,
		"ReplicatorService",
	)
	singleplayer := character_service_singleplayer(service.data_model)
	server_side := singleplayer || (replicator != nil && replicator.mode == .Server)
	local_side := singleplayer || (replicator != nil && replicator.mode == .Client)
	if !server_side && !local_side {return}
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if players == nil {return}
	dt := min(delta_time, 0.1)
	for child in players.children {
		if child == nil || child.destroyed || !classes.Is_A(child, "Player") {continue}
		player := cast(^Player)child
		if local_side {
			if player != players.local_player {continue}
			player.move_direction = service.move_direction
			if service.local_jump_pending {player.jump_queued = true; service.local_jump_pending = false}
		}


		if server_side {
			CharacterService_Update_Death(service, player, dt)
		} else if character_simulation_suspended(replicator, player.character) {


			continue
		}
		if player.ragdoll {


			if server_side {
				CharacterService_Update_Ragdoll(service, player.character)
			}
			continue
		}
		root := classes.CharacterModel_Root(player.character)
		if root == nil {continue}
		if server_side && character_client_authoritative(replicator, player.character) {
			physics := cast(^Physics)DataModel_Get_Service(service.data_model, "Physics")
			if physics != nil {
				CharacterService_Server_Touch(service, player.character, physics, dt)
			}
			continue
		}
		when !#config(FORCE_LEGACY_CHARACTERS, false) {
			controller := classes.CharacterController_From_Model(player.character)
			motor := cast(^classes.CharacterMotor)classes.Find_Child(
				&player.character.object,
				"CharacterMotor",
			)
			if controller != nil && motor != nil {
				movement := cast(^classes.MovementController)classes.CharacterController_Find(
					controller,
					"MovementController",
				)
				if movement != nil {movement.input_direction = player.move_direction}
				if player.jump_queued {
					classes.MovementController_Queue_Jump(movement)
					player.jump_queued = false
				}
				physics := cast(^Physics)DataModel_Get_Service(service.data_model, "Physics")
				L := service.data_model.registry.vm_state.L
				if physics != nil {
					CharacterMotor_Advance(motor, controller, physics, L, dt)
				}
				continue
			}
		}
		ground_y, found := character_ground_rest_y(service, root)
		if found {
			player.ground_y = ground_y
		} else {
			player.ground_y = -1.0e20
		}
		rest_y := player.ground_y
		if player.jump_queued && root.cframe.y <= f64(rest_y + 0.05) {
			player.vertical_speed = player.jump_power
		}
		player.jump_queued = false
		old_y := root.cframe.y
		new_y := old_y + f64(player.vertical_speed * dt)
		player.vertical_speed -= 50 * dt
		if found && new_y <= f64(rest_y) {new_y = f64(rest_y); player.vertical_speed = 0}
		dx := player.move_direction.x * f64(player.walk_speed) * f64(dt)
		dy := new_y - old_y
		dz := player.move_direction.z * f64(player.walk_speed) * f64(dt)
		if dx == 0 && dy == 0 && dz == 0 {continue}
		character_translate(player.character, f32(dx), f32(dy), f32(dz))
	}
}
