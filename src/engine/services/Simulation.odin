package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import "core:time"

// Movement and physics advance in steps of this many seconds, whatever the
// frame rate, so the same game gives the same result on every machine.
//
// Frames rarely line up with steps. Each frame therefore shows moving things
// part of the way between the two latest steps, which keeps them smooth at any
// frame rate and puts them at most one step behind the simulation. The shown
// poses are in place from just before RenderStepped until the next frame
// begins. Simulation, Stepped and Heartbeat always see the exact poses.
SIMULATION_STEP :: 1.0 / 60.0

// A frame stops catching up after spending this long on steps, so a scene that
// is too heavy for the machine slows down instead of freezing.
SIMULATION_CATCH_UP_LIMIT :: 50 * time.Millisecond

// While shown poses are in place, a script that moves a part less than this far
// is nudging it, and the movement is added to the exact pose. Anything further
// is a teleport, and the part goes exactly where the script put it.
SIMULATION_NUDGE_DISTANCE :: 1.0

Simulation :: struct {
	leftover:   f64,
	step:       u64,
	stepping:   bool,
	applied:    bool,
	motions:    [dynamic]Simulation_Motion,
	characters: [dynamic]Simulation_Character,
	shown:      [dynamic]Simulation_Shown,
}

// Where a part was before and after the latest step.
Simulation_Motion :: struct {
	part:              ^classes.Part,
	previous, current: datatypes.CFrame,
	step:              u64,
	character:         int, // index into characters, -1 for a loose part
	watched:           bool,
}

Simulation_Character :: struct {
	root:                            ^classes.Part,
	ground:                          kineffi.JPH_BodyID,
	ground_previous, ground_current: datatypes.CFrame,
	ground_shown:                    datatypes.CFrame,
	riding:                          bool,
	// Takes a part on joints from the shown pose to the exact one, or back.
	carry:                           datatypes.CFrame,
}

Simulation_Shown :: struct {
	part:         ^classes.Part,
	exact, shown: datatypes.CFrame,
	character:    int,
}

simulation_of :: proc(data_model: ^DataModel) -> ^Simulation {
	if data_model == nil || data_model.registry == nil {return nil}
	return &data_model.registry.simulation
}

simulation_destroy :: proc(sim: ^Simulation) {
	delete(sim.motions)
	delete(sim.characters)
	delete(sim.shown)
	sim^ = {}
}

// Drops every reference to a part that is being destroyed.
simulation_forget_part :: proc(sim: ^Simulation, part: ^classes.Part) {
	if part.motion_slot > 0 {
		simulation_remove_motion(sim, int(part.motion_slot) - 1)
	}
	if part.shown_slot > 0 {
		sim.shown[part.shown_slot - 1].part = nil
		part.shown_slot = 0
	}
	for &character in sim.characters {
		if character.root == part {character.root = nil}
	}
}

simulation_remove_motion :: proc(sim: ^Simulation, index: int) {
	if part := sim.motions[index].part; part != nil {part.motion_slot = 0}
	unordered_remove(&sim.motions, index)
	if index < len(sim.motions) && sim.motions[index].part != nil {
		sim.motions[index].part.motion_slot = i32(index + 1)
	}
}

simulation_motion :: proc(sim: ^Simulation, part: ^classes.Part) -> ^Simulation_Motion {
	if part.motion_slot == 0 {
		append(&sim.motions, Simulation_Motion{part = part})
		part.motion_slot = i32(len(sim.motions))
	}
	return &sim.motions[part.motion_slot - 1]
}

// Called by physics for each body it moved during a step.
simulation_record :: proc(sim: ^Simulation, part: ^classes.Part, previous: datatypes.CFrame) {
	if sim == nil || !sim.stepping || part.cframe == previous {return}
	motion := simulation_motion(sim, part)
	if motion.watched && motion.step == sim.step {return}
	motion^ = {
		part      = part,
		previous  = previous,
		current   = part.cframe,
		step      = sim.step,
		character = -1,
	}
}

// Notes a part's pose now and compares it when the step ends, for parts that
// something other than the physics bodies moves.
simulation_watch :: proc(sim: ^Simulation, part: ^classes.Part, character := -1) {
	if sim == nil || !sim.stepping {return}
	motion := simulation_motion(sim, part)
	motion^ = {
		part      = part,
		previous  = part.cframe,
		current   = part.cframe,
		step      = sim.step,
		character = character,
		watched   = true,
	}
}

simulation_watch_descendants :: proc(
	sim: ^Simulation,
	object: ^classes.Object,
	character: int,
	loose_only := false,
) {
	for child in object.children {
		if child == nil ||
		   child.destroyed ||
		   classes.Is_A_Class(child, &classes.ViewportFrame_Class) {continue}
		if classes.Is_A_Class(child, &classes.Part_Class) {
			part := cast(^classes.Part)child
			if !(loose_only && part.anchored) &&
			   !(part.motion_slot > 0 && sim.motions[part.motion_slot - 1].step == sim.step) {
				simulation_watch(sim, part, character)
			}
		}
		if len(child.children) != 0 {
			simulation_watch_descendants(sim, child, character, loose_only)
		}
	}
}

simulation_watch_characters :: proc(registry: ^Registry) {
	sim := &registry.simulation
	clear(&sim.characters)
	entry := Find_Service(registry, "Players")
	if entry == nil || entry.object == nil || registry.data_model == nil {return}
	players := cast(^Players)entry.object
	replicator_entry := Find_Service(registry, "ReplicatorService")
	replicator: ^ReplicatorService
	if replicator_entry != nil {replicator = cast(^ReplicatorService)replicator_entry.object}
	for child in players.children {
		if child == nil || child.destroyed || !classes.Is_A(child, "Player") {continue}
		player := cast(^Player)child
		if player.character == nil || player.character.destroyed {continue}
		// Other machines move these; their poses arrive already smoothed.
		if replicator != nil && !player.ragdoll {
			if replicator.mode == .Client && player != players.local_player {continue}
			if character_client_authoritative(replicator, player.character) {continue}
		}
		root := classes.CharacterModel_Root(player.character)
		if root == nil || root.destroyed {continue}
		character := Simulation_Character {
			root   = root,
			ground = kineffi.JPH_BODY_ID_INVALID,
		}
		controller := classes.CharacterController_From_Model(player.character)
		if character_riding(controller) {
			character.ground = controller.ride.body
			character.ground_previous = controller.ride.frame
		}
		index := len(sim.characters)
		append(&sim.characters, character)
		simulation_watch(sim, root, index)
		simulation_watch_descendants(sim, &player.character.object, index)
	}
}

simulation_finish_watching :: proc(sim: ^Simulation) {
	for &character in sim.characters {
		if character.root == nil || character.ground == kineffi.JPH_BODY_ID_INVALID {continue}
		model := character.root.parent
		if model == nil || !classes.Is_A(model, "CharacterModel") {continue}
		controller := classes.CharacterController_From_Model(cast(^classes.CharacterModel)model)
		character.riding = controller != nil && controller.ride.body == character.ground
		if character.riding {character.ground_current = controller.ride.frame}
	}
	for &motion in sim.motions {
		if !motion.watched || motion.step != sim.step || motion.part == nil {continue}
		motion.current = motion.part.cframe
		// Drop it at the next blend. A character's root stays, because its
		// other parts are placed from it.
		if motion.current == motion.previous &&
		   (motion.character < 0 || sim.characters[motion.character].root != motion.part) {
			motion.step = 0
		}
	}
}

// Runs as many whole steps as the elapsed time covers and keeps the rest.
Simulation_Advance :: proc(registry: ^Registry, delta_time: f32, is_2d: bool) {
	sim := &registry.simulation
	workspace_entry := Find_Service(registry, "Workspace")
	workspace: ^Workspace
	if workspace_entry != nil {workspace = cast(^Workspace)workspace_entry.object}

	if !is_2d && Native_Physics_Backend_Active(registry) {_ = Ensure_Service(registry, "Physics")}
	limit := f64(0.1)
	if entry := Find_Service(registry, "Physics"); entry != nil && entry.object != nil {
		if clamp_time := (cast(^Physics)entry.object).step_clamp; clamp_time > 0 {
			limit = f64(clamp_time)
		}
	}
	elapsed := f64(delta_time)
	if !(elapsed > 0) {return}
	game_time, water_time: f64
	if workspace != nil {
		game_time, water_time = workspace.distributed_game_time, workspace.water_time
	}

	sim.leftover += min(elapsed, limit)
	// The tolerance absorbs rounding when the frame rate divides evenly.
	count := int((sim.leftover + 1e-6) / SIMULATION_STEP)
	sim.leftover = max(sim.leftover - f64(count) * SIMULATION_STEP, 0)
	started := time.tick_now()
	for i in 0 ..< count {
		if i > 0 && time.tick_since(started) > SIMULATION_CATCH_UP_LIMIT {break}
		if workspace != nil {
			// Waves and gusts must be the ones at the time of the step.
			behind := sim.leftover + f64(count - 1 - i) * SIMULATION_STEP
			workspace.water_time = water_time - behind
			workspace.distributed_game_time = game_time + elapsed - behind - SIMULATION_STEP
		}
		simulation_step(registry, workspace, is_2d)
	}

	if workspace == nil {return}
	workspace.water_time = water_time
	workspace.distributed_game_time = game_time
	// Game time follows the frames, not the steps, so clocks stay smooth.
	if Workspace_Simulates(workspace) && !is_2d {
		if entry := Find_Service(registry, "Physics"); entry != nil && entry.object != nil {
			if (cast(^Physics)entry.object).initialized ||
			   Native_Physics_Backend_Active(registry) {
				workspace.distributed_game_time = game_time + elapsed
			}
		}
	}
}

simulation_step :: proc(registry: ^Registry, workspace: ^Workspace, is_2d: bool) {
	sim := &registry.simulation
	STEP :: f32(SIMULATION_STEP)
	sim.step += 1
	sim.stepping = true
	defer sim.stepping = false

	simulation_watch_characters(registry)
	if entry := Find_Service(registry, "CharacterService"); entry != nil && entry.object != nil {
		CharacterService_Advance(cast(^CharacterService)entry.object, STEP)
	}
	if !is_2d {
		if joints_need_placing(registry, workspace) {Motor6D_Step(registry, STEP)}
		if Workspace_Simulates(workspace) {
			Motor6D_Step(registry, STEP)
			if Native_Physics_Backend_Active(registry) {
				simulation_watch_descendants(sim, &workspace.object, -1, loose_only = true)
			}
		}
		if entry := Find_Service(registry, "Physics"); entry != nil && entry.object != nil {
			Physics_Step(cast(^Physics)entry.object, STEP)
			Character_Rides_Step(registry, STEP)
		}
	}
	simulation_finish_watching(sim)
}

simulation_same_rotation :: proc(a, b: datatypes.CFrame) -> bool {
	return(
		a.r00 == b.r00 &&
		a.r01 == b.r01 &&
		a.r02 == b.r02 &&
		a.r10 == b.r10 &&
		a.r11 == b.r11 &&
		a.r12 == b.r12 &&
		a.r20 == b.r20 &&
		a.r21 == b.r21 &&
		a.r22 == b.r22 \
	)
}

simulation_with_position :: proc(
	rotation: datatypes.CFrame,
	position: datatypes.Vector3,
) -> datatypes.CFrame {
	result := rotation
	result.x, result.y, result.z = position.x, position.y, position.z
	return result
}

simulation_lerp :: proc(a, b: datatypes.CFrame, alpha: f64) -> datatypes.CFrame {
	if simulation_same_rotation(a, b) {
		return simulation_with_position(
			b,
			datatypes.Vec3_Add(
				datatypes.CFrame_Position(a),
				datatypes.Vec3_Multiply(
					datatypes.Vec3_Subtract(
						datatypes.CFrame_Position(b),
						datatypes.CFrame_Position(a),
					),
					alpha,
				),
			),
		)
	}
	return datatypes.CFrame_Lerp(a, b, alpha)
}

// A script moved the part since the step. Keep the motion going from there, or
// restart it when the part was teleported.
simulation_adopt :: proc(motion: ^Simulation_Motion, frame: datatypes.CFrame) -> (teleported: bool) {
	if frame == motion.current {return false}
	moved := datatypes.Vec3_Subtract(
		datatypes.CFrame_Position(frame),
		datatypes.CFrame_Position(motion.current),
	)
	// Character parts are anchored too, but the character still moves them.
	teleported =
		(motion.part.anchored && motion.character < 0) ||
		datatypes.Vec3_Magnitude(moved) >= SIMULATION_NUDGE_DISTANCE
	if teleported {
		motion.previous = frame
	} else {
		rotation :=
			simulation_same_rotation(frame, motion.current) ? motion.previous : frame
		motion.previous = simulation_with_position(
			rotation,
			datatypes.Vec3_Add(datatypes.CFrame_Position(motion.previous), moved),
		)
	}
	motion.current = frame
	return
}

simulation_show :: proc(
	sim: ^Simulation,
	part: ^classes.Part,
	frame: datatypes.CFrame,
	character: int,
) {
	append(
		&sim.shown,
		Simulation_Shown{part = part, exact = part.cframe, shown = frame, character = character},
	)
	part.shown_slot = i32(len(sim.shown))
}

// Works out what this frame shows, then puts it in place when there is a screen.
Simulation_Show :: proc(registry: ^Registry) {
	sim := &registry.simulation
	Simulation_Restore(registry)
	for shown in sim.shown {if shown.part != nil {shown.part.shown_slot = 0}}
	clear(&sim.shown)

	for i := 0; i < len(sim.motions); {
		motion := sim.motions[i]
		if motion.step == sim.step && motion.part != nil && !motion.part.destroyed {
			i += 1
		} else {
			simulation_remove_motion(sim, i)
		}
	}

	displayed := registry.classes.renderer != nil
	if !displayed {
		entry := Find_Service(registry, "ReplicatorService")
		if entry == nil ||
		   entry.object == nil ||
		   (cast(^ReplicatorService)entry.object).mode == .Stopped {return}
	}
	alpha := clamp(sim.leftover / SIMULATION_STEP, 0, 1)

	// Loose parts first, because characters can be standing on them.
	for &motion in sim.motions {
		if motion.character >= 0 {continue}
		_ = simulation_adopt(&motion, motion.part.cframe)
		simulation_show(
			sim,
			motion.part,
			simulation_lerp(motion.previous, motion.current, alpha),
			-1,
		)
	}
	if len(sim.characters) > 0 {simulation_show_characters(registry, alpha)}
	simulation_show_deformables(registry, displayed, alpha)

	if !displayed || len(sim.shown) == 0 {return}
	sim.applied = true
	for shown in sim.shown {simulation_set_frame(shown.part, shown.shown)}
	classes.Render_3D_Mark_Dirty()
}

simulation_show_characters :: proc(registry: ^Registry, alpha: f64) {
	sim := &registry.simulation
	physics: ^Physics
	if entry := Find_Service(registry, "Physics"); entry != nil {
		physics = cast(^Physics)entry.object
	}
	for &character in sim.characters {
		if character.root == nil || character.root.motion_slot == 0 {continue}
		motion := &sim.motions[character.root.motion_slot - 1]
		if motion.character < 0 {continue}
		if simulation_adopt(motion, character.root.cframe) {character.riding = false}
		if character.riding {
			ground := physics_part_for_body(physics, character.ground)
			if ground == nil || ground.destroyed || !physics_valid_cframe(ground.cframe) {
				character.riding = false
			} else {
				character.ground_shown = simulation_shown_frame(sim, ground)
			}
		}
		shown := simulation_character_frame(character, motion^, alpha)
		character.carry = datatypes.CFrame_Mul_CFrame(
			shown,
			datatypes.CFrame_Inverse(character.root.cframe),
		)
		simulation_show(sim, character.root, shown, motion.character)
	}
	for &motion in sim.motions {
		if motion.character < 0 || motion.part.shown_slot > 0 {continue}
		character := sim.characters[motion.character]
		if character.root == nil || character.root.shown_slot == 0 {continue}
		if motion.part.joint_driven {
			simulation_show(
				sim,
				motion.part,
				datatypes.CFrame_Mul_CFrame(character.carry, motion.part.cframe),
				motion.character,
			)
			continue
		}
		_ = simulation_adopt(&motion, motion.part.cframe)
		simulation_show(
			sim,
			motion.part,
			simulation_character_frame(character, motion, alpha),
			motion.character,
		)
	}
}

// On moving ground the blend happens relative to that ground, so a character
// stays put on a platform or vehicle however either of them is moved.
simulation_character_frame :: proc(
	character: Simulation_Character,
	motion: Simulation_Motion,
	alpha: f64,
) -> datatypes.CFrame {
	if !character.riding ||
	   (character.ground_previous == character.ground_current &&
			   character.ground_shown == character.ground_current) {
		return simulation_lerp(motion.previous, motion.current, alpha)
	}
	return datatypes.CFrame_Mul_CFrame(
		character.ground_shown,
		simulation_lerp(
			datatypes.CFrame_ToObjectSpace(character.ground_previous, motion.previous),
			datatypes.CFrame_ToObjectSpace(character.ground_current, motion.current),
			alpha,
		),
	)
}

simulation_set_frame :: proc(part: ^classes.Part, frame: datatypes.CFrame) {
	if part == nil || part.cframe == frame {return}
	part.cframe = frame
	part.position = datatypes.CFrame_Position(frame)
	classes.Render_Static_Part_Changed(part)
}

// The exact pose behind what a script wrote while the shown pose was in place.
simulation_rebase :: proc(
	entry: Simulation_Shown,
	written: datatypes.CFrame,
) -> datatypes.CFrame {
	moved := datatypes.Vec3_Subtract(
		datatypes.CFrame_Position(written),
		datatypes.CFrame_Position(entry.shown),
	)
	if (entry.part.anchored && entry.character < 0) ||
	   datatypes.Vec3_Magnitude(moved) >= SIMULATION_NUDGE_DISTANCE {
		return written
	}
	return simulation_with_position(
		simulation_same_rotation(written, entry.shown) ? entry.exact : written,
		datatypes.Vec3_Add(datatypes.CFrame_Position(entry.exact), moved),
	)
}

// Puts the exact poses back. Runs before anything else in a frame.
Simulation_Restore :: proc(registry: ^Registry) {
	sim := &registry.simulation
	simulation_restore_deformables(registry)
	if !sim.applied {return}
	sim.applied = false
	moved_by_script := false
	for &character in sim.characters {
		root := character.root
		if root == nil || root.shown_slot == 0 {continue}
		entry := &sim.shown[root.shown_slot - 1]
		displayed := root.cframe
		if displayed != entry.shown {
			entry.exact = simulation_rebase(entry^, displayed)
			moved_by_script = true
		}
		simulation_set_frame(root, entry.exact)
		character.carry = datatypes.CFrame_Mul_CFrame(
			entry.exact,
			datatypes.CFrame_Inverse(displayed),
		)
	}
	for &entry in sim.shown {
		part := entry.part
		if part == nil || part.destroyed {continue}
		if entry.character >= 0 {
			root := sim.characters[entry.character].root
			if part == root {continue}
			if part.cframe != entry.shown && part.joint_driven && root != nil {
				entry.exact = datatypes.CFrame_Mul_CFrame(
					sim.characters[entry.character].carry,
					part.cframe,
				)
				simulation_set_frame(part, entry.exact)
				continue
			}
		}
		if part.cframe != entry.shown {
			entry.exact = simulation_rebase(entry, part.cframe)
			moved_by_script = true
		}
		simulation_set_frame(part, entry.exact)
	}
	if moved_by_script {Physics_Request_Sync_For_Data_Model(registry.data_model)}
}

// The pose the simulation holds for a part, whichever pose is in place.
simulation_exact_frame :: proc(sim: ^Simulation, part: ^classes.Part) -> datatypes.CFrame {
	if sim != nil && sim.applied && part.shown_slot > 0 {
		entry := sim.shown[part.shown_slot - 1]
		if part.cframe == entry.shown {return entry.exact}
	}
	return part.cframe
}

// The pose a part is shown at. Other machines are sent this one, because it
// moves evenly with time while the exact pose moves in steps.
simulation_shown_frame :: proc(sim: ^Simulation, part: ^classes.Part) -> datatypes.CFrame {
	if sim != nil && !sim.applied && part.shown_slot > 0 {
		entry := sim.shown[part.shown_slot - 1]
		if part.cframe == entry.exact {return entry.shown}
	}
	return part.cframe
}

// Where a character is shown relative to the ground that carries it.
simulation_shown_on_ground :: proc(
	sim: ^Simulation,
	root: ^classes.Part,
	body: kineffi.JPH_BodyID,
) -> (
	relative: datatypes.CFrame,
	ok: bool,
) {
	if sim == nil || root.shown_slot == 0 {return}
	entry := sim.shown[root.shown_slot - 1]
	if entry.character < 0 || entry.character >= len(sim.characters) {return}
	if (sim.applied ? entry.shown : entry.exact) != root.cframe {return}
	character := sim.characters[entry.character]
	if !character.riding || character.ground != body {return}
	return datatypes.CFrame_ToObjectSpace(character.ground_shown, entry.shown), true
}

simulation_note_cloth :: proc(sim: ^Simulation, cloth: ^classes.Cloth) {
	if sim == nil || !sim.stepping || len(cloth.particles) == 0 {return}
	if len(cloth.step_start) != len(cloth.particles) {
		delete(cloth.step_start)
		delete(cloth.step_end)
		cloth.step_start = make([][3]f32, len(cloth.particles))
		cloth.step_end = make([][3]f32, len(cloth.particles))
	}
	for particle, i in cloth.particles {cloth.step_start[i] = particle.position}
	cloth.step = sim.step
	cloth.step_revision = cloth.revision
	cloth.step_origin = cloth.simulation_origin
}

simulation_note_softbody :: proc(sim: ^Simulation, body: ^classes.SoftBody) {
	if sim == nil || !sim.stepping {return}
	if len(body.step_start) != len(body.positions) {
		delete(body.step_start)
		delete(body.step_end)
		body.step_start = make([]kineffi.JPH_Vec3, len(body.positions))
		body.step_end = make([]kineffi.JPH_Vec3, len(body.positions))
	}
	copy(body.step_start, body.positions)
	body.step_start_cframe = body.simulation_cframe
	body.step_positions = raw_data(body.positions)
	body.step = sim.step
}

simulation_show_deformables :: proc(registry: ^Registry, displayed: bool, alpha: f64) {
	if !displayed {return}
	sim := &registry.simulation
	blend := f32(alpha)
	changed := false
	if descriptor := classes.Find_Class(registry.classes, "Cloth"); descriptor != nil {
		for object in descriptor.instances {
			if object == nil || object.destroyed {continue}
			cloth := cast(^classes.Cloth)object
			if cloth.step != sim.step ||
			   cloth.revision == cloth.step_revision ||
			   cloth.pose_source != .Simulation ||
			   cloth.step_origin != cloth.simulation_origin ||
			   len(cloth.step_start) != len(cloth.particles) {continue}
			for &particle, i in cloth.particles {
				cloth.step_end[i] = particle.position
				particle.position =
					cloth.step_start[i] + (particle.position - cloth.step_start[i]) * blend
			}
			cloth.showing = true
			cloth.revision += 1
			cloth.shown_revision = cloth.revision
			changed = true
		}
	}
	if descriptor := classes.Find_Class(registry.classes, "SoftBody"); descriptor != nil {
		for object in descriptor.instances {
			if object == nil || object.destroyed {continue}
			body := cast(^classes.SoftBody)object
			if body.step != sim.step ||
			   body.step_positions != raw_data(body.positions) ||
			   len(body.step_start) != len(body.positions) {continue}
			for &position, i in body.positions {
				start := body.step_start[i]
				body.step_end[i] = position
				position = {
					start.x + (position.x - start.x) * blend,
					start.y + (position.y - start.y) * blend,
					start.z + (position.z - start.z) * blend,
				}
			}
			body.step_end_cframe = body.simulation_cframe
			body.simulation_cframe = simulation_lerp(
				body.step_start_cframe,
				body.simulation_cframe,
				alpha,
			)
			body.showing = true
			body.revision += 1
			changed = true
		}
	}
	if changed {classes.Render_3D_Mark_Dirty()}
}

simulation_restore_deformables :: proc(registry: ^Registry) {
	if registry.classes == nil {return}
	if descriptor := classes.Find_Class(registry.classes, "Cloth"); descriptor != nil {
		for object in descriptor.instances {
			if object == nil {continue}
			cloth := cast(^classes.Cloth)object
			if !cloth.showing {continue}
			cloth.showing = false
			// Something else has set a new pose since.
			if cloth.revision != cloth.shown_revision ||
			   len(cloth.step_end) != len(cloth.particles) {continue}
			for &particle, i in cloth.particles {particle.position = cloth.step_end[i]}
			cloth.revision += 1
			// The next frame still shows this step when it runs no new one.
			cloth.step_revision = cloth.revision - 1
		}
	}
	if descriptor := classes.Find_Class(registry.classes, "SoftBody"); descriptor != nil {
		for object in descriptor.instances {
			if object == nil {continue}
			body := cast(^classes.SoftBody)object
			if !body.showing {continue}
			body.showing = false
			if body.step_positions != raw_data(body.positions) ||
			   len(body.step_end) != len(body.positions) {continue}
			copy(body.positions, body.step_end)
			body.simulation_cframe = body.step_end_cframe
			body.revision += 1
		}
	}
}
