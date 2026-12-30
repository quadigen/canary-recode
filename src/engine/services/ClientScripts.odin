package services

import "core:fmt"
import "core:slice"
import "core:strings"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import target "../target"
import vm "../vm"

PlayerScripts_Class := classes.Class_Info {
	name   = "PlayerScripts",
	parent = &classes.Instance_Class,
}

PlayerGui_Class := classes.Class_Info {
	name   = "PlayerGui",
	parent = &classes.BasePlayerGui_Class,
}

Backpack_Class := classes.Class_Info {
	name   = "Backpack",
	parent = &classes.Instance_Class,
}

StarterGear_Class := classes.Class_Info {
	name   = "StarterGear",
	parent = &classes.Instance_Class,
}

StarterCharacterScripts_Class := classes.Class_Info {
	name   = "StarterCharacterScripts",
	parent = &classes.Instance_Class,
}

PlayerScripts :: struct {
	using object: classes.Object,
}

PlayerGui :: struct {
	using object: classes.Object,
	populated:    bool,
	spawn:        u64,
}

Backpack :: struct {
	using object: classes.Object,
	populated:    bool,
	spawn:        u64,
}

StarterGear :: struct {
	using object: classes.Object,
}

StarterCharacterScripts :: struct {
	using object: classes.Object,
}

player_scripts_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	container := new(PlayerScripts)
	container.object = classes.Object_Init(&PlayerScripts_Class, "PlayerScripts")
	return &container.object
}

backpack_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	container := new(Backpack)
	container.object = classes.Object_Init(&Backpack_Class, "Backpack")
	return &container.object
}

starter_gear_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	container := new(StarterGear)
	container.object = classes.Object_Init(&StarterGear_Class, "StarterGear")
	return &container.object
}

backpack_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	classes.Object_Destroy(object)
	free(cast(^Backpack)object)
}

starter_gear_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	classes.Object_Destroy(object)
	free(cast(^StarterGear)object)
}

Register_Backpack_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&Backpack_Class,
		backpack_construct,
		backpack_destroy,
		creatable = false,
	)
}

Register_StarterGear_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&StarterGear_Class,
		starter_gear_construct,
		starter_gear_destroy,
		creatable = false,
	)
}

player_gui_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	container := new(PlayerGui)
	container.object = classes.Object_Init(&PlayerGui_Class, "PlayerGui")
	return &container.object
}

starter_character_scripts_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	container := new(StarterCharacterScripts)
	container.object = classes.Object_Init(
		&StarterCharacterScripts_Class,
		"StarterCharacterScripts",
	)
	return &container.object
}

player_scripts_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	container := cast(^PlayerScripts)object
	classes.Object_Destroy(object)
	free(container)
}

player_gui_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	container := cast(^PlayerGui)object
	classes.Object_Destroy(object)
	free(container)
}

starter_character_scripts_destroy :: proc(
	object: ^classes.Object,
	renderer: ^classes.Renderer_Object,
) {
	container := cast(^StarterCharacterScripts)object
	classes.Object_Destroy(object)
	free(container)
}

Register_PlayerScripts_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&PlayerScripts_Class,
		player_scripts_construct,
		player_scripts_destroy,
		creatable = false,
	)
}

Register_PlayerGui_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&PlayerGui_Class,
		player_gui_construct,
		player_gui_destroy,
		creatable = false,
	)
}

Register_StarterCharacterScripts_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&StarterCharacterScripts_Class,
		starter_character_scripts_construct,
		starter_character_scripts_destroy,
		creatable = false,
	)
}

ClientScripts_Is_Template :: proc(object: ^classes.Object) -> bool {
	if object == nil {
		return false
	}
	switch classes.Get_Class_Name(object) {
	case "StarterGui":
		return object.name == "StarterGui"
	case "StarterCharacterScripts":
		return true
	case "PlayerScripts":
		return object.parent != nil && classes.Is_A(object.parent, "StarterPlayer")
	}
	return false
}

ClientScripts_In_Template :: proc(object: ^classes.Object) -> bool {
	current := object
	for current != nil {
		if ClientScripts_Is_Template(current) {
			return true
		}
		current = current.parent
	}
	return false
}

ClientScripts_Is_Client_Container :: proc(object: ^classes.Object) -> bool {
	if object == nil {
		return false
	}
	name := classes.Get_Class_Name(object)
	return name == "PlayerScripts" || name == "PlayerGui"
}

client_scripts_ensure_child :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	parent: ^classes.Object,
	class_name, name: string,
) -> ^classes.Object {
	if registry == nil || L == nil || parent == nil || parent.destroyed {
		return nil
	}

	for child in parent.children {
		if child != nil &&
		   !child.destroyed &&
		   child.name == name &&
		   classes.Is_A(child, class_name) {
			return child
		}
	}

	object, ok := classes.Push_New(registry, &vm.VM{L = L}, class_name, false)
	if !ok || object == nil {
		return nil
	}
	classes.Set_Name(object, name)
	classes.Set_Parent(object, parent)
	vm.Pop(L)
	return object
}

client_scripts_copy_contents :: proc(
	L: ^vm.State,
	registry: ^classes.Registry,
	source, destination: ^classes.Object,
) -> int {
	if L == nil ||
	   registry == nil ||
	   source == nil ||
	   destination == nil ||
	   destination.destroyed {
		return 0
	}

	copied := 0
	for child in source.children {
		if child == nil || child.destroyed || !child.archivable {
			continue
		}
		clone, ok := classes.Clone_Object(L, registry, child)
		if !ok || clone == nil {
			continue
		}
		classes.Set_Parent(clone, destination)

		vm.Pop(L)
		copied += 1
	}
	return copied
}

client_scripts_sync_template :: proc(
	L: ^vm.State,
	registry: ^classes.Registry,
	source, destination: ^classes.Object,
) -> int {
	if L == nil ||
	   registry == nil ||
	   source == nil ||
	   destination == nil ||
	   destination.destroyed {
		return 0
	}

	copied := 0
	for child in source.children {
		if child == nil || child.destroyed || !child.archivable {
			continue
		}
		if existing := classes.Find_First_Child(destination, child.name); existing != nil {
			continue
		}
		clone, ok := classes.Clone_Object(L, registry, child)
		if !ok || clone == nil {
			continue
		}
		classes.Set_Parent(clone, destination)
		vm.Pop(L)
		copied += 1
	}
	return copied
}

ClientScripts_Ensure_Player_Containers :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	player: ^Player,
) -> (
	player_scripts, player_gui: ^classes.Object,
) {
	if registry == nil || L == nil || player == nil || player.destroyed {
		return nil, nil
	}

	player_scripts = client_scripts_ensure_child(
		registry,
		L,
		&player.object,
		"PlayerScripts",
		"PlayerScripts",
	)
	player_gui = client_scripts_ensure_child(registry, L, &player.object, "PlayerGui", "PlayerGui")
	return
}

Backpack_Prepare :: proc(player: ^Player, L: ^vm.State) -> ^classes.Object {
	if player == nil || player.destroyed || player.signal_registry == nil || L == nil {return nil}
	return client_scripts_ensure_child(
		player.signal_registry,
		L,
		&player.object,
		"Backpack",
		"Backpack",
	)
}

StarterGear_Prepare :: proc(player: ^Player, L: ^vm.State) -> ^classes.Object {
	if player == nil || player.destroyed || player.signal_registry == nil || L == nil {return nil}
	return client_scripts_ensure_child(
		player.signal_registry,
		L,
		&player.object,
		"StarterGear",
		"StarterGear",
	)
}

backpack_copy_tools :: proc(
	L: ^vm.State,
	registry: ^classes.Registry,
	source, destination: ^classes.Object,
) {
	if source == nil || destination == nil || source.destroyed || destination.destroyed {return}
	for child in source.children {
		if child == nil ||
		   child.destroyed ||
		   !child.archivable ||
		   !classes.Is_A_Class(child, &classes.Tool_Class) {continue}
		clone, ok := classes.Clone_Object(L, registry, child)
		if !ok || clone == nil {continue}
		classes.Set_Parent(clone, destination)
		vm.Pop(L)
	}
}

Backpack_Fill_On_Spawn :: proc(player: ^Player, L: ^vm.State) {
	if player == nil || player.destroyed || L == nil || player.character_generation == 0 {return}
	object := Backpack_Prepare(player, L)
	gear := StarterGear_Prepare(player, L)
	if object == nil || gear == nil {return}
	backpack := cast(^Backpack)object
	if backpack.populated && backpack.spawn == player.character_generation {return}
	model := cast(^DataModel)player.signal_registry.data_model
	if model == nil {return}
	replicator := cast(^ReplicatorService)DataModel_Get_Service(model, "ReplicatorService")
	if replicator != nil && replicator.mode == .Client && replicator.remote != nil {
		return
	}
	if backpack.populated {
		classes.Destroy_Hierarchy(object)
		object = Backpack_Prepare(player, L)
		if object == nil {return}
		backpack = cast(^Backpack)object
	}
	backpack.populated = true
	backpack.spawn = player.character_generation
	children := slice.clone(object.children[:])
	defer delete(children)
	for child in children {
		if child != nil && !child.destroyed && classes.Is_A_Class(child, &classes.Tool_Class) {
			classes.Destroy_Hierarchy(child)
		}
	}
	starter_pack := DataModel_Get_Service(model, "StarterPack")
	backpack_copy_tools(L, player.signal_registry, starter_pack, object)
	backpack_copy_tools(L, player.signal_registry, gear, object)
}

PlayerGui_Prepare :: proc(player: ^Player, L: ^vm.State) -> ^classes.Object {
	if player == nil || player.destroyed || player.signal_registry == nil || L == nil {return nil}
	registry := player.signal_registry
	object := client_scripts_ensure_child(registry, L, &player.object, "PlayerGui", "PlayerGui")
	if object == nil {return nil}
	gui := cast(^PlayerGui)object
	if gui.populated && gui.spawn == player.character_generation {return object}

	model := cast(^DataModel)registry.data_model
	if model == nil {return object}
	replicator := cast(^ReplicatorService)DataModel_Get_Service(model, "ReplicatorService")
	if replicator != nil && replicator.mode == .Client && replicator.remote != nil {
		if !replicator.replication_finished {return object}
		if replication_uses_server_player_gui(replicator) {
			gui.populated = true
			gui.spawn = player.character_generation
			return object
		}
	}
	starter := DataModel_Get_Service(model, "StarterGui")
	if starter == nil {return object}

	if !gui.populated {
		gui.populated = true
		gui.spawn = player.character_generation
		client_scripts_copy_contents(L, registry, starter, object)
	} else {
		previous_spawn := gui.spawn
		gui.spawn = player.character_generation
		if previous_spawn != 0 {
			children := slice.clone(object.children[:])
			defer delete(children)
			for child in children {
				if classes.Is_A_Class(child, &classes.ScreenGui_Class) &&
				   !child.destroyed &&
				   child.parent == object &&
				   (cast(^classes.ScreenGui)child).reset_on_spawn {
					classes.Destroy_Hierarchy(child)
				}
			}
			client_scripts_sync_template(L, registry, starter, object)
		}
	}
	return object
}

PlayerGui_Can_Display :: proc(object: ^classes.Object, data_model: rawptr) -> bool {
	return player_gui_active(object, data_model, false)
}

// Storage containers only hide GUI. Client scripts inside them still run.
PlayerGui_Can_Run_Script :: proc(object: ^classes.Object, data_model: rawptr) -> bool {
	return player_gui_active(object, data_model, true)
}

player_gui_active :: proc(object: ^classes.Object, data_model: rawptr, is_script: bool) -> bool {
	model := cast(^DataModel)data_model
	if model == nil || model.registry == nil {return true}
	for ancestor := object.parent; ancestor != nil; ancestor = ancestor.parent {
		if ancestor.class == &StarterGui_Class && ancestor.name == "CoreGui" {return true}
		if !is_script &&
		   (ancestor.class == &ReplicatedStorage_Class || ancestor.class == &ReplicatedFirst_Class) {
			return false
		}
		player_gui := ancestor.class == &PlayerGui_Class
		starter_gui := ancestor.class == &StarterGui_Class && ClientScripts_Is_Template(ancestor)
		if !player_gui && !starter_gui {continue}
		players := cast(^Players)DataModel_Get_Service(model, "Players")
		local_player := players.local_player if players != nil else nil
		if player_gui {
			return local_player != nil && ancestor.parent == &local_player.object
		}
		if model.registry.mode == .Editor {
			return (cast(^StarterGui)ancestor).show_dev_gui
		}
		if local_player == nil {return true}
		gui := classes.Find_First_Child_Of_Class(&local_player.object, "PlayerGui")
		return gui == nil || !(cast(^PlayerGui)gui).populated
	}
	return true
}

ClientScripts_Prepare_Local_Player :: proc(data_model: ^DataModel, player: ^Player) -> int {
	if data_model == nil || data_model.registry == nil || player == nil || player.destroyed {
		return 0
	}
	registry := data_model.registry
	if replicator := cast(^ReplicatorService)DataModel_Get_Service(
		   data_model,
		   "ReplicatorService",
	   );
	   replicator != nil &&
	   replicator.mode == .Client &&
	   replicator.remote != nil &&
	   !replicator.replication_finished {return 0}
	L := registry.vm_state.L
	if L == nil {
		return 0
	}
	PlayerGui_Prepare(player, L)

	starter_player := cast(^StarterPlayer)Ensure_Service(registry, "StarterPlayer")
	if starter_player == nil || starter_player.destroyed {
		return 0
	}

	starter_scripts := client_scripts_ensure_child(
		registry.classes,
		L,
		&starter_player.object,
		"PlayerScripts",
		"StarterPlayerScripts",
	)

	starter_character_scripts := client_scripts_ensure_child(
		registry.classes,
		L,
		&starter_player.object,
		"StarterCharacterScripts",
		"StarterCharacterScripts",
	)


	for container in starter_player.object.children {
		if container == nil ||
		   container.destroyed ||
		   !ClientScripts_Is_Client_Container(container) ||
		   container == starter_scripts ||
		   container == starter_character_scripts {
			continue
		}
		destination := starter_scripts
		if container.name == "StarterCharacterScripts" ||
		   classes.Is_A(container, "StarterCharacterScripts") {
			destination = starter_character_scripts
		}
		if destination != nil {
			copied := client_scripts_copy_contents(L, registry.classes, container, destination)
			if copied >
			   0 {fmt.eprintln("[ClientScripts] merged", copied, "template items from", container.name)}
		}
		classes.Destroy_Hierarchy(container)
	}

	player_scripts, _ := ClientScripts_Ensure_Player_Containers(registry.classes, L, player)

	copied := 0
	if player_scripts != nil {
		copied += client_scripts_sync_template(
			L,
			registry.classes,
			starter_scripts,
			player_scripts,
		)
	}

	if player.character != nil && !player.character.destroyed {
		copied += client_scripts_sync_template(
			L,
			registry.classes,
			starter_character_scripts,
			&player.character.object,
		)
	}

	return copied
}

ClientScripts_Run :: proc(script_context: ^ScriptContext, data_model: ^DataModel) -> bool {
	if script_context == nil || data_model == nil || data_model.registry == nil {
		return false
	}
	registry := data_model.registry
	if registry.mode == .Server || registry.vm_state == nil || registry.vm_state.L == nil {
		return false
	}

	players_object := Ensure_Service(registry, "Players")
	players := cast(^Players)players_object
	if players == nil || players.destroyed || players.local_player == nil {
		return false
	}
	player := players.local_player

	ClientScripts_Prepare_Local_Player(data_model, player)

	player_scripts, player_gui := ClientScripts_Ensure_Player_Containers(
		registry.classes,
		registry.vm_state.L,
		player,
	)

	roots: [dynamic]^classes.Object
	defer delete(roots)
	if player_scripts != nil {
		append(&roots, player_scripts)
	}
	if player_gui != nil {
		append(&roots, player_gui)
	}
	if player.character != nil && !player.character.destroyed {
		append(&roots, &player.character.object)
	}

	started := false
	for root in roots {
		descendants: [dynamic]^classes.Object
		classes.append_descendants(&descendants, root)
		for instance in descendants {
			if instance == nil || instance.destroyed {
				continue
			}
			kind, ok := classes.Script_Kind_Of(instance)
			if !ok || kind != .LocalScript {
				continue
			}
			common := classes.Script_Common_Of(instance)
			if common == nil || !common.enabled {
				continue
			}
			if ScriptContext_Run_Script(script_context, instance) {
				started = true
			}
		}
		delete(descendants)
	}

	return started
}

ClientScripts_Mode_Allows_Local_Script :: proc(mode: target.Mode) -> bool {
	return mode == .Client || mode == .Standalone || mode == .Singleplayer
}

ClientScripts_Describe_Containers :: proc() -> string {
	return strings.concatenate(
		{
			"PlayerScripts (from StarterPlayerScripts), PlayerGui, Character ",
			"(from StarterCharacterScripts)",
		},
	)
}
