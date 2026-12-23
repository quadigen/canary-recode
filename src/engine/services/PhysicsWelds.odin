package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"

Physics_Velocity_Request :: enum u8 {
	Linear,
	Angular,
}

Physics_Assembly :: struct {
	first:    int,
	count:    int,
	anchored: bool,
	solver:   kineffi.JPH_AssemblyRef,
}

Physics_Assembly_Link :: struct {
	parent:   int,
	relative: datatypes.CFrame,
	pose:     ^classes.JointInstance,
	inverted: bool,
}

Physics_Weld_Link :: struct {
	other:    int,
	relative: datatypes.CFrame,
	joint:    kineffi.JPH_ConstraintRef,
	pose:     ^classes.JointInstance,
	inverted: bool,
}

physics_collect_weld_links :: proc(
	service: ^Physics,
	workspace: ^classes.Object,
) -> map[int][dynamic]Physics_Weld_Link {
	links := make(map[int][dynamic]Physics_Weld_Link, context.temp_allocator)
	index_of := make(map[kineffi.JPH_BodyID]int, context.temp_allocator)
	link :: proc(
		service: ^Physics,
		links: ^map[int][dynamic]Physics_Weld_Link,
		index_of: map[kineffi.JPH_BodyID]int,
		id0, id1: kineffi.JPH_BodyID,
		part0, part1: ^classes.Object,
		relative: datatypes.CFrame,
		joint: kineffi.JPH_ConstraintRef,
		pose: ^classes.JointInstance,
	) {
		a, found_a := index_of[id0]
		b, found_b := index_of[id1]
		if !found_a || !found_b || a == b {return}
		if service.bodies[a].object != part0 || service.bodies[b].object != part1 {return}
		if a not_in links {links[a] = make([dynamic]Physics_Weld_Link, context.temp_allocator)}
		if b not_in links {links[b] = make([dynamic]Physics_Weld_Link, context.temp_allocator)}
		append(&links[a], Physics_Weld_Link{b, relative, joint, pose, false})
		append(&links[b], Physics_Weld_Link{a, datatypes.CFrame_Inverse(relative), joint, pose, true})
	}
	for name in ([?]string{"WeldConstraint", "Weld", "Motor6D"}) {
		descriptor := classes.Find_Class(service.signal_registry, name)
		if descriptor == nil {continue}
		if len(descriptor.instances) > 0 && len(index_of) == 0 {
			for body, index in service.bodies {
				if body.body_id != kineffi.JPH_BODY_ID_INVALID {index_of[body.body_id] = index}
			}
		}
		for object in descriptor.instances {
			if object == nil ||
			   object.destroyed ||
			   !classes.Is_Descendant_Of(object, workspace) {continue}
			if name != "WeldConstraint" {
				weld := cast(^classes.JointInstance)object
				if weld.jolt_constraint == nil ||
				   weld.jolt_system != service.system.handle {continue}
				link(
					service,
					&links,
					index_of,
					weld.jolt_body0,
					weld.jolt_body1,
					weld.part0,
					weld.part1,
					weld.relative,
					weld.jolt_constraint,
					weld,
				)
			} else {
				weld := cast(^classes.WeldConstraint)object
				if weld.jolt_constraint == nil ||
				   weld.jolt_system != service.system.handle {continue}
				link(
					service,
					&links,
					index_of,
					weld.jolt_body0,
					weld.jolt_body1,
					weld.part0,
					weld.part1,
					weld.relative,
					weld.jolt_constraint,
					nil,
				)
			}
		}
	}
	return links
}

physics_sync_assemblies :: proc(service: ^Physics, workspace: ^classes.Object) {
	if service.weld_groups_dirty || service.weld_revision != classes.Weld_Revision {
		service.weld_groups_dirty = false
		service.weld_revision = classes.Weld_Revision
		physics_build_assemblies(service, workspace)
		for assembly in service.assemblies {
			physics_place_assembly(service, assembly, true)
			physics_adopt_requested_velocity(service, assembly)
		}
	} else {
		for assembly in service.assemblies {
			posed := physics_pose_assembly(service, assembly)
			physics_place_assembly(service, assembly, posed)
			if posed && !assembly.anchored {
				kineffi.JPH_BodyInterface_ActivateBody(
					service.system.body_interface,
					service.assembly_members[assembly.first].body,
				)
			}
		}
	}
	for &body in service.bodies {
		body.script_moved = false
		body.velocity_requests = {}
	}
}

physics_build_assemblies :: proc(service: ^Physics, workspace: ^classes.Object) {
	physics_release_assembly_solvers(service)
	links := physics_collect_weld_links(service, workspace)
	clear(&service.assemblies)
	clear(&service.assembly_members)
	clear(&service.assembly_links)
	groups: map[kineffi.JPH_BodyID]kineffi.JPH_BodyID
	visited := make([]bool, len(service.bodies), context.temp_allocator)
	component := make([dynamic]int, context.temp_allocator)
	for &body in service.bodies {body.assembly = 0}
	for index in 0 ..< len(service.bodies) {
		if visited[index] || index not_in links {continue}
		clear(&component)
		append(&component, index)
		visited[index] = true
		group := service.bodies[index].body_id
		remote := false
		for cursor := 0; cursor < len(component); cursor += 1 {
			body := &service.bodies[component[cursor]]
			group = min(group, body.body_id)
			remote |= body.remote
			for link in links[component[cursor]] {
				if visited[link.other] {continue}
				visited[link.other] = true
				append(&component, link.other)
			}
		}
		for member in component {
			groups[service.bodies[member].body_id] = group
			for link in links[member] {
				kineffi.JPH_Constraint_SetEnabled(link.joint, remote ? 1 : 0)
				if link.pose != nil {link.pose.in_assembly = !remote}
			}
		}
		if !remote {physics_append_assemblies(service, links, component[:])}
	}

	interface := service.system.body_interface
	for &body in service.bodies {
		anchored :=
			body.assembly > 0 &&
			service.assemblies[body.assembly - 1].anchored &&
			!body.anchored
		(cast(^classes.Part)body.object).assembly_anchored = anchored
		if body.assembly_anchored == anchored {continue}
		body.assembly_anchored = anchored
		if body.anchored || body.remote {continue}
		kineffi.JPH_BodyInterface_SetMotionType(
			interface,
			body.body_id,
			anchored ? .Static : .Dynamic,
			.Activate,
		)
	}

	for id in service.weld_groups {
		if id not_in groups {
			kineffi.JPH_BodyInterface_SetWeldGroup(interface, id, kineffi.JPH_BODY_ID_INVALID)
		}
	}
	for id, group in groups {
		if previous, found := service.weld_groups[id]; !found || previous != group {
			kineffi.JPH_BodyInterface_SetWeldGroup(interface, id, group)
		}
	}
	delete(service.weld_groups)
	service.weld_groups = groups
}

physics_append_assemblies :: proc(
	service: ^Physics,
	links: map[int][dynamic]Physics_Weld_Link,
	component: []int,
) {
	Pending :: struct {
		body:   int,
		root:   int,
		frame:  datatypes.CFrame,
		parent: int,
		link:   Physics_Weld_Link,
	}
	queue := make([dynamic]Pending, context.temp_allocator)
	placed := make(map[int]bool, context.temp_allocator)
	for index in component {
		if !service.bodies[index].anchored {continue}
		append(&queue, Pending{index, index, datatypes.CFrame_Identity, -1, {}})
		placed[index] = true
	}
	anchored := len(queue) > 0
	if !anchored {
		append(&queue, Pending{component[0], component[0], datatypes.CFrame_Identity, -1, {}})
		placed[component[0]] = true
	}
	roots := len(queue)
	for cursor := 0; cursor < len(queue); cursor += 1 {
		current := queue[cursor]
		for link in links[current.body] {
			if placed[link.other] {continue}
			placed[link.other] = true
			append(
				&queue,
				Pending {
					link.other,
					current.root,
					datatypes.CFrame_Mul_CFrame(current.frame, link.relative),
					cursor,
					link,
				},
			)
		}
	}
	member_of := make([]int, len(queue), context.temp_allocator)
	for root in queue[:roots] {
		assembly := Physics_Assembly {
			first    = len(service.assembly_members),
			anchored = anchored,
		}
		for entry, index in queue {
			if entry.root != root.body {continue}
			append(
				&service.assembly_members,
				kineffi.JPH_AssemblyMember {
					service.bodies[entry.body].body_id,
					{f32(entry.frame.x), f32(entry.frame.y), f32(entry.frame.z)},
					physics_quaternion_from_cframe(entry.frame),
				},
			)
			member_of[index] = assembly.first + assembly.count
			append(
				&service.assembly_links,
				Physics_Assembly_Link {
					entry.parent < 0 ? -1 : member_of[entry.parent],
					entry.link.relative,
					entry.link.pose,
					entry.link.inverted,
				},
			)
			service.bodies[entry.body].assembly = len(service.assemblies) + 1
			assembly.count += 1
		}
		if !anchored {
			assembly.solver = kineffi.JPH_Assembly_Create(
				service.system.handle,
				raw_data(service.assembly_members[assembly.first:]),
				u32(assembly.count),
			)
			if assembly.solver != nil {append(&service.assembly_solvers, assembly.solver)}
		}
		append(&service.assemblies, assembly)
	}
}

physics_pose_assembly :: proc(service: ^Physics, assembly: Physics_Assembly) -> bool {
	members := service.assembly_members[assembly.first:][:assembly.count]
	links := service.assembly_links[assembly.first:][:assembly.count]
	changed := false
	for &link in links {
		if link.pose == nil {continue}
		relative := link.pose.relative
		if link.inverted {relative = datatypes.CFrame_Inverse(relative)}
		if relative == link.relative {continue}
		link.relative = relative
		changed = true
	}
	if !changed {return false}
	frames := make([]datatypes.CFrame, assembly.count, context.temp_allocator)
	for link, index in links {
		if link.parent < 0 {
			frames[index] = datatypes.CFrame_Identity
			continue
		}
		frame := datatypes.CFrame_Mul_CFrame(frames[link.parent - assembly.first], link.relative)
		frames[index] = frame
		members[index].position = {f32(frame.x), f32(frame.y), f32(frame.z)}
		members[index].rotation = physics_quaternion_from_cframe(frame)
	}
	kineffi.JPH_Assembly_SetMembers(assembly.solver, raw_data(members), u32(len(members)))
	return true
}

physics_body_volume :: proc(body: ^Physics_Body) -> f64 {
	return abs(body.size.x * body.size.y * body.size.z)
}

physics_body_for_id :: proc(service: ^Physics, id: kineffi.JPH_BodyID) -> ^Physics_Body {
	part, found := service.body_to_part[id]
	if !found || part == nil || part.part_index < 0 || part.part_index >= len(service.bodies) {
		return nil
	}
	body := &service.bodies[part.part_index]
	return body.body_id == id ? body : nil
}

physics_assembly_members :: proc(
	service: ^Physics,
	body: ^Physics_Body,
) -> []kineffi.JPH_AssemblyMember {
	if body.assembly <= 0 || body.assembly > len(service.assemblies) {return nil}
	assembly := service.assemblies[body.assembly - 1]
	members := service.assembly_members[assembly.first:][:assembly.count]
	for member in members {if member.body == body.body_id {return members}}
	return nil
}

physics_place_assembly :: proc(service: ^Physics, assembly: Physics_Assembly, rebuilt: bool) {
	members := service.assembly_members[assembly.first:][:assembly.count]
	lead := -1
	lead_volume := -1.0
	moved := false
	for member, index in members {
		body := physics_body_for_id(service, member.body)
		if body == nil {continue}
		if assembly.anchored {
			moved |= body.script_moved
			lead = 0
			continue
		}
		volume := physics_body_volume(body)
		if body.script_moved && !moved {
			moved = true
			lead, lead_volume = index, volume
		} else if body.script_moved == moved && volume > lead_volume {
			lead, lead_volume = index, volume
		}
	}
	if lead < 0 || (!moved && !rebuilt) {return}
	kineffi.JPH_PhysicsSystem_PlaceAssembly(
		service.system.handle,
		raw_data(members),
		u32(len(members)),
		u32(lead),
	)
}

physics_set_assembly_velocity :: proc(
	service: ^Physics,
	body: ^Physics_Body,
	reference: kineffi.JPH_BodyID,
	linear, angular: ^kineffi.JPH_Vec3,
) -> bool {
	members := physics_assembly_members(service, body)
	if len(members) == 0 {return false}
	return(
		kineffi.JPH_PhysicsSystem_SetAssemblyVelocity(
			service.system.handle,
			raw_data(members),
			u32(len(members)),
			reference,
			linear,
			angular,
		) !=
		0 \
	)
}

physics_adopt_requested_velocity :: proc(service: ^Physics, assembly: Physics_Assembly) {
	if assembly.anchored {return}
	interface := service.system.body_interface
	for member in service.assembly_members[assembly.first:][:assembly.count] {
		body := physics_body_for_id(service, member.body)
		if body == nil || body.velocity_requests == {} {continue}
		linear, angular: kineffi.JPH_Vec3
		kineffi.JPH_BodyInterface_GetLinearVelocity(interface, body.body_id, &linear)
		kineffi.JPH_BodyInterface_GetAngularVelocity(interface, body.body_id, &angular)
		physics_set_assembly_velocity(
			service,
			body,
			body.body_id,
			.Linear in body.velocity_requests ? &linear : nil,
			.Angular in body.velocity_requests ? &angular : nil,
		)
	}
}

physics_raise_assembly_speed_limits :: proc(
	service: ^Physics,
	body: ^Physics_Body,
	minimum: f32,
) {
	for member in physics_assembly_members(service, body) {
		other := physics_body_for_id(service, member.body)
		if other == nil {continue}
		other.speed_limit_floor = minimum
		physics_update_body_speed_limit(service, other)
	}
}

physics_release_assembly_solvers :: proc(service: ^Physics) {
	for solver in service.assembly_solvers {kineffi.JPH_Assembly_Destroy(solver)}
	clear(&service.assembly_solvers)
}

physics_begin_assemblies :: proc(service: ^Physics, delta_time: f32) {
	kineffi.JPH_Assemblies_Begin(
		service.system.handle,
		raw_data(service.assembly_solvers),
		u32(len(service.assembly_solvers)),
		delta_time,
	)
}

physics_end_assemblies :: proc(service: ^Physics) {
	kineffi.JPH_Assemblies_End(
		raw_data(service.assembly_solvers),
		u32(len(service.assembly_solvers)),
	)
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

	physics_append_ride_pairs(service, &pairs)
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
