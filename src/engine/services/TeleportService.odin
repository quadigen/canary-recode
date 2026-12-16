package services

// wire:service global="teleportService"

import "core:fmt"
import "core:strings"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

TeleportService_Class := classes.Class_Info {
	name   = "TeleportService",
	parent = &Service_Class,
}

TeleportService :: struct {
	using service:     Service,
	teleport_settings: map[string]i32,
}

teleport_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(TeleportService)
	service.service = Service_Init(&TeleportService_Class, "TeleportService", data_model)
	service.teleport_settings = make(map[string]i32)
	return &service.object
}

teleport_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "TeleportAsync",
	     "Teleport",
	     "TeleportToPlaceInstance",
	     "SetTeleportGui",
	     "GetLocalPlayerTeleportData",
	     "GetTeleportSetting",
	     "SetTeleportSetting":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

teleport_data_index :: proc(L: ^vm.State, method: string) -> int {
	switch method {
	case "Teleport":
		return 4
	case "TeleportToPlaceInstance":
		return 6
	case "TeleportAsync":
		if !vm.IsTable(L, 4) {return 0}
		vm.GetField(L, 4, "TeleportData")
		if vm.IsNil(L, -1) {
			vm.Pop(L)
			return 0
		}
		return vm.StackTop(L)
	}
	return 0
}

teleport_player_at :: proc(L: ^vm.State, index: int) -> ^Player {
	object := classes.Object_From_Argument(L, index)
	if object == nil || object.destroyed || object.class != &Player_Class {return nil}
	return cast(^Player)object
}

teleport_collect_players :: proc(
	L: ^vm.State,
	method: string,
	registry: ^Registry,
	players: ^[dynamic]^Player,
) {
	player_index := method == "TeleportToPlaceInstance" ? 4 : 3
	if player := teleport_player_at(L, player_index); player != nil {
		append(players, player)
		return
	}
	if method == "TeleportAsync" && vm.IsTable(L, player_index) {
		for index in 1 ..= vm.RawLen(L, player_index) {
			_ = vm.RawGetIndex(L, player_index, index)
			if player := teleport_player_at(L, vm.StackTop(L)); player != nil {
				append(players, player)
			}
			vm.Pop(L)
		}
		return
	}
	if (method == "TeleportAsync" || method == "Teleport") && vm.IsNoneOrNil(L, player_index) {
		if descriptor := Find_Service(registry, "Players");
		   descriptor != nil && descriptor.object != nil {
			for child in (cast(^Players)descriptor.object).children {
				if child != nil && !child.destroyed && child.class == &Player_Class {
					append(players, cast(^Player)child)
				}
			}
		}
	}
}

teleport_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^TeleportService)object
	switch method {
	case "TeleportAsync", "Teleport", "TeleportToPlaceInstance":
		id, is_string := vm.ToString(L, 2)
		if !is_string {
			return vm.RaiseError(
					L,
					fmt.tprintf(
						"TeleportService:%s expects a scene name such as \"main\"",
						method,
					),
				),
				true
		}
		registry := service.data_model.registry
		target := strings.clone(id, context.temp_allocator)
		data_index := teleport_data_index(L, method)
		if replicator := Scene_Replicator_Server(registry); replicator != nil {
			players: [dynamic]^Player
			defer delete(players)
			teleport_collect_players(L, method, registry, &players)
			for player in players {
				if message := Scene_Request_Player_Teleport(
					registry,
					L,
					player,
					target,
					data_index,
				); message != "" {
					return vm.RaiseError(
							L,
							fmt.tprintf("TeleportService:%s: %s", method, message),
						),
						true
				}
			}
			return 0, true
		}
		message := Scene_Request_Teleport(registry, L, target, data_index)
		if message !=
		   "" {return vm.RaiseError(L, fmt.tprintf("TeleportService:%s: %s", method, message)), true}
		return 0, true
	case "GetTeleportSetting":
		name := vm.ArgString(L, 2)
		if reference, found := service.teleport_settings[name]; found {
			vm.PushRegistryReference(L, reference)
		} else {
			vm.PushNil(L)
		}
		return 1, true
	case "SetTeleportSetting":
		name := vm.ArgString(L, 2)
		if name == "" {
			return vm.RaiseError(
					L,
					"TeleportService:SetTeleportSetting expects a non-empty setting name",
				),
				true
		}
		if reference, found := service.teleport_settings[name]; found {
			vm.ReleaseValue(L, reference)
			deleted_key, _ := delete_key(&service.teleport_settings, name)
			delete(deleted_key)
		}
		if !vm.IsNil(L, 3) {
			vm.PushValue(L, 3)
			reference := vm.RetainValue(L)
			vm.Pop(L)
			service.teleport_settings[strings.clone(name)] = reference
		}
		return 0, true
	case "GetLocalPlayerTeleportData":
		Scene_Push_Arrival_Data(service.data_model.registry, L)
		return 1, true
	case "SetTeleportGui":
		vm.PushNil(L)
		return 1, true
	}
	return 0, false
}

teleport_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^TeleportService)object
	if service != nil {
		if object.signal_registry != nil &&
		   object.signal_registry.vm_state != nil &&
		   object.signal_registry.vm_state.L != nil {
			for _, reference in service.teleport_settings {
				vm.ReleaseValue(object.signal_registry.vm_state.L, reference)
			}
		}
		for key in service.teleport_settings {delete(key)}
		delete(service.teleport_settings)
	}
	classes.Object_Destroy(object)
	free(service)
}

Register_TeleportService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&TeleportService_Class,
		teleport_service_construct,
		teleport_service_destroy,
		creatable = false,
		get = teleport_service_get,
		namecall = teleport_service_namecall,
		methods = []string {
			"TeleportAsync",
			"Teleport",
			"TeleportToPlaceInstance",
			"SetTeleportGui",
			"GetLocalPlayerTeleportData",
			"GetTeleportSetting",
			"SetTeleportSetting",
		},
	)
}
