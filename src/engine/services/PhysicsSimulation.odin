package services

import aero "../aerodynamics"
import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import jolt "../physics"
import tracy "../util/odin-tracy"
import "core:math"

DEFAULT_COLLISION_SUBSTEPS :: 1

Physics_Cached_Constraint :: struct {
	object: ^classes.Object,
	step:   classes.Constraint_Step,
}


physics_collect_constraint_steps :: proc(
	object: ^classes.Object,
	steps: ^[dynamic]Physics_Cached_Constraint,
) {
	for child in object.children {
		if child == nil ||
		   child.destroyed ||
		   classes.Is_A_Class(child, &classes.ViewportFrame_Class) {continue}
		if classes.Is_A_Class(child, &classes.Constraint_Class) {
			for entry in classes.Constraint_Steps {
				if classes.Is_A_Class(child, entry.class) {
					append(steps, Physics_Cached_Constraint{child, entry.step})
					break
				}
			}
		} else if classes.Is_A_Class(child, &classes.JointInstance_Class) {
			append(steps, Physics_Cached_Constraint{child, classes.Weld_step})
		} else if classes.Is_A_Class(child, &classes.BodyGyro_Class) {
			append(steps, Physics_Cached_Constraint{child, classes.BodyGyro_step})
		} else if classes.Is_A_Class(child, &classes.BodyPosition_Class) {
			append(steps, Physics_Cached_Constraint{child, classes.BodyPosition_step})
		}
		if len(child.children) != 0 {physics_collect_constraint_steps(child, steps)}
	}
}

physics_body_inverse_mass :: proc(ctx: rawptr, body_id: kineffi.JPH_BodyID) -> f32 {
	service := cast(^Physics)ctx
	if service == nil || body_id == kineffi.JPH_BODY_ID_INVALID {return 0}
	for body in service.bodies {
		if body.body_id == body_id && body.motion_properties != nil {
			return max(kineffi.JPH_MotionProperties_GetInverseMass(body.motion_properties), 0)
		}
	}
	return 0
}

Physics_StepConstraints :: proc(object: ^classes.Object, service: ^Physics, delta_time: f32) {
	if object == nil || service == nil {return}
	epoch := classes.Hierarchy_Structure_Epoch()
	if service.constraint_workspace != object || service.constraint_epoch != epoch {
		clear(&service.constraint_steps)
		physics_collect_constraint_steps(object, &service.constraint_steps)
		service.constraint_workspace = object
		service.constraint_epoch = epoch
	}
	for entry in service.constraint_steps {
		if entry.object == nil || entry.object.destroyed {continue}
		if classes.Is_A_Class(entry.object, &classes.SpringConstraint_Class) {
			classes.SpringConstraint_step_with_mass(
				entry.object,
				service.system.handle,
				service.body_ids[:],
				delta_time,
				physics_body_inverse_mass,
				rawptr(service),
			)
		} else {
			entry.step(entry.object, service.system.handle, service.body_ids[:], delta_time)
		}
	}
}

physics_step_native_constraint_children :: proc(
	object: ^classes.Object,
	backend: ^Native_Physics_Backend,
	workspace_handle: u64,
	delta_time: f32,
) {
	if object == nil || object.destroyed || backend == nil || backend.step_constraint == nil {
		return
	}
	for child in object.children {
		if child == nil ||
		   child.destroyed ||
		   classes.Is_A_Class(child, &classes.ViewportFrame_Class) {
			continue
		}
		if classes.Is_A_Class(child, &classes.Constraint_Class) {
			constraint_handle := backend.register_handle(backend.backend_context, rawptr(child))
			if constraint_handle != 0 {
				backend.step_constraint(
					backend.backend_context,
					backend.user_data,
					constraint_handle,
					workspace_handle,
					f64(delta_time),
				)
			}
		}
		if len(child.children) != 0 {
			physics_step_native_constraint_children(child, backend, workspace_handle, delta_time)
		}
	}
}

Physics_Apply_Aerodynamics :: proc(
	service: ^Physics,
	workspace: ^Workspace,
	aerodynamics: ^Aerodynamics,
	delta_time: f32,
) {
	if service == nil ||
	   !service.initialized ||
	   workspace == nil ||
	   aerodynamics == nil ||
	   !aerodynamics.enabled ||
	   delta_time <= 0 {
		return
	}

	settings := Aerodynamics_Settings(aerodynamics, workspace)
	options := Aerodynamics_Options(aerodynamics)

	for &body in service.bodies {
		if body.body_id == kineffi.JPH_BODY_ID_INVALID || body.anchored || body.assembly_anchored || body.remote {
			continue
		}

		body_options := options
		if model := classes.PhysicsModel_For(body.object); model != nil {
			if !model.aerodynamics_enabled {continue}
			body_options.drag_coefficient *= model.drag_multiplier
			body_options.profile_drag *= model.drag_multiplier
			body_options.wave_drag *= model.drag_multiplier
			body_options.lift_multiplier *= model.lift_multiplier
		}
		inverse_mass: f32
		if body.motion_properties != nil {
			inverse_mass = kineffi.JPH_MotionProperties_GetInverseMass(body.motion_properties)
		}
		aero.Apply_Body(
			service.system.handle,
			body.body_id,
			settings,
			body_options,
			delta_time,
			inverse_mass,
		)
	}
}


physics_part_gravity :: proc(service: ^Physics, part: ^classes.Part) -> datatypes.Vector3 {
	gravity := part.gravity
	if gravity == classes.PART_DEFAULT_GRAVITY {gravity = {0, -f64(service.gravity), 0}}
	if model := classes.PhysicsModel_For(&part.object); model != nil {
		gravity = datatypes.Vector3 {
			gravity.x * f64(model.gravity_scale),
			gravity.y * f64(model.gravity_scale),
			gravity.z * f64(model.gravity_scale),
		}
	}
	return gravity
}

physics_part_gravity_factor :: proc(service: ^Physics, gravity: datatypes.Vector3) -> f32 {
	if service.gravity <= 0 {return 0}
	factor := -gravity.y / f64(service.gravity)
	return f32(physics_finite_f32(f32(factor)) ? factor : 0)
}

physics_apply_part_gravity :: proc(service: ^Physics) {
	bi := service.system.body_interface
	service.max_linear_speed = 0
	for &body in service.bodies {
		if body.object == nil ||
		   body.object.destroyed ||
		   body.anchored ||
		   body.assembly_anchored ||
		   body.remote ||
		   body.body_id == kineffi.JPH_BODY_ID_INVALID {continue}
		velocity: kineffi.JPH_Vec3
		kineffi.JPH_BodyInterface_GetLinearVelocity(bi, body.body_id, &velocity)
		speed2 := velocity.x * velocity.x + velocity.y * velocity.y + velocity.z * velocity.z
		if speed2 > service.max_linear_speed * service.max_linear_speed {
			service.max_linear_speed = math.sqrt(speed2)
		}
		physics_update_body_speed_limit(service, &body)
		gravity := physics_part_gravity(service, cast(^classes.Part)body.object)
		factor := physics_part_gravity_factor(service, gravity)
		if body.gravity_factor != factor {
			kineffi.JPH_BodyInterface_SetGravityFactor(bi, body.body_id, factor)
			body.gravity_factor = factor
		}
		if body.gravity != gravity {
			body.gravity = gravity
			kineffi.JPH_BodyInterface_ActivateBody(bi, body.body_id)
		}
		remaining := datatypes.Vector3 {
			gravity.x,
			gravity.y + f64(factor * service.gravity),
			gravity.z,
		}
		if remaining.x == 0 && abs(remaining.y) < 0.00001 && remaining.z == 0 {continue}


		if kineffi.JPH_BodyInterface_IsActive(bi, body.body_id) == 0 ||
		   body.motion_properties == nil {continue}
		inverse_mass := kineffi.JPH_MotionProperties_GetInverseMass(body.motion_properties)
		if inverse_mass <= 0 || !physics_finite_f32(inverse_mass) {continue}
		force := kineffi.JPH_Vec3 {
			f32(remaining.x / f64(inverse_mass)),
			f32(remaining.y / f64(inverse_mass)),
			f32(remaining.z / f64(inverse_mass)),
		}
		if physics_finite_f32(force.x) &&
		   physics_finite_f32(force.y) &&
		   physics_finite_f32(force.z) {
			kineffi.JPH_BodyInterface_AddForce(bi, body.body_id, &force)
		}
	}
}

// Advances physics once by delta_time. In a running game Simulation_Advance
// calls this with a fixed step; results change with the step length.
Physics_Step :: proc(service: ^Physics, delta_time: f32) {
	if service == nil {return}
	registry: ^Registry
	if service.data_model != nil {registry = service.data_model.registry}
	sim := simulation_of(service.data_model)
	// Simulation_Advance has already applied the clamp to the whole frame.
	clamp_time := service.step_clamp > 0 ? service.step_clamp : f32(0.1)
	if sim != nil && sim.stepping {clamp_time = max(clamp_time, delta_time)}
	if Native_Physics_Backend_Active(registry) {
		workspace := cast(^Workspace)Service_Get_Service(&service.service, "Workspace")
		if !Workspace_Simulates(workspace) {return}
		step_time := clamp(delta_time, 0, clamp_time)
		backend := &registry.native_physics_backend
		workspace_handle := backend.register_handle(
			backend.backend_context,
			rawptr(&workspace.object),
		)
		if workspace_handle != 0 && step_time > 0 {
			// Give the plugin live Constraint handles/configuration before it solves the
			// body state, so its custom solver can build or refresh joint state.
			physics_step_native_constraint_children(
				&workspace.object,
				backend,
				workspace_handle,
				step_time,
			)
			backend.step(
				backend.backend_context,
				backend.user_data,
				workspace_handle,
				f64(step_time),
				f64(service.gravity),
			)
		}
		workspace.distributed_game_time += f64(max(delta_time, 0))
		Physics_Part_Transform_Applied()
		return
	}
	if !service.initialized {return}
	workspace := cast(^Workspace)Service_Get_Service(&service.service, "Workspace")

	if !Workspace_Simulates(workspace) {return}

	tracy.ZoneNC("Jolt Synchronize", 0xE06C75)
	Physics_Synchronize(service, workspace)
	physics_apply_pending_motion(service)
	physics_wake_regions(service)


	for &body in service.bodies {
		if body.object == nil ||
		   body.object.destroyed ||
		   !body.remote ||
		   body.body_id == kineffi.JPH_BODY_ID_INVALID {continue}
		part := cast(^classes.Part)body.object
		if body.last_cframe == part.cframe || !physics_valid_cframe(part.cframe) {continue}
		position := kineffi.JPH_RVec3{f64(part.cframe.x), f64(part.cframe.y), f64(part.cframe.z)}
		rotation := physics_quaternion_from_cframe(part.cframe)
		kineffi.JPH_BodyInterface_SetPositionAndRotation(
			service.system.body_interface,
			body.body_id,
			&position,
			&rotation,
			.DontActivate,
		)
		body.last_cframe = part.cframe
	}
	step_time := min(delta_time, clamp_time)
	physics_collect_character_capsules(service, workspace)
	physics_prepare_softbodies(service, workspace, step_time)

	tracy.ZoneNC("Step Constraints", 0xE06C75)
	if descriptor := classes.Find_Class(service.signal_registry, "HingeConstraint");
	   descriptor != nil {
		for object in descriptor.instances {
			if object != nil && !classes.Is_Descendant_Of(object, workspace) {
				classes.HingeConstraint_release(cast(^classes.HingeConstraint)object)
			}
		}
	}
	if descriptor := classes.Find_Class(service.signal_registry, "SpringConstraint");
	   descriptor != nil {
		for object in descriptor.instances {
			if object != nil && !classes.Is_Descendant_Of(object, workspace) {
				classes.SpringConstraint_release(cast(^classes.SpringConstraint)object)
			}
		}
	}
	if descriptor := classes.Find_Class(service.signal_registry, "RopeConstraint");
	   descriptor != nil {
		for object in descriptor.instances {
			rope := cast(^classes.RopeConstraint)object
			if rope != nil &&
			   rope.jolt_system == service.system.handle &&
			   !workspace_contains_physics_object(workspace, object) {
				classes.RopeConstraint_release(rope)
			}
		}
	}
	for class in classes.Attachment_Joint_Classes {
		descriptor := classes.Find_Class(service.signal_registry, class.name)
		if descriptor == nil {continue}
		for object in descriptor.instances {
			if object != nil && !classes.Is_Descendant_Of(object, workspace) {
				classes.Attachment_Joint_release(cast(^classes.Attachment_Joint)object)
			}
		}
	}
	Physics_StepConstraints(workspace, service, clamp(delta_time, 0, 0.1))
	physics_sync_assemblies(service, &workspace.object)
	physics_sync_excluded_pairs(service, &workspace.object)
	aerodynamics := cast(^Aerodynamics)Service_Get_Service(&service.service, "Aerodynamics")
	Physics_Apply_Water(service, step_time, aerodynamics)
	if step_time > 0 {physics_apply_part_gravity(service)}

	if aerodynamics != nil && aerodynamics.enabled {
		tracy.ZoneNC("Aerodynamics", 0x61AFEF)
		Physics_Apply_Aerodynamics(service, workspace, aerodynamics, step_time)
	}

	tracy.ZoneNC("Jolt Step", 0xE06C75)
	steps := service.collision_steps
	if step_time > 0 && service.max_linear_speed > 0 {
		needed := int(math.ceil(f64(service.max_linear_speed * step_time) / 2.0))
		steps = clamp(max(steps, needed), 1, MAX_COLLISION_SUBSTEPS)
	}
	physics_begin_assemblies(service, step_time / f32(max(steps, 1)))
	jolt.System_Step(&service.system, step_time, i32(steps))
	physics_end_assemblies(service)
	physics_read_softbodies(service)

	tracy.ZoneNC("Jolt Drain", 0xE06C75)
	Physics_Drain_Contacts(service)
	workspace_service := cast(^Workspace)workspace
	workspace_service.distributed_game_time += f64(max(delta_time, 0))

	tracy.ZoneNC("Jolt Replicate CFrame", 0xE06C75)
	transform_written := false
	for &body in service.bodies {
		part := cast(^classes.Part)body.object

		if part == nil || body.body_id == kineffi.JPH_BODY_ID_INVALID {continue}
		if part.anchored || body.remote {continue}
		position: kineffi.JPH_RVec3
		rotation: kineffi.JPH_Quat
		kineffi.JPH_BodyInterface_GetPositionAndRotation(
			service.system.body_interface,
			body.body_id,
			&position,
			&rotation,
		)
		if !physics_finite_f64(position.x) ||
		   !physics_finite_f64(position.y) ||
		   !physics_finite_f64(position.z) ||
		   !physics_finite_f32(rotation.x) ||
		   !physics_finite_f32(rotation.y) ||
		   !physics_finite_f32(rotation.z) ||
		   !physics_finite_f32(rotation.w) {
			part.cframe = body.last_cframe
			continue
		}
		part.cframe = datatypes.CFrame_New_Quaternion(
			position.x,
			position.y,
			position.z,
			f64(rotation.x),
			f64(rotation.y),
			f64(rotation.z),
			f64(rotation.w),
		)
		if !physics_valid_cframe(part.cframe) {
			part.cframe = body.last_cframe
			continue
		}
		part.position = datatypes.Vector3{part.cframe.x, part.cframe.y, part.cframe.z}
		simulation_record(sim, part, body.last_cframe)
		body.last_cframe = part.cframe
		transform_written = true
		if workspace_service.fall_height_enabled &&
		   part.cframe.y < f64(workspace_service.fallen_parts_destroy_height) {
			classes.Destroy_Hierarchy(&part.object)
		}
	}
	if transform_written {
		Physics_Part_Transform_Applied()
	}
	Physics_Step_Cloth(service, workspace_service, delta_time)
	physics_drain_deformable_contacts(service)
}

Physics_Get_Num_Awake_Parts :: proc(service: ^Physics) -> int {
	if service == nil || !service.initialized {return 0}
	count := 0
	for body in service.bodies {
		if !body.anchored &&
		   kineffi.JPH_BodyInterface_IsActive(service.system.body_interface, body.body_id) !=
			   0 {count += 1}
	}
	return count
}
