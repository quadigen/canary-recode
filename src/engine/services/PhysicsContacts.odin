package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import signals "../signals"
import tracy "../util/odin-tracy"
import vm "../vm"

Pending_Contact_Kind :: enum u8 {
	Added,
	Removed,
}

Pending_Contact :: struct {
	kind:         Pending_Contact_Kind,
	body1, body2: kineffi.JPH_BodyID,
	manifold:     kineffi.JPH_ContactManifoldData,
}

Contact_Pair_Key :: [2]kineffi.JPH_BodyID

pending_contacts: [dynamic]Pending_Contact

contact_pair_key :: proc(a, b: kineffi.JPH_BodyID) -> Contact_Pair_Key {
	return a < b ? {a, b} : {b, a}
}

physics_on_contact_added :: proc "c" (
	body1: kineffi.JPH_BodyID,
	body2: kineffi.JPH_BodyID,
	manifold: ^kineffi.JPH_ContactManifoldData,
) {
	context = tracy.DefaultContext()
	contact := Pending_Contact {
		kind  = .Added,
		body1 = body1,
		body2 = body2,
	}
	if manifold != nil {contact.manifold = manifold^}
	append(&pending_contacts, contact)
}

physics_on_contact_removed :: proc "c" (
	body1: kineffi.JPH_BodyID,
	body2: kineffi.JPH_BodyID,
	sub_shape1: u32,
	sub_shape2: u32,
) {
	context = tracy.DefaultContext()
	append(&pending_contacts, Pending_Contact{kind = .Removed, body1 = body1, body2 = body2})
}

part_touched :: proc(part, other: ^classes.Part, L: ^vm.State) {
	if part == nil ||
	   other == nil ||
	   L == nil ||
	   part.touched == nil ||
	   part.destroyed ||
	   other.destroyed ||
	   !part.can_touch ||
	   !other.can_touch {return}
	classes.Push_Object(L, &other.object)
	signals.Fire(L, part.touched, 1)
	vm.Pop(L)
}

Contact_Info :: struct {
	points:            [4]datatypes.Vector3,
	point_count:       int,
	normal:            datatypes.Vector3,
	penetration:       f64,
	relative_velocity: datatypes.Vector3,
}

contact_info_from_manifold :: proc(manifold: ^kineffi.JPH_ContactManifoldData) -> Contact_Info {
	info := Contact_Info {
		normal            = {f64(manifold.normal.x), f64(manifold.normal.y), f64(manifold.normal.z)},
		penetration       = f64(manifold.penetrationDepth),
		relative_velocity = {
			f64(manifold.relativeVelocity.x),
			f64(manifold.relativeVelocity.y),
			f64(manifold.relativeVelocity.z),
		},
		point_count       = int(min(manifold.numContactPoints, 4)),
	}
	for i in 0 ..< info.point_count {
		point := manifold.contactPoints[i]
		info.points[i] = {point.x, point.y, point.z}
	}
	return info
}

contact_info_flipped :: proc(info: Contact_Info) -> Contact_Info {
	result := info
	result.normal = {-info.normal.x, -info.normal.y, -info.normal.z}
	result.relative_velocity = {
		-info.relative_velocity.x,
		-info.relative_velocity.y,
		-info.relative_velocity.z,
	}
	return result
}

contact_info_position :: proc(info: Contact_Info) -> datatypes.Vector3 {
	if info.point_count == 0 {return {}}
	sum: datatypes.Vector3
	for i in 0 ..< info.point_count {
		sum.x += info.points[i].x
		sum.y += info.points[i].y
		sum.z += info.points[i].z
	}
	n := f64(info.point_count)
	return {sum.x / n, sum.y / n, sum.z / n}
}

Push_Contact_Info :: proc(L: ^vm.State, info: Contact_Info) {
	vm.NewTable(L, 0, 6)
	datatypes.Push_Vector3(L, contact_info_position(info))
	vm.SetField(L, -2, "Position")
	datatypes.Push_Vector3(L, info.normal)
	vm.SetField(L, -2, "Normal")
	vm.PushNumber(L, info.penetration)
	vm.SetField(L, -2, "PenetrationDepth")
	datatypes.Push_Vector3(L, info.relative_velocity)
	vm.SetField(L, -2, "RelativeVelocity")
	approach :=
		info.relative_velocity.x * info.normal.x +
		info.relative_velocity.y * info.normal.y +
		info.relative_velocity.z * info.normal.z
	vm.PushNumber(L, max(0, -approach))
	vm.SetField(L, -2, "ImpactSpeed")
	vm.NewTable(L, info.point_count, 0)
	for i in 0 ..< info.point_count {
		datatypes.Push_Vector3(L, info.points[i])
		vm.SetArrayValue(L, -2, i + 1)
	}
	vm.SetField(L, -2, "Points")
	vm.SetReadOnly(L, -1)
}

part_collision_began :: proc(part, other: ^classes.Part, info: Contact_Info, L: ^vm.State) {
	if part == nil || other == nil || L == nil || part.destroyed || other.destroyed {return}
	if !part.can_touch || !other.can_touch {return}
	signal := classes.Part_Collision_Signal(part, "CollisionBegan")
	if signal == nil {return}
	classes.Push_Object(L, &other.object)
	Push_Contact_Info(L, info)
	signals.Fire(L, signal, 2)
	vm.Pop(L, 2)
}

part_collision_ended :: proc(part, other: ^classes.Part, L: ^vm.State) {
	if part == nil || other == nil || L == nil || part.destroyed || other.destroyed {return}
	if !part.can_touch || !other.can_touch {return}
	for key in ([]string{"TouchEnded", "CollisionEnded"}) {
		signal := classes.Part_Collision_Signal(part, key)
		if signal == nil || part.destroyed || other.destroyed {continue}
		classes.Push_Object(L, &other.object)
		signals.Fire(L, signal, 1)
		vm.Pop(L)
	}
}

physics_pair_has_character :: proc(service: ^Physics, key: Contact_Pair_Key) -> bool {
	return service.character_bodies[key[0]] || service.character_bodies[key[1]]
}

physics_contacts_body_removed :: proc(service: ^Physics, body_id: kineffi.JPH_BodyID) {
	if service == nil || len(service.active_contacts) == 0 {return}
	service.removed_contact_bodies[body_id] = service.body_to_part[body_id]
}

physics_contacts_forget_part :: proc(service: ^Physics, part: ^classes.Part) {
	if service == nil || part == nil {return}
	for body_id, owner in service.removed_contact_bodies {
		if owner == part {service.removed_contact_bodies[body_id] = nil}
	}
}

physics_contact_body_part :: proc(service: ^Physics, body_id: kineffi.JPH_BodyID) -> ^classes.Part {
	if owner, removed := service.removed_contact_bodies[body_id]; removed {return owner}
	return physics_part_for_body(service, body_id)
}

physics_end_removed_body_contacts :: proc(service: ^Physics, L: ^vm.State) {
	if len(service.removed_contact_bodies) == 0 {return}
	ended: [dynamic]Contact_Pair_Key
	defer delete(ended)
	for key in service.active_contacts {
		if key[0] in service.removed_contact_bodies || key[1] in service.removed_contact_bodies {
			append(&ended, key)
		}
	}
	for key in ended {
		delete_key(&service.active_contacts, key)
		delete_key(&service.dormant_contacts, key)
		if physics_pair_has_character(service, key) {continue}
		a := physics_contact_body_part(service, key[0])
		b := physics_contact_body_part(service, key[1])
		if a == nil || b == nil || a == b {continue}
		part_collision_ended(a, b, L)
		part_collision_ended(b, a, L)
	}
}

physics_contact_added :: proc(service: ^Physics, contact: ^Pending_Contact, L: ^vm.State) {
	if contact.body1 in service.removed_contact_bodies ||
	   contact.body2 in service.removed_contact_bodies {return}
	key := contact_pair_key(contact.body1, contact.body2)
	previous := service.active_contacts[key]
	service.active_contacts[key] = previous + 1
	woke := false
	if key in service.dormant_contacts {
		delete_key(&service.dormant_contacts, key)
		woke = true
	}
	a := physics_part_for_body(service, contact.body1)
	b := physics_part_for_body(service, contact.body2)
	if a == nil || b == nil || a == b {return}
	part_touched(a, b, L)
	part_touched(b, a, L)
	if previous > 0 || woke || physics_pair_has_character(service, key) {return}
	info := contact_info_from_manifold(&contact.manifold)
	part_collision_began(a, b, info, L)
	part_collision_began(b, a, contact_info_flipped(info), L)
}

physics_contact_removed :: proc(service: ^Physics, contact: ^Pending_Contact, L: ^vm.State) {
	key := contact_pair_key(contact.body1, contact.body2)
	count, found := service.active_contacts[key]
	if !found || key in service.dormant_contacts {return}
	if count > 1 {
		service.active_contacts[key] = count - 1
		return
	}
	if physics_pair_sleeping(service, key) {
		service.active_contacts[key] = 0
		service.dormant_contacts[key] = 0
		return
	}
	physics_end_contact_pair(service, key, L)
}

physics_end_contact_pair :: proc(service: ^Physics, key: Contact_Pair_Key, L: ^vm.State) {
	delete_key(&service.active_contacts, key)
	delete_key(&service.dormant_contacts, key)
	if physics_pair_has_character(service, key) {return}
	a := physics_part_for_body(service, key[0])
	b := physics_part_for_body(service, key[1])
	if a == nil || b == nil || a == b {return}
	part_collision_ended(a, b, L)
	part_collision_ended(b, a, L)
}

physics_body_awake :: proc(service: ^Physics, body_id: kineffi.JPH_BodyID) -> bool {
	return kineffi.JPH_BodyInterface_IsActive(service.system.body_interface, body_id) != 0
}

physics_body_present :: proc(service: ^Physics, body_id: kineffi.JPH_BodyID) -> bool {
	return kineffi.JPH_BodyInterface_IsAdded(service.system.body_interface, body_id) != 0
}

physics_pair_sleeping :: proc(service: ^Physics, key: Contact_Pair_Key) -> bool {
	if service.system.body_interface == nil {return false}
	if !physics_body_present(service, key[0]) || !physics_body_present(service, key[1]) {return false}
	return !physics_body_awake(service, key[0]) && !physics_body_awake(service, key[1])
}

PHYSICS_DORMANT_CONTACT_AWAKE_DRAINS :: 2

physics_resolve_dormant_contacts :: proc(service: ^Physics, L: ^vm.State) {
	if len(service.dormant_contacts) == 0 || service.system.body_interface == nil {return}
	separated: [dynamic]Contact_Pair_Key
	defer delete(separated)
	for key, &awake_drains in service.dormant_contacts {
		if physics_pair_sleeping(service, key) {
			awake_drains = 0
			continue
		}
		awake_drains += 1
		if awake_drains >= PHYSICS_DORMANT_CONTACT_AWAKE_DRAINS {append(&separated, key)}
	}
	for key in separated {physics_end_contact_pair(service, key, L)}
}

Physics_Drain_Contacts :: proc(service: ^Physics) {
	if service == nil || service.contact_listener == nil {return}
	procs := kineffi.JPH_ContactListener_Procs {
		OnContactAdded   = physics_on_contact_added,
		OnContactRemoved = physics_on_contact_removed,
	}
	for {
		handled := kineffi.JPH_ContactListener_PollEvents(service.contact_listener, &procs, 64)
		if handled < 64 {break}
	}
	drained_bodies := make([dynamic]kineffi.JPH_BodyID, 0, len(service.removed_contact_bodies))
	for body_id in service.removed_contact_bodies {append(&drained_bodies, body_id)}
	defer {
		for body_id in drained_bodies {delete_key(&service.removed_contact_bodies, body_id)}
		delete(drained_bodies)
	}
	L: ^vm.State
	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.vm_state != nil &&
	   service.data_model.registry.vm_state.L != nil {
		L = service.data_model.registry.vm_state.L
	}
	if L == nil {
		clear(&pending_contacts)
		return
	}
	physics_end_removed_body_contacts(service, L)
	queue := pending_contacts
	pending_contacts = nil
	for &contact in queue {
		switch contact.kind {
		case .Added:
			physics_contact_added(service, &contact, L)
		case .Removed:
			physics_contact_removed(service, &contact, L)
		}
	}
	delete(queue)
	physics_resolve_dormant_contacts(service, L)
}

Deformable_Contact_Key :: [2]datatypes.UniqueId
Deformable_Contact :: struct {
	object: ^classes.Object,
	root:   ^classes.Part,
}

physics_has_deformables :: proc(service: ^Physics) -> bool {
	for name in ([]string{"Cloth", "SoftBody"}) {
		if descriptor := classes.Find_Class(service.signal_registry, name);
		   descriptor != nil && len(descriptor.instances) > 0 {return true}
	}
	return false
}

physics_collect_character_capsules :: proc(service: ^Physics, workspace: ^classes.Object) {
	clear(&service.character_capsules)
	if !physics_has_deformables(service) {return}
	controllers := classes.Find_Class(service.signal_registry, "CollisionController")
	if controllers == nil {return}
	for instance in controllers.instances {
		if instance == nil ||
		   instance.destroyed ||
		   !classes.Is_A_Class(instance.parent, &classes.CharacterController_Class) ||
		   !classes.Is_Descendant_Of(instance, workspace) {continue}
		controller := cast(^classes.CollisionController)instance
		if !controller.body_created {continue}
		root := classes.CharacterController_Root(cast(^classes.CharacterController)instance.parent)
		if root != nil && !root.destroyed {service.character_capsules[controller.body_id] = root}
	}
}

physics_report_deformable_contact :: proc(
	service: ^Physics,
	object: ^classes.Object,
	body_id: kineffi.JPH_BodyID,
) {
	root := service.character_capsules[body_id]
	if root == nil &&
	   object.class == &classes.Cloth_Class {root = physics_part_for_body(service, body_id)}
	if root == nil || root.destroyed || !root.can_touch {return}
	key := Deformable_Contact_Key{object.unique_id, root.unique_id}
	service.deformable_contacts[key] = {object, root}
}

physics_fire_deformable_touched :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	root: ^classes.Part,
) {
	if L == nil || object.destroyed || root.destroyed || !root.can_touch {return}
	signal: ^signals.Signal
	if object.class == &classes.Cloth_Class {
		signal = (cast(^classes.Cloth)object).touched
	} else {
		signal = (cast(^classes.SoftBody)object).touched
	}
	if signal != nil {
		classes.Push_Object(L, &root.object)
		signals.Fire(L, signal, 1)
		vm.Pop(L)
	}
	if root.touched != nil && !root.destroyed && !object.destroyed && root.can_touch {
		classes.Push_Object(L, object)
		signals.Fire(L, root.touched, 1)
		vm.Pop(L)
	}
}

physics_drain_deformable_contacts :: proc(service: ^Physics) {
	for key, contact in service.deformable_contacts {
		if key in service.previous_deformable_contacts {continue}
		physics_fire_deformable_touched(
			service.signal_registry.vm_state.L,
			contact.object,
			contact.root,
		)
	}
	service.previous_deformable_contacts, service.deformable_contacts =
		service.deformable_contacts, service.previous_deformable_contacts
	clear(&service.deformable_contacts)
}
