package native_api

import classes "../classes"
import datatypes "../datatypes"
import services "../services"
import odin_runtime "base:runtime"

// Version 1 is kept separate so plugins compiled against the original descriptor
// remain accepted after the version-2 constraint callback was appended.
SDK_Physics_Backend_Desc_V1 :: struct {
	size:                      u32,
	version:                   u32,
	user_data:                 rawptr,
	step:                      proc "c" (
		backend_context, user_data: rawptr,
		workspace: u64,
		delta_seconds, gravity: f64,
	),
	get_linear_velocity:       proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		output: ^datatypes.Vector3,
	) -> bool,
	set_linear_velocity:       proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		value: ^datatypes.Vector3,
	) -> bool,
	get_angular_velocity:      proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		output: ^datatypes.Vector3,
	) -> bool,
	set_angular_velocity:      proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		value: ^datatypes.Vector3,
	) -> bool,
	get_mass:                  proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		output: ^f64,
	) -> bool,
	apply_impulse:             proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		impulse: ^datatypes.Vector3,
	) -> bool,
	apply_angular_impulse:     proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		impulse: ^datatypes.Vector3,
	) -> bool,
	apply_impulse_at_position: proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		impulse, position: ^datatypes.Vector3,
	) -> bool,
	can_collide_with:          proc "c" (
		backend_context, user_data: rawptr,
		part, other: u64,
	) -> bool,
	raycast:                   proc "c" (
		backend_context, user_data: rawptr,
		origin, direction: ^datatypes.Vector3,
		output: ^services.Native_Physics_Raycast_Hit,
	) -> bool,
}

SDK_Physics_Backend_Desc :: struct {
	size:                      u32,
	version:                   u32,
	user_data:                 rawptr,
	step:                      proc "c" (
		backend_context, user_data: rawptr,
		workspace: u64,
		delta_seconds, gravity: f64,
	),
	get_linear_velocity:       proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		output: ^datatypes.Vector3,
	) -> bool,
	set_linear_velocity:       proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		value: ^datatypes.Vector3,
	) -> bool,
	get_angular_velocity:      proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		output: ^datatypes.Vector3,
	) -> bool,
	set_angular_velocity:      proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		value: ^datatypes.Vector3,
	) -> bool,
	get_mass:                  proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		output: ^f64,
	) -> bool,
	apply_impulse:             proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		impulse: ^datatypes.Vector3,
	) -> bool,
	apply_angular_impulse:     proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		impulse: ^datatypes.Vector3,
	) -> bool,
	apply_impulse_at_position: proc "c" (
		backend_context, user_data: rawptr,
		part: u64,
		impulse, position: ^datatypes.Vector3,
	) -> bool,
	can_collide_with:          proc "c" (
		backend_context, user_data: rawptr,
		part, other: u64,
	) -> bool,
	raycast:                   proc "c" (
		backend_context, user_data: rawptr,
		origin, direction: ^datatypes.Vector3,
		output: ^services.Native_Physics_Raycast_Hit,
	) -> bool,
	step_constraint:           services.Native_Physics_Constraint_Callback,
}

sdk_native_register_physics_handle :: proc "c" (opaque: rawptr, object: rawptr) -> u64 {
	context = odin_runtime.default_context()
	return register_handle(cast(^Context)opaque, cast(^classes.Object)object)
}

@(export)
Kinemium_PhysicsSetBackend :: proc "c" (ctx: ^Context, desc: ^SDK_Physics_Backend_Desc) -> bool {
	context = odin_runtime.default_context()
	desc_v1 := cast(^SDK_Physics_Backend_Desc_V1)desc
	if ctx == nil ||
	   !ctx.active ||
	   desc == nil ||
	   desc_v1.size < u32(size_of(SDK_Physics_Backend_Desc_V1)) ||
	   (desc_v1.version != 1 && desc_v1.version != 2) ||
	   desc_v1.step == nil ||
	   desc_v1.get_linear_velocity == nil ||
	   desc_v1.set_linear_velocity == nil ||
	   desc_v1.get_angular_velocity == nil ||
	   desc_v1.set_angular_velocity == nil ||
	   desc_v1.get_mass == nil ||
	   desc_v1.apply_impulse == nil ||
	   desc_v1.apply_angular_impulse == nil ||
	   desc_v1.apply_impulse_at_position == nil ||
	   desc_v1.can_collide_with == nil ||
	   desc_v1.raycast == nil {
		if ctx !=
		   nil {sdk_error(ctx, "invalid physics backend descriptor; version 1 requires every callback")}
		return false
	}
	step_constraint: services.Native_Physics_Constraint_Callback
	if desc_v1.version == 2 {
		desc_v2 := cast(^SDK_Physics_Backend_Desc)desc
		if desc_v1.size < u32(size_of(SDK_Physics_Backend_Desc)) ||
		   desc_v2.step_constraint == nil {
			if ctx !=
			   nil {sdk_error(ctx, "physics backend version 2 requires a complete descriptor and step_constraint callback")}
			return false
		}
		step_constraint = desc_v2.step_constraint
	}
	backend := services.Native_Physics_Backend {
		backend_context           = rawptr(ctx),
		user_data                 = desc_v1.user_data,
		register_handle           = sdk_native_register_physics_handle,
		step                      = desc_v1.step,
		get_linear_velocity       = transmute(services.Native_Physics_Vector_Callback)desc_v1.get_linear_velocity,
		set_linear_velocity       = transmute(services.Native_Physics_Vector_Callback)desc_v1.set_linear_velocity,
		get_angular_velocity      = transmute(services.Native_Physics_Vector_Callback)desc_v1.get_angular_velocity,
		set_angular_velocity      = transmute(services.Native_Physics_Vector_Callback)desc_v1.set_angular_velocity,
		get_mass                  = desc_v1.get_mass,
		apply_impulse             = transmute(services.Native_Physics_Impulse_Callback)desc_v1.apply_impulse,
		apply_angular_impulse     = transmute(services.Native_Physics_Impulse_Callback)desc_v1.apply_angular_impulse,
		apply_impulse_at_position = transmute(services.Native_Physics_Impulse_At_Position_Callback)desc_v1.apply_impulse_at_position,
		can_collide_with          = desc_v1.can_collide_with,
		raycast                   = transmute(services.Native_Physics_Raycast_Callback)desc_v1.raycast,
		step_constraint           = step_constraint,
	}
	owner := services.NativePluginLoader_Active_ID(ctx.services)
	if !services.Native_Physics_Backend_Register(ctx.services, backend, owner) {
		sdk_error(ctx, "another native physics backend is already registered")
		return false
	}
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_PhysicsClearBackend :: proc "c" (ctx: ^Context) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil || !ctx.active {return false}
	cleared := services.Native_Physics_Backend_Clear_Context(ctx.services, rawptr(ctx))
	if cleared {sdk_clear_error(ctx)}
	return cleared
}

@(export)
Kinemium_PhysicsHasBackend :: proc "c" (ctx: ^Context) -> bool {
	context = odin_runtime.default_context()
	return(
		ctx != nil &&
		ctx.active &&
		services.Native_Physics_Backend_Active(ctx.services) &&
		ctx.services.native_physics_backend.backend_context == rawptr(ctx) \
	)
}

@(export)
Kinemium_PhysicsFireTouched :: proc "c" (ctx: ^Context, part_handle, other_handle: u64) -> bool {
	context = odin_runtime.default_context()
	part := resolve_handle(ctx, part_handle)
	other := resolve_handle(ctx, other_handle)
	if part == nil ||
	   other == nil ||
	   !classes.Is_A(part, "BasePart") ||
	   !classes.Is_A(other, "BasePart") ||
	   part == other {
		return false
	}
	part_instance := cast(^classes.Part)part
	other_instance := cast(^classes.Part)other
	if !part_instance.can_touch || !other_instance.can_touch {return false}
	argument := SDK_Value {
		kind     = .Instance,
		instance = other_handle,
	}
	return Kinemium_FireSignal(ctx, part_handle, "Touched", &argument, 1)
}
