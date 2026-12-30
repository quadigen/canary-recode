package services

import classes "../classes"
import datatypes "../datatypes"

Character_Joint :: struct {
	joint:    ^classes.Object,
	from:     ^classes.Part,
	to:       ^classes.Part,
	inverted: bool,
}

Character_Joints :: struct {
	order:     [dynamic]Character_Joint,
	structure: u64,
	revision:  u64,
	built:     bool,
	// Which joints outside characters are placed here too.
	loose:     Loose_Joints,
	// Who simulated each part of those models when the order was built.
	owners:    [dynamic]Joint_Part_Owner,
}

Loose_Joints :: enum {
	None,
	// The whole model, because no physics runs.
	All,
	// Models that another machine simulates. Guessing the way of each limb by itself
	// while an update is late would pull the model apart.
	Remote,
}

Joint_Part_Owner :: struct {
	part:   ^classes.Part,
	remote: bool,
}

loose_joints_mode :: proc(data_model: ^DataModel, workspace: ^Workspace) -> Loose_Joints {
	registry := data_model.registry
	if joints_need_placing(registry, workspace) {return .All}
	when ODIN_OS != .JS {
		replicator := cast(^ReplicatorService)DataModel_Get_Service(data_model, "ReplicatorService")
		if replicator != nil &&
		   replicator.mode == .Client &&
		   workspace != nil &&
		   workspace.dimension == .D3 &&
		   Workspace_Simulates(workspace) {return .Remote}
	}
	return .None
}

loose_joints_owners_changed :: proc(data_model: ^DataModel, state: ^Character_Joints) -> bool {
	if len(state.owners) == 0 {return false}
	physics := cast(^Physics)DataModel_Get_Service(data_model, "Physics")
	ownership := physics_ownership_context(physics)
	for owner in state.owners {
		if physics_remote_owned(physics, owner.part, ownership) != owner.remote {return true}
	}
	return false
}

// Physics moves the joints of ordinary models. With SimulatePhysics off nothing
// would, so they are placed like a character's limbs. The editor leaves them alone.
joints_need_placing :: proc(registry: ^Registry, workspace: ^Workspace) -> bool {
	return(
		registry != nil &&
		registry.mode != .Editor &&
		workspace != nil &&
		!workspace.simulate_physics &&
		workspace.dimension == .D3 \
	)
}

Motor6D_Step :: proc(registry: ^Registry, delta_time: f32) {
	descriptor := classes.Find_Class(registry.classes, "Motor6D")
	if descriptor == nil || delta_time <= 0 {return}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		classes.Motor6D_Advance(cast(^classes.Motor6D)object, f64(delta_time))
	}
}

character_joint_parts :: proc(
	object: ^classes.Object,
) -> (
	part0, part1: ^classes.Object,
	ok: bool,
) {
	if classes.Is_A_Class(object, &classes.JointInstance_Class) {
		joint := cast(^classes.JointInstance)object
		part0, part1, ok = joint.part0, joint.part1, joint.enabled
	} else if object.class == &classes.WeldConstraint_Class {
		weld := cast(^classes.WeldConstraint)object
		part0, part1, ok = weld.part0, weld.part1, weld.enabled
	}
	ok =
		ok &&
		part0 != nil &&
		part1 != nil &&
		part0 != part1 &&
		!part0.destroyed &&
		!part1.destroyed
	return
}

character_joint_weld_ready :: proc(
	data_model: ^DataModel,
	weld: ^classes.WeldConstraint,
) -> bool {
	parts := [2]^classes.Object{weld.part0, weld.part1}
	if weld.pose_received || weld.pose_parts == parts {return true}
	part0, part1 := cast(^classes.Part)weld.part0, cast(^classes.Part)weld.part1
	when ODIN_OS != .JS {
		replicator := cast(^ReplicatorService)DataModel_Get_Service(data_model, "ReplicatorService")
		if replicator != nil && replicator.mode == .Client && weld.network_id != 0 {return false}
		if replication_part_awaiting_transform(replicator, part0) ||
		   replication_part_awaiting_transform(replicator, part1) {return false}
	}
	weld.pose = datatypes.CFrame_ToObjectSpace(part0.cframe, part1.cframe)
	weld.pose_parts = parts
	return true
}

character_joints_collect :: proc(
	object: ^classes.Object,
	joints: ^[dynamic]^classes.Object,
	has_motor: ^bool,
) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if classes.Is_A_Class(child, &classes.Part_Class) {
			(cast(^classes.Part)child).joint_driven = false
		} else if _, _, ok := character_joint_parts(child); ok {
			append(joints, child)
			has_motor^ |= child.class == &classes.Motor6D_Class
		}
		character_joints_collect(child, joints, has_motor)
	}
}

character_joints_build :: proc(
	data_model: ^DataModel,
	state: ^Character_Joints,
	model: ^classes.CharacterModel,
) -> (
	complete: bool,
) {
	Joint_Edge :: struct {
		joint:    ^classes.Object,
		other:    ^classes.Object,
		inverted: bool,
	}
	complete = true
	joints := make([dynamic]^classes.Object, context.temp_allocator)
	has_motor := false
	character_joints_collect(&model.object, &joints, &has_motor)
	root := classes.CharacterModel_Root(model)
	if !has_motor || root == nil {return}

	edges := make(map[^classes.Object][dynamic]Joint_Edge, context.temp_allocator)
	for joint in joints {
		part0, part1, _ := character_joint_parts(joint)
		if part0 not_in edges {edges[part0] = make([dynamic]Joint_Edge, context.temp_allocator)}
		if part1 not_in edges {edges[part1] = make([dynamic]Joint_Edge, context.temp_allocator)}
		append(&edges[part0], Joint_Edge{joint, part1, false})
		append(&edges[part1], Joint_Edge{joint, part0, true})
	}
	visited := make(map[^classes.Object]bool, context.temp_allocator)
	queue := make([dynamic]^classes.Object, context.temp_allocator)
	visited[&root.object] = true
	append(&queue, &root.object)
	for cursor := 0; cursor < len(queue); cursor += 1 {
		from := queue[cursor]
		for edge in edges[from] {
			if visited[edge.other] || !classes.Is_Descendant_Of(edge.other, &model.object) {continue}
			if edge.joint.class == &classes.WeldConstraint_Class &&
			   !character_joint_weld_ready(
					   data_model,
					   cast(^classes.WeldConstraint)edge.joint,
				   ) {
				complete = false
				continue
			}
			visited[edge.other] = true
			part := cast(^classes.Part)edge.other
			part.joint_driven = true
			append(&queue, edge.other)
			append(
				&state.order,
				Character_Joint{edge.joint, cast(^classes.Part)from, part, edge.inverted},
			)
		}
	}
	return
}

joint_part_is_loose :: proc(object: ^classes.Object, workspace: ^classes.Object) -> bool {
	for node := object.parent; node != nil; node = node.parent {
		if node.destroyed || classes.Is_A(node, "CharacterModel") {return false}
		if node == workspace {return true}
	}
	return false
}

// Every group of parts that holds a motor, walked from its anchored parts, or from
// the part that leads when nothing is anchored.
loose_joints_build :: proc(
	data_model: ^DataModel,
	state: ^Character_Joints,
	workspace: ^Workspace,
) -> (
	complete: bool,
) {
	Joint_Edge :: struct {
		joint:    ^classes.Object,
		other:    ^classes.Object,
		inverted: bool,
	}
	complete = true
	registry := data_model.registry.classes
	motors := classes.Find_Class(registry, "Motor6D")
	if motors == nil || len(motors.instances) == 0 {return}
	edges := make(map[^classes.Object][dynamic]Joint_Edge, context.temp_allocator)
	leads := make([dynamic]^classes.Object, context.temp_allocator)
	follows := make(map[^classes.Object]bool, context.temp_allocator)
	for name in ([?]string{"Motor6D", "Weld", "WeldConstraint"}) {
		descriptor := classes.Find_Class(registry, name)
		if descriptor == nil {continue}
		for joint in descriptor.instances {
			if joint == nil || joint.destroyed {continue}
			part0, part1, ok := character_joint_parts(joint)
			if !ok ||
			   !classes.Is_Descendant_Of(joint, &workspace.object) ||
			   !joint_part_is_loose(part0, &workspace.object) ||
			   !joint_part_is_loose(part1, &workspace.object) {continue}
			if part0 not_in edges {edges[part0] = make([dynamic]Joint_Edge, context.temp_allocator)}
			if part1 not_in edges {edges[part1] = make([dynamic]Joint_Edge, context.temp_allocator)}
			append(&edges[part0], Joint_Edge{joint, part1, false})
			append(&edges[part1], Joint_Edge{joint, part0, true})
			if name == "Motor6D" {append(&leads, part0)}
			follows[part1] = true
		}
	}

	visited := make(map[^classes.Object]bool, context.temp_allocator)
	group := make([dynamic]^classes.Object, context.temp_allocator)
	queue := make([dynamic]^classes.Object, context.temp_allocator)
	placed := make(map[^classes.Object]bool, context.temp_allocator)
	physics := cast(^Physics)DataModel_Get_Service(data_model, "Physics")
	ownership := physics_ownership_context(physics)
	for lead in leads {
		if visited[lead] {continue}
		clear(&group)
		clear(&queue)
		visited[lead] = true
		append(&group, lead)
		for cursor := 0; cursor < len(group); cursor += 1 {
			if (cast(^classes.Part)group[cursor]).anchored {append(&queue, group[cursor])}
			for edge in edges[group[cursor]] {
				if visited[edge.other] {continue}
				visited[edge.other] = true
				append(&group, edge.other)
			}
		}
		if state.loose == .Remote {
			simulated_here := false
			for member in group {
				part := cast(^classes.Part)member
				remote := physics_remote_owned(physics, part, ownership)
				append(&state.owners, Joint_Part_Owner{part, remote})
				simulated_here |= !remote
			}
			if simulated_here {continue}
		}
		if len(queue) == 0 {
			root := lead
			for member in group {
				if !follows[member] {root = member; break}
			}
			append(&queue, root)
		}
		for part in queue {placed[part] = true}
		for cursor := 0; cursor < len(queue); cursor += 1 {
			from := queue[cursor]
			for edge in edges[from] {
				if placed[edge.other] {continue}
				if edge.joint.class == &classes.WeldConstraint_Class &&
				   !character_joint_weld_ready(
						   data_model,
						   cast(^classes.WeldConstraint)edge.joint,
					   ) {
					complete = false
					continue
				}
				placed[edge.other] = true
				part := cast(^classes.Part)edge.other
				part.joint_driven = true
				append(&queue, edge.other)
				append(
					&state.order,
					Character_Joint{edge.joint, cast(^classes.Part)from, part, edge.inverted},
				)
			}
		}
	}
	return
}

// Parts that no joint places any more follow physics and the network again.
loose_joints_release :: proc(registry: ^classes.Registry, workspace: ^Workspace) {
	for descriptor in registry.classes {
		for object in descriptor.instances {
			if object == nil {continue}
			if !classes.Is_A_Class(object, &classes.Part_Class) {break}
			part := cast(^classes.Part)object
			if part.joint_driven && joint_part_is_loose(object, &workspace.object) {
				part.joint_driven = false
			}
		}
	}
}

Character_Joints_Step :: proc(service: ^CharacterService, delta_time: f32) {
	if service == nil || service.data_model == nil || service.data_model.registry == nil {return}
	registry := service.data_model.registry.classes
	workspace := cast(^Workspace)DataModel_Get_Service(service.data_model, "Workspace")
	loose := loose_joints_mode(service.data_model, workspace)
	state := &service.joints
	structure := classes.Hierarchy_Structure_Epoch()
	if !state.built ||
	   state.loose != loose ||
	   state.structure != structure ||
	   state.revision != classes.Joint_Revision ||
	   loose_joints_owners_changed(service.data_model, state) {
		clear(&state.order)
		clear(&state.owners)
		if state.loose != .None && workspace != nil {loose_joints_release(registry, workspace)}
		state.loose = loose
		state.structure = structure
		state.revision = classes.Joint_Revision
		state.built = true
		motors := classes.Find_Class(registry, "Motor6D")
		characters := classes.Find_Class(registry, "CharacterModel")
		if motors != nil && len(motors.instances) > 0 && characters != nil {
			for object in characters.instances {
				if object == nil || object.destroyed {continue}
				complete := character_joints_build(
					service.data_model,
					state,
					cast(^classes.CharacterModel)object,
				)
				state.built = state.built && complete
			}
		}
		if loose != .None {
			complete := loose_joints_build(service.data_model, state, workspace)
			state.built = state.built && complete
		}
	}
	if motors := classes.Find_Class(registry, "Motor6D"); motors != nil {
		for object in motors.instances {
			if object == nil || object.destroyed {continue}
			classes.Motor6D_Ease(cast(^classes.Motor6D)object, delta_time)
		}
	}
	changed := false
	for item in state.order {
		relative :=
			item.joint.class == &classes.WeldConstraint_Class \
			? (cast(^classes.WeldConstraint)item.joint).pose \
			: classes.JointInstance_Relative(cast(^classes.JointInstance)item.joint)
		if item.inverted {relative = datatypes.CFrame_Inverse(relative)}
		target := datatypes.CFrame_Mul_CFrame(item.from.cframe, relative)
		if target == item.to.cframe {continue}
		item.to.cframe = target
		item.to.position = datatypes.CFrame_Position(target)
		classes.Render_Static_Part_Changed(item.to)
		changed = true
	}
	if changed {classes.Render_3D_Mark_Dirty()}
}
