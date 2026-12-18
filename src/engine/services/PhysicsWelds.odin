package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"

physics_weld_root :: proc(
	parents: ^map[kineffi.JPH_BodyID]kineffi.JPH_BodyID,
	id: kineffi.JPH_BodyID,
) -> kineffi.JPH_BodyID {
	current := id
	for {
		parent, found := parents^[current]
		if !found {return current}
		if next, found := parents^[parent]; found {
			parents^[current] = next
		}
		current = parent
	}
}


physics_sync_weld_groups :: proc(service: ^Physics, workspace: ^classes.Object) {
	if !service.weld_groups_dirty {return}
	service.weld_groups_dirty = false

	parents: map[kineffi.JPH_BodyID]kineffi.JPH_BodyID
	defer delete(parents)
	groups: map[kineffi.JPH_BodyID]kineffi.JPH_BodyID
	if descriptor := classes.Find_Class(service.signal_registry, "WeldConstraint");
	   descriptor != nil {
		for object in descriptor.instances {
			if object == nil ||
			   object.destroyed ||
			   !classes.Is_Descendant_Of(object, workspace) {continue}
			weld := cast(^classes.WeldConstraint)object
			if weld.jolt_constraint == nil || weld.jolt_system != service.system.handle {continue}
			a, b := weld.jolt_body0, weld.jolt_body1
			groups[a], groups[b] = a, b
			root_a, root_b := physics_weld_root(&parents, a), physics_weld_root(&parents, b)
			if root_a != root_b {parents[max(root_a, root_b)] = min(root_a, root_b)}
		}
	}
	if descriptor := classes.Find_Class(service.signal_registry, "Weld");
	   descriptor != nil {
		for object in descriptor.instances {
			if object == nil ||
			   object.destroyed ||
			   !classes.Is_Descendant_Of(object, workspace) {continue}
			weld := cast(^classes.JointInstance)object
			if weld.jolt_constraint == nil || weld.jolt_system != service.system.handle {continue}
			a, b := weld.jolt_body0, weld.jolt_body1
			groups[a], groups[b] = a, b
			root_a, root_b := physics_weld_root(&parents, a), physics_weld_root(&parents, b)
			if root_a != root_b {parents[max(root_a, root_b)] = min(root_a, root_b)}
		}
	}

	interface := service.system.body_interface
	for id in service.weld_groups {
		if id not_in groups {
			kineffi.JPH_BodyInterface_SetWeldGroup(interface, id, kineffi.JPH_BODY_ID_INVALID)
		}
	}
	for id in groups {
		group := physics_weld_root(&parents, id)
		groups[id] = group
		if previous, found := service.weld_groups[id]; !found || previous != group {
			kineffi.JPH_BodyInterface_SetWeldGroup(interface, id, group)
		}
	}
	delete(service.weld_groups)
	service.weld_groups = groups
}

physics_sync_excluded_pairs :: proc(service: ^Physics, workspace: ^classes.Object) {
	if service.contact_listener == nil {return}
	pairs := service.scratch_excluded_pairs
	clear(&pairs)
	descriptor := classes.Find_Class(service.signal_registry, "NoCollisionConstraint")
	if descriptor != nil {
		for object in descriptor.instances {
			if object == nil || object.destroyed {continue}
			c := cast(^classes.NoCollisionConstraint)object
			c.active = false
			if !c.enabled || !classes.Is_Descendant_Of(object, workspace) {continue}
			a, b := c.part0, c.part1
			if a == nil || b == nil || a.destroyed || b.destroyed || a == b {continue}
			ai, bi := (cast(^classes.Part)a).part_index, (cast(^classes.Part)b).part_index
			if ai < 0 ||
			   bi < 0 ||
			   ai >= len(service.body_ids) ||
			   bi >= len(service.body_ids) {continue}
			id0, id1 := service.body_ids[ai], service.body_ids[bi]
			if id0 == kineffi.JPH_BODY_ID_INVALID ||
			   id1 == kineffi.JPH_BODY_ID_INVALID ||
			   id0 == id1 {continue}
			append(&pairs, id0, id1)
			c.active = true
		}
	}


	previous := service.applied_excluded_pairs
	changed := len(previous) != len(pairs)
	if !changed {
		for id, i in pairs {
			if id != previous[i] {changed = true; break}
		}
	}
	if changed {
		kineffi.JPH_ContactListener_SetExcludedPairs(
			service.contact_listener,
			service.system.body_interface,
			raw_data(pairs),
			u32(len(pairs) / 2),
		)
		service.applied_excluded_pairs = pairs
		service.scratch_excluded_pairs = previous
	} else {
		service.scratch_excluded_pairs = pairs
	}
}

Physics_Weld_Link :: struct {
	other:    int,
	relative: datatypes.CFrame,
}

physics_body_volume :: proc(body: ^Physics_Body) -> f64 {
	return abs(body.size.x * body.size.y * body.size.z)
}

physics_project_weld_assemblies :: proc(service: ^Physics, workspace: ^classes.Object) {
	defer for &body in service.bodies {body.script_moved = false}
	constraint_descriptor := classes.Find_Class(service.signal_registry, "WeldConstraint")
	weld_descriptor := classes.Find_Class(service.signal_registry, "Weld")
	has_constraints := constraint_descriptor != nil && len(constraint_descriptor.instances) > 0
	has_welds := weld_descriptor != nil && len(weld_descriptor.instances) > 0
	if !has_constraints && !has_welds {return}

	index_of := make(map[kineffi.JPH_BodyID]int, context.temp_allocator)
	links := make(map[int][dynamic]Physics_Weld_Link, context.temp_allocator)
	if has_constraints {
		for object in constraint_descriptor.instances {
			if object == nil || object.destroyed || !classes.Is_Descendant_Of(object, workspace) {continue}
			weld := cast(^classes.WeldConstraint)object
			if weld.jolt_constraint == nil || weld.jolt_system != service.system.handle {continue}
			if len(index_of) == 0 {
				for &body, index in service.bodies {
					if body.body_id != kineffi.JPH_BODY_ID_INVALID {index_of[body.body_id] = index}
				}
			}
			a, found_a := index_of[weld.jolt_body0]
			b, found_b := index_of[weld.jolt_body1]
			if !found_a || !found_b || a == b {continue}
			if service.bodies[a].object != weld.part0 || service.bodies[b].object != weld.part1 {continue}
			if a not_in links {links[a] = make([dynamic]Physics_Weld_Link, context.temp_allocator)}
			if b not_in links {links[b] = make([dynamic]Physics_Weld_Link, context.temp_allocator)}
			append(&links[a], Physics_Weld_Link{b, weld.relative})
			append(&links[b], Physics_Weld_Link{a, datatypes.CFrame_Inverse(weld.relative)})
		}
	}
	if has_welds {
		for object in weld_descriptor.instances {
			if object == nil || object.destroyed || !classes.Is_Descendant_Of(object, workspace) {continue}
			weld := cast(^classes.JointInstance)object
			if weld.jolt_constraint == nil || weld.jolt_system != service.system.handle {continue}
			if len(index_of) == 0 {
				for &body, index in service.bodies {
					if body.body_id != kineffi.JPH_BODY_ID_INVALID {index_of[body.body_id] = index}
				}
			}
			a, found_a := index_of[weld.jolt_body0]
			b, found_b := index_of[weld.jolt_body1]
			if !found_a || !found_b || a == b {continue}
			if service.bodies[a].object != weld.part0 || service.bodies[b].object != weld.part1 {continue}
			if a not_in links {links[a] = make([dynamic]Physics_Weld_Link, context.temp_allocator)}
			if b not_in links {links[b] = make([dynamic]Physics_Weld_Link, context.temp_allocator)}
			append(&links[a], Physics_Weld_Link{b, weld.relative})
			append(&links[b], Physics_Weld_Link{a, datatypes.CFrame_Inverse(weld.relative)})
		}
	}
	if len(links) == 0 {return}

	interface := service.system.body_interface
	visited := make(map[int]bool, context.temp_allocator)
	component := make([dynamic]int, context.temp_allocator)
	queue := make([dynamic]int, context.temp_allocator)
	frames := make(map[int]datatypes.CFrame, context.temp_allocator)
	for start in links {
		if visited[start] {continue}
		clear(&component)
		append(&component, start)
		visited[start] = true
		for cursor := 0; cursor < len(component); cursor += 1 {
			for link in links[component[cursor]] {
				if visited[link.other] {continue}
				visited[link.other] = true
				append(&component, link.other)
			}
		}

		root := -1
		root_rank := -1
		root_volume := -1.0
		skip := false
		for index in component {
			body := &service.bodies[index]
			part := cast(^classes.Part)body.object
			if body.remote || part == nil {skip = true; break}
			rank := 0
			if body.script_moved {rank = 1}
			if part.anchored {rank = 2}
			volume := physics_body_volume(body)
			if rank > root_rank || (rank == root_rank && volume > root_volume) {
				root, root_rank, root_volume = index, rank, volume
			}
		}
		if skip || root < 0 {continue}

		root_body := &service.bodies[root]
		root_part := cast(^classes.Part)root_body.object
		linear, angular: kineffi.JPH_Vec3
		center: kineffi.JPH_RVec3
		if !root_part.anchored {
			kineffi.JPH_BodyInterface_GetLinearVelocity(interface, root_body.body_id, &linear)
			kineffi.JPH_BodyInterface_GetAngularVelocity(interface, root_body.body_id, &angular)
			kineffi.JPH_BodyInterface_GetCenterOfMassPosition(interface, root_body.body_id, &center)
		}
		root_frame := root_part.cframe
		if !root_part.anchored {
			position: kineffi.JPH_RVec3
			rotation: kineffi.JPH_Quat
			kineffi.JPH_BodyInterface_GetPositionAndRotation(
				interface,
				root_body.body_id,
				&position,
				&rotation,
			)
			root_frame = datatypes.CFrame_New_Quaternion(
				position.x,
				position.y,
				position.z,
				f64(rotation.x),
				f64(rotation.y),
				f64(rotation.z),
				f64(rotation.w),
			)
			if !physics_valid_cframe(root_frame) {continue}
		}

		clear(&frames)
		clear(&queue)
		frames[root] = root_frame
		append(&queue, root)
		for cursor := 0; cursor < len(queue); cursor += 1 {
			current := queue[cursor]
			current_frame := frames[current]
			for link in links[current] {
				if link.other in frames {continue}
				body := &service.bodies[link.other]
				part := cast(^classes.Part)body.object
				if part.anchored {
					frames[link.other] = part.cframe
					append(&queue, link.other)
					continue
				}
				frame := datatypes.CFrame_Mul_CFrame(current_frame, link.relative)
				frames[link.other] = frame
				append(&queue, link.other)
				if !physics_valid_cframe(frame) {continue}
				position := kineffi.JPH_RVec3{frame.x, frame.y, frame.z}
				rotation := physics_quaternion_from_cframe(frame)
				offset := [3]f32 {
					f32(frame.x - center.x),
					f32(frame.y - center.y),
					f32(frame.z - center.z),
				}
				velocity := kineffi.JPH_Vec3 {
					linear.x + angular.y * offset[2] - angular.z * offset[1],
					linear.y + angular.z * offset[0] - angular.x * offset[2],
					linear.z + angular.x * offset[1] - angular.y * offset[0],
				}
				spin := angular
				kineffi.JPH_BodyInterface_SetPositionRotationAndVelocity(
					interface,
					body.body_id,
					&position,
					&rotation,
					&velocity,
					&spin,
				)
			}
		}
	}
}
