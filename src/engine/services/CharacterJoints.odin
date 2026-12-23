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

Character_Joints_Step :: proc(service: ^CharacterService) {
	if service == nil || service.data_model == nil || service.data_model.registry == nil {return}
	registry := service.data_model.registry.classes
	state := &service.joints
	structure := classes.Hierarchy_Structure_Epoch()
	if !state.built || state.structure != structure || state.revision != classes.Joint_Revision {
		clear(&state.order)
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
