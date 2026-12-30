package services

import "core:crypto"
import "core:fmt"
import "core:strings"

import classes "../classes"
import serializer "../serializer"
import signals "../signals"
import vm "../vm"

Replication_Disconnect_Code :: enum u8 {
	None            = 0,
	Kicked          = 1,
	Server_Shutdown = 2,
	Session_Expired = 3,
	Client_Left     = 4,
	Connection_Lost = 5,
	Rejected        = 6,
}

Replication_Connect_Kind :: enum u8 {
	Ip,
	P2p,
}

REPLICATION_DEFAULT_GRACE_PERIOD :: 30
REPLICATION_MAX_GRACE_PERIOD :: 600
REPLICATION_MAX_DISCONNECT_REASON :: 512
REPLICATION_MAX_RESUME_ENTITIES :: 120_000
REPLICATION_SESSION_TOKEN_BYTES :: 24

replication_disconnect_code_name :: proc(code: Replication_Disconnect_Code) -> string {
	switch code {
	case .None:
		return "None"
	case .Kicked:
		return "Kicked"
	case .Server_Shutdown:
		return "ServerShutdown"
	case .Session_Expired:
		return "SessionExpired"
	case .Client_Left:
		return "ClientLeft"
	case .Connection_Lost:
		return "ConnectionLost"
	case .Rejected:
		return "Rejected"
	}
	return "None"
}

replication_make_session_token :: proc() -> string {
	raw: [REPLICATION_SESSION_TOKEN_BYTES]u8
	crypto.rand_bytes(raw[:])
	digits := "0123456789abcdef"
	builder := strings.builder_make(0, REPLICATION_SESSION_TOKEN_BYTES * 2)
	for byte in raw {
		strings.write_byte(&builder, digits[byte >> 4])
		strings.write_byte(&builder, digits[byte & 15])
	}
	return strings.to_string(builder)
}

replication_set_owned_string :: proc(target: ^string, value: string) {
	if len(target^) > 0 {delete(target^)}
	target^ = ""
	if len(value) > 0 {target^ = strings.clone(value)}
}

replication_session_signal :: proc(service: ^ReplicatorService, slot: ^^signals.Signal) -> ^signals.Signal {
	if slot^ == nil &&
	   service.signal_registry != nil &&
	   service.signal_registry.signal_registry != nil {
		slot^ = signals.Create(service.signal_registry.signal_registry)
	}
	return slot^
}

replication_fire_disconnected :: proc(service: ^ReplicatorService, L: ^vm.State) {
	if L == nil || service.disconnected_signal == nil {return}
	vm.PushString(L, replication_disconnect_code_name(service.disconnect_code))
	vm.PushString(L, service.disconnect_reason)
	signals.Fire(L, service.disconnected_signal, 2)
	vm.Pop(L, 2)
}

replication_send_disconnect :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	code: Replication_Disconnect_Code,
	reason: string,
) -> bool {
	if peer == nil {return false}
	if (remote_common_capabilities(service, peer) & Replication_Capability_Disconnect_Reason) ==
	   0 {return false}
	bytes: [dynamic]u8
	defer delete(bytes)
	append(&bytes, u8(code))
	text := reason
	if len(text) > REPLICATION_MAX_DISCONNECT_REASON {text = text[:REPLICATION_MAX_DISCONNECT_REASON]}
	replication_put_string(&bytes, text)
	return replication_send(service, peer, Replication_Kind_Disconnect, bytes[:], true)
}

replication_end_peer :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	index: int,
	notify: bool,
) {
	if index < 0 || index >= len(service.peers) {return}
	item := &service.peers[index]
	owner_id: u32
	if item.player != nil && !item.player.destroyed {
		owner_id = item.player.user_id
		if L != nil {
			players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
			Players_Remove(players, L, item.player)
		}
	}
	item.player = nil
	Replication_Peer_Dispose(item)
	ordered_remove(&service.peers, index)
	if owner_id != 0 {replication_reclaim_disconnected_owner(service, owner_id)}
	service.connected = false
	for other in service.peers {
		if other.handshake_complete && !other.detached {service.connected = true; break}
	}
}

Replication_Kick :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	player: ^Player,
	code: Replication_Disconnect_Code,
	reason: string,
) -> bool {
	if service == nil || player == nil {return false}
	switch service.mode {
	case .Server:
		for &connection, index in service.peers {
			if connection.player != player {continue}
			if connection.detached {
				replication_end_peer(service, L, index, false)
				service.players_kicked += 1
				return true
			}
			_ = replication_send_disconnect(service, connection.peer, code, reason)
			transport_host_flush(service.host)
			connection.kicked = true
			connection.handshake_complete = false
			peer := connection.peer
			owner_id := player.user_id
			if L != nil {
				players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
				Players_Remove(players, L, player)
			}
			connection.player = nil
			replication_reclaim_disconnected_owner(service, owner_id)
			transport_peer_disconnect(peer)
			service.players_kicked += 1
			fmt.printf(
				"[Replication] removed %s (%s)%s%s\n",
				player.name,
				replication_disconnect_code_name(code),
				len(reason) > 0 ? ": " : "",
				reason,
			)
			return true
		}
		return false
	case .Client:
		players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
		if players == nil || players.local_player != player {return false}
		replication_client_leave(service, L, code, reason)
		return true
	case .Stopped:
		return false
	}
	return false
}

replication_client_leave :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	code: Replication_Disconnect_Code,
	reason: string,
) {
	if service.mode != .Client {return}
	if service.remote != nil {
		_ = replication_send_disconnect(service, service.remote, .Client_Left, "")
		transport_host_flush(service.host)
		transport_peer_disconnect(service.remote)
		transport_host_flush(service.host)
	}
	service.remote = nil
	replication_client_session_over(service, L, code, reason)
}

replication_client_session_over :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	code: Replication_Disconnect_Code,
	reason: string,
) {
	already := service.session_ended
	service.session_ended = true
	service.reconnecting = false
	service.connected = false
	service.handshake_complete = false
	service.remote_allow_client_ownership_requests = false
	service.disconnect_code = code
	replication_set_owned_string(&service.disconnect_reason, reason)
	if len(service.session_token) > 0 {delete(service.session_token)}
	service.session_token = ""
	if !already {replication_fire_disconnected(service, L)}
}

replication_receive_disconnect :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if (reader.capabilities & Replication_Capability_Disconnect_Reason) == 0 {
		reader.valid = false
		return
	}
	code_value := replication_read_u8(reader)
	reason := replication_read_string(reader)
	if !reader.valid ||
	   reader.offset != len(reader.data) ||
	   code_value > u8(max(Replication_Disconnect_Code)) ||
	   len(reason) > REPLICATION_MAX_DISCONNECT_REASON {
		reader.valid = false
		return
	}
	code := Replication_Disconnect_Code(code_value)
	switch service.mode {
	case .Server:
		connection := replication_peer_of(service, peer)
		if connection == nil {return}
		connection.kicked = true
		if code != .Client_Left || connection.player == nil || connection.player.destroyed {return}
		player := connection.player
		owner_id := player.user_id
		connection.handshake_complete = false
		connection.player = nil
		if L != nil {
			players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
			Players_Remove(players, L, player)
		}
		replication_reclaim_disconnected_owner(service, owner_id)
		service.connected = false
		for other in service.peers {
			if other.handshake_complete && !other.detached {service.connected = true; break}
		}
	case .Client:
		if peer != service.remote {return}
		fmt.eprintf(
			"[Replication] the server ended this session (%s)%s%s\n",
			replication_disconnect_code_name(code),
			len(reason) > 0 ? ": " : "",
			reason,
		)
		remote := service.remote
		service.remote = nil
		transport_peer_disconnect(remote)
		replication_client_session_over(service, L, code, reason)
	case .Stopped:
	}
}

replication_client_can_resume :: proc(service: ^ReplicatorService) -> bool {
	return(
		service.mode == .Client &&
		service.auto_reconnect &&
		!service.session_ended &&
		service.reconnect_grace_period > 0 &&
		len(service.session_token) > 0 &&
		(service.server_capabilities & Replication_Capability_Session_Resume) != 0 \
	)
}

replication_client_begin_reconnect :: proc(service: ^ReplicatorService, L: ^vm.State) {
	service.reconnecting = true
	service.reconnect_started = service.clock
	service.reconnect_timer = 0.25
	service.reconnect_attempts = 0
	fmt.println("[Replication] lost the server; trying to resume the session")
}

replication_client_connect :: proc(service: ^ReplicatorService) -> bool {
	if service.host != nil {
		service.remote = nil
		transport_host_destroy(service.host)
		service.host = nil
	}
	service.host = transport_host_create_client()
	if service.host == nil {return false}
	when ODIN_OS != .JS {
		_ = transport_host_set_send_rate(service.host, replication_get_send_rate(service))
	}
	switch service.connect_kind {
	case .Ip:
		service.remote = transport_host_connect(
			service.host,
			service.join_address,
			service.join_port,
			2,
		)
	case .P2p:
		service.remote = replication_p2p_connect(service)
	}
	service.elapsed = 0
	service.handshake_elapsed = 0
	return service.remote != nil
}

replication_reconnect_step :: proc(service: ^ReplicatorService, L: ^vm.State, delta_time: f32) {
	if service.mode != .Client || !service.reconnecting || service.remote != nil {return}
	if service.clock - service.reconnect_started > service.reconnect_grace_period {
		fmt.eprintln("[Replication] could not resume the session before it expired")
		replication_client_session_over(service, L, .Connection_Lost, "")
		return
	}
	service.reconnect_timer -= delta_time
	if service.reconnect_timer > 0 {return}
	service.reconnect_attempts += 1
	service.reconnect_timer = min(0.5 * f32(u32(1) << u32(min(service.reconnect_attempts, 4))), 5)
	if service.reconnecting_signal != nil && L != nil {
		vm.PushNumber(L, f64(service.reconnect_attempts))
		signals.Fire(L, service.reconnecting_signal, 1)
		vm.Pop(L)
	}
	_ = replication_client_connect(service)
}

replication_client_reset_world :: proc(service: ^ReplicatorService, L: ^vm.State) {
	if service.mode != .Client {return}
	replication_client_reset_mods(service, L)
	replication_asset_pending_reset(service)
	replication_clear_script_receive(&service.script_receive)
	replication_clear_metadata_receive(&service.metadata_receive)
	objects: [dynamic]^classes.Object
	defer delete(objects)
	if L != nil {replication_clear_root_metadata(service, L)}
	for item in service.entity_list {
		if item.object == nil || item.object.destroyed {continue}
		if L != nil && classes.Is_A(item.object, "CharacterModel") {
			CharacterService_Unbind(
				service.data_model,
				cast(^classes.CharacterModel)item.object,
				L,
			)
		}
		append(&objects, item.object)
	}
	for item in service.entity_list {
		delete(item.recipients)
		delete(item.samples)
		delete(item.pose)
		free(item)
	}
	clear(&service.entity_list)
	clear(&service.entity_by_id)
	clear(&service.entity_ids)
	for object in objects {
		if !object.destroyed {classes.Destroy_Hierarchy(object)}
	}
	delete(service.terrain_pending)
	service.terrain_pending = nil
	service.terrain_receiving = false
	service.terrain_header_seen = false
	service.terrain_table_complete = false
	service.asset_table_complete = false
	service.scene_ready = false
	service.replication_finished = false
	service.time_offset_measured = false
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if L != nil && players != nil && players.local_player != nil {
		Players_Remove(players, L, players.local_player)
	}
}

replication_put_resume :: proc(service: ^ReplicatorService, bytes: ^[dynamic]u8) {
	replication_put_string(bytes, service.session_token)
	count := min(len(service.entity_list), REPLICATION_MAX_RESUME_ENTITIES)
	replication_put_u32(bytes, u32(count))
	for item in service.entity_list[:count] {replication_put_u32(bytes, item.id)}
}

replication_server_detach :: proc(service: ^ReplicatorService, connection: ^Replication_Peer) -> bool {
	if !connection.handshake_complete ||
	   connection.kicked ||
	   connection.detached ||
	   connection.player == nil ||
	   connection.player.destroyed ||
	   service.shutting_down ||
	   service.reconnect_grace_period <= 0 ||
	   len(connection.session_token) == 0 ||
	   (connection.client_capabilities & Replication_Capability_Session_Resume) == 0 {
		return false
	}
	connection.detached = true
	connection.detached_at = service.clock
	connection.peer = nil
	clear(&connection.join_batch)
	connection.join_batch_enabled = false
	fmt.printf(
		"[Replication] %s dropped; holding the session for %.1f s\n",
		connection.player.name,
		service.reconnect_grace_period,
	)
	return true
}

replication_server_expire_sessions :: proc(service: ^ReplicatorService, L: ^vm.State) {
	if service.mode != .Server {return}
	for index := len(service.peers) - 1; index >= 0; index -= 1 {
		connection := &service.peers[index]
		if !connection.detached {continue}
		if service.clock - connection.detached_at < service.reconnect_grace_period &&
		   !service.shutting_down {continue}
		if connection.player != nil {
			fmt.printf("[Replication] the session of %s expired\n", connection.player.name)
		}
		replication_end_peer(service, L, index, false)
	}
}

replication_reset_peer_streams :: proc(connection: ^Replication_Peer, holding: map[u32]bool) {
	stale: [dynamic]u32
	defer delete(stale)
	for id in connection.known {
		if !holding[id] {append(&stale, id)}
	}
	for id in stale {replication_forget_peer_entity(connection, id)}
	clear(&connection.initialized)
	clear(&connection.part_states)
	clear(&connection.property_hashes)
	clear(&connection.extra_hashes)
	clear(&connection.acked_state)
	clear(&connection.acked_property)
	clear(&connection.acked_extra)
	clear(&connection.deformable)
	clear(&connection.cloth_states)
	clear(&connection.pose_sent)
	clear(&connection.reliable_join_properties)
	clear(&connection.script_sources)
	clear(&connection.metadata_revisions)
	clear(&connection.appearance_states)
	replication_clear_script_send(&connection.script_send)
	replication_clear_scatter_sends(connection)
	replication_clear_metadata_send(&connection.metadata_send)
	clear(&connection.join_batch)
	connection.gravity_sent = false
	connection.last_dimension = .D3
	connection.ownership_policy_sent = false
	connection.character_settings_sent = false
	connection.bytes_this_tick = 0
}

replication_server_resume :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	fresh: ^Replication_Peer,
	token: string,
	holding_ids: []u32,
	capabilities: u32,
	stale: ^[dynamic]u32,
) -> bool {
	if len(token) == 0 || service.reconnect_grace_period <= 0 {return false}
	held_index := -1
	for &candidate, index in service.peers {
		if !candidate.detached || len(candidate.session_token) == 0 {continue}
		if replication_tokens_equal(candidate.session_token, token) {held_index = index; break}
	}
	if held_index < 0 {return false}
	fresh_index := -1
	for &candidate, index in service.peers {
		if &candidate == fresh {fresh_index = index; break}
	}
	if fresh_index < 0 {return false}
	peer := fresh.peer
	accepted_at := fresh.accepted_at_ms
	Replication_Peer_Dispose(fresh)
	fresh^ = service.peers[held_index]
	service.peers[held_index] = {}
	ordered_remove(&service.peers, held_index)
	connection := replication_peer_of_session(service, token)
	if connection == nil {return false}
	connection.peer = peer
	connection.accepted_at_ms = accepted_at
	connection.detached = false
	connection.kicked = false
	connection.client_capabilities = capabilities
	holding := make(map[u32]bool, len(holding_ids))
	defer delete(holding)
	for id in holding_ids {holding[id] = true}
	replication_reset_peer_streams(connection, holding)
	for id in holding_ids {
		if connection.known[id] != 0 && replication_entity_by_id(service, id) != nil {continue}
		replication_forget_peer_entity(connection, id)
		append(stale, id)
	}
	replication_set_owned_string(&connection.session_token, replication_make_session_token())
	service.sessions_resumed += 1
	return true
}

replication_peer_of_session :: proc(service: ^ReplicatorService, token: string) -> ^Replication_Peer {
	for &candidate in service.peers {
		if candidate.session_token == token {return &candidate}
	}
	return nil
}

replication_reset_peer_for_scene :: proc(service: ^ReplicatorService, connection: ^Replication_Peer) {
	if service == nil || connection == nil {return}
	_ = replication_flush_join_batch(service, connection)
	holding := make(map[u32]bool)
	replication_reset_peer_streams(connection, holding)
	delete(holding)
	connection.scene_ready_sent = false
	connection.finished_replicating_sent = false
	connection.asset_table_sent = false
	connection.asset_table_started = false
	connection.asset_table_index = 0
	connection.asset_table_limit = 0
	connection.asset_table_count = 0
	delete(connection.asset_transfer_id)
	connection.asset_transfer_id = ""
	connection.asset_transfer_offset = 0
	connection.terrain_snapshot_active = false
	connection.terrain_snapshot_header = false
	connection.terrain_snapshot_offset = 0
	connection.terrain_snapshot_batches = 0
	connection.terrain_initial_sent = false
	connection.terrain_stream_sent = false
	connection.terrain_cursor = 0
	connection.terrain_epoch = 0
	delete(connection.terrain_snapshot_cells)
	connection.terrain_snapshot_cells = nil
	connection.init_cursor = 0
	connection.bandwidth_cursor = 0
}

replication_receive_scene_teleport :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote || !service.handshake_complete {
		reader.valid = false
		return
	}
	name := replication_read_string(reader)
	has_data := replication_read_u8(reader)
	if !reader.valid || has_data > 1 || !serializer.Scene_Name_Is_Valid(name) {
		reader.valid = false
		return
	}
	data_ref := i32(-1)
	if has_data == 1 {
		replication_decode_value(L, reader, service.signal_registry.datatypes, 0, service)
		if !reader.valid {vm.Pop(L); return}
		data_ref = vm.RetainValue(L)
		vm.Pop(L)
	}
	if !reader.valid || reader.offset != len(reader.data) {
		reader.valid = false
		if data_ref >= 0 {vm.ReleaseValue(L, data_ref)}
		return
	}

	registry := service.data_model.registry
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	saved_id: u32
	saved_name := ""
	if players != nil && players.local_player != nil {
		saved_id = players.local_player.user_id
		saved_name = strings.clone(players.local_player.name)
	}
	defer delete(saved_name)

	script_context := ScriptContext_From_Registry(registry)
	ScriptContext_Stop_All(script_context)
	cancel_all_tasks(script_context_task_scheduler(script_context))
	signals.Begin_Session(registry.signal_registry)
	scene_expire_callbacks(registry, L)

	replication_client_reset_world(service, L)
	service.assets_received = 0
	service.asset_bytes_received = 0

	if players != nil && saved_id != 0 {
		players.local_player = Players_Add(players, L, saved_id, saved_name)
	}

	if scene_service := Scene_Service_Of(registry); scene_service != nil {
		scene_release_ref(L, &scene_service.arrival_data_ref)
		scene_service.arrival_data_ref = data_ref
		delete(scene_service.active)
		scene_service.active = serializer.Scene_Name_Is_Main(name) ? "" : strings.clone(name)
		scene_touch(scene_service)
	} else if data_ref >= 0 {
		vm.ReleaseValue(L, data_ref)
	}
	fmt.printf("[Replication] teleported to scene %s\n", name)
}

Replication_Shutdown :: proc(service: ^ReplicatorService, L: ^vm.State, reason: string) {
	if service == nil || service.mode != .Server {return}
	service.shutting_down = true
	for &connection in service.peers {
		if connection.detached || connection.peer == nil {continue}
		_ = replication_send_disconnect(service, connection.peer, .Server_Shutdown, reason)
		connection.kicked = true
	}
	transport_host_flush(service.host)
	for &connection in service.peers {
		if connection.peer != nil {transport_peer_disconnect(connection.peer)}
	}
	transport_host_flush(service.host)
	replication_server_expire_sessions(service, L)
}
