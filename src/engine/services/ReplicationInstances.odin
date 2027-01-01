package services

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

// Sent when a client has every first value of an instance and may parent it.
Replication_Kind_Instance_Ready :: u8(54)
REPLICATION_READY_TIMEOUT :: f32(10)
REPLICATION_PLAYERS_ROOT :: "Players"

Replication_Parent :: struct {
	id:      u32,
	root:    u8,
	user_id: u32,
}

@(private = "file")
Root_Players :: u8(200)
@(private = "file")
Root_Player_Gui :: u8(201)
@(private = "file")
Root_Backpack :: u8(202)
@(private = "file")
Root_Starter_Gear :: u8(203)

replication_player_container :: proc(object: ^classes.Object) -> bool {
	return(
		object != nil &&
		(object.class == &PlayerGui_Class ||
				object.class == &Backpack_Class ||
				object.class == &StarterGear_Class ||
				object.class == &PlayerScripts_Class) \
	)
}

// The Player that holds an instance such as leaderstats, which everyone sees.
replication_player_of_child :: proc(
	service: ^ReplicatorService,
	object: ^classes.Object,
) -> ^Player {
	if service == nil ||
	   service.data_model == nil ||
	   object == nil ||
	   replication_player_container(object) {return nil}
	player := object.parent
	if player == nil || player.destroyed || player.class != &Player_Class {return nil}
	players := player.parent
	if players == nil ||
	   players.destroyed ||
	   players.class != &Players_Class ||
	   players.parent != &service.data_model.object {return nil}
	return cast(^Player)player
}

replication_parent_of :: proc(
	service: ^ReplicatorService,
	object: ^classes.Object,
) -> Replication_Parent {
	parent := object.parent
	if owner := replication_player_gui_owner(service, parent); owner != nil {
		root := Root_Player_Gui
		if parent.class == &Backpack_Class {root = Root_Backpack}
		if parent.class == &StarterGear_Class {root = Root_Starter_Gear}
		return {0, root, owner.user_id}
	}
	if player := replication_player_of_child(service, object); player != nil {
		return {0, Root_Players, player.user_id}
	}
	if id := replication_entity_id(service, parent); id != 0 {return {id = id}}
	if parent != nil {
		for name, index in REPLICATION_ROOT_NAMES {
			if parent.name == name {return {root = u8(index + 1)}}
		}
	}
	return {}
}

// What a peer knows about where an instance is. It is never 0.
replication_parent_key :: proc(service: ^ReplicatorService, object: ^classes.Object) -> u64 {
	if replication_root_service(service, object) {return 1}
	parent := replication_parent_of(service, object)
	if parent.root != 0 {return u64(1) << 63 | u64(parent.root) << 32 | u64(parent.user_id)}
	return u64(parent.id) + 1
}

replication_parent_root :: proc(name: string) -> u8 {
	for root, index in REPLICATION_ROOT_NAMES {
		if root == name {return u8(index + 1)}
	}
	switch name {
	case REPLICATION_PLAYERS_ROOT:
		return Root_Players
	case "PlayerGui":
		return Root_Player_Gui
	case "Backpack":
		return Root_Backpack
	case "StarterGear":
		return Root_Starter_Gear
	}
	return 0
}

replication_resolve_parent :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	parent: Replication_Parent,
) -> ^classes.Object {
	if parent.root == 0 {return replication_entity_object(service, parent.id)}
	if int(parent.root) <= len(REPLICATION_ROOT_NAMES) {
		return DataModel_Get_Service(service.data_model, REPLICATION_ROOT_NAMES[parent.root - 1])
	}
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if players == nil {return nil}
	if parent.root == Root_Players {
		player := Players_Find_By_User_Id(players, parent.user_id)
		if player == nil || player.destroyed {return nil}
		return &player.object
	}
	if !replication_uses_server_player_gui(service) ||
	   players.local_player == nil ||
	   parent.user_id != players.local_player.user_id {return nil}
	switch parent.root {
	case Root_Player_Gui:
		return PlayerGui_Prepare(players.local_player, L)
	case Root_Backpack:
		return Backpack_Prepare(players.local_player, L)
	case Root_Starter_Gear:
		return StarterGear_Prepare(players.local_player, L)
	}
	return nil
}

replication_sync_player_children :: proc(service: ^ReplicatorService) {
	players := DataModel_Get_Service(service.data_model, "Players")
	if players == nil {return}
	for player in players.children {
		if player == nil || player.destroyed || player.class != &Player_Class {continue}
		for child in player.children {
			if !replication_player_container(child) {replication_sync_tree(service, child)}
		}
	}
}

replication_send_ready :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	id: u32,
) -> bool {
	bytes: [dynamic]u8
	defer delete(bytes)
	replication_put_u32(&bytes, id)
	return replication_send(service, connection.peer, Replication_Kind_Instance_Ready, bytes[:])
}

// A character is bound to its player part by part, so its tree is never held back.
replication_in_character :: proc(object: ^classes.Object) -> bool {
	for current := object; current != nil; current = current.parent {
		if classes.Is_A(current, "CharacterModel") {return true}
	}
	return false
}

replication_hold_parent :: proc(
	service: ^ReplicatorService,
	entity: ^Replication_Entity,
	parent: Replication_Parent,
) {
	entity.waiting = true
	entity.waiting_parent = parent
	entity.waiting_since = service.clock
	service.waiting_count += 1
}

replication_release_parent :: proc(service: ^ReplicatorService, entity: ^Replication_Entity) {
	if !entity.waiting {return}
	entity.waiting = false
	service.waiting_count = max(0, service.waiting_count - 1)
}

replication_attach_ready :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	entity: ^Replication_Entity,
) {
	if entity == nil || !entity.waiting || !entity.ready {return}
	object := entity.object
	if object == nil || object.destroyed {
		replication_release_parent(service, entity)
		return
	}
	target := entity.waiting_parent
	parent := replication_resolve_parent(service, L, target)
	if parent == nil || parent.destroyed {return}
	if target.root == 0 {
		holder := replication_entity_by_id(service, target.id)
		if holder != nil && holder.waiting {
			append(&holder.waiting_children, entity.id)
			return
		}
	}
	replication_release_parent(service, entity)
	children := entity.waiting_children
	entity.waiting_children = nil
	defer delete(children)
	replication_parent_in_order(object, parent, entity.id)
	if classes.Is_A(object, "Part") {Physics_Request_Sync_For_Data_Model(service.data_model)}
	for id in children {
		if child := replication_entity_by_id(service, id);
		   child != nil {replication_attach_ready(service, L, child)}
	}
}

// Instances can be ready in another order than the server made them in.
replication_parent_in_order :: proc(object, parent: ^classes.Object, id: u32) {
	index := len(parent.children)
	for index > 0 {
		sibling := parent.children[index - 1]
		if sibling == nil || sibling.network_id <= id {break}
		index -= 1
	}
	classes.Set_Parent(object, parent, index)
}

replication_receive_ready :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote {return}
	id := replication_read_u32(reader)
	if !reader.valid {return}
	entity := replication_entity_by_id(service, id)
	if entity == nil {return}
	entity.ready = true
	replication_attach_ready(service, L, entity)
}

replication_attach_overdue :: proc(service: ^ReplicatorService, L: ^vm.State) {
	if service.mode != .Client || service.waiting_count == 0 || L == nil {return}
	if service.clock - service.waiting_checked < 1 {return}
	service.waiting_checked = service.clock
	overdue: [dynamic]u32
	defer delete(overdue)
	for entity in service.entity_list {
		if entity.waiting &&
		   !entity.ready &&
		   service.clock - entity.waiting_since > REPLICATION_READY_TIMEOUT {
			append(&overdue, entity.id)
		}
	}
	for id in overdue {
		if entity := replication_entity_by_id(service, id); entity != nil {
			entity.ready = true
			replication_attach_ready(service, L, entity)
		}
	}
}

replication_receive_move :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	entity: ^Replication_Entity,
	target: Replication_Parent,
) {
	object := entity.object
	parent := replication_resolve_parent(service, L, target)
	if object == nil || object.destroyed || parent == nil || parent.destroyed {return}
	holder: ^Replication_Entity
	if target.root == 0 {holder = replication_entity_by_id(service, target.id)}
	if entity.waiting || (holder != nil && holder.waiting) {
		if !entity.waiting {replication_hold_parent(service, entity, target)}
		entity.waiting_parent = target
		classes.Set_Parent(object, nil)
		replication_attach_ready(service, L, entity)
		return
	}
	if object.parent == parent {return}
	classes.Set_Parent(object, parent)
	classes.Object_Fire_Property_Changed(object, "Parent", L)
	if classes.Is_A(object, "Part") {Physics_Request_Sync_For_Data_Model(service.data_model)}
}

// Every instance is removed by its own message, so one that is still known here has moved
// away on the server and its new parent is about to arrive.
replication_keep_entities :: proc(service: ^ReplicatorService, object: ^classes.Object) {
	for index := len(object.children) - 1; index >= 0; index -= 1 {
		if index >= len(object.children) {continue}
		child := object.children[index]
		if child == nil || child.destroyed {continue}
		if entity := replication_entity(service, child); entity != nil {
			if !entity.waiting {replication_hold_parent(service, entity, {})}
			entity.ready = true
			classes.Set_Parent(child, nil)
		} else {
			replication_keep_entities(service, child)
		}
	}
}

Replication_Part_Values :: struct {
	cframe:       datatypes.CFrame,
	size:         datatypes.Vector3,
	color:        datatypes.Color3,
	transparency: f64,
	anchored:     bool,
	can_collide:  bool,
	material:     enums.Material,
	shape:        enums.PartType,
}

replication_part_values :: proc(part: ^classes.Part) -> Replication_Part_Values {
	return {
		part.cframe,
		part.size,
		part.color,
		part.transparency,
		part.anchored,
		part.can_collide,
		part.material,
		part.shape,
	}
}

replication_property_watched :: proc(object: ^classes.Object) -> bool {
	return(
		object.event_state != nil &&
		(classes.Object_Has_Changed_Signal(object) ||
				len(object.event_state.property_signals) > 0) \
	)
}

// Handlers can destroy the instance, so it is looked up again for every signal.
replication_fire_part_changes :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	id: u32,
	before: Replication_Part_Values,
	renamed: bool = false,
) {
	entity := replication_entity_by_id(service, id)
	if entity == nil || entity.object == nil || entity.object.destroyed {return}
	after := replication_part_values(cast(^classes.Part)entity.object)
	names: [dynamic; 11]string
	if before.cframe != after.cframe {
		append(&names, "CFrame")
		if datatypes.CFrame_Position(before.cframe) !=
		   datatypes.CFrame_Position(after.cframe) {append(&names, "Position")}
	}
	if before.size != after.size {append(&names, "Size")}
	if before.color != after.color {append(&names, "Color")}
	if before.transparency != after.transparency {append(&names, "Transparency")}
	if before.anchored != after.anchored {append(&names, "Anchored")}
	if before.can_collide != after.can_collide {append(&names, "CanCollide")}
	if before.material != after.material {append(&names, "Material")}
	if before.shape != after.shape {append(&names, "Shape")}
	if renamed {append(&names, "Name")}
	for name in names {
		object := replication_entity_object(service, id)
		if object == nil || object.destroyed {return}
		classes.Object_Fire_Property_Changed(object, name, L)
	}
}

// Instances made this frame get their id and reach the peers before the message that
// carries them.
remote_prepare_instances :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	instance: ^classes.Object,
	first, last: int,
	target: ^Replication_Transport_Peer,
) {
	if service.mode != .Server || service.sync_active {return}
	objects: [dynamic]^classes.Object
	defer delete(objects)
	if instance != nil {append(&objects, instance)}
	for index in first ..= last {remote_collect_instances(L, index, 0, &objects)}
	for object in objects {
		if object == nil || object.destroyed || !replication_in_scope(service, object) {continue}
		replication_register_with_parents(service, object)
		if replication_entity(service, object) == nil {continue}
		for &connection in service.peers {
			if connection.peer == nil ||
			   connection.detached ||
			   !connection.handshake_complete ||
			   (target != nil && connection.peer != target) ||
			   !connection.scene_ready_sent {continue}
			x, y, z, focus := replication_focus(service, &connection)
			replication_introduce(service, &connection, object, x, y, z, focus)
		}
	}
}

@(private = "file")
remote_collect_instances :: proc(
	L: ^vm.State,
	index, depth: int,
	objects: ^[dynamic]^classes.Object,
) {
	if depth > 8 || len(objects) > 256 {return}
	#partial switch vm.TypeOf(L, index) {
	case .Table:
		if !vm.CheckStack(L, 8) {return}
		table_index := vm.StackTop(L) + index + 1 if index < 0 else index
		top := vm.StackTop(L)
		defer vm.SetStackTop(L, top)
		vm.PushNil(L)
		for count := 0; count < 256 && vm.Next(L, table_index); count += 1 {
			remote_collect_instances(L, vm.StackTop(L), depth + 1, objects)
			vm.Pop(L)
		}
	case .Userdata:
		binding := vm.UserdataBindingOf(L, index)
		if binding == nil || binding.name != "Instance" {return}
		object := cast(^classes.Object)vm.UserdataValue(L, index)
		if object != nil && !object.destroyed && object.class != &Player_Class {
			append(objects, object)
		}
	}
}

@(private = "file")
replication_register_with_parents :: proc(
	service: ^ReplicatorService,
	object: ^classes.Object,
) {
	if object == nil ||
	   object.destroyed ||
	   object.class == &Player_Class ||
	   replication_player_container(object) ||
	   replication_root_service(service, object) ||
	   object == &service.data_model.object {return}
	if replication_entity_id(service, object) != 0 {return}
	replication_register_with_parents(service, object.parent)
	if replication_class_known(service, classes.Get_Class_Name(object)) &&
	   !service.suppressed[object] {_ = replication_register(service, object)}
}

// Sends an instance and everything above it that the peer doesn't have yet.
@(private = "file")
replication_introduce :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	object: ^classes.Object,
	x, y, z: f64,
	focus: bool,
) {
	item := replication_entity(service, object)
	if item == nil || replication_root_service(service, object) {return}
	if connection.known[item.id] != 0 && connection.initialized[item.id] {return}
	if object.parent != nil {
		replication_introduce(service, connection, object.parent, x, y, z, focus)
	}
	if connection.known[item.id] == 0 {
		_ = replication_spawn_entity(service, connection, object, x, y, z, focus)
	}
	if connection.known[item.id] != 0 {
		_ = replication_initialise_entity(service, connection, item)
	}
}
