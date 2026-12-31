package services

// wire:service

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import serializer "../serializer"
import signals "../signals"
import vm "../vm"
import "core:fmt"
import "core:slice"
import "core:strings"

SceneService_Class := classes.Class_Info {
	name   = "SceneService",
	parent = &Service_Class,
}

SceneService :: struct {
	using service:    Service,
	scenes:           [dynamic]serializer.Kine_Scene,
	main_data:        []u8,
	active:           string,
	start:            string,
	pending:          string,
	pending_set:      bool,
	pending_data_ref: i32,
	arrival_data_ref: i32,
	revision:         u64,
}

scene_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(SceneService)
	service.service = Service_Init(&SceneService_Class, "SceneService", data_model)
	service.pending_data_ref = -1
	service.arrival_data_ref = -1
	return &service.object
}

scene_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^SceneService)object
	L := scene_service_state(service)
	scene_release_ref(L, &service.pending_data_ref)
	scene_release_ref(L, &service.arrival_data_ref)
	serializer.Kine_Scenes_Destroy(&service.scenes)
	delete(service.main_data)
	delete(service.active)
	delete(service.start)
	delete(service.pending)
	classes.Object_Destroy(object)
	free(service)
}

scene_service_state :: proc(service: ^SceneService) -> ^vm.State {
	if service == nil ||
	   service.data_model == nil ||
	   service.data_model.registry == nil {return nil}
	if service.data_model.registry.vm_state == nil {return nil}
	return service.data_model.registry.vm_state.L
}

scene_release_ref :: proc(L: ^vm.State, ref: ^i32) {
	if ref^ >= 0 && L != nil {vm.ReleaseValue(L, ref^)}
	ref^ = -1
}

Scene_Service_Of :: proc(registry: ^Registry) -> ^SceneService {
	object := Ensure_Service(registry, "SceneService")
	if object == nil || object.class != &SceneService_Class {return nil}
	return cast(^SceneService)object
}

Scene_Service_Find :: proc(registry: ^Registry) -> ^SceneService {
	descriptor := Find_Service(registry, "SceneService")
	if descriptor == nil ||
	   descriptor.object == nil ||
	   descriptor.object.class != &SceneService_Class {
		return nil
	}
	return cast(^SceneService)descriptor.object
}

Scene_Thread_Session :: proc(model: ^DataModel, L: ^vm.State) -> u32 {
	if model == nil || model.registry == nil {return 0}
	return signals.Thread_Session(model.registry.signal_registry, L)
}

Scene_Active_Name :: proc(service: ^SceneService) -> string {
	if service == nil || service.active == "" {return serializer.KINE_MAIN_SCENE}
	return service.active
}

Scene_Id :: proc(name: string, allocator := context.temp_allocator) -> string {
	return strings.concatenate({serializer.KINE_SCENE_SCHEME, name}, allocator)
}

Scene_Start :: proc(service: ^SceneService) -> string {
	if service == nil {return ""}
	return service.start
}

Scene_Start_Name :: proc(registry: ^Registry) -> string {
	service := Scene_Service_Find(registry)
	if service == nil || service.start == "" {return serializer.KINE_MAIN_SCENE}
	return service.start
}

Scene_Entries :: proc(service: ^SceneService) -> []serializer.Kine_Scene {
	if service == nil {return nil}
	return service.scenes[:]
}

scene_find :: proc(service: ^SceneService, name: string) -> int {
	if service == nil {return -1}
	for scene, index in service.scenes {
		if strings.equal_fold(scene.name, name) {return index}
	}
	return -1
}

scene_exists :: proc(service: ^SceneService, name: string) -> bool {
	return serializer.Scene_Name_Is_Main(name) || scene_find(service, name) >= 0
}

scene_is_active :: proc(service: ^SceneService, name: string) -> bool {
	if serializer.Scene_Name_Is_Main(name) {return service.active == ""}
	return service.active != "" && strings.equal_fold(service.active, name)
}

scene_touch :: proc(service: ^SceneService) {
	service.revision += 1
}

Scene_Library_Reset :: proc(service: ^SceneService) {
	if service == nil {return}
	serializer.Kine_Scenes_Destroy(&service.scenes)
	delete(service.main_data)
	service.main_data = nil
	delete(service.active)
	service.active = ""
	delete(service.start)
	service.start = ""
	scene_touch(service)
}

scene_library_adopt :: proc(
	registry: ^Registry,
	file_scenes: ^[dynamic]serializer.Kine_Scene,
	file_start: ^string,
	data: []u8,
) {
	service := Scene_Service_Of(registry)
	if service == nil {return}
	Scene_Library_Reset(service)
	service.scenes = file_scenes^
	file_scenes^ = nil
	service.start = file_start^
	file_start^ = ""
	if registry.mode == .Editor {return}
	service.main_data = slice.clone(data)
	for scene in service.scenes {
		if len(scene.data) == 0 {continue}
		err := serializer.Load_Embedded_Path_Assets(scene.data)
		if !serializer.Error_Is_None(err) {
			prefix := fmt.tprintf("Could not load the project files of scene %s: ", scene.name)
			serializer.Error_Print(err, prefix)
			serializer.Error_Delete(&err)
		}
	}
}

Scene_Compose :: proc(service: ^SceneService, current: []u8) -> ([]u8, serializer.Error) {
	if service == nil || service.active == "" {
		return nil, serializer.Error_Make(.Invalid_Argument, -1, "the main scene is open")
	}
	if len(service.main_data) == 0 {
		return nil, serializer.Error_Make(
			.Internal,
			-1,
			"the main scene was not kept while another scene is open",
		)
	}
	scenes := slice.clone(service.scenes[:], context.temp_allocator)
	index := scene_find(service, service.active)
	if index < 0 {
		return nil, serializer.Error_Make(
			.Internal,
			-1,
			"the open scene %q is missing",
			service.active,
		)
	}
	scenes[index].data = current
	return serializer.Replace_Scenes(service.main_data, scenes, service.start)
}

scene_reset_history :: proc(registry: ^Registry) {
	object := DataModel_Get_Service(registry.data_model, "ChangeHistoryService")
	if object == nil || object.class != &ChangeHistoryService_Class {return}
	history := cast(^ChangeHistoryService)object
	change_history_clear_stack(&history.undo_stack)
	change_history_clear_stack(&history.redo_stack)
}

scene_load_data :: proc(registry: ^Registry, L: ^vm.State, data: []u8, name: string) -> bool {
	Clear_Map_Content(registry, L)
	if len(data) == 0 {return true}
	return Restore_Map(registry, L, data, Scene_Id(name), clear_assets = false, keep_scenes = true)
}

Scene_Open :: proc(service: ^SceneService, L: ^vm.State, name: string) -> string {
	registry := service.data_model.registry
	if registry.mode != .Editor {return "scenes can only be opened in the editor"}
	if !scene_exists(service, name) {return fmt.tprintf("there is no scene named %q", name)}
	if scene_is_active(service, name) {return ""}

	current, err := scene_snapshot_current(registry, L)
	if !serializer.Error_Is_None(err) {
		message := serializer.Error_String(err)
		serializer.Error_Delete(&err)
		result := fmt.tprintf("could not save the open scene: %s", message)
		delete(message)
		return result
	}
	previous_name := Scene_Active_Name(service)
	if service.active == "" {
		delete(service.main_data)
		service.main_data = current
	} else {
		index := scene_find(service, service.active)
		delete(service.scenes[index].data)
		service.scenes[index].data = current
	}

	target_main := serializer.Scene_Name_Is_Main(name)
	canonical := serializer.KINE_MAIN_SCENE
	data := service.main_data
	if !target_main {
		index := scene_find(service, name)
		canonical = service.scenes[index].name
		data = service.scenes[index].data
	}
	if !scene_load_data(registry, L, data, canonical) {
		_ = scene_load_data(registry, L, current, previous_name)
		return fmt.tprintf("could not load scene %q", canonical)
	}
	delete(service.active)
	service.active = target_main ? "" : strings.clone(canonical)
	if target_main {
		delete(service.main_data)
		service.main_data = nil
	}
	scene_reset_history(registry)
	scene_touch(service)
	return ""
}

Scene_Create :: proc(service: ^SceneService, name: string) -> string {
	if !serializer.Scene_Name_Is_Valid(name) {
		return "scene names use letters, digits, '-', '_' and '.', up to 64 characters"
	}
	if scene_exists(service, name) {return fmt.tprintf("a scene named %q already exists", name)}
	if len(service.scenes) >=
	   serializer.KINE_MAX_SCENE_COUNT {return "this project has too many scenes"}
	append(&service.scenes, serializer.Kine_Scene{name = strings.clone(name)})
	scene_touch(service)
	return ""
}

Scene_Rename :: proc(service: ^SceneService, name, new_name: string) -> string {
	if serializer.Scene_Name_Is_Main(name) {return "the main scene cannot be renamed"}
	index := scene_find(service, name)
	if index < 0 {return fmt.tprintf("there is no scene named %q", name)}
	if !serializer.Scene_Name_Is_Valid(new_name) {
		return "scene names use letters, digits, '-', '_' and '.', up to 64 characters"
	}
	other := scene_find(service, new_name)
	if serializer.Scene_Name_Is_Main(new_name) || (other >= 0 && other != index) {
		return fmt.tprintf("a scene named %q already exists", new_name)
	}
	was_active := scene_is_active(service, name)
	was_start := service.start != "" && strings.equal_fold(service.start, name)
	delete(service.scenes[index].name)
	service.scenes[index].name = strings.clone(new_name)
	if was_active {
		delete(service.active)
		service.active = strings.clone(new_name)
	}
	if was_start {
		delete(service.start)
		service.start = strings.clone(new_name)
	}
	scene_touch(service)
	return ""
}

Scene_Set_Start :: proc(service: ^SceneService, name: string) -> string {
	if !scene_exists(service, name) {return fmt.tprintf("there is no scene named %q", name)}
	delete(service.start)
	service.start = ""
	if !serializer.Scene_Name_Is_Main(name) {
		service.start = strings.clone(service.scenes[scene_find(service, name)].name)
	}
	scene_touch(service)
	return ""
}

Scene_Delete :: proc(service: ^SceneService, name: string) -> string {
	if serializer.Scene_Name_Is_Main(name) {return "the main scene cannot be deleted"}
	index := scene_find(service, name)
	if index < 0 {return fmt.tprintf("there is no scene named %q", name)}
	if scene_is_active(service, name) {return "open another scene before deleting this one"}
	if service.start != "" && strings.equal_fold(service.start, name) {
		delete(service.start)
		service.start = ""
	}
	serializer.Kine_Scene_Destroy(&service.scenes[index])
	ordered_remove(&service.scenes, index)
	scene_touch(service)
	return ""
}

Scene_Duplicate :: proc(service: ^SceneService, L: ^vm.State, name, new_name: string) -> string {
	if !scene_exists(service, name) {return fmt.tprintf("there is no scene named %q", name)}
	if message := Scene_Create(service, new_name); message != "" {return message}
	copy_index := len(service.scenes) - 1
	if scene_is_active(service, name) {
		current, err := scene_snapshot_current(service.data_model.registry, L)
		if !serializer.Error_Is_None(err) {
			serializer.Error_Delete(&err)
			serializer.Kine_Scene_Destroy(&service.scenes[copy_index])
			pop(&service.scenes)
			return "could not copy the open scene"
		}
		service.scenes[copy_index].data = current
	} else if serializer.Scene_Name_Is_Main(name) {
		service.scenes[copy_index].data = slice.clone(service.main_data)
	} else {
		service.scenes[copy_index].data = slice.clone(
			service.scenes[scene_find(service, name)].data,
		)
	}
	return ""
}

scene_replicator :: proc(registry: ^Registry) -> ^ReplicatorService {
	if registry == nil {return nil}
	descriptor := Find_Service(registry, "ReplicatorService")
	if descriptor == nil ||
	   descriptor.object == nil ||
	   descriptor.object.class != &ReplicatorService_Class {
		return nil
	}
	return cast(^ReplicatorService)descriptor.object
}

Scene_Replicator_Server :: proc(registry: ^Registry) -> ^ReplicatorService {
	replicator := scene_replicator(registry)
	if replicator == nil || replicator.mode != .Server {return nil}
	return replicator
}

scene_resolve_target :: proc(service: ^SceneService, target: string) -> (string, string) {
	name, valid := serializer.Scene_Name_From_Target(target)
	if !valid {
		return "", fmt.tprintf(
			"expects a scene name such as \"main\" or \"%smain\", got %q",
			serializer.KINE_SCENE_SCHEME,
			target,
		)
	}
	if !scene_exists(service, name) {return "", fmt.tprintf("this game has no scene %q", name)}
	if serializer.Scene_Name_Is_Main(name) {return serializer.KINE_MAIN_SCENE, ""}
	return service.scenes[scene_find(service, name)].name, ""
}

Scene_Request_Teleport :: proc(
	registry: ^Registry,
	L: ^vm.State,
	id: string,
	data_index: int,
) -> string {
	switch registry.mode {
	case .Standalone, .Singleplayer:
	case .Editor:
		return "TeleportService cannot teleport in the editor; start a playtest first"
	case .Client:
		return(
			"scene teleports are server-authoritative; call Player:Teleport(scene) from a server script" \
		)
	case .Server:
		return "use Player:Teleport(scene) on the server to teleport players between scenes"
	}
	service := Scene_Service_Of(registry)
	if service == nil {return "SceneService is unavailable"}
	canonical, problem := scene_resolve_target(service, id)
	if problem != "" {return fmt.tprintf("TeleportService %s", problem)}

	scene_release_ref(L, &service.pending_data_ref)
	if data_index > 0 && !vm.IsNoneOrNil(L, data_index) {
		service.pending_data_ref = vm.RetainValue(L, data_index)
	}
	delete(service.pending)
	service.pending = strings.clone(canonical)
	service.pending_set = true
	return ""
}

Scene_Request_Player_Teleport :: proc(
	registry: ^Registry,
	L: ^vm.State,
	player: ^Player,
	target: string,
	data_index: int,
) -> string {
	if registry == nil || player == nil || player.destroyed {
		return "Player:Teleport(scene) requires a player"
	}
	switch registry.mode {
	case .Standalone, .Singleplayer, .Server:
	case .Editor:
		return "Player:Teleport(scene) cannot teleport in the editor; start a playtest first"
	case .Client:
		return(
			"scene teleports are server-authoritative; call Player:Teleport(scene) from a server script" \
		)
	}
	if replicator := scene_replicator(registry); replicator != nil && replicator.mode == .Client {
		return(
			"scene teleports are server-authoritative; call Player:Teleport(scene) from a server script" \
		)
	}
	service := Scene_Service_Of(registry)
	if service == nil {return "SceneService is unavailable"}
	canonical, problem := scene_resolve_target(service, target)
	if problem != "" {return fmt.tprintf("Player:Teleport %s", problem)}

	scene_release_ref(L, &player.scene_teleport_data_ref)
	if data_index > 0 && !vm.IsNoneOrNil(L, data_index) {
		player.scene_teleport_data_ref = vm.RetainValue(L, data_index)
	}
	delete(player.scene_teleport)
	player.scene_teleport = strings.clone(canonical)
	player.scene_teleport_pending = true
	return ""
}

scene_expire_callbacks :: proc(registry: ^Registry, L: ^vm.State) {
	signal_registry := registry.signal_registry
	if object := Find_Service(registry, "RunService"); object != nil && object.object != nil {
		run := cast(^RunService)object.object
		write := 0
		for binding in run.callbacks {
			if signals.Session_Expired(signal_registry, binding.session) {
				vm.ReleaseValue(L, binding.callback_ref)
				delete(binding.name)
				delete(binding.plugin_id)
				vm.ScriptRun_Release(binding.script_run)
			} else {
				run.callbacks[write] = binding
				write += 1
			}
		}
		resize(&run.callbacks, write)
	}
	if object := Find_Service(registry, "ContextActionService");
	   object != nil && object.object != nil {
		actions := cast(^ContextActionService)object.object
		write := 0
		for action in actions.actions {
			if signals.Session_Expired(signal_registry, action.session) {
				context_action_release(L, action)
			} else {
				actions.actions[write] = action
				write += 1
			}
		}
		resize(&actions.actions, write)
	}
	if model := registry.data_model; model != nil {
		write := 0
		for callback in model.bind_to_close_callbacks {
			if signals.Session_Expired(signal_registry, callback.session) {
				vm.ReleaseValue(L, callback.reference)
			} else {
				model.bind_to_close_callbacks[write] = callback
				write += 1
			}
		}
		resize(&model.bind_to_close_callbacks, write)
	}
}

scene_reset_players :: proc(registry: ^Registry) {
	players := cast(^Players)Ensure_Service(registry, "Players")
	characters := cast(^CharacterService)Ensure_Service(registry, "CharacterService")
	if players == nil {return}
	roster := slice.clone(players.children[:], context.temp_allocator)
	for child in roster {
		if child == nil || child.destroyed || !classes.Is_A(child, "Player") {continue}
		player := cast(^Player)child
		if characters != nil {_ = CharacterService_Unload(characters, player)}
		owned := slice.clone(player.children[:], context.temp_allocator)
		for item in owned {
			if item != nil && !item.destroyed {classes.Destroy_Hierarchy(item)}
		}
	}
}

scene_next_player_teleport :: proc(registry: ^Registry) -> ^Player {
	descriptor := Find_Service(registry, "Players")
	if descriptor == nil || descriptor.object == nil {return nil}
	players := cast(^Players)descriptor.object
	for child in players.children {
		if child == nil || child.destroyed || child.class != &Player_Class {continue}
		player := cast(^Player)child
		if player.scene_teleport_pending {return player}
	}
	return nil
}

scene_player_take_teleport :: proc(player: ^Player) -> (string, i32) {
	name := player.scene_teleport
	player.scene_teleport = ""
	player.scene_teleport_pending = false
	data_ref := player.scene_teleport_data_ref
	player.scene_teleport_data_ref = -1
	return name, data_ref
}

scene_process_multiplayer_teleport :: proc(
	registry: ^Registry,
	L: ^vm.State,
	service: ^SceneService,
	replicator: ^ReplicatorService,
	player: ^Player,
) {
	name, data_ref := scene_player_take_teleport(player)
	defer delete(name)

	data := service.main_data
	if !serializer.Scene_Name_Is_Main(name) {
		index := scene_find(service, name)
		if index < 0 {
			scene_release_ref(L, &data_ref)
			fmt.eprintf("[SceneService] teleport target %s disappeared\n", Scene_Id(name))
			return
		}
		data = service.scenes[index].data
	} else if len(data) == 0 {
		scene_release_ref(L, &data_ref)
		fmt.eprintln("[SceneService] the main scene is not available for teleporting")
		return
	}

	players := cast(^Players)Ensure_Service(registry, "Players")
	characters := cast(^CharacterService)Ensure_Service(registry, "CharacterService")
	if players != nil && characters != nil {
		for child in players.children {
			if child == nil || child.destroyed || child.class != &Player_Class {continue}
			_ = CharacterService_Unload(characters, cast(^Player)child)
		}
	}

	script_context := ScriptContext_From_Registry(registry)
	ScriptContext_Stop_All(script_context)
	cancel_all_tasks(script_context_task_scheduler(script_context))
	signals.Begin_Session(registry.signal_registry)
	scene_expire_callbacks(registry, L)

	loaded := scene_load_data(registry, L, data, name)
	if loaded {
		delete(service.active)
		service.active = serializer.Scene_Name_Is_Main(name) ? "" : strings.clone(name)
	} else {
		fmt.eprintf(
			"[SceneService] could not load %s; the teleport was abandoned\n",
			Scene_Id(name),
		)
		scene_release_ref(L, &data_ref)
	}
	scene_touch(service)

	if players != nil {
		for child in players.children {
			if child == nil || child.destroyed || child.class != &Player_Class {continue}
			delete((cast(^Player)child).scene_name)
			(cast(^Player)child).scene_name = strings.clone(name)
		}
	}

	data_stored := false
	for &connection in replicator.peers {
		if !connection.handshake_complete ||
		   connection.detached ||
		   connection.peer == nil {continue}
		replication_reset_peer_for_scene(replicator, &connection)
		payload: [dynamic]u8
		replication_put_string(&payload, name)
		is_target := connection.player == player
		if is_target && data_ref >= 0 {
			encoded_bytes: [dynamic]u8
			defer delete(encoded_bytes)
			vm.PushRegistryReference(L, data_ref)
			encoded := replication_encode_value(L, vm.StackTop(L), &encoded_bytes, 0, &connection)
			vm.Pop(L)
			append(&payload, u8(1) if encoded else u8(0))
			if encoded {
				append(&payload, ..encoded_bytes[:])
				scene_release_ref(L, &data_ref)
				data_stored = true
			}
		} else {
			append(&payload, u8(0))
		}
		_ = replication_send(
			replicator,
			connection.peer,
			Replication_Kind_Scene_Teleport,
			payload[:],
			true,
		)
		delete(payload)
		player_list_send_all(replicator, &connection)
	}
	if !data_stored {
		if data_ref >= 0 && loaded {
			scene_release_ref(L, &service.arrival_data_ref)
			service.arrival_data_ref = data_ref
		} else {
			scene_release_ref(L, &data_ref)
		}
	}

	if ScriptContext_Runs_Server_Scripts(script_context) {
		if server_scripts := Ensure_Service(registry, "ServerScriptService");
		   server_scripts != nil {
			ServerScriptService_RunScripts(
				registry.classes.renderer,
				registry.data_model,
				server_scripts,
			)
		}
	}
	if players != nil && characters != nil {
		for child in players.children {
			if child == nil || child.destroyed || child.class != &Player_Class {continue}
			_ = CharacterService_Load(characters, cast(^Player)child)
		}
	}
	fmt.printf("[SceneService] teleported %s to %s\n", player.name, Scene_Id(name))
}

Scene_Process_Pending :: proc(registry: ^Registry, L: ^vm.State) {
	if registry == nil || L == nil {return}
	service := Scene_Service_Find(registry)
	if service == nil {return}

	if player := scene_next_player_teleport(registry); player != nil {
		if replicator := Scene_Replicator_Server(registry); replicator != nil {
			scene_process_multiplayer_teleport(registry, L, service, replicator, player)
			return
		}
		name, data_ref := scene_player_take_teleport(player)
		delete(player.scene_name)
		player.scene_name = strings.clone(name)
		scene_release_ref(L, &service.pending_data_ref)
		service.pending_data_ref = data_ref
		delete(service.pending)
		service.pending = name
		service.pending_set = true
	}
	if !service.pending_set {return}

	name := service.pending
	service.pending = ""
	service.pending_set = false
	defer delete(name)
	data_ref := service.pending_data_ref
	service.pending_data_ref = -1

	data := service.main_data
	if !serializer.Scene_Name_Is_Main(name) {
		index := scene_find(service, name)
		if index < 0 {
			scene_release_ref(L, &data_ref)
			fmt.eprintf("[SceneService] teleport target %s disappeared\n", Scene_Id(name))
			return
		}
		data = service.scenes[index].data
	} else if len(data) == 0 {
		scene_release_ref(L, &data_ref)
		fmt.eprintln("[SceneService] the main scene is not available for teleporting")
		return
	}

	script_context := ScriptContext_From_Registry(registry)
	ScriptContext_Stop_All(script_context)
	cancel_all_tasks(script_context_task_scheduler(script_context))
	signals.Begin_Session(registry.signal_registry)
	scene_expire_callbacks(registry, L)
	scene_reset_players(registry)

	if scene_load_data(registry, L, data, name) {
		delete(service.active)
		service.active = serializer.Scene_Name_Is_Main(name) ? "" : strings.clone(name)
	} else {
		fmt.eprintf(
			"[SceneService] could not load %s; the teleport was abandoned\n",
			Scene_Id(name),
		)
	}
	scene_release_ref(L, &service.arrival_data_ref)
	service.arrival_data_ref = data_ref
	scene_touch(service)

	if ScriptContext_Runs_Server_Scripts(script_context) {
		if server_scripts := Ensure_Service(registry, "ServerScriptService");
		   server_scripts != nil {
			ServerScriptService_RunScripts(
				registry.classes.renderer,
				registry.data_model,
				server_scripts,
			)
		}
	}
	CharacterService_Load_Local_Player(registry)

	if players := cast(^Players)Ensure_Service(registry, "Players");
	   players != nil && players.local_player != nil && players.local_player.character != nil {
		character := players.local_player.character
		if !character.destroyed {
			if workspace := cast(^Workspace)Ensure_Service(registry, "Workspace");
			   workspace != nil && workspace.current_camera != nil {
				workspace.current_camera.CameraSubject = &character.object
				classes.Camera_Reset_To_Subject(workspace.current_camera)
			}
		}
	}

	fmt.printf("[SceneService] teleported to %s\n", Scene_Id(name))
}

Scene_Push_Arrival_Data :: proc(registry: ^Registry, L: ^vm.State) {
	service := Scene_Service_Find(registry)
	if service == nil || service.arrival_data_ref < 0 {
		vm.PushNil(L)
		return
	}
	vm.PushRegistryReference(L, service.arrival_data_ref)
}

Scene_Start_In :: proc(registry: ^Registry, L: ^vm.State, name: string) -> bool {
	if name == "" || serializer.Scene_Name_Is_Main(name) {return true}
	service := Scene_Service_Of(registry)
	index := scene_find(service, name)
	if index < 0 {
		fmt.eprintf("The map has no scene named %q\n", name)
		return false
	}
	canonical := service.scenes[index].name
	if !scene_load_data(registry, L, service.scenes[index].data, canonical) {return false}
	delete(service.active)
	service.active = strings.clone(canonical)
	scene_touch(service)
	return true
}

scene_push_list :: proc(L: ^vm.State, service: ^SceneService) {
	vm.NewTable(L, len(service.scenes) + 1)
	scene_push_entry(
		L,
		serializer.KINE_MAIN_SCENE,
		true,
		service.active == "",
		service.start == "",
	)
	vm.SetArrayValue(L, -2, 1)
	for scene, index in service.scenes {
		scene_push_entry(
			L,
			scene.name,
			false,
			scene_is_active(service, scene.name),
			service.start == scene.name,
		)
		vm.SetArrayValue(L, -2, index + 2)
	}
}

scene_push_entry :: proc(L: ^vm.State, name: string, main, active, start: bool) {
	vm.NewTable(L, 0, 5)
	vm.PushBoolean(L, start)
	vm.SetField(L, -2, "Start")
	vm.PushString(L, name)
	vm.SetField(L, -2, "Name")
	vm.PushString(L, Scene_Id(name))
	vm.SetField(L, -2, "Id")
	vm.PushBoolean(L, main)
	vm.SetField(L, -2, "Main")
	vm.PushBoolean(L, active)
	vm.SetField(L, -2, "Active")
}

scene_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^SceneService)object
	switch key {
	case "ActiveScene", "CurrentScene":
		vm.PushString(L, Scene_Active_Name(service))
	case "ActiveSceneId":
		vm.PushString(L, Scene_Id(Scene_Active_Name(service)))
	case "StartScene":
		vm.PushString(L, service.start == "" ? serializer.KINE_MAIN_SCENE : service.start)
	case "StartSceneId":
		vm.PushString(
			L,
			Scene_Id(service.start == "" ? serializer.KINE_MAIN_SCENE : service.start),
		)
	case "Revision":
		vm.PushNumber(L, f64(service.revision))
	case "GetScenes",
	     "GetSceneId",
	     "HasScene",
	     "OpenScene",
	     "CreateScene",
	     "RenameScene",
	     "DeleteScene",
	     "DuplicateScene",
	     "SetStartScene":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

scene_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^SceneService)object
	editor_only :: proc(service: ^SceneService) -> bool {
		return(
			service.data_model != nil &&
			service.data_model.registry != nil &&
			service.data_model.registry.mode == .Editor \
		)
	}
	message := ""
	switch method {
	case "GetScenes":
		scene_push_list(L, service)
		return 1, true
	case "GetSceneId":
		vm.PushString(L, Scene_Id(vm.ArgOptionalString(L, 2, Scene_Active_Name(service))))
		return 1, true
	case "HasScene":
		vm.PushBoolean(L, scene_exists(service, vm.ArgString(L, 2)))
		return 1, true
	case "OpenScene":
		message = Scene_Open(service, L, vm.ArgString(L, 2))
	case "CreateScene":
		if !editor_only(
			service,
		) {return vm.RaiseError(L, "SceneService:CreateScene is only available in the editor"), true}
		message = Scene_Create(service, vm.ArgString(L, 2))
	case "RenameScene":
		if !editor_only(
			service,
		) {return vm.RaiseError(L, "SceneService:RenameScene is only available in the editor"), true}
		message = Scene_Rename(service, vm.ArgString(L, 2), vm.ArgString(L, 3))
	case "DeleteScene":
		if !editor_only(
			service,
		) {return vm.RaiseError(L, "SceneService:DeleteScene is only available in the editor"), true}
		message = Scene_Delete(service, vm.ArgString(L, 2))
	case "DuplicateScene":
		if !editor_only(
			service,
		) {return vm.RaiseError(L, "SceneService:DuplicateScene is only available in the editor"), true}
		message = Scene_Duplicate(service, L, vm.ArgString(L, 2), vm.ArgString(L, 3))
	case "SetStartScene":
		if !editor_only(
			service,
		) {return vm.RaiseError(L, "SceneService:SetStartScene is only available in the editor"), true}
		message = Scene_Set_Start(service, vm.ArgString(L, 2))
	case:
		return 0, false
	}
	if message != "" {
		return vm.RaiseError(L, fmt.tprintf("SceneService:%s: %s", method, message)), true
	}
	return 0, true
}

Register_SceneService_Class :: proc(registry: ^classes.Registry) {
	studio := vm.SecurityRequirementFromValue(datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS)
	classes.Register_Class(
		registry,
		&SceneService_Class,
		scene_service_construct,
		scene_service_destroy,
		creatable = false,
		get = scene_service_get,
		namecall = scene_service_namecall,
		properties = []string {
			"ActiveScene",
			"CurrentScene",
			"ActiveSceneId",
			"StartScene",
			"StartSceneId",
			"Revision",
		},
		methods = []string {
			"GetScenes",
			"GetSceneId",
			"HasScene",
			"OpenScene",
			"CreateScene",
			"RenameScene",
			"DeleteScene",
			"DuplicateScene",
			"SetStartScene",
		},
		member_security = []classes.Member_Security {
			classes.Method_Security("OpenScene", studio),
			classes.Method_Security("CreateScene", studio),
			classes.Method_Security("RenameScene", studio),
			classes.Method_Security("DeleteScene", studio),
			classes.Method_Security("DuplicateScene", studio),
			classes.Method_Security("SetStartScene", studio),
		},
	)
}
