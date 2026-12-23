package services
// wire:service

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:time"

Player_Class := classes.Class_Info {
	name   = "Player",
	parent = &classes.Instance_Class,
}
Players_Class := classes.Class_Info {
	name   = "Players",
	parent = &Service_Class,
}

Player :: struct {
	using object:         classes.Object,
	user_id:              u32,
	team:                 ^Team,
	team_color:           datatypes.Color3,
	neutral:              bool,
	character:            ^classes.CharacterModel,
	character_added:      ^signals.Signal,
	character_removing:   ^signals.Signal,
	character_generation: u64,
	move_direction:       datatypes.Vector3,
	network_ping:         f64,
	jump_queued:          bool,
	input_sequence:       u32,
	ground_y:             f32,
	vertical_speed:       f32,
	walk_speed:           f32,
	jump_power:           f32,
	ragdoll:              bool,
	respawn_timer:        f32,
	replication_focus:    ^classes.Object,
	stream_point:         datatypes.Vector3,
	stream_until:         time.Tick,
	stream_active:        bool,
	scene_name:           string,
	scene_teleport:       string,
	scene_teleport_pending: bool,
	scene_teleport_data_ref: i32,
}

player_clear_reference :: proc(holder: ^classes.Object, released: ^classes.Object) {
	player := cast(^Player)holder
	if player.replication_focus == released {player.replication_focus = nil}
	if player.team != nil && &player.team.object == released {
		player.team = nil
		player.neutral = true
	}
}

Player_Set_Team :: proc(player: ^Player, team: ^Team) {
	if player == nil {return}
	if team == nil || team.destroyed {
		player.team = nil
		player.neutral = true
		return
	}
	player.team = team
	player.team_color = team.team_color
	player.neutral = false
}

player_set_team_color :: proc(player: ^Player, color: datatypes.Color3) {
	if player == nil {return}
	player.team_color = color
	if player.signal_registry == nil || player.signal_registry.data_model == nil {
		Player_Set_Team(player, nil)
		player.team_color = color
		return
	}
	teams := cast(^Teams)DataModel_Get_Service(
		cast(^DataModel)player.signal_registry.data_model,
		"Teams",
	)
	if teams == nil {
		Player_Set_Team(player, nil)
		player.team_color = color
		return
	}
	for child in teams.children {
		if child == nil || child.destroyed || child.class != &Team_Class {continue}
		team := cast(^Team)child
		if team.team_color.R == color.R && team.team_color.G == color.G && team.team_color.B == color.B {
			Player_Set_Team(player, team)
			return
		}
	}
	Player_Set_Team(player, nil)
	player.team_color = color
}

Player_Stream_Point :: proc(player: ^Player) -> (datatypes.Vector3, bool) {
	if player == nil || !player.stream_active {return {}, false}
	if time.tick_diff(player.stream_until, time.tick_now()) > 0 {
		player.stream_active = false
		return {}, false
	}
	return player.stream_point, true
}

Players :: struct {
	using service:   Service,
	local_player:    ^Player,
	player_added:    ^signals.Signal,
	player_removing: ^signals.Signal,
}

player_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	player := new(Player)
	player.object = classes.Object_Init(&Player_Class, "Player")
	player.walk_speed = 16
	player.jump_power = 22
	player.team_color = datatypes.Color3{R = 1, G = 1, B = 1}
	player.neutral = true
	player.scene_teleport_data_ref = -1
	classes.Physics2D_Track_References(&player.object, player_clear_reference)
	return &player.object
}

player_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	player := cast(^Player)object
	if player.scene_teleport_data_ref >= 0 && !vm.Is_Closing() &&
	   player.signal_registry != nil &&
	   player.signal_registry.vm_state != nil &&
	   player.signal_registry.vm_state.L != nil {
		vm.ReleaseValue(player.signal_registry.vm_state.L, player.scene_teleport_data_ref)
	}
	player.scene_teleport_data_ref = -1
	delete(player.scene_name)
	delete(player.scene_teleport)
	if player.character != nil && !player.character.destroyed {
		player.character.backpack = nil
	}
	if player.character_added != nil {signals.Destroy(player.character_added)}
	if player.character_removing != nil {signals.Destroy(player.character_removing)}
	classes.Physics2D_Untrack_References(object)
	classes.Object_Destroy(object)
	free(player)
}

Player_Set_Character :: proc(player: ^Player, L: ^vm.State, model: ^classes.CharacterModel) {
	if player == nil || player.character == model {return}
	previous := player.character
	if previous != nil && !previous.destroyed {previous.backpack = nil}
	if previous != nil && !previous.destroyed && player.character_removing != nil && L != nil {
		classes.Push_Object(L, &previous.object)
		signals.Fire(L, player.character_removing, 1)
		vm.Pop(L)
	}
	player.character = model
	if model != nil && !model.destroyed {
		player.character_generation += 1
		Backpack_Fill_On_Spawn(player, L)
		model.backpack = Backpack_Prepare(player, L)
		PlayerGui_Prepare(player, L)
	}
	if model != nil && !model.destroyed && player.character_added != nil && L != nil {
		classes.Push_Object(L, &model.object)
		signals.Fire(L, player.character_added, 1)
		vm.Pop(L)
	}
}

player_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	player := cast(^Player)object
	switch key {
	case "UserId":
		vm.PushNumber(L, f64(player.user_id))
	case "Team":
		if player.team == nil || player.team.destroyed {
			Player_Set_Team(player, nil)
			vm.PushNil(L)
		} else {
			classes.Push_Object(L, &player.team.object)
		}
	case "TeamColor":
		if player.team != nil && player.team.destroyed {Player_Set_Team(player, nil)}
		color := player.team_color
		if player.team != nil {color = player.team.team_color}
		datatypes.Push_Color3(L, datatype_registry, color)
	case "Neutral":
		if player.team != nil && player.team.destroyed {Player_Set_Team(player, nil)}
		vm.PushBoolean(L, player.neutral)
	case "DisplayName":
		vm.PushString(L, player.name)
	case "WalkSpeed":
		vm.PushNumber(L, f64(player.walk_speed))
	case "JumpPower":
		vm.PushNumber(L, f64(player.jump_power))
	case "Character":
		if player.character == nil ||
		   player.character.destroyed {vm.PushNil(L)} else {classes.Push_Object(L, &player.character.object)}
	case "CurrentScene":
		vm.PushString(L, Player_Scene_Name(player))
	case "PlayerScripts":
		scripts := client_scripts_ensure_child(
			player.signal_registry,
			L,
			object,
			"PlayerScripts",
			"PlayerScripts",
		)
		classes.Push_Object(L, scripts)
	case "PlayerGui":
		classes.Push_Object(L, PlayerGui_Prepare(player, L))
	case "Backpack":
		classes.Push_Object(L, Backpack_Prepare(player, L))
	case "StarterGear":
		classes.Push_Object(L, StarterGear_Prepare(player, L))
	case "CharacterAdded":
		if player.character_added ==
		   nil {player.character_added = signals.Create(player.signal_registry.signal_registry)}
		signals.Push(L, player.character_added)
	case "CharacterRemoving":
		if player.character_removing ==
		   nil {player.character_removing = signals.Create(player.signal_registry.signal_registry)}
		signals.Push(L, player.character_removing)
	case "ReplicationFocus":
		if player.replication_focus == nil || player.replication_focus.destroyed {
			vm.PushNil(L)
		} else {
			classes.Push_Object(L, player.replication_focus)
		}
	case "LoadCharacter",
	     "LoadCharacterAsync",
	     "GetMouse",
	     "Kick",
	     "GetNetworkPing",
	     "DistanceFromCharacter",
	     "RequestStreamAroundAsync":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

player_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	player := cast(^Player)object
	switch key {
	case "Team":
		if vm.IsNoneOrNil(L, value_index) {
			Player_Set_Team(player, nil)
			return true
		}
		team_object := classes.object_from_argument(L, value_index)
		if team_object == nil || !classes.Is_A(team_object, "Team") {
			_ = vm.RaiseError(L, "Team must be a Team or nil")
			return true
		}
		Player_Set_Team(player, cast(^Team)team_object)
	case "TeamColor":
		if datatype_registry == nil {return false}
		player_set_team_color(player, datatypes.Arg_Color3(L, value_index, datatype_registry))
	case "Neutral":
		player.neutral = vm.ArgBoolean(L, value_index)
		if player.neutral {player.team = nil}
	case "Character":
		target: ^classes.Object
		if !vm.IsNoneOrNil(L, value_index) {
			target = classes.object_from_argument(L, value_index)
			if target == nil {
				_ = vm.RaiseError(L, "Player.Character must be a Model or nil")
				return true
			}
		}
		data_model := cast(^DataModel)player.signal_registry.data_model
		service: ^CharacterService
		if data_model != nil && data_model.registry != nil {
			service = cast(^CharacterService)Ensure_Service(
				data_model.registry,
				"CharacterService",
			)
		}
		if message := character_assignment_error(service, player, target); message != "" {
			_ = vm.RaiseError(L, message)
			return true
		}
		CharacterService_Assign(service, player, target)
	case "ReplicationFocus":
		if vm.IsNoneOrNil(L, value_index) {
			player.replication_focus = nil
			return true
		}
		focus := classes.object_from_argument(L, value_index)
		if focus == nil || !classes.Is_A_Class(focus, &classes.Part_Class) {
			_ = vm.RaiseError(L, "ReplicationFocus must be a BasePart")
			return true
		}
		player.replication_focus = focus
	case "WalkSpeed":
		value := vm.ArgNumber(L, value_index)
		if value < 0 ||
		   value > 100 {_ = vm.RaiseError(L, "WalkSpeed must be between 0 and 100"); return true}
		player.walk_speed = f32(value)
		if controller := player_controller(player);
		   controller != nil {controller.walk_speed = f32(value)}
	case "JumpPower":
		value := vm.ArgNumber(L, value_index)
		if value < 0 ||
		   value > 100 {_ = vm.RaiseError(L, "JumpPower must be between 0 and 100"); return true}
		player.jump_power = f32(value)
		if controller := player_controller(player); controller != nil {
			controller.jump_height = f32(value * value / (2 * classes.CHARACTER_GRAVITY))
		}
	case:
		return false
	}
	return true
}

Player_Scene_Name :: proc(player: ^Player) -> string {
	if player == nil {return "main"}
	if player.scene_name != "" {return player.scene_name}
	if player.signal_registry != nil && player.signal_registry.data_model != nil {
		model := cast(^DataModel)player.signal_registry.data_model
		if model.registry != nil {
			return Scene_Active_Name(Scene_Service_Find(model.registry))
		}
	}
	return "main"
}

player_controller :: proc(player: ^Player) -> ^classes.CharacterController {
	if player == nil || player.character == nil || player.character.destroyed {return nil}
	return classes.CharacterController_From_Model(player.character)
}

Player_Mouse :: proc(player: ^Player) -> ^Mouse {
	if player == nil || player.destroyed || player.signal_registry == nil {return nil}
	model := cast(^DataModel)player.signal_registry.data_model
	if model == nil || model.registry == nil {return nil}
	players_object := DataModel_Get_Service(model, "Players")
	if players_object == nil {return nil}
	players := cast(^Players)players_object
	if players.local_player != player {return nil}
	input_object := DataModel_Get_Service(model, "UserInputService")
	if input_object == nil {return nil}
	return User_Input_Service_Mouse(cast(^UserInputService)input_object)
}

player_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	player := cast(^Player)object
	switch method {
	case "DistanceFromCharacter":
		if player.character == nil || player.character.destroyed {
			vm.PushNumber(L, 0)
			return 1, true
		}
		root := classes.CharacterModel_Root(player.character)
		if root == nil {
			vm.PushNumber(L, 0)
			return 1, true
		}
		point := datatypes.Arg_Vector3(L, 2)
		delta := datatypes.Vector3 {
			x = point.x - root.position.x,
			y = point.y - root.position.y,
			z = point.z - root.position.z,
		}
		vm.PushNumber(L, f64(datatypes.Vec3_Magnitude(delta)))
		return 1, true

	case "LoadCharacterAsync":
		when ODIN_OS == .JS {
			return vm.RaiseError(L, "Player:LoadCharacterAsync is unavailable on this platform"), true
		} else {
			if player.signal_registry == nil || player.signal_registry.data_model == nil {
				return vm.RaiseError(L, "Player:LoadCharacterAsync requires a live DataModel"), true
			}
			data_model := cast(^DataModel)player.signal_registry.data_model
			service := cast(^CharacterService)DataModel_Get_Service(data_model, "CharacterService")
			if service == nil && data_model.registry != nil {
				service = cast(^CharacterService)Ensure_Service(data_model.registry, "CharacterService")
			}
			if service == nil {
				return vm.RaiseError(L, "Player:LoadCharacterAsync requires CharacterService"), true
			}
			singleplayer := character_service_singleplayer(data_model)
			if !singleplayer {
				replicator := cast(^ReplicatorService)DataModel_Get_Service(data_model, "ReplicatorService")
				if replicator == nil || replicator.mode != .Server {
					return vm.RaiseError(L, "Player:LoadCharacterAsync can only be called in singleplayer or on the server"), true
				}
			}
			if player.character != nil && !player.character.destroyed {
				if !CharacterService_Unload(service, player) {
					return vm.RaiseError(L, "Player:LoadCharacterAsync could not remove the current character"), true
				}
			}
			if CharacterService_Load(service, player) == nil {
				return vm.RaiseError(L, "Player:LoadCharacterAsync could not load a character (the caller must run on the server)"), true
			}
		}
		return 0, true

	case "LoadCharacter":
		when ODIN_OS == .JS {
			vm.PushNil(L)
		} else {
			service := cast(^CharacterService)DataModel_Get_Service(
				cast(^DataModel)player.signal_registry.data_model,
				"CharacterService",
			)
			model := CharacterService_Load(service, player)
			if model == nil {vm.PushNil(L)} else {classes.Push_Object(L, &model.object)}
		}
		return 1, true
	case "GetMouse":
		Mouse_Push(L, Player_Mouse(player))
		return 1, true
	case "GetNetworkPing":
		vm.PushNumber(L, player.network_ping)
		return 1, true
	case "Kick":
		message := vm.ArgOptionalString(L, 2, "")
		if len(message) > REPLICATION_MAX_DISCONNECT_REASON {
			message = message[:REPLICATION_MAX_DISCONNECT_REASON]
		}
		model := cast(^DataModel)player.signal_registry.data_model
		replicator := cast(^ReplicatorService)DataModel_Get_Service(model, "ReplicatorService")
		if replicator == nil || !Replication_Kick(replicator, L, player, .Kicked, message) {
			fmt.printf("[Players] %s was kicked%s%s\n", player.name, len(message) > 0 ? ": " : "", message)
		}
		return 0, true
	case "RequestStreamAroundAsync":
		hold := vm.IsNoneOrNil(L, 3) ? 30.0 : clamp(vm.ArgNumber(L, 3), 0, 3600)
		player.stream_point = datatypes.Arg_Vector3(L, 2)
		player.stream_until = time.tick_add(
			time.tick_now(),
			time.Duration(hold * f64(time.Second)),
		)
		player.stream_active = true
		return 0, true
	case "Teleport":
		if vm.IsString(L, 2) {
			model := cast(^DataModel)player.signal_registry.data_model
			if model == nil || model.registry == nil {
				return vm.RaiseError(L, "Player:Teleport(scene) is unavailable"), true
			}
			data_index := 0
			if vm.StackTop(L) >= 3 && !vm.IsNoneOrNil(L, 3) {data_index = 3}
			message := Scene_Request_Player_Teleport(
				model.registry,
				L,
				player,
				vm.ArgString(L, 2),
				data_index,
			)
			if message != "" {
				return vm.RaiseError(L, fmt.tprintf("Player:Teleport: %s", message)), true
			}
			vm.PushBoolean(L, true)
			return 1, true
		}
		if player.character == nil || player.character.destroyed {
			return vm.RaiseError(L, "Player:Teleport requires a loaded character"), true
		}
		root := classes.CharacterModel_Root(player.character)
		if root ==
		   nil {return vm.RaiseError(L, "Player:Teleport requires a HumanoidRootPart"), true}
		frame := datatypes.Arg_CFrame(L, 2, datatype_registry)
		previous := root.cframe
		root.cframe = frame
		root.position = datatypes.Vector3{frame.x, frame.y, frame.z}
		classes.Render_Static_Part_Changed(root)
		character_delta := datatypes.CFrame_Mul_CFrame(frame, datatypes.CFrame_Inverse(previous))
		for child in player.character.children {
			if child == nil ||
			   child.destroyed ||
			   child == &root.object ||
			   !classes.Is_A(child, "Part") {continue}
			part := cast(^classes.Part)child
			part.cframe = datatypes.CFrame_Mul_CFrame(character_delta, part.cframe)
			part.position = datatypes.Vector3{part.cframe.x, part.cframe.y, part.cframe.z}
			classes.Render_Static_Part_Changed(part)
		}
		when ODIN_OS != .JS {
			_, yaw, _ := datatypes.CFrame_ToEulerAnglesYXZ(frame)
			if controller := player_controller(player); controller != nil {
				controller.vertical_speed = 0
				controller.coyote_time = 0
				if rotation := cast(^classes.RotationController)classes.CharacterController_Find(
					   controller,
					   "RotationController",
				   ); rotation != nil {
					rotation.yaw = f32(math.to_degrees(yaw))
					rotation.target_yaw = rotation.yaw
				}
				if collision := cast(^classes.CollisionController)classes.CharacterController_Find(
					   controller,
					   "CollisionController",
				   ); collision != nil {
					physics := cast(^Physics)DataModel_Get_Service(
						cast(^DataModel)player.signal_registry.data_model,
						"Physics",
					)
					if physics !=
					   nil {Physics_Set_Character_Capsule(physics, collision, datatypes.Vector3{frame.x, frame.y, frame.z}, f32(math.to_degrees(yaw)))}
				}
			}
			player.vertical_speed = 0
			player.ground_y = f32(frame.y)
		}
		vm.PushBoolean(L, true)
		return 1, true
	case "ApplyImpulse":
		impulse := datatypes.Arg_Vector3(L, 2)
		if !classes.CharacterController_Apply_Impulse(player_controller(player), impulse) {
			return vm.RaiseError(L, "Player:ApplyImpulse requires a loaded character"), true
		}
		return 0, true

	}
	return 0, false
}

players_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(Players)
	service.service = Service_Init(&Players_Class, "Players", data_model)
	players_audio_service = service
	classes.audio_local_player_proc = players_audio_local_player
	return &service.object
}

@(private = "file")
players_audio_service: ^Players

@(private = "file")
players_audio_local_player :: proc() -> ^classes.Object {
	service := players_audio_service
	if service == nil || service.local_player == nil || service.local_player.destroyed {return nil}
	return &service.local_player.object
}

players_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^Players)object
	if players_audio_service == service {
		players_audio_service = nil
		classes.audio_local_player_proc = nil
	}
	if service.player_added != nil {signals.Destroy(service.player_added)}
	if service.player_removing != nil {signals.Destroy(service.player_removing)}
	classes.Object_Destroy(object)
	free(service)
}

players_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^Players)object
	switch key {
	case "LocalPlayer":
		if service.local_player == nil ||
		   service.local_player.destroyed {vm.PushNil(L)} else {classes.Push_Object(L, &service.local_player.object)}
	case "PlayerAdded":
		if service.player_added ==
		   nil {service.player_added = signals.Create(service.signal_registry.signal_registry)}
		signals.Push(L, service.player_added)
	case "PlayerRemoving":
		if service.player_removing ==
		   nil {service.player_removing = signals.Create(service.signal_registry.signal_registry)}
		signals.Push(L, service.player_removing)
	case "GetPlayers", "GetPlayerByUserId", "GetPlayerFromCharacter":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

players_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^Players)object
	if method == "GetPlayerFromCharacter" {
		character := classes.Object_From_Argument(L, 2)
		if character != nil {
			for child in service.children {
				if child == nil || child.destroyed || !classes.Is_A(child, "Player") {continue}
				player := cast(^Player)child
				if player.character != nil &&
				   !player.character.destroyed &&
				   &player.character.object == character {
					classes.Push_Object(L, child)
					return 1, true
				}
			}
		}
		vm.PushNil(L)
		return 1, true
	}
	if method == "GetPlayerByUserId" {
		id := vm.ArgNumber(L, 2)
		player: ^Player
		if id >= 0 && id <= f64(max(u32)) && id == f64(u32(id)) {
			player = Players_Find_By_User_Id(service, u32(id))
		}
		classes.Push_Object(L, &player.object if player != nil else nil)
		return 1, true
	}
	if method != "GetPlayers" {return 0, false}
	vm.NewTable(L, len(service.children))
	index := 1
	for child in service.children {
		if child == nil || child.destroyed || !classes.Is_A(child, "Player") {continue}
		classes.Push_Object(L, child)
		vm.SetArrayValue(L, -2, index)
		index += 1
	}
	return 1, true
}

Players_Find_By_User_Id :: proc(service: ^Players, id: u32) -> ^Player {
	if service == nil {return nil}
	for child in service.children {
		if child == nil || child.destroyed || child.class != &Player_Class {continue}
		player := cast(^Player)child
		if player.user_id == id {return player}
	}
	return nil
}

Players_Add :: proc(service: ^Players, L: ^vm.State, id: u32, name: string) -> ^Player {
	if service == nil ||
	   service.data_model == nil ||
	   service.data_model.registry == nil {return nil}
	registry := service.data_model.registry.classes
	object, ok := classes.Push_New(registry, service.data_model.registry.vm_state, "Player", false)
	if !ok || object == nil {return nil}
	player := cast(^Player)object
	player.user_id = id
	classes.Set_Name(object, name)
	_ = Backpack_Prepare(player, L)
	_ = StarterGear_Prepare(player, L)
	PlayerGui_Prepare(player, L)
	classes.Set_Parent(object, &service.object)
	vm.Pop(L)
	if service.player_added != nil {
		classes.Push_Object(L, object)
		signals.Fire(L, service.player_added, 1)
		vm.Pop(L)
	}
	return player
}

Players_Remove :: proc(service: ^Players, L: ^vm.State, player: ^Player) {
	if service == nil || player == nil || player.destroyed {return}
	when ODIN_OS != .JS {
		character_service := cast(^CharacterService)DataModel_Get_Service(
			service.data_model,
			"CharacterService",
		)
		if character_service != nil &&
		   player.character != nil {CharacterService_Unload(character_service, player)}
	}
	when ODIN_OS != .JS {
		character_send_assignment(
			cast(^ReplicatorService)DataModel_Get_Service(service.data_model, "ReplicatorService"),
			player,
			0,
			0,
			.Left,
		)
	}
	if service.player_removing != nil {
		classes.Push_Object(L, &player.object)
		signals.Fire(L, service.player_removing, 1)
		vm.Pop(L)
	}
	if service.local_player == player {service.local_player = nil}
	classes.Destroy_Hierarchy(&player.object)
}

players_parallel_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "LocalPlayer", "GetPlayers", "GetPlayerByUserId", "GetPlayerFromCharacter":
		return players_get(L, object, d, e, key)
	}
	return false
}

players_parallel_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	switch method {
	case "GetPlayers", "GetPlayerByUserId", "GetPlayerFromCharacter":
		return players_namecall(L, object, d, e, method)
	}
	return 0, false
}

player_parallel_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "UserId",
	     "Team",
	     "TeamColor",
	     "Neutral",
	     "DisplayName",
	     "WalkSpeed",
	     "JumpPower",
	     "Character",
	     "CurrentScene",
	     "DistanceFromCharacter",
	     "GetNetworkPing":
		return player_get(L, object, d, e, key)
	}
	return false
}

player_parallel_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	switch method {
	case "DistanceFromCharacter", "GetNetworkPing":
		return player_namecall(L, object, d, e, method)
	}
	return 0, false
}

Register_Players_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&Player_Class,
		player_construct,
		player_destroy,
		creatable = false,
		get = player_get,
		parallel_get = player_parallel_get,
		set = player_set,
		namecall = player_namecall,
		parallel_namecall = player_parallel_namecall,
		methods = []string {
			"LoadCharacter",
			"LoadCharacterAsync",
			"GetMouse",
			"GetNetworkPing",
			"Kick",
			"DistanceFromCharacter",
			"Teleport",
			"ApplyImpulse",
			"RequestStreamAroundAsync",
		},
		events = []string{"CharacterAdded", "CharacterRemoving"},
		properties = []string {
			"UserId",
			"Team",
			"TeamColor",
			"Neutral",
			"DisplayName",
			"Character",
			"CurrentScene",
			"PlayerScripts",
			"PlayerGui",
			"Backpack",
			"StarterGear",
			"WalkSpeed",
			"JumpPower",
			"ReplicationFocus",
		},
	)
	classes.Register_Class(
		registry,
		&Players_Class,
		players_construct,
		players_destroy,
		creatable = false,
		get = players_get,
		parallel_get = players_parallel_get,
		namecall = players_namecall,
		parallel_namecall = players_parallel_namecall,
		events = []string{"PlayerAdded", "PlayerRemoving"},
		methods = []string{"GetPlayers", "GetPlayerByUserId", "GetPlayerFromCharacter"},
		properties = []string{"LocalPlayer"},
	)
}
