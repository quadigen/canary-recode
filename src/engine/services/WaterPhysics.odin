package services

import k "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import jolt "../physics"
import "core:math"
import "core:slice"

Water_Parameters :: proc(model: ^DataModel) -> k.KineFilamentWaterParams {
	params := classes.Water_Render_Params(nil)
	if model == nil || model.registry == nil {return params}
	if terrain := cast(^Terrain)DataModel_Get_Service(model, "Terrain"); terrain != nil {
		params.strength = terrain.water_wave_size
		params.speed = terrain.water_wave_speed * 0.1
	}
	if descriptor := classes.Find_Class(model.registry.classes, "Water"); descriptor != nil {
		for object in descriptor.instances {
			if object == nil || object.destroyed {continue}
			water := cast(^classes.Water)object
			if water.enabled && water.parent != nil {params = classes.Water_Render_Params(water)}
		}
	}
	return params
}

Water_Time :: proc(model: ^DataModel) -> f32 {
	if model == nil {return 0}
	if replication := cast(^ReplicatorService)DataModel_Get_Service(model, "ReplicatorService");
	   replication != nil {
		if replication.mode == .Server {return replication.clock}
		if replication.mode == .Client &&
		   replication.time_offset_measured {return replication.clock + replication.time_offset}
	}
	workspace := cast(^Workspace)DataModel_Get_Service(model, "Workspace")
	return workspace != nil ? f32(workspace.water_time) : 0
}

Water_Height :: proc(params: k.KineFilamentWaterParams, x, z, time: f32) -> f32 {
	elevation, _ := water_wave_sample(params, x, z, time)
	return elevation
}

Water_Ocean_Settings :: proc(params: k.KineFilamentWaterParams) -> datatypes.Ocean_Settings {
	return {
		wind_speed = params.oceanWindSpeed,
		wind_direction = params.oceanWindDirection,
		choppiness = params.oceanChoppiness,
		amplitude = params.strength * params.height / classes.WATER_DEFAULT_HEIGHT,
	}
}


water_wave_sample :: proc(
	params: k.KineFilamentWaterParams,
	x, z, time: f32,
) -> (
	elevation, velocity: f32,
) {
	if params.ocean > 0.5 {
		return datatypes.Ocean_Sample(Water_Ocean_Settings(params), x, z, time * params.speed)
	}
	return datatypes.Water_Wave_Sample(
		x,
		z,
		time,
		params.speed,
		params.strength,
		params.height,
		params.waveScale,
		int(params.octaves),
	)
}

WATER_SPLASH_LIFETIME :: f32(2.5)
WATER_SPLASH_ENTRY_THRESHOLD :: f32(0.08)
WATER_SPLASH_MIN_IMPACT_SPEED :: f32(1.25)
WATER_SPLASH_CAPACITY :: 16

Water_Splash_Event :: struct {
	x, z, y:  f32,
	time:     f32,
	strength: f32,
}

Water_Box :: struct {
	inverse: datatypes.CFrame,
	half:    datatypes.Vector3,
}

Water_Compartment :: struct {
	using box:     Water_Box,
	part:          ^classes.Part,
	frame:         datatypes.CFrame,
	voxels:        []u8,
	mesh_revision: u64,
	fill:          f64,
}

Water_Context :: struct {
	params:       k.KineFilamentWaterParams,
	time:         f32,
	terrain:      ^Terrain,
	parts:        [dynamic]Water_Box,
	compartments: [dynamic]Water_Compartment,
}

Water_Context_Create :: proc(physics: ^Physics) -> Water_Context {
	if workspace := DataModel_Get_Service(physics.data_model, "Workspace");
	   workspace != nil {Physics_Synchronize(physics, workspace)}
	return water_context_from_parts(
		physics.data_model,
		physics.signal_registry,
		physics.scratch_parts_workspace,
		physics.scratch_parts[:],
	)
}

water_context_from_parts :: proc(
	model: ^DataModel,
	registry: ^classes.Registry,
	workspace: ^classes.Object,
	parts: []^classes.Part,
) -> Water_Context {
	result := Water_Context {
		params  = Water_Parameters(model),
		time    = Water_Time(model),
		terrain = cast(^Terrain)DataModel_Get_Service(model, "Terrain"),
	}
	if result.terrain != nil {
		has_liquid := result.terrain.stream != nil && result.terrain.stream.config.gen.sea_level > -TERRAIN_STREAM_HEIGHT_LIMIT
		for _, chunk in result.terrain.chunks {
			if chunk != nil &&
			   chunk.data != nil &&
			   chunk.data.surface > 0 {has_liquid = true; break}
		}
		if !has_liquid {result.terrain = nil}
	}
	for part in parts {
		if part == nil || part.destroyed || part.material != .Water {continue}
		append(
			&result.parts,
			Water_Box{datatypes.CFrame_Inverse(part.cframe), water_half_size(part.size)},
		)
	}
	if len(result.parts) > 0 || result.terrain != nil {
		result.compartments = water_collect_compartments(registry, workspace)
	}
	return result
}

water_half_size :: proc(size: datatypes.Vector3) -> datatypes.Vector3 {
	return {size.x * 0.5, size.y * 0.5, size.z * 0.5}
}

water_collect_compartments :: proc(
	registry: ^classes.Registry,
	workspace: ^classes.Object,
) -> (
	result: [dynamic]Water_Compartment,
) {
	if registry == nil || workspace == nil {return}
	descriptor := classes.Find_Class(registry, "WaterCompartment")
	if descriptor == nil {return}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		compartment := cast(^classes.WaterCompartment)object
		parent := object.parent
		if !compartment.sealed ||
		   parent == nil ||
		   parent.destroyed ||
		   !classes.Is_A_Class(parent, &classes.Part_Class) ||
		   !workspace_contains_physics_object(workspace, parent) {continue}
		part := cast(^classes.Part)parent
		if part.material == .Water {continue}
		frame := datatypes.CFrame_Mul_CFrame(part.cframe, compartment.cframe)
		if !physics_valid_cframe(frame) {continue}
		half := water_half_size(compartment.size)
		if half.x <= 0 || half.y <= 0 || half.z <= 0 {continue}
		if !water_load_compartment_mesh(compartment) {continue}
		append(
			&result,
			Water_Compartment {
				box = {datatypes.CFrame_Inverse(frame), half},
				part = part,
				frame = frame,
				voxels = compartment.mesh_voxels,
				mesh_revision = compartment.mesh_revision,
				fill = compartment.mesh_id == "" ? 1 : compartment.mesh_fill,
			},
		)
	}
	return
}

physics_render_parts :: proc(
	physics: ^Physics,
	workspace: ^Workspace,
	fresh: ^[dynamic]^classes.Part,
) -> []^classes.Part {
	if physics != nil &&
	   physics.scratch_parts_workspace == &workspace.object &&
	   physics.synced_structure_epoch == classes.Hierarchy_Structure_Epoch() {
		return physics.scratch_parts[:]
	}
	physics_collect_parts(&workspace.object, fresh)
	return fresh[:]
}

Water_Prepare_Render :: proc(
	registry: ^Registry,
	workspace: ^Workspace,
	renderer: ^classes.Renderer_Object,
) {
	physics := cast(^Physics)DataModel_Get_Service(registry.data_model, "Physics")
	fresh_parts: [dynamic]^classes.Part
	defer delete(fresh_parts)
	parts := physics_render_parts(physics, workspace, &fresh_parts)
	water := water_context_from_parts(
		registry.data_model,
		registry.classes,
		&workspace.object,
		parts,
	)
	defer Water_Context_Destroy(&water)
	compartments := water.compartments[:]
	camera := workspace.current_camera
	if camera != nil && !camera.destroyed {
		k.Kine_Filament_SetUnderwater(
			renderer.Filament,
			Water_Point_Is_Wet(&water, datatypes.CFrame_Position(camera.CFrame)),
		)
	} else {
		k.Kine_Filament_SetUnderwater(renderer.Filament, false)
	}
	entries: [k.KINE_MAX_RENDER_WATER_COMPARTMENTS]k.KineFilamentWaterCompartment
	count := min(len(compartments), len(entries))
	if len(compartments) > len(entries) && camera != nil && !camera.destroyed {
		Compartment_Distance :: struct {
			index:    int,
			distance: f64,
		}
		distances := make([]Compartment_Distance, len(compartments))
		defer delete(distances)
		eye := datatypes.CFrame_Position(camera.CFrame)
		for compartment, i in compartments {
			local := datatypes.CFrame_Mul_Vector3(compartment.inverse, eye)
			dx := max(abs(local.x) - compartment.half.x, 0)
			dy := max(abs(local.y) - compartment.half.y, 0)
			dz := max(abs(local.z) - compartment.half.z, 0)
			distances[i] = {i, dx * dx + dy * dy + dz * dz}
		}
		slice.sort_by(distances, proc(a, b: Compartment_Distance) -> bool {
			if a.distance == b.distance {return a.index < b.index}
			return a.distance < b.distance
		})
		for i in 0 ..< count {
			entries[i] = water_render_compartment(compartments[distances[i].index])
		}
	} else {
		for i in 0 ..< count {
			entries[i] = water_render_compartment(compartments[i])
		}
	}
	k.Kine_Filament_SetWaterCompartments(renderer.Filament, &entries[0], i32(count))
	k.Kine_Filament_SetWaterTime(renderer.Filament, water.time)
	splashes: [k.KINE_MAX_WATER_SPLASHES]k.KineFilamentWaterSplash
	splash_count := 0
	if physics != nil {
		for i in 0 ..< physics.water_splash_count {
			event := physics.water_splashes[i]
			age := water.time - event.time
			if age < 0 || age >= WATER_SPLASH_LIFETIME {continue}
			splashes[splash_count] = {event.x, event.z, age, event.strength}
			splash_count += 1
		}
	}
	k.Kine_Filament_SetWaterSplashes(renderer.Filament, &splashes[0], i32(splash_count))
	if water.params.ocean > 0.5 {
		settings := Water_Ocean_Settings(water.params)
		state := datatypes.Ocean_Update(settings, water.time * water.params.speed)
		water.params.oceanPatch = state.patch
		texels: [datatypes.OCEAN_N * datatypes.OCEAN_N * 4]u16
		for value, i in state.field {
			for c in 0 ..< 4 {texels[i * 4 + c] = transmute(u16)f16(value[c])}
		}
		k.Kine_Filament_SetOceanField(
			renderer.Filament,
			&texels[0],
			datatypes.OCEAN_N,
			state.revision,
		)
	}
	if water.params.planarReflection > 0.5 {

		eye: datatypes.Vector3
		if camera != nil && !camera.destroyed {eye = datatypes.CFrame_Position(camera.CFrame)}
		best := math.F64_MAX
		found := false
		for part in water.parts {
			local := datatypes.CFrame_Mul_Vector3(part.inverse, eye)
			dx := max(abs(local.x) - part.half.x, 0)
			dz := max(abs(local.z) - part.half.z, 0)
			distance := dx * dx + dz * dz
			if distance < best {
				best = distance
				top := datatypes.CFrame_Mul_Vector3(
					datatypes.CFrame_Inverse(part.inverse),
					{local.x, part.half.y, local.z},
				)
				water.params.planarHeight = f32(top.y)
				found = true
			}
		}
		if !found {water.params.planarReflection = 0}
	}
	k.Kine_Filament_SetWaterParams(renderer.Filament, &water.params)
}

water_render_compartment :: proc(
	compartment: Water_Compartment,
) -> k.KineFilamentWaterCompartment {
	cf, half := compartment.inverse, compartment.half
	return {
		voxels = raw_data(compartment.voxels),
		mesh_revision = compartment.mesh_revision,
		rows = {
			{f32(cf.r00 / half.x), f32(cf.r01 / half.x), f32(cf.r02 / half.x), f32(cf.x / half.x)},
			{f32(cf.r10 / half.y), f32(cf.r11 / half.y), f32(cf.r12 / half.y), f32(cf.y / half.y)},
			{f32(cf.r20 / half.z), f32(cf.r21 / half.z), f32(cf.r22 / half.z), f32(cf.z / half.z)},
		},
	}
}

water_shape_interval :: proc(
	shape: Water_Compartment,
	x, z, bottom, top: f64,
) -> (
	low, high: f64,
	found: bool,
) {
	low, high, found = water_box_interval(shape.inverse, shape.half, x, z)
	low, high = max(low, bottom), min(high, top)
	if !found || high <= low {return 0, 0, false}
	if len(shape.voxels) == 0 {return low, high, true}
	return water_mesh_interval(shape, x, z, low, high)
}

Water_Context_Destroy :: proc(water: ^Water_Context) {
	delete(water.parts)
	delete(water.compartments)
}

water_box_interval :: proc(
	inverse: datatypes.CFrame,
	half: datatypes.Vector3,
	x, z: f64,
) -> (
	bottom, top: f64,
	found: bool,
) {
	origin := datatypes.CFrame_Mul_Vector3(inverse, {x, 0, z})
	low, high := math.inf_f64(-1), math.inf_f64(1)
	o := [?]f64{origin.x, origin.y, origin.z}
	d := [?]f64{inverse.r01, inverse.r11, inverse.r21}
	h := [?]f64{half.x, half.y, half.z}
	for i in 0 ..< 3 {
		if abs(d[i]) < 0.00000001 {
			if abs(o[i]) > h[i] {return}
		} else {
			a, b := (-h[i] - o[i]) / d[i], (h[i] - o[i]) / d[i]
			low = max(low, min(a, b))
			high = min(high, max(a, b))
			if high <= low {return}
		}
	}
	return low, high, true
}

Water_Column :: struct {
	depth:  f64,
	moment: f64,
}

water_column_interval :: proc(bottom, top, base, surface: f64) -> Water_Column {
	low := max(bottom, base)
	high := min(top, surface)
	if high <= low {return {}}
	return {high - low, (high - low) * (low + high) * 0.5}
}

water_column_segment :: proc(
	water: ^Water_Context,
	x, z, bottom, top: f64,
	wave: f32,
) -> Water_Column {
	wet: Water_Column
	for part in water.parts {
		low, high, inside := water_box_interval(part.inverse, part.half, x, z)
		if !inside {continue}
		overlap := water_column_interval(bottom, top, low, high + f64(wave))
		if overlap.depth > wet.depth {wet = overlap}
	}
	if terrain := water.terrain; terrain != nil && (len(terrain.chunks) > 0 || terrain.stream != nil) {
		vs := terrain.voxel_size
		cell_x, cell_z := int(math.floor(x / f64(vs))), int(math.floor(z / f64(vs)))
		amplitude := 0.65 * water.params.strength * water.params.height
		first := int(math.floor((bottom - f64(amplitude) - 0.15) / f64(vs) + 0.5)) - 1
		last := int(math.ceil((top + f64(amplitude) - 0.15) / f64(vs) + 0.5)) + 1
		terrain_wet: Water_Column
		ground := terrain.stream != nil
		for y in first ..= last {
			if ground && f32(y) * vs >= terrain.stream.config.gen.sea_level {continue}
			cell, exists := Terrain_Get_Cell(terrain, cell_x, y, cell_z)
			if !exists || cell.water <= 0 || cell.material == .Glass {continue}
			low := (f32(y) - 0.5) * vs + 0.15
			high := (f32(y) + max(cell.water, cell.occupancy) - 0.5) * vs + 0.15
			above, has_above := Terrain_Get_Cell(terrain, cell_x, y + 1, cell_z)
			if !has_above || (above.water <= 0 && above.occupancy <= 0) {high += wave}
			overlap := water_column_interval(bottom, top, f64(low), f64(high))
			terrain_wet.depth += overlap.depth
			terrain_wet.moment += overlap.moment
		}
		if terrain_wet.depth > wet.depth {wet = terrain_wet}
	}
	return wet
}

water_column :: proc(
	water: ^Water_Context,
	x, z, bottom, top: f64,
	dry: []Water_Compartment,
) -> (
	wet: Water_Column,
	velocity: f32,
) {
	if len(water.parts) == 0 && water.terrain == nil {return}
	params := water.params
	wave, speed := water_wave_sample(params, f32(x), f32(z), water.time)

	for bottom := bottom; bottom < top; {
		next := top
		dry_end := bottom
		for compartment in dry {
			low, high, inside := water_shape_interval(compartment, x, z, bottom, top)
			if !inside {continue}
			if low <= bottom {
				dry_end = max(dry_end, high)
			} else {
				next = min(next, low)
			}
		}
		if dry_end > bottom {
			bottom = dry_end
			continue
		}
		segment := water_column_segment(water, x, z, bottom, next, wave)
		wet.depth += segment.depth
		wet.moment += segment.moment
		bottom = next
	}
	return wet, speed
}

Water_Submersion :: proc(
	water: ^Water_Context,
	position: datatypes.Vector3,
	half_height: f32,
) -> (
	fraction, velocity: f32,
) {
	half := f64(max(half_height, 0.05))
	wet, speed := water_column(
		water,
		position.x,
		position.z,
		position.y - half,
		position.y + half,
		water.compartments[:],
	)
	return f32(clamp(wet.depth / (half * 2), 0, 1)), speed
}

Water_Point_Is_Wet :: proc(water: ^Water_Context, position: datatypes.Vector3) -> bool {
	if !physics_finite_f64(position.x) ||
	   !physics_finite_f64(position.y) ||
	   !physics_finite_f64(position.z) {return false}
	half :: 0.0005
	wet, _ := water_column(
		water,
		position.x,
		position.z,
		position.y - half,
		position.y + half,
		water.compartments[:],
	)
	return wet.depth > half
}

water_displacement :: proc(
	water: ^Water_Context,
	shape: Water_Compartment,
	dry: []Water_Compartment,
) -> (
	fraction: f32,
	center: datatypes.Vector3,
	velocity: f32,
) {
	frame, half := shape.frame, shape.half
	extent_x := abs(frame.r00) * half.x + abs(frame.r01) * half.y + abs(frame.r02) * half.z
	extent_z := abs(frame.r20) * half.x + abs(frame.r21) * half.y + abs(frame.r22) * half.z
	total_depth, wet_depth, speed_sum: f64
	radius := len(shape.voxels) > 0 ? 4 : 1
	spacing := 2.0 / f64(2 * radius + 1)
	for ix in -radius ..= radius {
		for iz in -radius ..= radius {
			x := frame.x + f64(ix) * extent_x * spacing
			z := frame.z + f64(iz) * extent_z * spacing
			bottom, top, found := water_box_interval(shape.inverse, half, x, z)
			if !found {continue}
			for start := bottom; start < top; {
				low, high := start, top
				if len(shape.voxels) > 0 {
					low, high, found = water_mesh_interval(shape, x, z, start, top)
					if !found || high <= start {break}
				}
				total_depth += high - low
				wet, speed := water_column(water, x, z, low, high, dry)
				wet_depth += wet.depth
				center.x += (x - frame.x) * wet.depth
				center.y += wet.moment - frame.y * wet.depth
				center.z += (z - frame.z) * wet.depth
				speed_sum += f64(speed) * wet.depth
				start = high
			}
		}
	}
	if wet_depth <= 0 || total_depth <= 0 {return 0, {}, 0}
	center = {
		frame.x + center.x / wet_depth,
		frame.y + center.y / wet_depth,
		frame.z + center.z / wet_depth,
	}
	return f32(clamp(wet_depth / total_depth, 0, 1)), center, f32(speed_sum / wet_depth)
}


Water_Buoyant_Velocity :: proc(
	current, water_velocity, fraction, gravity, dt: f32,
	buoyancy: f32 = 1.6,
) -> f32 {
	return(
		water_velocity +
		(current - water_velocity) * math.exp(-4 * fraction * dt) +
		gravity * buoyancy * fraction * dt \
	)
}

water_prune_splashes :: proc(physics: ^Physics, time: f32) {
	if physics == nil {return}
	write := 0
	for i in 0 ..< physics.water_splash_count {
		event := physics.water_splashes[i]
		age := time - event.time
		if age >= 0 && age < WATER_SPLASH_LIFETIME {
			physics.water_splashes[write] = event
			write += 1
		}
	}
	physics.water_splash_count = write
}

water_record_splash :: proc(
	physics: ^Physics,
	position: datatypes.Vector3,
	time, impact_speed: f32,
) {
	if physics == nil ||
	   !physics_finite_f32(impact_speed) ||
	   impact_speed < WATER_SPLASH_MIN_IMPACT_SPEED {return}

	water_prune_splashes(physics, time)
	if physics.water_splash_count >= WATER_SPLASH_CAPACITY {
		for i in 1 ..< physics.water_splash_count {
			physics.water_splashes[i - 1] = physics.water_splashes[i]
		}
		physics.water_splash_count -= 1
	}
	strength := clamp(impact_speed / 18.0, 0.2, 1.25)
	physics.water_splashes[physics.water_splash_count] = {
		f32(position.x),
		f32(position.z),
		f32(position.y),
		time,
		strength,
	}
	physics.water_splash_count += 1
}

water_update_character_splash :: proc(
	physics: ^Physics,
	controller: ^classes.CharacterController,
	position: datatypes.Vector3,
	fraction, wave_speed, vertical_speed, horizontal_speed, time: f32,
) {
	if controller == nil || controller.destroyed {return}
	if !controller.water_submersion_initialized {


		controller.water_submersion = fraction
		controller.water_submersion_initialized = true
		return
	}
	previous_fraction := controller.water_submersion
	controller.water_submersion = fraction
	if previous_fraction < WATER_SPLASH_ENTRY_THRESHOLD &&
	   fraction >= WATER_SPLASH_ENTRY_THRESHOLD {
		downward_speed := max(wave_speed - vertical_speed, 0)
		impact_speed := math.sqrt(
			downward_speed * downward_speed + horizontal_speed * horizontal_speed * 0.22,
		)
		water_record_splash(physics, position, time, impact_speed)
	}
}

Water_Splash_Count :: proc(physics: ^Physics) -> int {
	if physics == nil {return 0}
	return physics.water_splash_count
}

Water_Splash_Last :: proc(physics: ^Physics) -> (event: Water_Splash_Event, ok: bool) {
	if physics == nil || physics.water_splash_count <= 0 {return}
	return physics.water_splashes[physics.water_splash_count - 1], true
}

physics_apply_displacement :: proc(
	physics: ^Physics,
	body: ^Physics_Body,
	water: ^Water_Context,
	dt, density: f32,
	shape: Water_Compartment,
	volume: f32,
	dry: []Water_Compartment,
) {
	if body.anchored ||
	   body.assembly_anchored ||
	   body.remote ||
	   body.body_id == k.JPH_BODY_ID_INVALID ||
	   body.motion_properties == nil ||
	   volume <= 0 ||
	   !physics_finite_f32(volume) {
		body.water_submersion = 0
		return
	}
	inverse_mass := k.JPH_MotionProperties_GetInverseMass(body.motion_properties)
	if inverse_mass <= 0 || !physics_finite_f32(inverse_mass) {
		body.water_submersion = 0
		return
	}

	fraction, center, wave_speed := water_displacement(water, shape, dry)
	previous_fraction := body.water_submersion
	body.water_submersion = fraction

	bi := physics.system.body_interface
	velocity: k.JPH_Vec3
	k.JPH_BodyInterface_GetLinearVelocity(bi, body.body_id, &velocity)


	if previous_fraction < WATER_SPLASH_ENTRY_THRESHOLD &&
	   fraction >= WATER_SPLASH_ENTRY_THRESHOLD {


		k.JPH_BodyInterface_ActivateBody(bi, body.body_id)
		downward_speed := max(wave_speed - velocity.y, 0)
		horizontal_speed := math.sqrt(velocity.x * velocity.x + velocity.z * velocity.z)
		impact_speed := math.sqrt(
			downward_speed * downward_speed + horizontal_speed * horizontal_speed * 0.22,
		)
		part := cast(^classes.Part)body.object
		if part != nil {
			water_record_splash(
				physics,
				datatypes.Vector3{part.cframe.x, part.cframe.y, part.cframe.z},
				water.time,
				impact_speed,
			)
		}
	}
	if fraction <= 0 {return}

	displaced_mass := density * volume * fraction
	gravity := physics_part_gravity(physics, cast(^classes.Part)body.object)
	force := k.JPH_Vec3 {
		-f32(gravity.x) * displaced_mass,
		-f32(gravity.y) * displaced_mass,
		-f32(gravity.z) * displaced_mass,
	}
	if !physics_finite_f32(force.x) ||
	   !physics_finite_f32(force.y) ||
	   !physics_finite_f32(force.z) {return}
	point := k.JPH_RVec3{center.x, center.y, center.z}
	k.JPH_BodyInterface_AddForce2(bi, body.body_id, &force, &point)

	drag := displaced_mass * inverse_mass
	velocity.x *= math.exp(-0.8 * drag * dt)
	velocity.y = wave_speed + (velocity.y - wave_speed) * math.exp(-4 * drag * dt)
	velocity.z *= math.exp(-0.8 * drag * dt)
	k.JPH_BodyInterface_SetLinearVelocity(bi, body.body_id, &velocity)
}

Physics_Apply_Water :: proc(physics: ^Physics, dt: f32, aerodynamics: ^Aerodynamics = nil) {
	if dt <= 0 {return}
	water := Water_Context_Create(physics)
	defer Water_Context_Destroy(&water)
	water_prune_splashes(physics, water.time)
	if len(water.parts) == 0 && water.terrain == nil {
		for &body in physics.bodies {body.water_submersion = 0}
		return
	}
	water_density := jolt.Material_Get_Properties(.Water).density
	if aerodynamics != nil {water_density = aerodynamics.water_density}
	if water_density > 0 {
		for &body in physics.bodies {
			part := cast(^classes.Part)body.object
			if part == nil ||
			   part.destroyed ||
			   body.anchored ||
			   body.assembly_anchored ||
			   body.remote ||
			   body.body_id == k.JPH_BODY_ID_INVALID {continue}
			frame := part.cframe
			half := water_half_size(part.size)
			shape := Water_Compartment {
				box   = {datatypes.CFrame_Inverse(frame), half},
				frame = frame,
			}
			physics_apply_displacement(
				physics,
				&body,
				&water,
				dt,
				water_density,
				shape,
				body.volume,
				water.compartments[:],
			)
		}
		for compartment, i in water.compartments {
			body_index := compartment.part.part_index
			if body_index < 0 ||
			   body_index >= len(physics.bodies) ||
			   physics.bodies[body_index].object != &compartment.part.object {continue}
			half := compartment.half
			volume := f32(8 * half.x * half.y * half.z * compartment.fill)

			physics_apply_displacement(
				physics,
				&physics.bodies[body_index],
				&water,
				dt,
				water_density,
				compartment,
				volume,
				water.compartments[:i],
			)
		}
	}

	replication := cast(^ReplicatorService)DataModel_Get_Service(
		physics.data_model,
		"ReplicatorService",
	)
	if replication != nil && replication.mode == .Client {return}
	players := DataModel_Get_Service(physics.data_model, "Players")
	if players == nil {return}
	for object in players.children {
		if object == nil || object.destroyed || !classes.Is_A(object, "Player") {continue}
		player := cast(^Player)object
		if !player.ragdoll || player.character == nil || player.character.destroyed {continue}
		cc := classes.CharacterController_From_Model(player.character)
		if cc == nil {continue}
		collision := cast(^classes.CollisionController)classes.CharacterController_Find(
			cc,
			"CollisionController",
		)
		if collision == nil || !collision.body_created || !collision.ragdoll {continue}
		cf, ok := Physics_Get_Character_Capsule_CFrame(physics, collision)
		if !ok {continue}
		fraction, wave_speed := Water_Submersion(
			&water,
			{cf.x, cf.y, cf.z},
			collision.half_height + collision.radius,
		)
		velocity: k.JPH_Vec3
		k.JPH_BodyInterface_GetLinearVelocity(
			physics.system.body_interface,
			collision.body_id,
			&velocity,
		)
		water_update_character_splash(
			physics,
			cc,
			{cf.x, cf.y, cf.z},
			fraction,
			wave_speed,
			velocity.y,
			math.sqrt(velocity.x * velocity.x + velocity.z * velocity.z),
			water.time,
		)
		if fraction <= 0 {continue}
		velocity.y = Water_Buoyant_Velocity(velocity.y, wave_speed, fraction, physics.gravity, dt)
		k.JPH_BodyInterface_ActivateBody(physics.system.body_interface, collision.body_id)
		k.JPH_BodyInterface_SetLinearVelocity(
			physics.system.body_interface,
			collision.body_id,
			&velocity,
		)
	}
}
