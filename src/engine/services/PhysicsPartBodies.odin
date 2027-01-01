package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import jolt "../physics"
import "core:math"

physics_native_backend :: proc(ctx: rawptr) -> ^Native_Physics_Backend {
	registry := cast(^Registry)ctx
	if !Native_Physics_Backend_Active(registry) {return nil}
	return &registry.native_physics_backend
}

physics_native_handle :: proc(backend: ^Native_Physics_Backend, object: ^classes.Object) -> u64 {
	if backend == nil || backend.register_handle == nil || object == nil {return 0}
	return backend.register_handle(backend.backend_context, rawptr(object))
}

physics_hook_service :: proc(ctx: rawptr) -> ^Physics {
	registry := cast(^Registry)ctx
	if registry == nil {return nil}
	descriptor := Find_Service(registry, "Physics")
	if descriptor == nil {return nil}
	return cast(^Physics)descriptor.object
}

physics_hook_body :: proc(ctx: rawptr, object: ^classes.Object) -> (^Physics, ^Physics_Body) {
	physics := physics_hook_service(ctx)
	if physics == nil || object == nil || !physics.initialized {return nil, nil}
	index := physics_find_body_index(physics, object)
	if index < 0 {return nil, nil}
	body := &physics.bodies[index]
	if body.body_id == kineffi.JPH_BODY_ID_INVALID || body.remote {return nil, nil}
	return physics, body
}

physics_hook_remote_velocity :: proc(
	ctx: rawptr,
	object: ^classes.Object,
) -> (
	linear, angular: datatypes.Vector3,
	ok: bool,
) {
	when ODIN_OS != .JS {
		registry := cast(^Registry)ctx
		if registry == nil || object == nil {return}
		descriptor := Find_Service(registry, "ReplicatorService")
		if descriptor == nil || descriptor.object == nil {return}
		replicator := cast(^ReplicatorService)descriptor.object
		if replicator.mode != .Client {return}
		entity := replication_entity(replicator, object)
		if entity == nil ||
		   len(entity.samples) == 0 ||
		   (entity.owner_id != 0 &&
				   entity.owner_id == ownership_local_user_id(replicator)) {return}
		sample := entity.samples[len(entity.samples) - 1]
		if sample.has_velocity {return sample.linear_velocity, sample.angular_velocity, true}
	}
	return
}

physics_hook_pending :: proc(
	ctx: rawptr,
	object: ^classes.Object,
) -> ^classes.Part_Pending_Motion {
	if object == nil ||
	   object.destroyed ||
	   !classes.Is_A_Class(object, &classes.Part_Class) {return nil}
	part := cast(^classes.Part)object
	if part.material == .Water {return nil}
	physics := physics_hook_service(ctx)
	if physics == nil {return nil}
	index := physics_find_body_index(physics, object)
	if index >= 0 {
		body := &physics.bodies[index]
		if body.remote || body.motion_properties != nil || part.anchored {return nil}
	}
	return &part.pending_motion
}

physics_forget_pending_part :: proc(service: ^Physics, part: ^classes.Part) {
	for index := len(service.pending_parts) - 1; index >= 0; index -= 1 {
		if service.pending_parts[index] == part {unordered_remove(&service.pending_parts, index)}
	}
}

physics_apply_pending_motion :: proc(service: ^Physics) {
	if len(service.pending_parts) == 0 {return}
	ctx := service.data_model != nil ? rawptr(service.data_model.registry) : nil
	for part in service.pending_parts {
		motion := part.pending_motion
		part.pending_motion = {}
		if ctx == nil || part.anchored || physics_hook_pending(ctx, &part.object) != nil {continue}
		if motion.set_linear {physics_hook_set_linear_velocity(ctx, &part.object, motion.linear)}
		if motion.set_angular {physics_hook_set_angular_velocity(ctx, &part.object, motion.angular)}
		if motion.impulse != {} {_ = physics_hook_apply_impulse(ctx, &part.object, motion.impulse)}
		if motion.angular_impulse != {} {
			_ = physics_hook_apply_angular_impulse(ctx, &part.object, motion.angular_impulse)
		}
	}
	clear(&service.pending_parts)
}

physics_hook_get_linear_velocity :: proc(
	ctx: rawptr,
	object: ^classes.Object,
) -> (
	datatypes.Vector3,
	bool,
) {
	if backend := physics_native_backend(ctx); backend != nil {
		handle := physics_native_handle(backend, object)
		velocity: datatypes.Vector3
		ok :=
			handle != 0 &&
			backend.get_linear_velocity(
				backend.backend_context,
				backend.user_data,
				handle,
				&velocity,
			)
		return velocity, ok
	}
	if pending := physics_hook_pending(ctx, object); pending != nil && pending.set_linear {
		return pending.linear, true
	}
	physics, body := physics_hook_body(ctx, object)
	if physics == nil {
		linear, _, ok := physics_hook_remote_velocity(ctx, object)
		return linear, ok
	}
	velocity: kineffi.JPH_Vec3
	kineffi.JPH_BodyInterface_GetLinearVelocity(
		physics.system.body_interface,
		body.body_id,
		&velocity,
	)
	return datatypes.Vector3{f64(velocity.x), f64(velocity.y), f64(velocity.z)}, true
}

physics_hook_set_linear_velocity :: proc(
	ctx: rawptr,
	object: ^classes.Object,
	value: datatypes.Vector3,
) {
	if backend := physics_native_backend(ctx); backend != nil {
		handle := physics_native_handle(backend, object)
		velocity := value
		_ = backend.set_linear_velocity(
			backend.backend_context,
			backend.user_data,
			handle,
			&velocity,
		)
		return
	}
	if pending := physics_hook_pending(ctx, object); pending != nil {
		pending.waiting = true
		pending.set_linear = true
		pending.linear = value
		pending.impulse = {}
		return
	}
	physics, body := physics_hook_body(ctx, object)
	if physics == nil {return}
	requested := f32(datatypes.Vec3_Magnitude(value))
	if !physics_finite_f32(requested) {requested = 0}
	body.speed_limit_floor = requested
	physics_update_body_speed_limit(physics, body)
	if requested > 0 {
		physics_raise_weld_neighbor_speed_limits(physics, object, requested)
		physics_raise_assembly_speed_limits(physics, body, requested)
	}
	velocity := kineffi.JPH_Vec3{f32(value.x), f32(value.y), f32(value.z)}
	body.velocity_requests += {.Linear}
	if physics_set_assembly_velocity(physics, body, body.body_id, &velocity, nil) {return}
	kineffi.JPH_BodyInterface_SetLinearVelocity(
		physics.system.body_interface,
		body.body_id,
		&velocity,
	)


	kineffi.JPH_BodyInterface_ActivateBody(physics.system.body_interface, body.body_id)
}

physics_hook_get_assembly_velocity :: proc(
	ctx: rawptr,
	object: ^classes.Object,
) -> (
	datatypes.Vector3,
	bool,
) {
	if physics_native_backend(ctx) != nil {return {}, false}
	physics, body := physics_hook_body(ctx, object)
	if physics == nil {return {}, false}
	members := physics_assembly_members(physics, body)
	linear, angular: kineffi.JPH_Vec3
	if len(members) == 0 ||
	   kineffi.JPH_PhysicsSystem_GetAssemblyVelocity(
		   physics.system.handle,
		   raw_data(members),
		   u32(len(members)),
		   &linear,
		   &angular,
	   ) ==
		   0 {return {}, false}
	return {f64(linear.x), f64(linear.y), f64(linear.z)}, true
}

physics_hook_set_assembly_velocity :: proc(
	ctx: rawptr,
	object: ^classes.Object,
	value: datatypes.Vector3,
) -> bool {
	if physics_native_backend(ctx) != nil {return false}
	physics, body := physics_hook_body(ctx, object)
	if physics == nil || len(physics_assembly_members(physics, body)) == 0 {return false}
	physics_hook_set_linear_velocity(ctx, object, value)
	velocity := kineffi.JPH_Vec3{f32(value.x), f32(value.y), f32(value.z)}
	return physics_set_assembly_velocity(
		physics,
		body,
		kineffi.JPH_BODY_ID_INVALID,
		&velocity,
		nil,
	)
}

physics_hook_get_angular_velocity :: proc(
	ctx: rawptr,
	object: ^classes.Object,
) -> (
	datatypes.Vector3,
	bool,
) {
	if backend := physics_native_backend(ctx); backend != nil {
		handle := physics_native_handle(backend, object)
		velocity: datatypes.Vector3
		ok :=
			handle != 0 &&
			backend.get_angular_velocity(
				backend.backend_context,
				backend.user_data,
				handle,
				&velocity,
			)
		return velocity, ok
	}
	if pending := physics_hook_pending(ctx, object); pending != nil && pending.set_angular {
		return pending.angular, true
	}
	physics, body := physics_hook_body(ctx, object)
	if physics == nil {
		_, angular, ok := physics_hook_remote_velocity(ctx, object)
		return angular, ok
	}
	velocity: kineffi.JPH_Vec3
	kineffi.JPH_BodyInterface_GetAngularVelocity(
		physics.system.body_interface,
		body.body_id,
		&velocity,
	)
	return datatypes.Vector3{f64(velocity.x), f64(velocity.y), f64(velocity.z)}, true
}

physics_hook_set_angular_velocity :: proc(
	ctx: rawptr,
	object: ^classes.Object,
	value: datatypes.Vector3,
) {
	if backend := physics_native_backend(ctx); backend != nil {
		handle := physics_native_handle(backend, object)
		velocity := value
		_ = backend.set_angular_velocity(
			backend.backend_context,
			backend.user_data,
			handle,
			&velocity,
		)
		return
	}
	if pending := physics_hook_pending(ctx, object); pending != nil {
		pending.waiting = true
		pending.set_angular = true
		pending.angular = value
		pending.angular_impulse = {}
		return
	}
	physics, body := physics_hook_body(ctx, object)
	if physics == nil {return}
	velocity := kineffi.JPH_Vec3{f32(value.x), f32(value.y), f32(value.z)}
	body.velocity_requests += {.Angular}
	if physics_set_assembly_velocity(physics, body, kineffi.JPH_BODY_ID_INVALID, nil, &velocity) {return}
	kineffi.JPH_BodyInterface_SetAngularVelocity(
		physics.system.body_interface,
		body.body_id,
		&velocity,
	)
	kineffi.JPH_BodyInterface_ActivateBody(physics.system.body_interface, body.body_id)
}

physics_hook_apply_impulse :: proc(
	ctx: rawptr,
	object: ^classes.Object,
	impulse: datatypes.Vector3,
) -> bool {
	if backend := physics_native_backend(ctx); backend != nil {
		handle := physics_native_handle(backend, object)
		value := impulse
		return(
			handle != 0 &&
			backend.apply_impulse(backend.backend_context, backend.user_data, handle, &value) \
		)
	}
	if pending := physics_hook_pending(ctx, object); pending != nil {
		pending.waiting = true
		pending.impulse = datatypes.Vec3_Add(pending.impulse, impulse)
		return true
	}
	physics, body := physics_hook_body(ctx, object)
	if physics == nil {return false}
	part := cast(^classes.Part)object
	if part.material == .Water {return false}
	physics_update_body_material(physics, body, part)
	value := kineffi.JPH_Vec3{f32(impulse.x), f32(impulse.y), f32(impulse.z)}
	kineffi.JPH_BodyInterface_AddImpulse(physics.system.body_interface, body.body_id, &value)
	kineffi.JPH_BodyInterface_ActivateBody(physics.system.body_interface, body.body_id)
	return true
}

physics_hook_apply_angular_impulse :: proc(
	ctx: rawptr,
	object: ^classes.Object,
	impulse: datatypes.Vector3,
) -> bool {
	if backend := physics_native_backend(ctx); backend != nil {
		handle := physics_native_handle(backend, object)
		value := impulse
		return(
			handle != 0 &&
			backend.apply_angular_impulse(
				backend.backend_context,
				backend.user_data,
				handle,
				&value,
			) \
		)
	}
	if pending := physics_hook_pending(ctx, object); pending != nil {
		pending.waiting = true
		pending.angular_impulse = datatypes.Vec3_Add(pending.angular_impulse, impulse)
		return true
	}
	physics, body := physics_hook_body(ctx, object)
	if physics == nil ||
	   (cast(^classes.Part)object).anchored ||
	   (cast(^classes.Part)object).material == .Water {return false}
	value := kineffi.JPH_Vec3{f32(impulse.x), f32(impulse.y), f32(impulse.z)}
	kineffi.JPH_BodyInterface_AddAngularImpulse(
		physics.system.body_interface,
		body.body_id,
		&value,
	)
	kineffi.JPH_BodyInterface_ActivateBody(physics.system.body_interface, body.body_id)
	return true
}

physics_hook_apply_impulse_at_position :: proc(
	ctx: rawptr,
	object: ^classes.Object,
	impulse, position: datatypes.Vector3,
) -> bool {
	if backend := physics_native_backend(ctx); backend != nil {
		handle := physics_native_handle(backend, object)
		impulse_value := impulse
		position_value := position
		return(
			handle != 0 &&
			backend.apply_impulse_at_position(
				backend.backend_context,
				backend.user_data,
				handle,
				&impulse_value,
				&position_value,
			) \
		)
	}
	if pending := physics_hook_pending(ctx, object); pending != nil {
		part := cast(^classes.Part)object
		arm := datatypes.Vec3_Subtract(position, part.position)
		pending.waiting = true
		pending.impulse = datatypes.Vec3_Add(pending.impulse, impulse)
		pending.angular_impulse = datatypes.Vec3_Add(
			pending.angular_impulse,
			datatypes.Vec3_Cross(arm, impulse),
		)
		return true
	}
	physics, body := physics_hook_body(ctx, object)
	if physics == nil ||
	   (cast(^classes.Part)object).anchored ||
	   (cast(^classes.Part)object).material == .Water {return false}
	value := kineffi.JPH_Vec3{f32(impulse.x), f32(impulse.y), f32(impulse.z)}
	point := kineffi.JPH_RVec3{position.x, position.y, position.z}
	kineffi.JPH_BodyInterface_AddImpulse2(
		physics.system.body_interface,
		body.body_id,
		&value,
		&point,
	)
	kineffi.JPH_BodyInterface_ActivateBody(physics.system.body_interface, body.body_id)
	return true
}

physics_hook_get_mass :: proc(ctx: rawptr, object: ^classes.Object) -> f64 {
	if object == nil {return 0}
	if backend := physics_native_backend(ctx); backend != nil {
		handle := physics_native_handle(backend, object)
		mass: f64
		if handle != 0 &&
		   backend.get_mass(backend.backend_context, backend.user_data, handle, &mass) {
			return max(mass, 0)
		}
		return 0
	}
	part := cast(^classes.Part)object
	physics := physics_hook_service(ctx)
	if physics == nil || !physics.initialized {return 0}
	if index := physics_find_body_index(physics, object); index >= 0 {
		body := &physics.bodies[index]
		if body.motion_properties != nil {
			inverse := kineffi.JPH_MotionProperties_GetInverseMass(body.motion_properties)
			if inverse > 0 {return 1 / f64(inverse)}
		}
	}
	shape := physics_shape_for_part(physics, part)
	if shape == nil {return 0}
	defer kineffi.JPH_Shape_Destroy(shape)
	properties := classes.Part_Material_Properties(part)
	return f64(kineffi.JPH_Shape_GetVolume(shape)) * f64(properties.density)
}

physics_hook_can_collide_with :: proc(ctx: rawptr, object, other: ^classes.Object) -> bool {
	if object == nil || other == nil || object == other {return false}
	a, b := cast(^classes.Part)object, cast(^classes.Part)other
	if !a.can_collide || !b.can_collide {return false}
	if backend := physics_native_backend(ctx); backend != nil {
		part_handle := physics_native_handle(backend, object)
		other_handle := physics_native_handle(backend, other)
		return(
			part_handle != 0 &&
			other_handle != 0 &&
			backend.can_collide_with(
				backend.backend_context,
				backend.user_data,
				part_handle,
				other_handle,
			) \
		)
	}
	registry := cast(^Registry)ctx
	if registry == nil {return false}
	if descriptor := classes.Find_Class(registry.classes, "NoCollisionConstraint");
	   descriptor != nil {
		for candidate in descriptor.instances {
			if candidate == nil || candidate.destroyed {continue}
			c := cast(^classes.NoCollisionConstraint)candidate
			if !c.enabled ||
			   !((c.part0 == object && c.part1 == other) ||
					   (c.part1 == object && c.part0 == other)) {continue}
			for parent := candidate.parent; parent != nil; parent = parent.parent {
				if classes.Is_A(parent, "Workspace") {return false}
			}
		}
	}
	groups := physics_service_groups_for(registry.data_model)
	ga := max(physics_service_group_id(groups, a.collision_group), 0)
	gb := max(physics_service_group_id(groups, b.collision_group), 0)
	return groups == nil || !groups.noncolliding[ga][gb]
}


physics_hook_billboard_occluded :: proc(
	ctx: rawptr,
	part: ^classes.Object,
	origin, target: datatypes.Vector3,
) -> bool {
	if part == nil {return false}
	if backend := physics_native_backend(ctx); backend != nil {
		direction := datatypes.Vec3_Subtract(target, origin)
		if datatypes.Vec3_Magnitude(direction) < 0.001 {return false}
		hit: Native_Physics_Raycast_Hit
		ray_origin := origin
		if !backend.raycast(
			backend.backend_context,
			backend.user_data,
			&ray_origin,
			&direction,
			&hit,
		) {
			return false
		}
		return hit.instance != physics_native_handle(backend, part)
	}
	physics := physics_hook_service(ctx)
	if physics == nil || !physics.initialized {return false}
	workspace := part
	for workspace != nil && !classes.Is_A(workspace, "Workspace") {workspace = workspace.parent}
	if workspace == nil {return false}
	direction := datatypes.Vec3_Subtract(target, origin)
	if datatypes.Vec3_Magnitude(direction) < 0.001 {return false}
	accept :: proc(candidate: ^classes.Part, data: rawptr) -> bool {
		for object := &candidate.object; object != nil; object = object.parent {
			if object == cast(^classes.Object)data {return false}
			if classes.Is_A_Class(object, &classes.Part_Class) &&
			   (cast(^classes.Part)object).part_index >= 0 &&
			   (cast(^classes.Part)object).transparency >= 0.99 {return false}
		}
		return true
	}
	_, hit := physics_cast_filtered_ray(physics, origin, direction, accept, part)
	return hit
}

Install_Part_Body_Access :: proc(registry: ^Registry) {
	if registry == nil || registry.classes == nil {return}
	registry.classes.billboard_occluded = physics_hook_billboard_occluded
	classes.Set_Part_Body_Access(
		registry.classes,
		classes.Part_Body_Access {
			get_linear_velocity = physics_hook_get_linear_velocity,
			set_linear_velocity = physics_hook_set_linear_velocity,
			get_angular_velocity = physics_hook_get_angular_velocity,
			set_angular_velocity = physics_hook_set_angular_velocity,
			apply_impulse = physics_hook_apply_impulse,
			get_assembly_velocity = physics_hook_get_assembly_velocity,
			set_assembly_velocity = physics_hook_set_assembly_velocity,
			get_mass = physics_hook_get_mass,
			can_collide_with = physics_hook_can_collide_with,
			apply_angular_impulse = physics_hook_apply_angular_impulse,
			apply_impulse_at_position = physics_hook_apply_impulse_at_position,
		},
		rawptr(registry),
	)
}

physics_weld_neighbors :: proc(a: ^classes.Object, b: ^classes.Object) -> bool {
	if a == nil || b == nil || a.signal_registry == nil {return false}
	descriptor := classes.Find_Class(a.signal_registry, "WeldConstraint")
	if descriptor == nil {return false}
	for instance in descriptor.instances {
		if instance == nil || instance.destroyed {continue}
		weld := cast(^classes.WeldConstraint)instance
		if weld.part0 == a && weld.part1 == b {return true}
		if weld.part0 == b && weld.part1 == a {return true}
	}
	return false
}

physics_raise_weld_neighbor_speed_limits :: proc(
	service: ^Physics,
	object: ^classes.Object,
	minimum: f32,
) {
	if service == nil || object == nil || object.signal_registry == nil {return}
	descriptor := classes.Find_Class(object.signal_registry, "WeldConstraint")
	if descriptor == nil {return}
	for instance in descriptor.instances {
		if instance == nil || instance.destroyed {continue}
		weld := cast(^classes.WeldConstraint)instance
		neighbor: ^classes.Object
		if weld.part0 == object {
			neighbor = weld.part1
		} else if weld.part1 == object {
			neighbor = weld.part0
		} else {
			continue
		}
		if neighbor == nil || neighbor.destroyed {continue}
		for &candidate in service.bodies {
			if candidate.object == neighbor {
				candidate.speed_limit_floor = minimum
				physics_update_body_speed_limit(service, &candidate)
				break
			}
		}
	}
}

// PhysicsModel.MaxLinearVelocity caps every body in the model, so a scripted
// velocity must not raise the limit past it.
physics_body_has_speed_cap :: proc(object: ^classes.Object) -> bool {
	model := classes.PhysicsModel_For(object)
	return model != nil && model.max_linear_velocity > 0
}

physics_body_speed_limit :: proc(object: ^classes.Object) -> f32 {
	if model := classes.PhysicsModel_For(object); model != nil && model.max_linear_velocity > 0 {
		return model.max_linear_velocity
	}
	limit := f32(500)
	if object == nil || object.signal_registry == nil {return limit}
	descriptor := classes.Find_Class(object.signal_registry, "LinearVelocity")
	if descriptor == nil {return limit}
	for instance in descriptor.instances {
		if instance == nil || instance.destroyed {continue}
		lv := cast(^classes.LinearVelocity)instance
		if !lv.enabled || lv.attachment0 == nil || lv.attachment0.destroyed {continue}
		anchor := lv.attachment0.parent
		if anchor == nil || anchor.destroyed {continue}
		if anchor != object && !physics_weld_neighbors(object, anchor) {continue}
		target := f32(0)
		switch lv.velocity_constraint_mode {
		case .Vector:
			target = f32(datatypes.Vec3_Magnitude(lv.vector_velocity))
		case .Line:
			target = f32(abs(lv.line_velocity))
		case .Plane:
			target = f32(
				math.sqrt(
					lv.plane_velocity.X * lv.plane_velocity.X +
					lv.plane_velocity.Y * lv.plane_velocity.Y,
				),
			)
		}
		if target > limit {limit = target}
	}
	return limit
}

physics_update_body_speed_limit :: proc(service: ^Physics, body: ^Physics_Body) {
	if service == nil || body == nil || body.motion_properties == nil {return}
	limit := physics_body_speed_limit(body.object)
	if body.speed_limit_floor > limit && !physics_body_has_speed_cap(body.object) {
		limit = body.speed_limit_floor
	}
	if limit == body.max_linear_velocity {return}
	kineffi.JPH_MotionProperties_SetMaxLinearVelocity(body.motion_properties, limit)
	body.max_linear_velocity = limit
	linear_cast := limit > 500 && body.can_collide
	if linear_cast != body.linear_cast {
		quality: kineffi.JPH_MotionQuality = linear_cast ? .LinearCast : .Discrete
		kineffi.JPH_BodyInterface_SetMotionQuality(
			service.system.body_interface,
			body.body_id,
			quality,
		)
		body.linear_cast = linear_cast
	}
}
