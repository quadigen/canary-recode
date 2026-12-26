package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import tracy "../util/odin-tracy"
import "core:math"

PHYSICS_SCATTER_CREATES :: 256

Physics_Scatter_Key :: struct {
	model, id: u64,
}

Physics_Scatter_Entry :: struct {
	placement: classes.Scatter_Placement,
	signature: u64,
	seen:      u64,
	bodies:    [dynamic]kineffi.JPH_BodyID,
}

Physics_Scatter :: struct {
	entries:   map[Physics_Scatter_Key]^Physics_Scatter_Entry,
	parts:     map[kineffi.JPH_BodyID]^classes.Part,
	focuses:   [dynamic]datatypes.Vector3,
	last:      [dynamic]datatypes.Vector3,
	tick:      u64,
	content:   u64,
	epoch:     u64,
	pass:      u64,
	pending:   bool,
	has_scene: bool,
}

physics_scatter_drop :: proc(service: ^Physics, key: Physics_Scatter_Key) {
	entry := service.scatter.entries[key]
	if entry == nil {return}
	for body in entry.bodies {
		kineffi.JPH_BodyInterface_RemoveAndDestroyBody(service.system.body_interface, body)
		delete_key(&service.scatter.parts, body)
	}
	delete(entry.bodies)
	free(entry)
	delete_key(&service.scatter.entries, key)
}

physics_forget_scatter :: proc(service: ^Physics, model: u64) {
	dropped: [dynamic]Physics_Scatter_Key
	defer delete(dropped)
	for key in service.scatter.entries {if key.model == model {append(&dropped, key)}}
	for key in dropped {physics_scatter_drop(service, key)}
}

physics_scatter_forget_part :: proc(service: ^Physics, part: ^classes.Part) {
	if len(service.scatter.parts) == 0 {return}
	dropped: [dynamic]Physics_Scatter_Key
	defer delete(dropped)
	for key, entry in service.scatter.entries {
		for body in entry.bodies {
			if service.scatter.parts[body] == part {append(&dropped, key); break}
		}
	}
	for key in dropped {physics_scatter_drop(service, key)}
}

physics_scatter_destroy :: proc(service: ^Physics) {
	dropped: [dynamic]Physics_Scatter_Key
	defer delete(dropped)
	for key in service.scatter.entries {append(&dropped, key)}
	for key in dropped {physics_scatter_drop(service, key)}
	if descriptor := classes.Find_Class(service.signal_registry, "ScatterModel"); descriptor != nil {
		for object in descriptor.instances {
			runtime := cast(^Scatter_Runtime)(cast(^classes.ScatterModel)object).runtime
			if runtime != nil {runtime.physics = nil}
		}
	}
	delete(service.scatter.entries)
	delete(service.scatter.parts)
	delete(service.scatter.focuses)
	delete(service.scatter.last)
	service.scatter = {}
}

physics_scatter_signature :: proc(parts: []^classes.Part) -> u64 {
	hash := WORKSPACE_HASH_SEED
	for part in parts {
		if !part.can_collide || part.material == .Water {continue}
		cf := part.cframe
		for value in ([15]f64 {
				cf.x,
				cf.y,
				cf.z,
				cf.r00,
				cf.r01,
				cf.r02,
				cf.r10,
				cf.r11,
				cf.r12,
				cf.r20,
				cf.r21,
				cf.r22,
				part.size.x,
				part.size.y,
				part.size.z,
			}) {hash = workspace_hash_f64(hash, value)}
		hash = workspace_hash_u64(hash, u64(uintptr(part)))
		hash = workspace_hash_u64(hash, u64(part.shape) << 8 | u64(part.material))
		if mesh := physics_mesh_part_of(part); mesh != nil {
			hash = workspace_hash_u64(hash, physics_mesh_part_version(mesh))
			hash = workspace_hash_u64(hash, u64(mesh.mesh_index) << 8 | u64(mesh.collision_fidelity))
			for byte in transmute([]u8)classes.MeshPart_Source_Path(mesh) {
				hash = workspace_hash_u64(hash, u64(byte))
			}
		}
	}
	return hash
}

physics_scatter_create :: proc(
	service: ^Physics,
	parts: []^classes.Part,
	placement: classes.Scatter_Placement,
	entry: ^Physics_Scatter_Entry,
) {
	low, high := classes.ScatterModel_Part_Bounds(parts)
	r, s := placement.rotation, f64(placement.scale)
	for part in parts {
		if !part.can_collide || part.material == .Water || !physics_valid_cframe(part.cframe) {continue}
		size := part.size
		part.size = datatypes.Vec3_Multiply(size, math.round(s * 32) / 32 if s >= 0.05 else s)
		shape := physics_shape_for_part(service, part)
		part.size = size
		if shape == nil {continue}
		defer kineffi.JPH_Shape_Destroy(shape)
		local := part.cframe
		local.x = (local.x - (low.x + high.x) * 0.5) * s
		local.y = (local.y - low.y) * s
		local.z = (local.z - (low.z + high.z) * 0.5) * s
		frame := datatypes.CFrame_Mul_CFrame(
			{
				x = placement.position.x,
				y = placement.position.y,
				z = placement.position.z,
				r00 = f64(r[0]),
				r01 = f64(r[1]),
				r02 = f64(r[2]),
				r10 = f64(r[3]),
				r11 = f64(r[4]),
				r12 = f64(r[5]),
				r20 = f64(r[6]),
				r21 = f64(r[7]),
				r22 = f64(r[8]),
			},
			local,
		)
		if !physics_valid_cframe(frame) {continue}
		position := kineffi.JPH_RVec3{frame.x, frame.y, frame.z}
		rotation := physics_quaternion_from_cframe(frame)
		settings := kineffi.JPH_BodyCreationSettings_Create3(
			shape,
			&position,
			&rotation,
			.Static,
			physics_group_layer(service, part, false),
		)
		if settings == nil {continue}
		defer kineffi.JPH_BodyCreationSettings_Destroy(settings)
		properties := classes.Part_Material_Properties(part)
		kineffi.JPH_BodyCreationSettings_SetFriction(settings, properties.friction)
		kineffi.JPH_BodyCreationSettings_SetRestitution(settings, properties.restitution)
		body := kineffi.JPH_BodyInterface_CreateBody(service.system.body_interface, settings)
		if body == nil {return}
		id := kineffi.JPH_Body_GetID(body)
		if id == kineffi.JPH_BODY_ID_INVALID {
			kineffi.JPH_BodyInterface_DestroyBody(service.system.body_interface, body)
			return
		}
		kineffi.JPH_BodyInterface_AddBody(service.system.body_interface, id, .DontActivate)
		append(&entry.bodies, id)
		service.scatter.parts[id] = part
	}
}

Physics_Synchronize_Scatter :: proc(service: ^Physics, root: ^classes.Object) {
	state := &service.scatter
	if !classes.Is_A_Class(root, &Workspace_Class) {return}
	workspace := cast(^Workspace)root
	descriptor := classes.Find_Class(service.signal_registry, "ScatterModel")
	if descriptor == nil || (len(descriptor.instances) == 0 && len(state.entries) == 0) {return}
	content := classes.Scatter_Content_Serial()
	if state.has_scene &&
	   state.tick == workspace.scatter_tick &&
	   state.content == content &&
	   state.epoch == classes.Hierarchy_Epoch() {return}
	state.tick = workspace.scatter_tick
	renderer := service.signal_registry.renderer
	clear(&state.focuses)
	stream_collect_focuses(service.data_model, terrain_camera(renderer), &state.focuses)
	moved := !state.has_scene || len(state.focuses) != len(state.last)
	if !moved {
		for focus, index in state.focuses {
			if workspace_distance_squared(focus, state.last[index]) > 16 {moved = true; break}
		}
	}
	if !moved &&
	   !state.pending &&
	   state.content == content &&
	   state.epoch == classes.Hierarchy_Epoch() {return}
	tracy.ZoneNC("Scatter Collision", 0xE06C75)
	clear(&state.last)
	append(&state.last, ..state.focuses[:])
	state.has_scene = true
	state.epoch = classes.Hierarchy_Epoch()
	state.pending = false
	state.pass += 1
	created := 0

	near, far: [dynamic]^classes.Part
	defer delete(near)
	defer delete(far)
	ranges: [dynamic][2]int
	defer delete(ranges)
	signatures: [dynamic]u64
	defer delete(signatures)
	for object in descriptor.instances {
		model := cast(^classes.ScatterModel)object
		if model.collision_distance <= 0 || !scatter_model_live(model, root) {continue}
		scatter_runtime(model).physics = service
		clear(&near)
		clear(&far)
		clear(&ranges)
		clear(&signatures)
		for child in model.children {
			if !classes.ScatterModel_Is_Template(child) {continue}
			first := len(near)
			classes.ScatterModel_Collect_Parts(child, &near, &far)
			append(&ranges, [2]int{first, len(near)})
			append(&signatures, physics_scatter_signature(near[first:]))
		}
		if len(ranges) == 0 {continue}
		for focus in state.focuses {
			reach := model.collision_distance * 1.25
			if model.on_terrain {scatter_fill_area(model, focus, reach)}
			low := classes.Scatter_Cell_Of(focus.x - reach, focus.z - reach)
			high := classes.Scatter_Cell_Of(focus.x + reach, focus.z + reach)
			for x in low.x ..= high.x {
				for z in low.y ..= high.y {
					cell := model.cells[{x, z}]
					if cell == nil {continue}
					for list in ([2][]classes.Scatter_Placement{cell.manual[:], cell.terrain[:]}) {
						for &placement in list {
							if placement.hidden {continue}
							dx := placement.position.x - focus.x
							dz := placement.position.z - focus.z
							distance := math.sqrt(dx * dx + dz * dz)
							if distance > reach {continue}
							key := Physics_Scatter_Key{model.serial, placement.id}
							variant := classes.ScatterModel_Variant_Of(&placement, len(ranges))
							entry := state.entries[key]
							if entry != nil &&
							   (entry.placement != placement ||
									   entry.signature != signatures[variant]) {
								physics_scatter_drop(service, key)
								entry = nil
							}
							if entry == nil {
								if distance > model.collision_distance {continue}
								if created >= PHYSICS_SCATTER_CREATES {state.pending = true; continue}
								created += 1
								entry = new(Physics_Scatter_Entry)
								entry.placement = placement
								entry.signature = signatures[variant]
								state.entries[key] = entry
								range := ranges[variant]
								physics_scatter_create(service, near[range[0]:range[1]], placement, entry)
							}
							entry.seen = state.pass
						}
					}
				}
			}
		}
	}
	state.content = classes.Scatter_Content_Serial()

	dropped: [dynamic]Physics_Scatter_Key
	defer delete(dropped)
	for key, entry in state.entries {if entry.seen != state.pass {append(&dropped, key)}}
	for key in dropped {physics_scatter_drop(service, key)}
}

