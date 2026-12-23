package services

import classes "../classes"
import vm "../vm"

Character_Release :: enum u8 {
	Unloaded,
	Released,
	Left,
}

character_assignment_error :: proc(
	service: ^CharacterService,
	player: ^Player,
	object: ^classes.Object,
) -> string {
	if service == nil || service.data_model == nil || player == nil || player.destroyed {
		return "Player.Character requires a player in the game"
	}
	if !character_service_has_authority(service) {
		return "Player.Character can only be set by the server"
	}
	if object == nil {return ""}
	if object.destroyed ||
	   (object.class != &classes.Model_Class && object.class != &classes.CharacterModel_Class) {
		return "Player.Character must be a Model or nil"
	}
	root := classes.Find_First_Child(object, "HumanoidRootPart")
	if root == nil || !classes.Is_A_Class(root, &classes.Part_Class) {
		return "Player.Character needs a Part named HumanoidRootPart directly inside the model"
	}
	workspace := DataModel_Get_Service(service.data_model, "Workspace")
	if workspace == nil ||
	   (object.parent != nil && !classes.Is_Descendant_Of(object, workspace)) {
		return "Player.Character must be in Workspace or have no parent; clone a stored model first"
	}
	for parent := object.parent; parent != nil; parent = parent.parent {
		if parent.class == &classes.CharacterModel_Class {
			return "Player.Character can't be inside another character"
		}
	}
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if players == nil {return "Player.Character requires a player in the game"}
	for child in players.children {
		if child == nil || child.destroyed || child.class != &Player_Class {continue}
		other := cast(^Player)child
		if other != player && other.character != nil && &other.character.object == object {
			return "Player.Character already belongs to another player"
		}
	}
	return ""
}

character_service_has_authority :: proc(service: ^CharacterService) -> bool {
	if character_service_singleplayer(service.data_model) {return true}
	replicator := cast(^ReplicatorService)DataModel_Get_Service(
		service.data_model,
		"ReplicatorService",
	)
	return replicator != nil && replicator.mode == .Server
}

character_destroy_capsule :: proc(data_model: ^DataModel, model: ^classes.CharacterModel) {
	controller := classes.CharacterController_From_Model(model)
	if controller == nil {return}
	collision := classes.CharacterController_Find(controller, "CollisionController")
	if collision == nil {return}
	physics := cast(^Physics)DataModel_Get_Service(data_model, "Physics")
	if physics == nil {return}
	Physics_Destroy_Character_Capsule(physics, cast(^classes.CollisionController)collision)
}

character_forget_bodies :: proc(physics: ^Physics, object: ^classes.Object) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if classes.Is_A_Class(child, &classes.Part_Class) {
			part := cast(^classes.Part)child
			physics_forget_part(physics, part)
			part.part_index = -1
		}
		character_forget_bodies(physics, child)
	}
}

character_detach_camera :: proc(
	data_model: ^DataModel,
	player: ^Player,
	model: ^classes.CharacterModel,
) {
	players := cast(^Players)DataModel_Get_Service(data_model, "Players")
	if players == nil || player != players.local_player {return}
	workspace := cast(^Workspace)DataModel_Get_Service(data_model, "Workspace")
	if workspace != nil &&
	   workspace.current_camera != nil &&
	   workspace.current_camera.CameraSubject == &model.object {
		classes.Camera_Set_Subject_Pending(workspace.current_camera, true)
		workspace.current_camera.CameraSubject = nil
	}
}

character_promote :: proc(
	data_model: ^DataModel,
	object: ^classes.Object,
	owner_user_id: u32,
) -> ^classes.CharacterModel {
	was_plain := object.class == &classes.Model_Class
	model := classes.CharacterModel_From_Model(object)
	if model == nil {return nil}
	model.owner_user_id = owner_user_id
	if was_plain {
		physics := cast(^Physics)DataModel_Get_Service(data_model, "Physics")
		if physics != nil {
			character_forget_bodies(physics, object)
			physics.weld_groups_dirty = true
			Physics_Request_Sync(physics)
		}
	}
	return model
}

character_demote :: proc(data_model: ^DataModel, model: ^classes.CharacterModel) {
	if model == nil || model.destroyed {return}
	character_destroy_capsule(data_model, model)
	controller := classes.CharacterController_From_Model(model)
	if controller != nil {controller.ragdoll = false}
	classes.CharacterModel_To_Model(model)
	Physics_Request_Sync_For_Data_Model(data_model)
}

CharacterService_Assign :: proc(
	service: ^CharacterService,
	player: ^Player,
	object: ^classes.Object,
) {
	data_model := service.data_model
	registry := data_model.registry
	L := registry.vm_state.L
	previous := player.character
	if previous != nil && previous.destroyed {previous = nil}
	if previous == nil && object == nil {return}
	if previous != nil && &previous.object == object {return}

	replicator: ^ReplicatorService
	if !character_service_singleplayer(data_model) {
		replicator = cast(^ReplicatorService)DataModel_Get_Service(data_model, "ReplicatorService")
	}
	previous_id := previous != nil ? previous.network_id : 0
	player.ragdoll = false
	player.respawn_timer = 0
	player.move_direction = {}
	player.jump_queued = false
	player.vertical_speed = 0

	model: ^classes.CharacterModel
	controller_provided := false
	if object != nil {
		controller_provided = classes.Find_Child(object, "CharacterController") != nil
		model = character_promote(data_model, object, player.user_id)
		if model == nil {return}
		character_service_install_starter_character_scripts(data_model, model)
		if object.parent == nil {
			classes.Set_Parent(object, DataModel_Get_Service(data_model, "Workspace"))
		}
		when !#config(FORCE_LEGACY_CHARACTERS, false) {
			classes.CharacterController_Build(registry.classes, L, model)
			if !controller_provided {
				StarterPlayer_Apply_Character(
					data_model,
					classes.CharacterController_From_Model(model),
				)
			}
		}
		classes.Model_Pivot_To(&model.model, classes.Model_Get_Pivot(&model.model))
		player.ground_y = f32(classes.CharacterModel_Root(model).cframe.y)
	}
	if previous != nil {character_detach_camera(data_model, player, previous)}
	if replicator != nil {
		if previous != nil {
			if entity := replication_entity(replicator, classes.CharacterModel_Root(previous));
			   entity != nil {replication_set_ownership(replicator, entity, 0, false)}
		}
		if model != nil {
			_ = replication_register(replicator, object)
			root := classes.CharacterModel_Root(model)
			entity := replication_entity_by_id(
				replicator,
				replication_register(replicator, &root.object),
			)
			if entity != nil {replication_set_ownership(replicator, entity, player.user_id, false)}
		}
		character_send_assignment(
			replicator,
			player,
			previous_id,
			object != nil ? object.network_id : 0,
			.Released,
		)
	}
	Player_Set_Character(player, L, model)
	if previous != nil && !previous.destroyed && player.character != previous {
		character_demote(data_model, previous)
	}
	if model != nil && player.character == model {
		character_service_bind_local_camera(service, player, model)
	}
}

character_send_assignment :: proc(
	service: ^ReplicatorService,
	player: ^Player,
	previous_id, next_id: u32,
	release: Character_Release,
) {
	if service == nil || service.mode != .Server || player == nil {return}
	payload: [dynamic]u8
	defer delete(payload)
	replication_put_u32(&payload, player.user_id)
	replication_put_u32(&payload, previous_id)
	replication_put_u32(&payload, next_id)
	append(&payload, u8(release))
	for &connection in service.peers {
		if connection.handshake_complete && !connection.detached && connection.peer != nil {
			_ = replication_send(
				service,
				connection.peer,
				Replication_Kind_Character_Assignment,
				payload[:],
				true,
			)
		}
	}
}

character_receive_assignment :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote || !service.handshake_complete {return}
	user_id := replication_read_u32(reader)
	previous_id := replication_read_u32(reader)
	next_id := replication_read_u32(reader)
	release := replication_read_u8(reader)
	if !reader.valid ||
	   reader.offset != len(reader.data) ||
	   release > u8(max(Character_Release)) {
		reader.valid = false
		return
	}
	data_model := service.data_model
	players := cast(^Players)DataModel_Get_Service(data_model, "Players")
	if players == nil {return}
	player := Players_Find_By_User_Id(players, user_id)
	previous := character_replicated_model(service, previous_id)
	next := character_replicated_model(service, next_id)

	if player != nil && player.character != nil && &player.character.object != next {
		character_detach_camera(data_model, player, player.character)
		if next == nil {Player_Set_Character(player, L, nil)}
	}
	if next != nil && !next.destroyed {
		model := character_promote(data_model, next, user_id)
		if model != nil && classes.CharacterModel_Root(model) != nil {
			CharacterService_Bind(data_model, model, L)
		}
	}
	if previous != nil && previous.class == &classes.CharacterModel_Class {
		character := cast(^classes.CharacterModel)previous
		if Character_Release(release) == .Released {
			character_demote(data_model, character)
		} else {
			character_destroy_capsule(data_model, character)
		}
	}
	if Character_Release(release) == .Left && player != nil && player != players.local_player {
		Players_Remove(players, L, player)
	}
}

character_replicated_model :: proc(service: ^ReplicatorService, id: u32) -> ^classes.Object {
	object := replication_entity_object(service, id)
	if object == nil || object.destroyed {return nil}
	if object.class != &classes.Model_Class && object.class != &classes.CharacterModel_Class {
		return nil
	}
	return object
}
