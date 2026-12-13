package services

import "core:fmt"
import "core:strings"

import classes "../classes"
import vm "../vm"

REPLICATION_MAX_SDP :: 64 * 1024
REPLICATION_DEFAULT_SIGNALING_PORT :: 10000

replication_publish_mode :: proc(service: ^ReplicatorService, mode: Replication_Mode) {
	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.vm_state != nil &&
	   service.data_model.registry.vm_state.L != nil {
		local := replication_hosts_local_player(service)
		vm.AddGlobal_Boolean(
			service.data_model.registry.vm_state,
			"IsServer",
			mode == .Server || local,
		)
		vm.AddGlobal_Boolean(
			service.data_model.registry.vm_state,
			"IsClient",
			mode == .Client || local,
		)
	}
}

replication_hosts_local_player :: proc(service: ^ReplicatorService) -> bool {
	if service.data_model == nil || service.data_model.registry == nil {return false}
	mode := service.data_model.registry.mode
	return mode == .Singleplayer || mode == .Standalone
}

replication_free_user_id :: proc(players: ^Players, start: u32) -> u32 {
	id := max(start, 1)
	if players == nil {return id}
	for {
		taken := false
		for child in players.children {
			if child == nil || child.destroyed || !classes.Is_A(child, "Player") {continue}
			if (cast(^Player)child).user_id == id {taken = true; break}
		}
		if !taken {return id}
		id += 1
	}
}

replication_option_string :: proc(L: ^vm.State, index: int, name: string) -> (string, bool) {
	_ = vm.GetField(L, index, name)
	defer vm.Pop(L)
	if vm.IsNoneOrNil(L, -1) {return "", true}
	if !vm.IsString(L, -1) {return "", false}
	return strings.clone(vm.ArgString(L, -1), context.temp_allocator), true
}

replication_read_server_options :: proc(
	L: ^vm.State,
	service: ^ReplicatorService,
	index: int,
) -> bool {
	certificate, ok_certificate := replication_option_string(L, index, "tlsCertificate")
	key, ok_key := replication_option_string(L, index, "tlsPrivateKey")
	ice, ok_ice := replication_option_string(L, index, "iceServers")
	if !ok_certificate || !ok_key || !ok_ice {
		_ = vm.RaiseError(L, "StartServer options must be strings")
		return false
	}
	if (len(certificate) == 0) != (len(key) == 0) {
		_ = vm.RaiseError(L, "tlsCertificate and tlsPrivateKey must be given together")
		return false
	}
	if len(certificate) > 4096 || len(key) > 4096 || len(ice) > 2048 {
		_ = vm.RaiseError(L, "StartServer option is too long")
		return false
	}
	replication_set_owned_string(&service.tls_certificate, certificate)
	replication_set_owned_string(&service.tls_private_key, key)
	if len(ice) > 0 {replication_set_owned_string(&service.ice_servers, ice)}
	return true
}

replication_receive_webrtc_signal :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if (reader.capabilities & Replication_Capability_Webrtc) == 0 {
		reader.valid = false
		return
	}
	kind := replication_read_u8(reader)
	sdp := replication_read_string(reader)
	if !reader.valid ||
	   reader.offset != len(reader.data) ||
	   kind > 1 ||
	   len(sdp) > REPLICATION_MAX_SDP {
		reader.valid = false
		return
	}
	switch service.mode {
	case .Server:
		if kind != 0 {reader.valid = false; return}
		connection := replication_peer_of(service, peer)
		if connection == nil || !connection.handshake_complete {return}
		now_ms := transport_time_get()
		if transmute(i32)(now_ms - connection.webrtc_offer_window) >= 1000 {
			connection.webrtc_offer_window = now_ms
			connection.webrtc_offer_count = 0
		}
		connection.webrtc_offer_count += 1
		if connection.webrtc_offer_count > 8 {
			fmt.eprintln("[WebRTC] rejecting offer flood from a connected peer")
			return
		}
		if !transport_peer_accept_webrtc_offer(service.host, peer, sdp) {
			fmt.eprintln("[WebRTC] could not accept an unreliable channel offer")
		}
	case .Client:
		if kind != 1 || peer != service.remote {reader.valid = false; return}
		replication_webrtc_client_answer(service, sdp)
	case .Stopped:
	}
}

replication_update_connection_quality :: proc(service: ^ReplicatorService) {
	switch service.mode {
	case .Server:
		for &connection in service.peers {
			if connection.peer == nil ||
			   connection.player == nil ||
			   connection.player.destroyed {continue}
			if status, ok := transport_peer_status(connection.peer); ok {
				connection.ping_ms = status.ping_ms
				connection.player.network_ping = f64(status.ping_ms) / 1000
			}
		}
	case .Client:
		replication_webrtc_client_step(service)
		players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
		if players == nil || players.local_player == nil || service.remote == nil {return}
		if status, ok := transport_peer_status(service.remote); ok {
			players.local_player.network_ping = f64(status.ping_ms) / 1000
		} else if service.rtt_measured {
			players.local_player.network_ping = f64(service.rtt_ms) / 1000
		}
	case .Stopped:
	}
}

replication_note_rtt :: proc(service: ^ReplicatorService, sample_ms: f32) {
	if sample_ms < 0 || sample_ms > 10_000 {return}
	if !service.rtt_measured {
		service.rtt_ms = sample_ms
		service.rtt_measured = true
	} else {
		service.rtt_ms += (sample_ms - service.rtt_ms) * 0.25
	}
}

replication_push_status_table :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	player: ^Player,
	held: bool,
) {
	status, ok := transport_peer_status(peer)
	if !ok && service.mode == .Client && service.rtt_measured {
		status.ping_ms = service.rtt_ms
		status.transport = "WebSocket"
		status.quality_local = 1
		status.quality_remote = 1
		ok = true
	}
	vm.NewTable(L, 0, 20)
	if player != nil && !player.destroyed {
		vm.PushNumber(L, f64(player.user_id)); vm.SetField(L, -2, "userId")
		vm.PushString(L, player.name); vm.SetField(L, -2, "name")
	}
	vm.PushBoolean(L, held); vm.SetField(L, -2, "held")
	vm.PushBoolean(L, ok); vm.SetField(L, -2, "measured")
	vm.PushString(L, status.transport if ok else ""); vm.SetField(L, -2, "transport")
	vm.PushNumber(L, f64(status.ping_ms) / 1000); vm.SetField(L, -2, "ping")
	vm.PushNumber(L, f64(status.ping_ms)); vm.SetField(L, -2, "pingMs")
	vm.PushNumber(L, f64(status.quality_local)); vm.SetField(L, -2, "quality")
	vm.PushNumber(L, f64(status.quality_remote)); vm.SetField(L, -2, "remoteQuality")
	vm.PushNumber(L, f64(status.out_bytes)); vm.SetField(L, -2, "outBytesPerSecond")
	vm.PushNumber(L, f64(status.in_bytes)); vm.SetField(L, -2, "inBytesPerSecond")
	vm.PushNumber(L, f64(status.out_packets)); vm.SetField(L, -2, "outPacketsPerSecond")
	vm.PushNumber(L, f64(status.in_packets)); vm.SetField(L, -2, "inPacketsPerSecond")
	vm.PushNumber(L, f64(status.send_rate)); vm.SetField(L, -2, "sendRate")
	vm.PushNumber(L, f64(status.pending_reliable)); vm.SetField(L, -2, "pendingReliable")
	vm.PushNumber(L, f64(status.pending_unreliable)); vm.SetField(L, -2, "pendingUnreliable")
	vm.PushNumber(L, f64(status.unacked_reliable)); vm.SetField(L, -2, "unackedReliable")
	vm.PushNumber(L, f64(status.queue_time)); vm.SetField(L, -2, "queueTime")
	vm.PushBoolean(L, status.relayed); vm.SetField(L, -2, "relayed")
	vm.PushBoolean(L, status.webrtc); vm.SetField(L, -2, "webrtc")
	vm.PushBoolean(L, status.encrypted); vm.SetField(L, -2, "encrypted")
}

replication_push_connection_list :: proc(service: ^ReplicatorService, L: ^vm.State) -> i32 {
	vm.NewTable(L, len(service.peers), 0)
	index := 1
	switch service.mode {
	case .Server:
		for &connection in service.peers {
			if !connection.handshake_complete && !connection.detached {continue}
			replication_push_status_table(
				service,
				L,
				connection.peer,
				connection.player,
				connection.detached,
			)
			vm.SetArrayValue(L, -2, index)
			index += 1
		}
	case .Client:
		if service.remote != nil {
			players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
			local: ^Player
			if players != nil {local = players.local_player}
			replication_push_status_table(service, L, service.remote, local, false)
			vm.SetArrayValue(L, -2, index)
		}
	case .Stopped:
	}
	return 1
}

replication_push_connection_stats :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	target: ^classes.Object,
) -> i32 {
	switch service.mode {
	case .Server:
		if target == nil || !classes.Is_A(target, "Player") {
			vm.PushNil(L)
			return 1
		}
		for &connection in service.peers {
			if connection.player == nil || &connection.player.object != target {continue}
			replication_push_status_table(
				service,
				L,
				connection.peer,
				connection.player,
				connection.detached,
			)
			return 1
		}
	case .Client:
		if service.remote != nil {
			players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
			local: ^Player
			if players != nil {local = players.local_player}
			replication_push_status_table(service, L, service.remote, local, false)
			return 1
		}
	case .Stopped:
	}
	vm.PushNil(L)
	return 1
}

replication_p2p_namecall :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	object: ^classes.Object,
	method: string,
) -> i32 {
	when ODIN_OS == .JS {
		return vm.RaiseError(L, "peer-to-peer networking is not available in the browser build")
	} else {
		switch method {
		case "StartSignalingServer":
			address := vm.ArgOptionalString(L, 2, "0.0.0.0")
			port := vm.ArgOptionalNumber(L, 3, REPLICATION_DEFAULT_SIGNALING_PORT)
			if port < 1 || port > 65535 || f64(i64(port)) != port {
				return vm.RaiseError(L, "invalid signaling port")
			}
			if service.p2p_signaling_server != nil {
				replication_p2p_signaling_server_stop(service.p2p_signaling_server)
			}
			service.p2p_signaling_server = replication_p2p_signaling_server_start(
				address,
				u16(port),
			)
			vm.PushBoolean(L, service.p2p_signaling_server != nil)
			return 1
		case "StartP2PHost", "ConnectP2P":
			identity := vm.ArgString(L, 2)
			if !replication_p2p_valid_name(identity) {
				return vm.RaiseError(
					L,
					"P2P identity must be 1-30 letters, digits, '-', '_' or '.'",
				)
			}
			address := vm.ArgOptionalString(L, 3, "127.0.0.1")
			port := vm.ArgOptionalNumber(L, 4, REPLICATION_DEFAULT_SIGNALING_PORT)
			if port < 1 || port > 65535 || f64(i64(port)) != port {
				return vm.RaiseError(L, "invalid signaling port")
			}
			mode := Replication_Mode.Server if method == "StartP2PHost" else .Client
			if replication_p2p_begin(service, mode, identity, address, u16(port)) {
				classes.Push_Object(L, object)
			} else {
				vm.PushNil(L)
			}
			return 1
		}
		return 0
	}
}
