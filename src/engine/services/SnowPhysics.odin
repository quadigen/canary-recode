package services

import k "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import jolt "../physics"
import "core:slice"

SNOW_PUSH_RANGE :: 62.0
SNOW_SHELTER_HEIGHT :: 120.0
SNOW_GROUND_SEARCH :: 8.0
SNOW_MOVE_DISTANCE :: 0.02
SNOW_MOVE_HOLD :: f32(1)

Snow_Mover :: struct {
	part:      ^classes.Part,
	character: bool,
	distance:  f64,
}

Snow_Prepare_Render :: proc(
	registry: ^Registry,
	workspace: ^Workspace,
	renderer: ^classes.Renderer_Object,
) {
	pushers: [k.KINE_MAX_SNOW_PUSHERS]k.KineFilamentSnowPusher
	count := 0
	defer k.Kine_Filament_SetSnowPushers(renderer.Filament, &pushers[0], i32(count))
	physics := cast(^Physics)DataModel_Get_Service(registry.data_model, "Physics")
	lighting := cast(^Lighting)DataModel_Get_Service(registry.data_model, "Lighting")
	camera := workspace.current_camera
	if physics == nil ||
	   lighting == nil ||
	   lighting.snow_depth <= 0 ||
	   camera == nil ||
	   camera.destroyed {return}
	eye := datatypes.CFrame_Position(camera.CFrame)
	now := Water_Time(registry.data_model)
	lighting.snow_frame += 1
	fresh: [dynamic]^classes.Part
	defer delete(fresh)
	movers := make([dynamic]Snow_Mover, context.temp_allocator)
	ignored := make([dynamic]k.JPH_BodyID, context.temp_allocator)
	for part in physics_render_parts(physics, workspace, &fresh) {
		character := snow_character(part)
		if character != nil {
			if classes.CharacterModel_Root(character) != part {continue}
		} else if !snow_part_moving(part, eye, lighting.snow_frame, now) {continue}
		offset := datatypes.Vec3_Subtract(datatypes.CFrame_Position(part.cframe), eye)
		if max(abs(offset.x), abs(offset.z)) > SNOW_PUSH_RANGE {continue}
		append(
			&movers,
			Snow_Mover{part, character != nil, offset.x * offset.x + offset.z * offset.z},
		)
	}
	if len(movers) == 0 {return}
	for body in physics.bodies {
		part := cast(^classes.Part)body.object
		if part.snow_moving || part.transparency >= 1 || snow_character(part) != nil {
			append(&ignored, body.body_id)
		}
	}
	for body_id in physics.character_bodies {append(&ignored, body_id)}
	slice.sort_by(movers[:], proc(a, b: Snow_Mover) -> bool {
		if a.character != b.character {return a.character}
		return a.distance < b.distance
	})
	for mover in movers {
		if count == len(pushers) {break}
		pushers[count] = snow_pusher(physics, mover, ignored[:], lighting.snow_depth) or_continue
		count += 1
	}
}

snow_character :: proc(part: ^classes.Part) -> ^classes.CharacterModel {
	for parent := part.object.parent; parent != nil; parent = parent.parent {
		if !classes.Is_A_Class(parent, &classes.CharacterModel_Class) {continue}
		model := cast(^classes.CharacterModel)parent
		if classes.CharacterController_From_Model(model) != nil {return model}
	}
	return nil
}

snow_part_moving :: proc(
	part: ^classes.Part,
	eye: datatypes.Vector3,
	frame: u64,
	now: f32,
) -> bool {
	was_moving := part.snow_moving
	offset := datatypes.Vec3_Subtract(datatypes.CFrame_Position(part.cframe), eye)
	reach := SNOW_PUSH_RANGE + max(part.size.x, part.size.y, part.size.z)
	if part.transparency >= 1 || max(abs(offset.x), abs(offset.z)) > reach {
		part.snow_moving = false
	} else if part.snow_frame == 0 || part.snow_frame + 1 != frame {
		part.snow_moving = false
		part.snow_cframe = part.cframe
		part.snow_frame = frame
	} else {
		part.snow_frame = frame
		if snow_frame_changed(part) {
			part.snow_cframe = part.cframe
			part.snow_moved_at = now
			part.snow_moving = true
		} else if abs(now - part.snow_moved_at) > SNOW_MOVE_HOLD {
			part.snow_moving = false
		}
	}
	if part.snow_moving != was_moving {classes.Render_Static_Part_Changed(part)}
	return part.snow_moving
}

snow_frame_changed :: proc(part: ^classes.Part) -> bool {
	a, b := part.cframe, part.snow_cframe
	if a == b {return false}
	reach := max(part.size.x, part.size.y, part.size.z) / 2
	turned := max(
		abs(a.r00 - b.r00),
		abs(a.r01 - b.r01),
		abs(a.r02 - b.r02),
		abs(a.r10 - b.r10),
		abs(a.r11 - b.r11),
		abs(a.r12 - b.r12),
		abs(a.r20 - b.r20),
		abs(a.r21 - b.r21),
		abs(a.r22 - b.r22),
	)
	return(
		max(abs(a.x - b.x), abs(a.y - b.y), abs(a.z - b.z), turned * reach) >
		SNOW_MOVE_DISTANCE \
	)
}

snow_pusher :: proc(
	physics: ^Physics,
	mover: Snow_Mover,
	ignored: []k.JPH_BodyID,
	depth: f32,
) -> (
	pusher: k.KineFilamentSnowPusher,
	exposed: bool,
) {
	part := mover.part
	frame := part.cframe
	half := datatypes.Vector3{part.size.x / 2, part.size.y / 2, part.size.z / 2}
	pusher.id = u64(uintptr(part))
	pusher.position = {frame.x, frame.y, frame.z}
	if mover.character {
		radius := f32(max(half.x, half.z))
		pusher.axes = {{0, f32(half.y), 0}, {radius, 0, 0}, {0, 0, radius}}
		pusher.shape = k.KINE_SNOW_PUSHER_CYLINDER
	} else {
		pusher.axes = {
			{f32(frame.r00 * half.x), f32(frame.r10 * half.x), f32(frame.r20 * half.x)},
			{f32(frame.r01 * half.y), f32(frame.r11 * half.y), f32(frame.r21 * half.y)},
			{f32(frame.r02 * half.z), f32(frame.r12 * half.z), f32(frame.r22 * half.z)},
		}
		#partial switch part.shape {
		case .Ball:
			pusher.shape = k.KINE_SNOW_PUSHER_BALL
		case .Cylinder:
			pusher.shape = k.KINE_SNOW_PUSHER_CYLINDER
		}
	}
	height := abs(pusher.axes[0].y) + abs(pusher.axes[1].y) + abs(pusher.axes[2].y)
	origin := k.JPH_RVec3{frame.x, frame.y, frame.z}
	reach := height + depth + SNOW_GROUND_SEARCH
	ground := jolt.System_Cast_Ray(
		&physics.system,
		origin,
		{0, -reach, 0},
		ignored,
		.Exclude,
	) or_return
	if _, sheltered := jolt.System_Cast_Ray(
		&physics.system,
		origin,
		{0, SNOW_SHELTER_HEIGHT, 0},
		ignored,
		.Exclude,
	); sheltered {return}
	pusher.ground = reach * ground.fraction
	return pusher, true
}
