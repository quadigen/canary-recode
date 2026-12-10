package services

import vm "../vm"
import "core:strings"

Replication_Kind_Mod_Pack :: u8(42)
Replication_Kind_Mod_Unload :: u8(43)

REPLICATION_MOD_HEADER :: 64
REPLICATION_MOD_CHUNK_MAX :: 32 * 1024

Replication_Mod_Send :: struct {
	id:     string,
	offset: int,
}

Replication_Mod_Receive :: struct {
	id:    string,
	total: int,
	bytes: [dynamic]u8,
}

replication_clear_mod_receive :: proc(transfer: ^Replication_Mod_Receive) {
	delete(transfer.id)
	delete(transfer.bytes)
	transfer^ = {}
}

replication_mod_service :: proc(service: ^ReplicatorService) -> ^ModService {
	if service.data_model == nil || service.data_model.registry == nil {return nil}
	descriptor := Find_Service(service.data_model.registry, "ModService")
	if descriptor == nil || descriptor.object == nil {return nil}
	return cast(^ModService)descriptor.object
}

replication_send_mods :: proc(service: ^ReplicatorService, connection: ^Replication_Peer) {
	if service.mode != .Server {return}
	if (connection.client_capabilities & service.server_capabilities & Replication_Capability_Mods) == 0 {
		return
	}
	mods := replication_mod_service(service)

	stale: [dynamic]string
	defer delete(stale)
	for id in connection.mods_sent {
		record: ^Mod_Record
		if mods != nil {record, _ = mod_find(mods, id)}
		if record == nil || record.pack == nil {append(&stale, id)}
	}
	for id in stale {
		bytes: [dynamic]u8
		replication_put_string(&bytes, id)
		sent := replication_send(service, connection.peer, Replication_Kind_Mod_Unload, bytes[:])
		delete(bytes)
		if !sent {return}
		delete_key(&connection.mods_sent, id)
		delete(id)
	}
	if mods == nil {return}

	transfer := &connection.mod_send
	if transfer.id != "" {
		record, _ := mod_find(mods, transfer.id)
		if record == nil || record.pack == nil {
			delete(transfer.id)
			transfer^ = {}
		}
	}
	if transfer.id == "" {
		for record in mods.mods {
			if record.pack == nil || connection.mods_sent[record.id] {continue}
			transfer.id = strings.clone(record.id)
			transfer.offset = 0
			break
		}
	}
	if transfer.id == "" {return}
	record, _ := mod_find(mods, transfer.id)

	for transfer.offset < len(record.pack) || len(record.pack) == 0 {
		budget :=
			min(
				replication_remaining_budget(service, connection, Replication_Kind_Mod_Pack) - 5,
				REPLICATION_MOD_CHUNK_MAX,
			) -
			REPLICATION_MOD_HEADER -
			len(record.id)
		if budget < 1 {return}
		end := transfer.offset + min(len(record.pack) - transfer.offset, budget)
		payload: [dynamic]u8
		replication_put_string(&payload, record.id)
		replication_put_u32(&payload, u32(len(record.pack)))
		replication_put_u32(&payload, u32(transfer.offset))
		append(&payload, ..record.pack[transfer.offset:end])
		sent := replication_send(service, connection.peer, Replication_Kind_Mod_Pack, payload[:])
		delete(payload)
		if !sent {return}
		transfer.offset = end
		if end >= len(record.pack) {break}
	}
	connection.mods_sent[transfer.id] = true
	transfer^ = {}
}

replication_receive_mod_pack :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote || !service.handshake_complete {return}
	id := replication_read_string(reader)
	total := int(replication_read_u32(reader))
	offset := int(replication_read_u32(reader))
	if !reader.valid || !mod_id_valid(id) || total <= 0 || total > MOD_MAX_FILE_SIZE {
		reader.valid = false
		return
	}
	chunk := reader.data[reader.offset:]
	reader.offset = len(reader.data)
	transfer := &service.mod_receive
	if offset == 0 {
		replication_clear_mod_receive(transfer)
		transfer.id = strings.clone(id)
		transfer.total = total
		reserve(&transfer.bytes, total)
	}
	if transfer.id != id ||
	   transfer.total != total ||
	   offset != len(transfer.bytes) ||
	   len(chunk) > total - offset ||
	   len(chunk) == 0 {
		replication_clear_mod_receive(transfer)
		reader.valid = false
		return
	}
	append(&transfer.bytes, ..chunk)
	if len(transfer.bytes) < total {return}
	mods := cast(^ModService)DataModel_Get_Service(service.data_model, "ModService")
	if mods != nil {Mod_Receive_Replicated(mods, L, transfer.id, transfer.bytes[:])}
	replication_clear_mod_receive(transfer)
}

replication_receive_mod_unload :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote {return}
	id := replication_read_string(reader)
	if !reader.valid {return}
	if mods := replication_mod_service(service); mods != nil {Mod_Unload_Replicated(mods, L, id)}
}

replication_client_reset_mods :: proc(service: ^ReplicatorService, L: ^vm.State) {
	replication_clear_mod_receive(&service.mod_receive)
	if L == nil {return}
	if mods := replication_mod_service(service); mods != nil {Mod_Unload_All_Replicated(mods, L)}
}
