package native_api

import classes "../classes"
import services "../services"
import odin_runtime "base:runtime"
import "core:math"
import box2d "vendor:box2d"

SDK_Physics2D_Pixels_Per_Meter :: classes.Query2D_PIXELS_PER_METER
SDK_Physics2D_Max_Speed :: f32(1_000_000)
SDK_Physics2D_Max_Angular_Speed :: f32(100_000)
SDK_Physics2D_Max_Impulse :: f32(1.0e8)

sdk_physics2d_workspace :: proc(ctx: ^Context) -> ^services.Workspace2D {
	if ctx == nil || !ctx.active || ctx.services == nil || ctx.services.data_model == nil {
		return nil
	}
	object := services.DataModel_Get_Service(ctx.services.data_model, "Workspace2D")
	if object == nil {return nil}
	return cast(^services.Workspace2D)object
}

sdk_physics2d_part :: proc(ctx: ^Context, handle: u64) -> ^classes.Part2D {
	object := resolve_handle(ctx, handle)
	if object == nil || !classes.Is_A(object, "Part2D") {return nil}
	return cast(^classes.Part2D)object
}

sdk_physics2d_trigger :: proc(ctx: ^Context, handle: u64) -> ^classes.Trigger2D {
	object := resolve_handle(ctx, handle)
	if object == nil || !classes.Is_A(object, "Trigger2D") {return nil}
	return cast(^classes.Trigger2D)object
}

sdk_physics2d_finite :: proc(value: f64) -> bool {
	return !math.is_nan(value) && !math.is_inf(value)
}

sdk_physics2d_valid_vector :: proc(
	value: SDK_Vector2,
	maximum: f32 = SDK_Physics2D_Max_Speed,
) -> bool {
	return(
		sdk_physics2d_finite(value.x) &&
		sdk_physics2d_finite(value.y) &&
		abs(value.x) <= f64(maximum) &&
		abs(value.y) <= f64(maximum) \
	)
}

@(export)
Kinemium_Physics2DGetGravity :: proc "c" (ctx: ^Context, output: ^SDK_Vector2) -> bool {
	context = odin_runtime.default_context()
	ws := sdk_physics2d_workspace(ctx)
	if ws == nil || output == nil {return false}
	output^ = {f64(ws.gravity[0]), f64(ws.gravity[1])}
	return true
}

@(export)
Kinemium_Physics2DSetGravity :: proc "c" (ctx: ^Context, gravity: SDK_Vector2) -> bool {
	context = odin_runtime.default_context()
	ws := sdk_physics2d_workspace(ctx)
	if ws == nil || !sdk_physics2d_valid_vector(gravity, f32(100_000)) {return false}
	ws.gravity = {f32(gravity.x), f32(gravity.y)}
	if box2d.World_IsValid(ws.world) {
		box2d.World_SetGravity(ws.world, ws.gravity / SDK_Physics2D_Pixels_Per_Meter)
	}
	return true
}

@(export)
Kinemium_Physics2DGetLinearVelocity :: proc "c" (
	ctx: ^Context,
	handle: u64,
	output: ^SDK_Vector2,
) -> bool {
	context = odin_runtime.default_context()
	part := sdk_physics2d_part(ctx, handle)
	ws := sdk_physics2d_workspace(ctx)
	if part == nil || ws == nil || output == nil {return false}
	velocity := part.velocity
	if body, found := ws.body_map[part]; found && box2d.Body_IsValid(body.id) {
		velocity = box2d.Body_GetLinearVelocity(body.id) * SDK_Physics2D_Pixels_Per_Meter
	}
	output^ = {f64(velocity[0]), f64(velocity[1])}
	return true
}

@(export)
Kinemium_Physics2DSetLinearVelocity :: proc "c" (
	ctx: ^Context,
	handle: u64,
	velocity: SDK_Vector2,
) -> bool {
	context = odin_runtime.default_context()
	part := sdk_physics2d_part(ctx, handle)
	if part == nil || !sdk_physics2d_valid_vector(velocity) {return false}
	part.velocity = {f32(velocity.x), f32(velocity.y)}
	part.velocity_dirty = true
	return true
}

@(export)
Kinemium_Physics2DGetAngularVelocity :: proc "c" (
	ctx: ^Context,
	handle: u64,
	output: ^f64,
) -> bool {
	context = odin_runtime.default_context()
	part := sdk_physics2d_part(ctx, handle)
	ws := sdk_physics2d_workspace(ctx)
	if part == nil || ws == nil || output == nil {return false}
	value := part.angular_velocity
	if body, found := ws.body_map[part]; found && box2d.Body_IsValid(body.id) {
		value = box2d.Body_GetAngularVelocity(body.id) * (180 / math.PI)
	}
	output^ = f64(value)
	return true
}

@(export)
Kinemium_Physics2DSetAngularVelocity :: proc "c" (
	ctx: ^Context,
	handle: u64,
	velocity: f64,
) -> bool {
	context = odin_runtime.default_context()
	part := sdk_physics2d_part(ctx, handle)
	if part == nil ||
	   !sdk_physics2d_finite(velocity) ||
	   abs(velocity) > f64(SDK_Physics2D_Max_Angular_Speed) {
		return false
	}
	part.angular_velocity = f32(velocity)
	part.angular_dirty = true
	return true
}

@(export)
Kinemium_Physics2DApplyImpulse :: proc "c" (
	ctx: ^Context,
	handle: u64,
	impulse: SDK_Vector2,
) -> bool {
	context = odin_runtime.default_context()
	part := sdk_physics2d_part(ctx, handle)
	if part == nil ||
	   !sdk_physics2d_valid_vector(impulse, SDK_Physics2D_Max_Impulse) {return false}
	if part.anchored {return true}
	total := part.pending_impulse + [2]f32{f32(impulse.x), f32(impulse.y)}
	if !sdk_physics2d_valid_vector(
		SDK_Vector2{f64(total[0]), f64(total[1])},
		SDK_Physics2D_Max_Impulse,
	) {
		return false
	}
	part.pending_impulse = total
	return true
}

@(export)
Kinemium_Physics2DApplyAngularImpulse :: proc "c" (
	ctx: ^Context,
	handle: u64,
	impulse: f64,
) -> bool {
	context = odin_runtime.default_context()
	part := sdk_physics2d_part(ctx, handle)
	if part == nil ||
	   !sdk_physics2d_finite(impulse) ||
	   abs(impulse) > f64(SDK_Physics2D_Max_Impulse) {
		return false
	}
	if part.anchored {return true}
	total := part.pending_angular_impulse + f32(impulse)
	if !sdk_physics2d_finite(f64(total)) || abs(total) > SDK_Physics2D_Max_Impulse {return false}
	part.pending_angular_impulse = total
	return true
}

@(export)
Kinemium_Physics2DGetTransform :: proc "c" (
	ctx: ^Context,
	handle: u64,
	output: ^SDK_Physics2DTransform,
) -> bool {
	context = odin_runtime.default_context()
	part := sdk_physics2d_part(ctx, handle)
	if part == nil || output == nil {return false}
	center, size, angle := classes.Part2D_Get_Transform(part)
	output^ = SDK_Physics2DTransform {
		position         = {f64(center[0]), f64(center[1])},
		size             = {f64(size[0]), f64(size[1])},
		rotation_degrees = f64(angle),
	}
	return true
}

@(export)
Kinemium_Physics2DSetTransform :: proc "c" (
	ctx: ^Context,
	handle: u64,
	transform: SDK_Physics2DTransform,
) -> bool {
	context = odin_runtime.default_context()
	part := sdk_physics2d_part(ctx, handle)
	if part == nil ||
	   !sdk_physics2d_valid_vector(transform.position, 10_000_000) ||
	   !sdk_physics2d_valid_vector(transform.size, 100_000) ||
	   min(transform.size.x, transform.size.y) < 0.1 ||
	   !sdk_physics2d_finite(transform.rotation_degrees) ||
	   abs(transform.rotation_degrees) > 1_000_000 {
		return false
	}
	size := SDK_UDim2 {
		x_scale  = 0,
		x_offset = transform.size.x,
		y_scale  = 0,
		y_offset = transform.size.y,
	}
	if !sdk_property_set(ctx, &part.object, "Size", .UDim2, udim2 = size) {return false}
	classes.Part2D_Set_Transform(
		part,
		{f32(transform.position.x), f32(transform.position.y)},
		f32(transform.rotation_degrees),
	)
	return true
}

@(export)
Kinemium_Physics2DRaycast :: proc "c" (
	ctx: ^Context,
	origin, direction: SDK_Vector2,
	output: ^SDK_Raycast_Hit_2D,
) -> bool {
	context = odin_runtime.default_context()
	ws := sdk_physics2d_workspace(ctx)
	if ws == nil ||
	   output == nil ||
	   !sdk_physics2d_valid_vector(origin, 10_000_000) ||
	   !sdk_physics2d_valid_vector(direction) ||
	   (direction.x == 0 && direction.y == 0) ||
	   !box2d.World_IsValid(ws.world) {
		return false
	}
	hit := box2d.World_CastRayClosest(
		ws.world,
		[2]f32{f32(origin.x), f32(origin.y)} / SDK_Physics2D_Pixels_Per_Meter,
		[2]f32{f32(direction.x), f32(direction.y)} / SDK_Physics2D_Pixels_Per_Meter,
		classes.Physics2D_Query_Filter(),
	)
	if !hit.hit {return false}
	part := cast(^classes.Part2D)box2d.Shape_GetUserData(hit.shapeId)
	if part == nil || part.destroyed {return false}
	length := math.sqrt(direction.x * direction.x + direction.y * direction.y)
	output^ = SDK_Raycast_Hit_2D {
		instance = register_handle(ctx, &part.object),
		position = {
			f64(hit.point[0] * SDK_Physics2D_Pixels_Per_Meter),
			f64(hit.point[1] * SDK_Physics2D_Pixels_Per_Meter),
		},
		normal   = {f64(hit.normal[0]), f64(hit.normal[1])},
		distance = length * f64(hit.fraction),
	}
	return true
}

@(export)
Kinemium_Physics2DGetTouchingPartCount :: proc "c" (ctx: ^Context, trigger_handle: u64) -> u64 {
	context = odin_runtime.default_context()
	trigger := sdk_physics2d_trigger(ctx, trigger_handle)
	if trigger == nil {return 0}
	results: classes.Trigger2D_Overlap_Context
	defer delete(results.results)
	classes.Trigger2D_Query(trigger, &results)
	return u64(len(results.results))
}

@(export)
Kinemium_Physics2DGetTouchingPartAt :: proc "c" (
	ctx: ^Context,
	trigger_handle: u64,
	index: u64,
) -> u64 {
	context = odin_runtime.default_context()
	trigger := sdk_physics2d_trigger(ctx, trigger_handle)
	if trigger == nil {return 0}
	results: classes.Trigger2D_Overlap_Context
	defer delete(results.results)
	classes.Trigger2D_Query(trigger, &results)
	if index >= u64(len(results.results)) {return 0}
	part := results.results[int(index)]
	if part == nil || part.destroyed {return 0}
	return register_handle(ctx, &part.object)
}

@(export)
Kinemium_Physics2DConnectTouched :: proc "c" (
	ctx: ^Context,
	trigger_handle: u64,
	callback: Signal_Callback,
	user_data: rawptr,
	once: bool,
) -> u64 {
	context = odin_runtime.default_context()
	if sdk_physics2d_trigger(ctx, trigger_handle) == nil || callback == nil {return 0}
	return Kinemium_ConnectSignal(ctx, trigger_handle, "Touched", callback, user_data, once)
}

@(export)
Kinemium_Physics2DConnectTouchEnded :: proc "c" (
	ctx: ^Context,
	trigger_handle: u64,
	callback: Signal_Callback,
	user_data: rawptr,
	once: bool,
) -> u64 {
	context = odin_runtime.default_context()
	if sdk_physics2d_trigger(ctx, trigger_handle) == nil || callback == nil {return 0}
	return Kinemium_ConnectSignal(ctx, trigger_handle, "TouchEnded", callback, user_data, once)
}
