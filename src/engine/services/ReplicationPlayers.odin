package services

import vm "../vm"
import "core:slice"

Replication_Kind_Player_List :: u8(53)

Player_List_Mode :: enum u8 {
	Joined,
	Complete,
}

player_list_put :: proc(payload: ^[dynamic]u8, player: ^Player) {
	replication_put_u32(payload, player.user_id)
	replication_put_string(payload, player.name)
}

player_list_send_all :: proc(service: ^ReplicatorService, connection: ^Replication_Peer) {
	if service == nil || service.mode != .Server || connection == nil {return}
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if players == nil {return}
	payload: [dynamic]u8
	defer delete(payload)
	append(&payload, u8(Player_List_Mode.Complete))
	for child in players.children {
		if child == nil || child.destroyed || child.class != &Player_Class {continue}
		player_list_put(&payload, cast(^Player)child)
	}
	_ = replication_send(service, connection.peer, Replication_Kind_Player_List, payload[:])
}

player_list_announce :: proc(service: ^ReplicatorService, player: ^Player) {
	if service == nil || service.mode != .Server || player == nil || player.destroyed {return}
	payload: [dynamic]u8
	defer delete(payload)
	append(&payload, u8(Player_List_Mode.Joined))
	player_list_put(&payload, player)
	for &connection in service.peers {
		if !connection.handshake_complete ||
		   connection.detached ||
		   connection.peer == nil ||
		   connection.player == player {continue}
		_ = replication_send(service, connection.peer, Replication_Kind_Player_List, payload[:])
	}
}

player_list_receive :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote || !service.handshake_complete {
		reader.valid = false
		return
	}
	mode := replication_read_u8(reader)
	if !reader.valid || mode > u8(max(Player_List_Mode)) {reader.valid = false; return}
	Entry :: struct {
		id:   u32,
		name: string,
	}
	entries: [dynamic]Entry
	defer delete(entries)
	for reader.valid && reader.offset < len(reader.data) {
		entry := Entry {
			id   = replication_read_u32(reader),
			name = replication_read_string(reader),
		}
		if !reader.valid || entry.id == 0 || len(entry.name) > 64 {reader.valid = false; return}
		append(&entries, entry)
	}
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if players == nil {return}
	if Player_List_Mode(mode) == .Complete {
		keep := make(map[u32]bool, len(entries))
		defer delete(keep)
		for entry in entries {keep[entry.id] = true}
		if players.local_player != nil {keep[players.local_player.user_id] = true}
		players_remove_except(players, L, keep)
	}
	for entry in entries {
		if Players_Find_By_User_Id(players, entry.id) == nil {
			_ = Players_Add(players, L, entry.id, entry.name)
		}
	}
}

players_remove_except :: proc(players: ^Players, L: ^vm.State, keep: map[u32]bool) {
	if players == nil || L == nil {return}
	children := slice.clone(players.children[:])
	defer delete(children)
	for child in children {
		if child == nil || child.destroyed || child.class != &Player_Class {continue}
		player := cast(^Player)child
		if !keep[player.user_id] {Players_Remove(players, L, player)}
	}
}
