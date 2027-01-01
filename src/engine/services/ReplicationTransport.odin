package services

import assetstore "../assetstore"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import target "../target"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:slice"
import "core:sort"
import "core:strings"


Replication_Protocol_Version: u32 = 15


Replication_Max_Frame_Payload: u32 = 1048576


Replication_Max_Native_Send_Payload: u32 = 512 * 1024 - 6


Replication_Minimum_Framing_Version: u32 = 5

REPLICATION_MAX_CLIENT_PACKETS_PER_SECOND :: 480
REPLICATION_MAX_RPC_PACKETS_PER_SECOND :: 240
REPLICATION_MAX_RPC_BYTES_PER_SECOND :: 2 * 1024 * 1024
REPLICATION_MAX_CLIENT_BYTES_PER_SECOND :: 4 * 1024 * 1024
REPLICATION_HANDSHAKE_TIMEOUT_MS :: 10000
REPLICATION_MAX_EVENTS_PER_STEP :: 4096
REPLICATION_DEFAULT_MAX_PLAYERS :: 32
REPLICATION_MAX_PLAYERS_LIMIT :: 1000
REPLICATION_MAX_ENTITIES :: 250000

Replication_Capability_Ack_Tokens: u32 = 1 << 0
Replication_Capability_Batch_Properties: u32 = 1 << 1
Replication_Capability_Time_Sync: u32 = 1 << 2


Replication_Capability_Asset_Transfer: u32 = 1 << 3


Replication_Capability_Terrain: u32 = 1 << 4


Replication_Capability_Scene_Ready: u32 = 1 << 5


Replication_Capability_Finished_Replicating: u32 = 1 << 6
Replication_Capability_Model_Pivot: u32 = 1 << 7
Replication_Capability_Group_Ownership :: u32(1 << 8)
Replication_Capability_World_Gravity :: u32(1 << 9)
Replication_Capability_Snapshot_Clock :: u32(1 << 10)
Replication_Capability_Owned_Correction :: u32(1 << 11)
Replication_Capability_Player_Gui :: u32(1 << 12)
Replication_Capability_Script_Source :: u32(1 << 13)
Replication_Capability_Metadata :: u32(1 << 14)
Replication_Capability_Player_Reference :: u32(1 << 15)
Replication_Capability_Buffer :: u32(1 << 16)
Replication_Capability_Join_Batch :: u32(1 << 17)
Replication_Capability_Character_Settings :: u32(1 << 18)
Replication_Capability_Body_Velocity :: u32(1 << 19)
Replication_Capability_Unreliable_Remote :: u32(1 << 20)
Replication_Capability_Ownership_Policy :: u32(1 << 21)
Replication_Capability_Compact_Values :: u32(1 << 22)
Replication_Capability_Compact_Physics :: u32(1 << 23)
Replication_Capability_Character_Pose :: u32(1 << 24)
Replication_Capability_Remote_Zstd :: u32(1 << 25)
Replication_Capability_Disconnect_Reason :: u32(1 << 26)
Replication_Capability_Session_Resume :: u32(1 << 27)
Replication_Capability_Quantized_Physics :: u32(1 << 28)
Replication_Capability_Join_Zstd :: u32(1 << 29)
Replication_Capability_Webrtc :: u32(1 << 30)
Replication_Capability_Mods :: u32(1 << 31)
REPLICATION_SNAPSHOT_CLOCK_RATE :: 120


Replication_Local_Capabilities: u32 =
	Replication_Capability_Ack_Tokens |
	Replication_Capability_Batch_Properties |
	Replication_Capability_Time_Sync |
	Replication_Capability_Asset_Transfer |
	Replication_Capability_Terrain |
	Replication_Capability_Scene_Ready |
	Replication_Capability_Finished_Replicating |
	Replication_Capability_Model_Pivot |
	Replication_Capability_Group_Ownership |
	Replication_Capability_World_Gravity |
	Replication_Capability_Snapshot_Clock |
	Replication_Capability_Owned_Correction |
	Replication_Capability_Player_Gui |
	Replication_Capability_Script_Source |
	Replication_Capability_Mods |
	Replication_Capability_Metadata |
	Replication_Capability_Player_Reference |
	Replication_Capability_Buffer |
	Replication_Capability_Join_Batch |
	Replication_Capability_Character_Settings |
	Replication_Capability_Body_Velocity |
	Replication_Capability_Unreliable_Remote |
	Replication_Capability_Ownership_Policy |
	Replication_Capability_Compact_Values |
	Replication_Capability_Compact_Physics |
	Replication_Capability_Character_Pose |
	Replication_Capability_Remote_Zstd |
	Replication_Capability_Disconnect_Reason |
	Replication_Capability_Session_Resume |
	Replication_Capability_Quantized_Physics |
	Replication_Capability_Join_Zstd |
	Replication_Capability_Webrtc

Replication_Handshake_Ok: u8 = 0
Replication_Handshake_Version_Mismatch: u8 = 1
Replication_Handshake_Auth_Rejected: u8 = 2
Replication_Handshake_Malformed: u8 = 3
Replication_Handshake_Already_Complete: u8 = 4
Replication_Handshake_Schema_Mismatch: u8 = 5


Replication_Kind_Owned_State :: u8(11)
Replication_Kind_Owned_Correction :: u8(15)
Replication_Kind_Asset :: u8(21)
Replication_Kind_Terrain :: u8(22)


Replication_Kind_Scene_Ready :: u8(23)


Replication_Kind_Finished_Replicating :: u8(24)
Replication_Kind_Model_Pivot :: u8(25)
Replication_Kind_Group_Ownership :: u8(26)
Replication_Kind_World_Gravity :: u8(27)
Replication_Kind_World_Dimension :: u8(52)
Replication_Kind_Deformable :: u8(28)
Replication_Kind_Script_Source :: u8(29)
Replication_Kind_Metadata :: u8(30)
Replication_Kind_Join_Batch :: u8(31)
Replication_Kind_Character_Settings :: u8(32)
Replication_Kind_Unreliable_Remote :: u8(33)
Replication_Kind_Ownership_Policy :: u8(34)
Replication_Kind_Character_Pose :: u8(35)
Replication_Kind_Remote_Zstd :: u8(36)
Replication_Kind_Disconnect :: u8(38)
Replication_Kind_Join_Batch_Zstd :: u8(39)
Replication_Kind_Webrtc_Signal :: u8(40)
Replication_Kind_Scene_Teleport :: u8(45)
Replication_Kind_Click_Detector :: u8(46)
Replication_Kind_Proximity_Prompt :: u8(47)
Replication_Kind_Log_Forward :: u8(48)
Replication_Kind_Character_Assignment :: u8(49)
Replication_Kind_Character_Ride :: u8(50)
REPLICATION_DIAG_KINDS :: 49

Replication_Deformable_Cloth :: u8(0)
Replication_Deformable_SoftBody :: u8(1)
Replication_Deformable_Max_Vertices :: u32(8192)

replication_string_compare :: proc(a, b: string) -> int {
	if a < b {return -1}
	if a > b {return 1}
	return 0
}

replication_u64_compare :: proc(a, b: u64) -> int {
	if a < b {return -1}
	if a > b {return 1}
	return 0
}


replication_voxel_key_compare :: proc(a, b: Terrain_Voxel_Key) -> int {
	if a.y != b.y {return a.y < b.y ? -1 : 1}
	if a.z != b.z {return a.z < b.z ? -1 : 1}
	if a.x != b.x {return a.x < b.x ? -1 : 1}
	return 0
}


replication_cell_entry_compare :: proc(a, b: Terrain_Cell_Entry) -> int {
	if a.y != b.y {return a.y < b.y ? -1 : 1}
	if a.z != b.z {return a.z < b.z ? -1 : 1}
	if a.x != b.x {return a.x < b.x ? -1 : 1}
	return 0
}


replication_schema_hash :: proc(service: ^ReplicatorService) -> u64 {
	FNV_OFFSET: u64 = 14695981039346656037
	FNV_PRIME: u64 = 1099511628211
	hash: u64 = FNV_OFFSET
	if service == nil ||
	   service.data_model == nil ||
	   service.data_model.registry == nil ||
	   service.data_model.registry.classes == nil {return hash}
	registry := service.data_model.registry.classes
	if service.schema_hash_cached &&
	   service.schema_hash_generation == registry.schema_generation &&
	   service.schema_hash_class_count == len(registry.classes) {
		return service.schema_hash_cache
	}


	class_digests: [dynamic]u64
	defer delete(class_digests)
	for descriptor in registry.classes {
		if descriptor == nil || descriptor.info == nil {continue}
		if replication_builtin_class(descriptor.info.name) {continue}
		if classes.Custom_Class_Of_Info(descriptor.info) != nil {continue}
		properties := classes.Class_Property_List(
			registry,
			descriptor.info.name,
			include_imported = false,
		)


		filtered: [dynamic]string
		for property in properties {
			switch property {
			case "Parent",
			     "Name",
			     "ReplicationMode",
			     "ReplicationGroup",
			     "AbsolutePosition",
			     "AbsoluteSize",
			     "TextBounds",
			     "ContentText",
			     "SelectedText",
			     "LineCount",
			     "AbsoluteCellCount",
			     "AbsoluteCellSize",
			     "AbsoluteContentSize",
			     "PositionCallback",
			     "HasNativeInput",
			     "ClassName",
			     "NetworkId",
			     "UniqueId",
			     "Capabilities",
			     "IsInSandbox":
				continue
			}
			append(&filtered, property)
		}
		delete(properties)
		if len(filtered) == 0 {
			delete(filtered)
			continue
		}


		sort.quick_sort_proc(filtered[:], replication_string_compare)
		digest: u64 = FNV_OFFSET
		for byte in transmute([]u8)descriptor.info.name {
			digest = (digest ~ u64(byte)) * FNV_PRIME
		}
		digest = (digest ~ 0xFF) * FNV_PRIME
		for property in filtered {
			for byte in transmute([]u8)property {digest = (digest ~ u64(byte)) * FNV_PRIME}

			digest = (digest ~ u64(len(property))) * FNV_PRIME
		}
		append(&class_digests, digest)
		delete(filtered)
	}
	sort.quick_sort_proc(class_digests[:], replication_u64_compare)
	for digest in class_digests {hash = (hash ~ digest) * FNV_PRIME}
	service.schema_hash_cache = hash
	service.schema_hash_generation = registry.schema_generation
	service.schema_hash_class_count = len(registry.classes)
	service.schema_hash_cached = true
	return hash
}

Replication_Handshake_Timeout: f32 = 10
Replication_Time_Sync_Interval: f32 = 1


replication_tokens_equal :: proc(a: string, b: string) -> bool {
	if len(a) != len(b) {return false}
	difference: u8
	for index in 0 ..< len(a) {
		difference |= u8(a[index]) ~ u8(b[index])
	}
	return difference == 0
}


replication_make_nonce :: proc(service: ^ReplicatorService) -> u32 {
	value := transmute(u32)service.clock * 2654435761
	value ~= service.next_user_id * 40503
	value ~= service.tick * 2246822519
	return value | 1
}

replication_send_hello :: proc(service: ^ReplicatorService) {
	if service.mode != .Client || service.remote == nil {return}
	bytes: [dynamic]u8
	defer delete(bytes)
	replication_put_u32(&bytes, Replication_Protocol_Version)
	replication_put_u32(&bytes, service.client_capabilities)


	replication_put_u64(&bytes, replication_schema_hash(service))
	replication_put_string(&bytes, service.join_token)
	replication_put_string(&bytes, service.username)
	if service.reconnecting &&
	   (service.server_capabilities & Replication_Capability_Session_Resume) != 0 &&
	   len(service.session_token) > 0 {
		replication_put_resume(service, &bytes)
	}
	_ = replication_send(service, service.remote, 1, bytes[:], true)
}

replication_send_welcome :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	status: u8,
	user_id: u32,
	name: string,
	capabilities: u32,
	nonce: u32,
	schema_hash: u64,
	session_token: string = "",
	resumed: bool = false,
) {
	bytes: [dynamic]u8
	defer delete(bytes)
	append(&bytes, status)
	replication_put_u32(&bytes, Replication_Protocol_Version)
	replication_put_u32(&bytes, capabilities)


	replication_put_u64(&bytes, schema_hash)
	replication_put_u32(&bytes, user_id)
	replication_put_string(&bytes, name)
	replication_put_u32(&bytes, nonce)
	if status == Replication_Handshake_Ok &&
	   (capabilities & Replication_Capability_Snapshot_Clock) != 0 {
		replication_put_f32(&bytes, service.snapshot_rate)
	} else {
		replication_put_u32(&bytes, u32(service.snapshot_rate))
	}
	if status == Replication_Handshake_Ok &&
	   (capabilities & Replication_Capability_Session_Resume) != 0 &&
	   len(session_token) > 0 {
		if peer_status, status_ok := transport_peer_status(peer);
		   status_ok && !peer_status.encrypted {
			fmt.eprintln(
				"[Replication] WARNING: session token is being sent over an unencrypted transport; anyone who can observe the traffic can resume this session",
			)
		}
		replication_put_string(&bytes, session_token)
		append(&bytes, u8(1) if resumed else u8(0))
	}
	_ = replication_send(service, peer, 3, bytes[:], true)
}

replication_peer_of :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
) -> ^Replication_Peer {
	if service == nil || peer == nil {return nil}
	for &connection in service.peers {
		if connection.peer == peer {return &connection}
	}
	return nil
}

replication_receive_hello :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Server {reader.valid = false; return}
	version := replication_read_u32(reader)
	capabilities := replication_read_u32(reader)
	schema_hash := replication_read_u64(reader)
	token := replication_read_string(reader)
	if !reader.valid || len(token) > 256 {reader.valid = false; return}


	username := ""
	if reader.offset < len(reader.data) {
		username = replication_read_string(reader)
		if !reader.valid || len(username) > 32 {reader.valid = false; return}
		for ch in transmute([]u8)username {
			if ch < 32 || ch == 127 {reader.valid = false; return}
		}
	}
	resume_token := ""
	resume_ids: [dynamic]u32
	defer delete(resume_ids)
	if reader.offset < len(reader.data) &&
	   (capabilities & service.server_capabilities & Replication_Capability_Session_Resume) != 0 {
		resume_token = replication_read_string(reader)
		count := replication_read_u32(reader)
		if !reader.valid ||
		   len(resume_token) > 128 ||
		   count > REPLICATION_MAX_RESUME_ENTITIES ||
		   int(count) * 4 != len(reader.data) - reader.offset {
			reader.valid = false
			return
		}
		reserve(&resume_ids, int(count))
		for _ in 0 ..< int(count) {append(&resume_ids, replication_read_u32(reader))}
	}
	connection: ^Replication_Peer
	for &candidate in service.peers {if candidate.peer == peer {connection = &candidate; break}}
	if connection == nil {reader.valid = false; return}
	if connection.handshake_complete {


		replication_send_welcome(
			service,
			peer,
			Replication_Handshake_Already_Complete,
			0,
			"",
			service.server_capabilities,
			0,
			0,
		)
		return
	}
	if reader.offset != len(reader.data) {reader.valid = false; return}
	if version != Replication_Protocol_Version {
		service.version_mismatches += 1
		service.handshake_rejections += 1
		fmt.eprintf(
			"[Replication] refused a client speaking protocol %d (this server speaks %d)\n",
			version,
			Replication_Protocol_Version,
		)
		replication_send_welcome(
			service,
			peer,
			Replication_Handshake_Version_Mismatch,
			0,
			"",
			service.server_capabilities,
			0,
			0,
		)
		transport_peer_disconnect_now(peer)
		return
	}


	if (service.require_join_token && len(service.join_token) == 0) ||
	   (len(service.join_token) > 0 && !replication_tokens_equal(token, service.join_token)) {
		service.auth_failures += 1
		service.handshake_rejections += 1
		fmt.eprintln("[Replication] refused a client with an invalid join token")
		replication_send_welcome(
			service,
			peer,
			Replication_Handshake_Auth_Rejected,
			0,
			"",
			service.server_capabilities,
			0,
			0,
		)
		transport_peer_disconnect_now(peer)
		return
	}

	local_schema := replication_schema_hash(service)
	if schema_hash != local_schema {
		service.schema_mismatches += 1
		service.handshake_rejections += 1
		fmt.eprintf(
			"[Replication] refused a client whose replicated class surface differs (client %016x, server %016x)\n",
			schema_hash,
			local_schema,
		)
		replication_send_welcome(
			service,
			peer,
			Replication_Handshake_Schema_Mismatch,
			0,
			"",
			service.server_capabilities,
			0,
			local_schema,
		)
		transport_peer_disconnect_now(peer)
		return
	}


	welcome_capabilities := service.server_capabilities
	if (capabilities & Replication_Capability_Snapshot_Clock) == 0 {
		welcome_capabilities &= ~Replication_Capability_Snapshot_Clock
	}
	stale_ids: [dynamic]u32
	defer delete(stale_ids)
	if len(resume_token) > 0 &&
	   replication_server_resume(
		   service,
		   L,
		   connection,
		   resume_token,
		   resume_ids[:],
		   capabilities,
		   &stale_ids,
	   ) {
		connection = replication_peer_of(service, peer)
		connection.snapshot_clock_rate = f32(u32(service.snapshot_rate))
		if (welcome_capabilities & Replication_Capability_Snapshot_Clock) != 0 {
			connection.snapshot_clock_rate = REPLICATION_SNAPSHOT_CLOCK_RATE
		}
		connection.handshake_complete = true
		connection.server_nonce = replication_make_nonce(service)
		replication_send_welcome(
			service,
			peer,
			Replication_Handshake_Ok,
			connection.player.user_id,
			connection.player.name,
			welcome_capabilities,
			connection.server_nonce,
			local_schema,
			connection.session_token,
			true,
		)
		for id in stale_ids {
			bytes: [dynamic]u8
			replication_put_u32(&bytes, id)
			_ = replication_send(service, peer, 8, bytes[:])
			delete(bytes)
		}
		player_list_send_all(service, connection)
		service.connected = true
		fmt.printf(
			"[Replication] %s resumed their session (user %d)\n",
			connection.player.name,
			connection.player.user_id,
		)
		return
	}

	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	id := replication_free_user_id(players, service.next_user_id)
	service.next_user_id = id + 1
	name := username


	if name == "" {name = fmt.tprintf("Player%d", id)}
	if players != nil {
		for child in players.children {
			if child != nil && !child.destroyed && strings.equal_fold(child.name, name) {
				name = fmt.tprintf("Player%d#%d", id, id)
				break
			}
		}
	}
	player := Players_Add(players, L, id, name)
	character_service := cast(^CharacterService)Ensure_Service(
		service.data_model.registry,
		"CharacterService",
	)
	_ = CharacterService_Auto_Load(character_service, player)
	connection.player = player
	connection.client_capabilities = capabilities
	if (capabilities & Replication_Capability_Session_Resume) != 0 {
		replication_set_owned_string(&connection.session_token, replication_make_session_token())
	}
	connection.snapshot_clock_rate = f32(u32(service.snapshot_rate))
	if (welcome_capabilities & Replication_Capability_Snapshot_Clock) != 0 {
		connection.snapshot_clock_rate = REPLICATION_SNAPSHOT_CLOCK_RATE
	}
	connection.handshake_complete = true
	connection.server_nonce = replication_make_nonce(service)
	replication_send_welcome(
		service,
		peer,
		Replication_Handshake_Ok,
		id,
		name,
		welcome_capabilities,
		connection.server_nonce,
		local_schema,
		connection.session_token,
		false,
	)
	player_list_send_all(service, connection)
	player_list_announce(service, player)
	service.connected = true
	fmt.printf("Network server accepted %s (user %d)\n", name, id)


	replication_send_asset_table(service, connection)
	replication_send_terrain(service, connection)
}

replication_receive_welcome :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote {return}
	if reader.offset >= len(reader.data) {reader.valid = false; return}
	status := reader.data[reader.offset]
	reader.offset += 1
	server_version := replication_read_u32(reader)
	capabilities := replication_read_u32(reader)
	server_schema := replication_read_u64(reader)
	user_id := replication_read_u32(reader)
	name := replication_read_string(reader)
	nonce := replication_read_u32(reader)
	snapshot_rate_bits := replication_read_u32(reader)
	session_token := ""
	resumed := false
	if reader.valid &&
	   status == Replication_Handshake_Ok &&
	   reader.offset < len(reader.data) &&
	   (capabilities & service.client_capabilities & Replication_Capability_Session_Resume) != 0 {
		session_token = replication_read_string(reader)
		flag := replication_read_u8(reader)
		if !reader.valid || flag > 1 || len(session_token) > 128 {reader.valid = false; return}
		resumed = flag == 1
	}
	if !reader.valid || reader.offset != len(reader.data) {reader.valid = false; return}
	service.server_capabilities = capabilities
	if status != Replication_Handshake_Ok {
		service.handshake_status = status
		service.handshake_rejections += 1
		if service.reconnecting {replication_client_session_over(service, L, .Rejected, "")}
		switch status {
		case Replication_Handshake_Version_Mismatch:
			fmt.eprintf(
				"[Replication] server speaks protocol %d but this client speaks %d\n",
				server_version,
				Replication_Protocol_Version,
			)
		case Replication_Handshake_Auth_Rejected:
			fmt.eprintln("[Replication] the server rejected this client's join token")
		case Replication_Handshake_Schema_Mismatch:
			service.schema_mismatches += 1
			fmt.eprintf(
				"[Replication] this client replicates a different class surface than the server (client %016x, server %016x)\n",
				replication_schema_hash(service),
				server_schema,
			)
		case:
			fmt.eprintf("[Replication] the server refused the connection (status %d)\n", status)
		}
		return
	}
	if server_version != Replication_Protocol_Version {
		service.version_mismatches += 1
		service.handshake_status = Replication_Handshake_Version_Mismatch
		fmt.eprintf(
			"[Replication] server speaks protocol %d but this client speaks %d\n",
			server_version,
			Replication_Protocol_Version,
		)
		return
	}


	local_schema := replication_schema_hash(service)
	if server_schema != local_schema {
		service.schema_mismatches += 1
		service.handshake_status = Replication_Handshake_Schema_Mismatch
		fmt.eprintf(
			"[Replication] server replicates a different class surface than this client (client %016x, server %016x)\n",
			local_schema,
			server_schema,
		)
		return
	}
	if user_id == 0 ||
	   len(name) == 0 ||
	   len(name) > 64 {service.handshake_status = Replication_Handshake_Malformed; return}
	was_reconnecting := service.reconnecting
	if was_reconnecting {
		service.reconnecting = false
		if !resumed {
			fmt.println("[Replication] the server started a new session; rebuilding the world")
			replication_client_reset_world(service, L)
		}
	}
	replication_set_owned_string(&service.session_token, session_token)
	service.server_nonce = nonce
	service.handshake_status = Replication_Handshake_Ok
	service.handshake_complete = true
	service.connected = true
	if was_reconnecting && resumed {
		service.ack_full_elapsed = 1
		service.ack_elapsed = 1
		for entity in service.entity_list {
			entity.reported_state_token = 0
			entity.reported_property_token = 0
			entity.reported_extra_token = 0
		}
	}


	snapshot_rate := f32(snapshot_rate_bits)
	fixed_clock :=
		(capabilities & service.client_capabilities & Replication_Capability_Snapshot_Clock) != 0
	if fixed_clock {
		snapshot_rate = transmute(f32)snapshot_rate_bits
	}
	if snapshot_rate >= 1 && snapshot_rate <= 120 {service.snapshot_rate = snapshot_rate}
	service.snapshot_clock_rate =
		REPLICATION_SNAPSHOT_CLOCK_RATE if fixed_clock else service.snapshot_rate
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if players != nil &&
	   players.local_player == nil {players.local_player = Players_Add(players, L, user_id, name)}
	fmt.printf("Network client connected as %s (user %d)\n", name, user_id)
	if was_reconnecting && resumed {
		fmt.println("[Replication] resumed the previous session")
		if service.reconnected_signal != nil &&
		   L != nil {signals.Fire(L, service.reconnected_signal)}
	}
	replication_webrtc_client_begin(service)
}

replication_send_time_sync :: proc(service: ^ReplicatorService) {
	if service.mode != .Client || service.remote == nil || !service.handshake_complete {return}
	service.time_sync_sequence += 1
	bytes: [dynamic]u8
	defer delete(bytes)
	replication_put_u32(&bytes, u32(service.clock * 1000))
	replication_put_u32(&bytes, service.time_sync_sequence)


	replication_put_u32(&bytes, service.server_nonce)
	_ = replication_send(service, service.remote, 19, bytes[:], false)
}

replication_receive_time_sync :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Server {reader.valid = false; return}
	client_ms := replication_read_u32(reader)
	sequence := replication_read_u32(reader)
	nonce := replication_read_u32(reader)
	if !reader.valid {return}
	connection := replication_peer_of(service, peer)
	if connection == nil || !connection.handshake_complete {return}
	if nonce != connection.server_nonce {


		return
	}
	bytes: [dynamic]u8
	defer delete(bytes)
	replication_put_u32(&bytes, client_ms)
	replication_put_u32(&bytes, u32(service.clock * 1000))
	replication_put_u32(&bytes, sequence)
	replication_put_u32(&bytes, connection.server_nonce)
	if (connection.client_capabilities &
		   service.server_capabilities &
		   Replication_Capability_Snapshot_Clock) !=
	   0 {
		replication_put_f32(&bytes, service.snapshot_rate)
	}
	_ = replication_send(service, peer, 20, bytes[:], false)
}

replication_receive_time_sync_reply :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote {return}
	client_ms := replication_read_u32(reader)
	server_ms := replication_read_u32(reader)
	sequence := replication_read_u32(reader)
	nonce := replication_read_u32(reader)
	rate := service.snapshot_rate
	if (service.server_capabilities &
			   service.client_capabilities &
			   Replication_Capability_Snapshot_Clock) !=
		   0 &&
	   reader.offset < len(reader.data) {
		rate = replication_read_f32(reader)
	}
	if !reader.valid {return}
	if sequence == 0 || service.server_nonce != nonce {return}
	now_ms := u32(service.clock * 1000)


	elapsed: u32 = 0
	if now_ms > client_ms {elapsed = now_ms - client_ms}
	if elapsed > 2000 {return}
	replication_note_rtt(service, f32(elapsed))
	if rate >= 1 && rate <= 120 {service.snapshot_rate = rate}
	local_midpoint := f64(client_ms) + f64(elapsed) / 2
	offset := (f64(server_ms) - local_midpoint) / 1000
	if !service.time_offset_measured {


		service.time_offset = f32(offset)
		service.time_offset_measured = true
		return
	}


	service.time_offset = service.time_offset + f32((offset - f64(service.time_offset)) * 0.25)
}


REPLICATION_DEFAULT_SEND_RATE :: u32(4 * 1024 * 1024)
replication_configured_send_rates: map[^ReplicatorService]u32

replication_get_send_rate :: proc(service: ^ReplicatorService) -> u32 {
	if service == nil {return REPLICATION_DEFAULT_SEND_RATE}
	if value, found := replication_configured_send_rates[service]; found {return value}
	return REPLICATION_DEFAULT_SEND_RATE
}

replication_set_send_rate :: proc(service: ^ReplicatorService, rate: u32) -> bool {
	if service == nil || rate < 16 * 1024 || rate > 64 * 1024 * 1024 {return false}
	when ODIN_OS == .JS {return false} else {
		if service.host != nil && !transport_host_set_send_rate(service.host, rate) {return false}
	}
	if replication_configured_send_rates == nil {
		replication_configured_send_rates = make(map[^ReplicatorService]u32)
	}
	replication_configured_send_rates[service] = rate
	return true
}

replication_clear_send_rate :: proc(service: ^ReplicatorService) {
	if service == nil || replication_configured_send_rates == nil {return}
	delete_key(&replication_configured_send_rates, service)
}

replication_start :: proc(
	service: ^ReplicatorService,
	address: string,
	port: u16,
	mode: Replication_Mode,
	username: string = "",
) -> bool {
	replication_apply_env_join_token(service)
	if mode == .Server && service.require_join_token && service.join_token == "" {return false}
	if mode == .Server && len(service.join_token) == 0 {
		fmt.eprintln(
			"[Replication] WARNING: server is listening without a join token; any client that can reach the port may connect",
		)
	}
	replication_stop(service)
	if mode == .Client && (address == "" || address == "0.0.0.0") {
		fmt.eprintln(
			"Network client needs a reachable server address; use 127.0.0.1 for a server on this computer",
		)
		return false
	}
	if !transport_init() {
		fmt.eprintln("Could not initialize SteamNetworkingSockets")
		return false
	}
	service.transport_initialized = true
	replication_set_owned_string(&service.join_address, address)
	service.join_port = port
	service.connect_kind = .Ip
	replication_set_owned_string(&service.username, username)
	service.session_ended = false
	service.disconnect_code = .None
	replication_set_owned_string(&service.disconnect_reason, "")
	if mode == .Server {
		service.host = transport_host_create_server(
			address,
			port,
			REPLICATION_MAX_PLAYERS_LIMIT,
			2,
		)
		if service.host != nil &&
		   !transport_host_configure_tls(
				   service.host,
				   service.tls_certificate,
				   service.tls_private_key,
			   ) {
			fmt.eprintln("Could not load the WebSocket TLS certificate or private key")
			replication_stop(service)
			return false
		}
		if service.host != nil {transport_host_set_ice_servers(service.host, service.ice_servers)}
	} else {
		service.host = transport_host_create_client()
	}
	when ODIN_OS != .JS {
		if service.host != nil &&
		   !transport_host_set_send_rate(service.host, replication_get_send_rate(service)) {
			fmt.eprintln("Could not configure SteamNetworkingSockets outgoing send rate")
			replication_stop(service)
			return false
		}
	}
	if mode == .Client && service.host != nil {
		service.remote = transport_host_connect(service.host, address, port, 2)
	}
	if service.host == nil || (mode == .Client && service.remote == nil) {
		if service.host == nil {
			fmt.eprintf(
				"Could not create the %s network host\n",
				mode == .Server ? "server" : "client",
			)
		} else {
			fmt.eprintf("Could not begin the connection to %s:%d\n", address, port)
		}
		replication_stop(service)
		return false
	}
	service.mode = mode
	replication_publish_mode(service, mode)
	return true
}


replication_budgeted :: proc(service: ^ReplicatorService, kind: u8) -> bool {
	if service == nil || service.mode != .Server {return false}


	return(
		kind != 1 &&
		kind != 2 &&
		kind != 3 &&
		kind != 7 &&
		kind != 8 &&
		kind != 10 &&
		kind != 16 &&
		kind != 17 &&
		kind != 18 &&
		kind != 20 &&
		kind != Replication_Kind_Instance_Ready &&
		kind != Replication_Kind_Asset &&
		kind != Replication_Kind_Cloth_Config &&
		kind != Replication_Kind_Terrain &&
		kind != Replication_Kind_Model_Pivot &&
		kind != Replication_Kind_Group_Ownership &&
		kind != Replication_Kind_World_Gravity &&
		kind != Replication_Kind_World_Dimension &&
		kind != Replication_Kind_Ownership_Policy &&
		kind != Replication_Kind_Scene_Ready &&
		kind != Replication_Kind_Scene_Teleport &&
		kind != Replication_Kind_Class_Schema &&
		kind != Replication_Kind_Class_Undefine &&
		kind != Replication_Kind_Log_Forward &&
		kind != Replication_Kind_Character_Assignment &&
		kind != Replication_Kind_Player_List &&
		kind != Replication_Kind_Mod_Unload \
	)
}

REPLICATION_DEFAULT_JOIN_BUDGET :: 192 * 1024

replication_initial_snapshot_pending :: proc(connection: ^Replication_Peer) -> bool {
	return(
		(connection.client_capabilities & Replication_Capability_Finished_Replicating) != 0 &&
		!connection.finished_replicating_sent \
	)
}

replication_peer_bandwidth_budget :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
) -> u32 {

	if replication_initial_snapshot_pending(connection) {
		if service.bandwidth_budget_configured {return service.base_bandwidth_budget}
		return REPLICATION_DEFAULT_JOIN_BUDGET
	}
	return service.bandwidth_budget
}

replication_send :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	kind: u8,
	payload: []u8,
	reliable: bool = true,
) -> bool {
	if peer == nil || service.host == nil {return false}
	client_rpc :=
		kind == 12 ||
		kind == 16 ||
		kind == 17 ||
		kind == 18 ||
		kind == Replication_Kind_Unreliable_Remote
	if client_rpc && !remote_client_send_permitted(service, 0, 0) {return false}
	capabilities := remote_common_capabilities(service, peer)
	compressed_payload, compressed := replication_remote_zstd_compress(
		kind,
		payload,
		(capabilities & Replication_Capability_Remote_Zstd) != 0,
	)
	defer if compressed_payload != nil {delete(compressed_payload)}
	wire_kind := Replication_Kind_Remote_Zstd if compressed else kind
	wire_payload := compressed_payload if compressed else payload
	if len(wire_payload) > int(Replication_Max_Native_Send_Payload) {return false}
	if int(kind) < len(service.diag_kind_counts) {
		service.diag_kind_counts[int(kind)] += 1
		service.diag_kind_bytes[int(kind)] += u64(len(wire_payload))


		if len(payload) > 0 && int(payload[0]) < 16 {
			service.diag_subtype_counts[int(payload[0])][int(kind)] += 1
		}
	}
	connection: ^Replication_Peer
	if service.mode == .Server {
		for &candidate in service.peers {
			if candidate.peer == peer {connection = &candidate; break}
		}
	}
	wire_size := len(wire_payload) + 5
	if client_rpc &&
	   !remote_client_send_permitted(service, wire_size, len(payload) + 5) {return false}
	budgeted := connection != nil && replication_budgeted(service, kind)
	if budgeted &&
	   u64(connection.bytes_this_tick) + u64(wire_size) >
		   u64(replication_peer_bandwidth_budget(service, connection)) {
		service.bandwidth_drops += 1
		if !replication_initial_snapshot_pending(connection) {service.drops_window += 1}
		return false
	}

	if connection != nil {
		batch := &connection.join_batch
		if connection.join_batch_enabled &&
		   reliable &&
		   replication_join_batch_kind(kind) &&
		   wire_size + 4 <= REPLICATION_JOIN_BATCH_MAX {
			if len(batch^) + wire_size + 4 > REPLICATION_JOIN_BATCH_MAX &&
			   !replication_flush_join_batch(service, connection) {return false}
			replication_put_u32(batch, u32(wire_size))
			append(batch, 'K', 'R', 'P', u8(Replication_Protocol_Version), wire_kind)
			append(batch, ..wire_payload)
			if budgeted {connection.bytes_this_tick += u32(wire_size)}
			return true
		}
		if !replication_flush_join_batch(service, connection) {return false}
	}

	bytes := make([dynamic]u8, 0, wire_size)
	defer delete(bytes)
	append(&bytes, 'K', 'R', 'P', u8(Replication_Protocol_Version), wire_kind)
	append(&bytes, ..wire_payload)
	channel :=
		reliable ? Replication_Transport_Channel_Reliable : Replication_Transport_Channel_Unreliable
	if !transport_peer_send(
		peer,
		channel,
		bytes[:],
		reliable,
		kind == Replication_Kind_Unreliable_Remote,
	) {return false}
	service.packets_sent += 1
	service.bytes_sent += u64(len(bytes))
	if client_rpc {remote_client_record_send(service, wire_size, len(payload) + 5)}
	if compressed {
		service.remote_zstd_sent += 1
		service.remote_zstd_bytes_saved += u64(len(payload) - len(wire_payload))
	}
	if budgeted {connection.bytes_this_tick += u32(wire_size)}
	return true
}


replication_send_character_settings :: proc(service: ^ReplicatorService) {
	characters := cast(^CharacterService)DataModel_Get_Service(
		service.data_model,
		"CharacterService",
	)
	if characters == nil {return}
	flags := u8(0)
	if characters.character_auto_loads {flags |= 1}
	if characters.native_input_enabled {flags |= 2}
	payload := [1]u8{flags}
	for &peer in service.peers {
		if !peer.handshake_complete ||
		   (peer.client_capabilities &
				   service.server_capabilities &
				   Replication_Capability_Character_Settings) ==
			   0 ||
		   (peer.character_settings_sent && peer.last_character_settings == flags) {continue}
		if replication_send(service, peer.peer, Replication_Kind_Character_Settings, payload[:]) {
			peer.character_settings_sent = true
			peer.last_character_settings = flags
		}
	}
}


replication_send_ownership_policy :: proc(service: ^ReplicatorService) {
	if service == nil || service.mode != .Server {return}
	allowed := service.allow_client_ownership_requests
	payload := [1]u8{allowed ? u8(1) : u8(0)}
	for &peer in service.peers {
		if !peer.handshake_complete ||
		   (peer.client_capabilities &
				   service.server_capabilities &
				   Replication_Capability_Ownership_Policy) ==
			   0 ||
		   (peer.ownership_policy_sent && peer.last_ownership_policy == allowed) {continue}
		if replication_send(service, peer.peer, Replication_Kind_Ownership_Policy, payload[:]) {
			peer.ownership_policy_sent = true
			peer.last_ownership_policy = allowed
		}
	}
}

replication_send_gravity_updates :: proc(service: ^ReplicatorService) {
	physics := cast(^Physics)DataModel_Get_Service(service.data_model, "Physics")
	if physics == nil || !physics_finite_f32(physics.gravity) {return}

	payload: [dynamic]u8
	defer delete(payload)
	for &peer in service.peers {
		if !peer.handshake_complete ||
		   (peer.client_capabilities & Replication_Capability_World_Gravity) == 0 ||
		   (peer.gravity_sent && peer.last_gravity == physics.gravity) {continue}
		if len(payload) == 0 {replication_put_f32(&payload, physics.gravity)}
		if replication_send(service, peer.peer, Replication_Kind_World_Gravity, payload[:]) {
			peer.gravity_sent = true
			peer.last_gravity = physics.gravity
		}
	}
}

replication_send_dimension_updates :: proc(service: ^ReplicatorService) {
	workspace := cast(^Workspace)DataModel_Get_Service(service.data_model, "Workspace")
	if workspace == nil {return}
	for &peer in service.peers {
		if !peer.handshake_complete || peer.last_dimension == workspace.dimension {continue}
		payload := [1]u8{u8(workspace.dimension)}
		if replication_send(service, peer.peer, Replication_Kind_World_Dimension, payload[:]) {
			peer.last_dimension = workspace.dimension
		}
	}
}

REPLICATION_LOG_FORWARD_MAX_ENTRIES :: 128
REPLICATION_LOG_FORWARD_MAX_BYTES :: 32768
REPLICATION_LOG_FORWARD_MAX_MESSAGE :: 16384

replication_log_kind_code :: proc(kind: string) -> u8 {
	switch kind {
	case "Info":
		return 1
	case "Warn":
		return 2
	case "Error":
		return 3
	case:
		return 0
	}
}

replication_forward_playtest_logs :: proc(service: ^ReplicatorService) {
	if service == nil ||
	   service.mode != .Server ||
	   !target.is_playtest() ||
	   service.data_model == nil ||
	   service.data_model.registry == nil {return}
	peer_ready := false
	for &peer in service.peers {
		if peer.handshake_complete && peer.peer != nil {peer_ready = true; break}
	}
	if !peer_ready {return}
	descriptor := Find_Service(service.data_model.registry, "LogService")
	if descriptor == nil || descriptor.object == nil {return}
	logs := cast(^LogService)descriptor.object
	if logs.history_generation != service.log_forward_generation {
		service.log_forward_generation = logs.history_generation
		service.log_forward_count = 0
	}
	new_count := logs.message_count - service.log_forward_count
	if new_count <= 0 {return}
	take := min(new_count, i64(len(logs.history)), REPLICATION_LOG_FORWARD_MAX_ENTRIES)
	if take <= 0 {
		service.log_forward_count = logs.message_count
		return
	}
	start := len(logs.history) - int(take)
	payload: [dynamic]u8
	defer delete(payload)
	replication_put_u32(&payload, 0)
	sent_count: u32
	for index in start ..< len(logs.history) {
		entry := &logs.history[index]
		if sent_count > 0 && len(payload) >= REPLICATION_LOG_FORWARD_MAX_BYTES {break}
		message := string(entry.message)
		if len(message) > REPLICATION_LOG_FORWARD_MAX_MESSAGE {
			cut := REPLICATION_LOG_FORWARD_MAX_MESSAGE
			for cut > 1 && message[cut] >= 128 && message[cut] < 192 {cut -= 1}
			message = message[:cut]
		}
		append(&payload, replication_log_kind_code(entry.log_type))
		replication_put_string(&payload, message)
		sent_count += 1
	}
	if sent_count == 0 {return}
	for i in 0 ..< 4 {payload[i] = u8(sent_count >> u32(i * 8))}
	any_sent := false
	for &peer in service.peers {
		if !peer.handshake_complete || peer.peer == nil {continue}
		if replication_send(service, peer.peer, Replication_Kind_Log_Forward, payload[:]) {
			any_sent = true
		}
	}
	if any_sent {service.log_forward_count = logs.message_count}
}

replication_receive_log_forward :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client ||
	   peer != service.remote ||
	   !service.handshake_complete ||
	   !target.is_playtest() ||
	   service.data_model == nil ||
	   service.data_model.registry == nil {return}
	count := replication_read_u32(reader)
	if !reader.valid || count > 512 {return}
	descriptor := Find_Service(service.data_model.registry, "LogService")
	if descriptor == nil || descriptor.object == nil {return}
	logs := cast(^LogService)descriptor.object
	for _ in 0 ..< count {
		code := replication_read_u8(reader)
		message := replication_read_string(reader)
		if !reader.valid {return}
		kind := "Log"
		switch code {
		case 1:
			kind = "Info"
		case 2:
			kind = "Warn"
		case 3:
			kind = "Error"
		case 0:
		case:
			return
		}
		full := strings.concatenate({"[Playtest server] ", message})
		defer delete(full)
		log_service_write_forwarded(logs, full, kind)
	}
}

replication_send_owned_correction :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	id: u32,
	frame: datatypes.CFrame,
) {
	payload: [dynamic]u8
	defer delete(payload)
	replication_put_u32(&payload, id)
	if (connection.client_capabilities & Replication_Capability_Owned_Correction) != 0 {
		replication_put_cframe(&payload, frame)
	}
	_ = replication_send(service, connection.peer, Replication_Kind_Owned_Correction, payload[:])
}

replication_apply_property :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	name := vm.ArgString(L, int(vm.UpvalueIndex(1)))
	object := classes.object_from_argument(L, 1)
	if object != nil &&
	   object.class == &classes.WeldConstraint_Class &&
	   name == REPLICATION_WELD_POSE {
		weld := cast(^classes.WeldConstraint)object
		weld.pose = datatypes.Arg_CFrame(L, 2, object.signal_registry.datatypes)
		weld.pose_received = true
		return 0
	}
	if object != nil && object.class == &classes.Path2D_Class && name == REPLICATION_PATH_POINTS {
		data := transmute([]u8)vm.ArgString(L, 2)
		points: [classes.PATH2D_MAX_CONTROL_POINTS]datatypes.Path2DControlPoint
		count := len(data) / size_of(datatypes.Path2DControlPoint)
		if count <= len(points) && len(data) % size_of(datatypes.Path2DControlPoint) == 0 {
			copy(slice.to_bytes(points[:]), data)
			classes.Path2D_Set_Control_Points(object, points[:count])
			classes.path2d_changed(cast(^classes.Path2D)object, L)
		}
		return 0
	}
	if object != nil && name == "PrimaryPart" && classes.Is_A_Class(object, &classes.Model_Class) {
		// The part may not be parented yet. Model checks that it is a descendant when it is read.
		part := classes.Object_From_Argument(L, 2)
		if part != nil && classes.Is_A_Class(part, &classes.Part_Class) {
			model := cast(^classes.Model)object
			if model.primary_part != part {
				model.primary_part = part
				classes.Object_Fire_Property_Changed(object, name, L)
			}
			return 0
		}
	}
	if object != nil && name == REPLICATION_PLAYBACK {
		reader := Replication_Reader {
			data  = transmute([]u8)vm.ArgString(L, 2),
			valid = true,
		}
		state := classes.Audio_Playback {
			position = replication_read_f64(&reader),
			playing  = replication_read_u8(&reader) != 0,
			revision = replication_read_u32(&reader),
		}
		if reader.valid {classes.Audio_Playback_Apply(object, state)}
		return 0
	}
	if object != nil && object.class == &classes.Motor6D_Class && name == "Transform" {
		motor := cast(^classes.Motor6D)object
		previous := motor.transform
		vm.SetField(L, -2, name)
		classes.Motor6D_Receive(motor, previous)
		return 0
	}
	vm.SetField(L, -2, name)
	return 0
}


REPLICATION_ASSET_TICK_BYTES :: 512 * 1024

replication_send_asset_entry :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	entry: ^assetstore.Asset,
	budget: ^int,
) -> bool {
	if len(connection.asset_transfer_id) > 0 &&
	   connection.asset_transfer_id != entry.id {return false}
	chunk_size := int(Replication_Asset_Max_Chunk)
	payload: [dynamic]u8
	defer delete(payload)
	if len(entry.bytes) <= chunk_size {
		encode_asset_entry(&payload, entry.id, entry.path, entry.kind, entry.bytes)
		if len(payload) > budget^ {return false}
		if !replication_send(
			service,
			connection.peer,
			Replication_Kind_Asset,
			payload[:],
			true,
		) {return false}
		budget^ -= len(payload)
		return true
	}
	if connection.asset_transfer_id == "" {
		encode_asset_begin(&payload, entry.id, entry.path, entry.kind, u32(len(entry.bytes)))
		if len(payload) > budget^ {return false}
		if !replication_send(
			service,
			connection.peer,
			Replication_Kind_Asset,
			payload[:],
			true,
		) {return false}
		budget^ -= len(payload)
		connection.asset_transfer_id = strings.clone(entry.id)
		connection.asset_transfer_offset = 0
	}
	for connection.asset_transfer_offset < len(entry.bytes) {
		start := connection.asset_transfer_offset
		end := min(start + chunk_size, len(entry.bytes))
		clear(&payload)
		encode_asset_chunk(&payload, u32(start / chunk_size), entry.bytes[start:end])
		if len(payload) > budget^ {return false}
		if !replication_send(
			service,
			connection.peer,
			Replication_Kind_Asset,
			payload[:],
			true,
		) {return false}
		budget^ -= len(payload)
		connection.asset_transfer_offset = end
	}
	delete(connection.asset_transfer_id)
	connection.asset_transfer_id = ""
	connection.asset_transfer_offset = 0
	return true
}

replication_send_asset_table :: proc(service: ^ReplicatorService, connection: ^Replication_Peer) {
	if connection.asset_table_sent {
		if connection.asset_transfer_id != "" {
			entry, found := assetstore.Find(connection.asset_transfer_id)
			if found && entry != nil {
				budget := REPLICATION_ASSET_TICK_BYTES
				if replication_send_asset_entry(service, connection, entry, &budget) {
					if (entry.kind == .Mesh || entry.kind == .Data) && !connection.mesh_assets[entry.id] {
						connection.mesh_assets[strings.clone(entry.id)] = true
					}
					service.assets_sent += 1
				}
			} else {
				delete(connection.asset_transfer_id)
				connection.asset_transfer_id = ""
				connection.asset_transfer_offset = 0
			}
		}
		return
	}
	if (connection.client_capabilities & Replication_Capability_Asset_Transfer) == 0 {
		connection.asset_table_sent = true
		return
	}
	if !connection.asset_table_started {
		connection.asset_table_started = true
		connection.asset_table_limit = assetstore.Count()
	}
	budget := REPLICATION_ASSET_TICK_BYTES
	for connection.asset_table_index < connection.asset_table_limit {
		entry, ok := assetstore.At(connection.asset_table_index)
		if !ok || entry == nil {
			connection.asset_table_index += 1
			continue
		}
		if entry.kind == .Path_File &&
		   strings.has_prefix(entry.path, assetstore.PROJECT_ASSET_SCHEME) &&
		   !strings.has_prefix(entry.path, "project://assets/replicated/") {
			connection.asset_table_index += 1
			continue
		}
		if !replication_send_asset_entry(service, connection, entry, &budget) {return}
		if (entry.kind == .Mesh || entry.kind == .Data) && !connection.mesh_assets[entry.id] {
			connection.mesh_assets[strings.clone(entry.id)] = true
		}
		connection.asset_table_count += 1
		connection.asset_table_index += 1
		service.assets_sent += 1
	}
	footer: [dynamic]u8
	defer delete(footer)
	append(&footer, Replication_Asset_Subtype_End)
	replication_put_u32(&footer, connection.asset_table_count)
	if !replication_send(
		service,
		connection.peer,
		Replication_Kind_Asset,
		footer[:],
		true,
	) {return}
	connection.asset_table_sent = true
	fmt.printf("Sent %d embedded assets to a client\n", connection.asset_table_count)
}


replication_send_instance_mesh :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	object: ^classes.Object,
) -> bool {
	if (connection.client_capabilities & Replication_Capability_Asset_Transfer) == 0 {return true}
	uri: string
	if object.class == &classes.WaterCompartment_Class {
		uri = (cast(^classes.WaterCompartment)object).mesh_id
	} else if classes.Is_A_Class(object, &classes.PartOperation_Class) {
		uri = classes.MeshPart_Source_Path(cast(^classes.MeshPart)object)
	}
	id, embedded := assetstore.Parse_Uri(uri)
	if !embedded || connection.mesh_assets[id] {return true}
	entry, found := assetstore.Find(id)
	if !found {return object.class == &classes.WaterCompartment_Class}
	if !connection.asset_table_sent {return false}
	budget := REPLICATION_ASSET_TICK_BYTES
	if !replication_send_asset_entry(service, connection, entry, &budget) {return false}
	connection.mesh_assets[strings.clone(id)] = true
	service.assets_sent += 1
	return true
}

REPLICATION_TERRAIN_BATCHES_PER_TICK :: 2

replication_send_terrain :: proc(service: ^ReplicatorService, connection: ^Replication_Peer) {
	if (connection.client_capabilities & Replication_Capability_Terrain) == 0 {return}
	terrain := cast(^Terrain)DataModel_Get_Service(service.data_model, "Terrain")
	if terrain == nil {return}
	if terrain.stream != nil && terrain.stream.config.gen.height_map.source != nil {
		id := terrain.stream.config.gen.height_map.source.id
		if entry, found := assetstore.Find(id); found && !connection.mesh_assets[id] {
			if !connection.asset_table_sent {return}
			budget := REPLICATION_ASSET_TICK_BYTES
			if !replication_send_asset_entry(service, connection, entry, &budget) {return}
			connection.mesh_assets[strings.clone(id)] = true
		}
	}
	if !connection.terrain_snapshot_active {
		connection.terrain_snapshot_active = true
		connection.terrain_snapshot_header = false
		connection.terrain_snapshot_offset = 0
		connection.terrain_snapshot_batches = 0
		connection.terrain_snapshot_serial = terrain.change_serial
		connection.terrain_snapshot_epoch = terrain.dirty_epoch
		terrain.dirty_tracking = true
		entries: [dynamic]Terrain_Cell_Entry
		if terrain.stream != nil {
			entries = terrain_ground_collect_edits(terrain)
		} else {
			entries = Terrain_Collect_Cells(terrain)
		}
		defer delete(entries)
		sort.quick_sort_proc(entries[:], replication_cell_entry_compare)
		connection.terrain_snapshot_cells = make([dynamic]Terrain_Cell_Record, 0, len(entries))
		for entry in entries {
			append(
				&connection.terrain_snapshot_cells,
				Terrain_Cell_Record {
					x = i32(entry.x),
					y = i32(entry.y),
					z = i32(entry.z),
					occupancy = entry.cell.occupancy,
					water = entry.cell.water,
					material = entry.cell.material,
					variant = entry.cell.variant,
				},
			)
		}
	}
	if connection.terrain_snapshot_epoch != terrain.dirty_epoch {
		delete(connection.terrain_snapshot_cells)
		connection.terrain_snapshot_cells = nil
		connection.terrain_snapshot_active = false
		return
	}
	cells := connection.terrain_snapshot_cells[:]
	payload: [dynamic]u8
	defer delete(payload)
	if !connection.terrain_snapshot_header {
		if terrain.stream != nil || connection.terrain_stream_sent {
			encode_terrain_stream(&payload, terrain)
			if !replication_send(
				service,
				connection.peer,
				Replication_Kind_Terrain,
				payload[:],
				true,
			) {return}
			connection.terrain_stream_sent = terrain.stream != nil
			clear(&payload)
		}
		append(&payload, Replication_Terrain_Subtype_Header)
		replication_put_u32(&payload, u32(len(cells)))
		replication_put_f32(&payload, terrain.voxel_size)
		replication_put_f32(&payload, terrain.iso_level)
		replication_put_u32(&payload, u32(terrain.draw_version))
		if !replication_send(
			service,
			connection.peer,
			Replication_Kind_Terrain,
			payload[:],
			true,
		) {return}
		connection.terrain_snapshot_header = true
	}
	for _ in 0 ..< REPLICATION_TERRAIN_BATCHES_PER_TICK {
		start := connection.terrain_snapshot_offset
		if start >= len(cells) {break}
		end := min(start + int(Replication_Terrain_Max_Cells), len(cells))
		clear(&payload)
		encode_terrain_batch(&payload, cells[start:end])
		if !replication_send(
			service,
			connection.peer,
			Replication_Kind_Terrain,
			payload[:],
			true,
		) {return}
		connection.terrain_snapshot_offset = end
		connection.terrain_snapshot_batches += 1
	}
	if connection.terrain_snapshot_offset < len(cells) {return}
	clear(&payload)
	append(&payload, Replication_Terrain_Subtype_End)
	replication_put_u32(&payload, connection.terrain_snapshot_batches)
	replication_put_u32(&payload, u32(len(cells)))
	if !replication_send(
		service,
		connection.peer,
		Replication_Kind_Terrain,
		payload[:],
		true,
	) {return}
	connection.terrain_initial_sent = true
	connection.terrain_cursor = connection.terrain_snapshot_serial
	connection.terrain_epoch = connection.terrain_snapshot_epoch
	connection.terrain_snapshot_active = false
	fmt.printf(
		"Sent %d terrain cells in %d batches to a client\n",
		len(cells),
		connection.terrain_snapshot_batches,
	)
	delete(connection.terrain_snapshot_cells)
	connection.terrain_snapshot_cells = nil
}


replication_receive_deformable :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote {return}
	id := replication_read_u32(reader)
	kind := replication_read_u8(reader)
	if !reader.valid || id == 0 {reader.valid = false; return}
	entity := replication_entity_by_id(service, id)
	if entity == nil || entity.object == nil || entity.object.destroyed {return}
	object := entity.object
	switch kind {
	case Replication_Deformable_Cloth:
		if !classes.Is_A(object, "Cloth") {reader.valid = false; return}
		replication_receive_cloth_pose(cast(^classes.Cloth)object, reader)
	case Replication_Deformable_SoftBody:
		if !classes.Is_A(object, "SoftBody") {reader.valid = false; return}
		body := cast(^classes.SoftBody)object
		frame := replication_read_cframe(reader)
		count := replication_read_u32(reader)
		if !reader.valid ||
		   count > Replication_Deformable_Max_Vertices {reader.valid = false; return}
		if int(count) > len(body.positions) {reader.valid = false; return}
		for index in 0 ..< int(count) {
			body.positions[index].x = replication_read_f32(reader)
			body.positions[index].y = replication_read_f32(reader)
			body.positions[index].z = replication_read_f32(reader)
		}
		if !reader.valid {return}
		body.cframe = frame
		body.simulation_cframe = frame
		body.pose_dirty = false
		body.revision += 1
	case:
		reader.valid = false
	}
}

replication_receive_terrain :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote {return}
	if reader.offset >= len(reader.data) {reader.valid = false; return}
	subtype := reader.data[reader.offset]
	reader.offset += 1

	terrain_object := DataModel_Get_Service(service.data_model, "Terrain")
	if terrain_object == nil {reader.valid = false; return}
	terrain := cast(^Terrain)terrain_object
	if terrain == nil {reader.valid = false; return}

	if subtype == Replication_Terrain_Subtype_Stream {
		config, active, ok := decode_terrain_stream(reader)
		if !ok {return}
		if active {
			Terrain_Start_Streaming(terrain, config)
		} else if terrain.stream != nil {
			terrain_clear(terrain, terrain.renderer)
		}
		return
	}

	if subtype == Replication_Terrain_Subtype_Header {
		voxel_size, iso_level, draw_version, declared, ok := decode_terrain_header(reader)
		if !ok {return}


		delete(service.terrain_pending)
		service.terrain_pending = make(map[Terrain_Voxel_Key]Terrain_Cell_Record)
		service.terrain_pending_voxel_size = voxel_size
		service.terrain_pending_iso_level = iso_level
		service.terrain_receiving = true
		service.terrain_batches_received = 0
		service.terrain_cells_received = 0
		service.terrain_header_seen = true
		service.terrain_cells_declared = declared
		service.terrain_draw_version = draw_version
		return
	}

	if subtype == Replication_Terrain_Subtype_End {
		batches := replication_read_u32(reader)
		cells := replication_read_u32(reader)
		if !reader.valid {return}
		if !service.terrain_receiving ||
		   u32(service.terrain_batches_received) != batches ||
		   u32(service.terrain_cells_received) != cells ||
		   cells != service.terrain_cells_declared ||
		   len(service.terrain_pending) != int(cells) {
			fmt.eprintf(
				"[Replication] terrain transfer is incomplete: server closed after %d batches / %d cells, received %d / %d\n",
				batches,
				cells,
				service.terrain_batches_received,
				service.terrain_cells_received,
			)
			service.terrain_rejections += 1
			return
		}
		if terrain.stream != nil {
			if terrain.iso_level != service.terrain_pending_iso_level {
				terrain.iso_level = service.terrain_pending_iso_level
				terrain_mark_all_dirty(terrain)
			}
		} else if terrain.voxel_size != service.terrain_pending_voxel_size ||
		   terrain.iso_level != service.terrain_pending_iso_level {
			terrain_clear(terrain, terrain.renderer)
			terrain.voxel_size = service.terrain_pending_voxel_size
			terrain.iso_level = service.terrain_pending_iso_level
		} else {
			old := Terrain_Collect_Cells(terrain)
			for entry in old {
				if _, exists :=
					   service.terrain_pending[Terrain_Voxel_Key{entry.x, entry.y, entry.z}];
				   !exists {
					terrain_set_cell(terrain, entry.x, entry.y, entry.z, 0, 0, .Air)
				}
			}
			delete(old)
		}
		for key, cell in service.terrain_pending {
			if terrain.stream != nil {
				terrain_ground_restore(terrain, key.x, key.y, key.z, cell.occupancy, cell.material)
				continue
			}
			previous, exists := Terrain_Get_Cell(terrain, key.x, key.y, key.z)
			if exists &&
			   previous.material == cell.material &&
			   abs(previous.occupancy - cell.occupancy) < 0.00002 &&
			   abs(previous.water - cell.water) < 0.00002 {continue}
			terrain_set_cell(
				terrain,
				key.x,
				key.y,
				key.z,
				cell.occupancy,
				cell.water,
				cell.material,
				cell.variant,
			)
		}
		delete(service.terrain_pending)
		service.terrain_pending = nil
		service.terrain_receiving = false
		service.terrain_table_complete = true
		fmt.printf("Received %d terrain cells from the server\n", cells)
		return
	}

	if subtype != Replication_Terrain_Subtype_Batch {reader.valid = false; return}
	if !service.terrain_header_seen {reader.valid = false; return}

	// On failure decode_terrain_batch has already freed the cells it returns.
	cells, ok := decode_terrain_batch(reader)
	if !ok {
		service.terrain_rejections += 1
		return
	}
	defer delete(cells)

	for cell in cells {
		if service.terrain_receiving {
			key := Terrain_Voxel_Key{int(cell.x), int(cell.y), int(cell.z)}
			if _, exists := service.terrain_pending[key];
			   !exists && len(service.terrain_pending) >= int(service.terrain_cells_declared) {
				service.terrain_rejections += 1
				reader.valid = false
				return
			}
			service.terrain_pending[key] = cell
			continue
		}
		if terrain.stream != nil {
			terrain_ground_restore(terrain, int(cell.x), int(cell.y), int(cell.z), cell.occupancy, cell.material)
			continue
		}
		terrain_set_cell(
			terrain,
			int(cell.x),
			int(cell.y),
			int(cell.z),
			cell.occupancy,
			cell.water,
			cell.material,
			cell.variant,
		)
	}

	service.terrain_batches_received += 1
	service.terrain_cells_received += len(cells)
}


replication_trim_terrain_history :: proc(service: ^ReplicatorService) {
	terrain := cast(^Terrain)DataModel_Get_Service(service.data_model, "Terrain")
	if terrain == nil {return}
	cursor := terrain.change_serial
	for peer in service.peers {
		if !peer.handshake_complete ||
		   (peer.client_capabilities & Replication_Capability_Terrain) == 0 {continue}
		if peer.terrain_snapshot_active && peer.terrain_snapshot_epoch == terrain.dirty_epoch {
			cursor = min(cursor, peer.terrain_snapshot_serial)
		} else if peer.terrain_initial_sent && peer.terrain_epoch == terrain.dirty_epoch {
			cursor = min(cursor, peer.terrain_cursor)
		}
	}


	for key, dirty in terrain.replication_dirty {
		if dirty.serial <= cursor {delete_key(&terrain.replication_dirty, key)}
	}
}


replication_send_terrain_delta :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
) {
	if (connection.client_capabilities & Replication_Capability_Terrain) == 0 {return}

	terrain_object := DataModel_Get_Service(service.data_model, "Terrain")
	if terrain_object == nil {return}
	terrain := cast(^Terrain)terrain_object
	if terrain == nil {return}

	if !connection.terrain_initial_sent {
		replication_send_terrain(service, connection)
		return
	}


	if connection.terrain_epoch != terrain.dirty_epoch {
		replication_send_terrain(service, connection)
		return
	}

	if terrain.change_serial <= connection.terrain_cursor {return}

	dirty_cells: [dynamic]Terrain_Dirty_Cell
	defer delete(dirty_cells)
	for _, dirty in terrain.replication_dirty {
		if dirty.serial > connection.terrain_cursor {append(&dirty_cells, dirty)}
	}
	if len(dirty_cells) == 0 {
		connection.terrain_cursor = terrain.change_serial
		return
	}
	sort.quick_sort_proc(dirty_cells[:], proc(a, b: Terrain_Dirty_Cell) -> int {
		if a.serial < b.serial {return -1}
		if a.serial > b.serial {return 1}
		return 0
	})
	cells := make([dynamic]Terrain_Cell_Record, 0, int(Replication_Terrain_Max_Cells))
	defer delete(cells)
	payload: [dynamic]u8
	defer delete(payload)
	start := 0
	for _ in 0 ..< REPLICATION_TERRAIN_BATCHES_PER_TICK {
		if start >= len(dirty_cells) {break}
		end := min(start + int(Replication_Terrain_Max_Cells), len(dirty_cells))
		clear(&cells)
		for dirty in dirty_cells[start:end] {append(&cells, dirty.record)}
		clear(&payload)
		encode_terrain_batch(&payload, cells[:])
		if !replication_send(
			service,
			connection.peer,
			Replication_Kind_Terrain,
			payload[:],
			true,
		) {return}
		connection.terrain_cursor = dirty_cells[end - 1].serial
		connection.terrain_deltas_sent += u64(end - start)
		start = end
	}
	if start == len(dirty_cells) {connection.terrain_cursor = terrain.change_serial}
}


replication_asset_pending_reset :: proc(service: ^ReplicatorService) {
	delete(service.asset_pending_bytes)
	service.asset_pending_bytes = nil


	delete(service.asset_pending_id)
	delete(service.asset_pending_path)
	service.asset_pending_id = ""
	service.asset_pending_path = ""
	service.asset_pending_total = 0
	service.asset_pending_next = 0
}


replication_asset_commit :: proc(
	service: ^ReplicatorService,
	id: string,
	path: string,
	kind: assetstore.Asset_Kind,
	data: []u8,
) -> bool {


	if service.assets_received >= u64(assetstore.MAX_ASSET_COUNT) {
		fmt.eprintln("[Replication] refused an asset past the asset count limit")
		service.asset_rejections += 1
		return false
	}
	if service.asset_bytes_received + u64(len(data)) > u64(assetstore.MAX_ASSET_TOTAL_BYTES) {
		fmt.eprintln("[Replication] refused an asset past the total size limit")
		service.asset_rejections += 1
		return false
	}


	owned := slice.clone(data)
	if !assetstore.Register_As(id, owned, path, kind) {
		delete(owned)
		fmt.eprintf("[Replication] refused a malformed asset entry: %s\n", id)
		service.asset_rejections += 1
		return false
	}
	service.assets_received += 1
	service.asset_bytes_received += u64(len(data))
	return true
}

replication_receive_asset :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote {return}
	if reader.offset >= len(reader.data) {reader.valid = false; return}
	subtype := reader.data[reader.offset]
	reader.offset += 1

	if subtype == Replication_Asset_Subtype_End {


		if service.asset_pending_id != "" {
			fmt.eprintf(
				"[Replication] asset table closed with %s still incomplete (%d of %d bytes)\n",
				service.asset_pending_id,
				len(service.asset_pending_bytes),
				service.asset_pending_total,
			)
			service.asset_rejections += 1
			replication_asset_pending_reset(service)
		}
		count := replication_read_u32(reader)
		if !reader.valid {return}


		if u64(count) != service.assets_received {
			fmt.eprintf(
				"[Replication] asset table is incomplete: the server closed it after %d entries but only %d arrived\n",
				count,
				service.assets_received,
			)
			service.asset_rejections += 1
			return
		}
		service.asset_table_complete = true
		fmt.printf("Received %d embedded assets from the server\n", count)
		return
	}

	if subtype == Replication_Asset_Subtype_Begin {
		id, path, kind, total, ok := decode_asset_begin(reader)
		if !ok {return}


		replication_asset_pending_reset(service)


		service.asset_pending_id = strings.clone(id)
		service.asset_pending_path = strings.clone(path)
		service.asset_pending_kind = kind
		service.asset_pending_total = total
		service.asset_pending_next = 0
		service.asset_pending_bytes = make([dynamic]u8, 0, min(int(total), 1024 * 1024))


		if total == 0 {
			replication_asset_commit(
				service,
				service.asset_pending_id,
				service.asset_pending_path,
				service.asset_pending_kind,
				service.asset_pending_bytes[:],
			)
			replication_asset_pending_reset(service)
		}
		return
	}

	if subtype == Replication_Asset_Subtype_Chunk {
		if service.asset_pending_id == "" {


			fmt.eprintln("[Replication] refused an asset chunk with no transfer open")
			service.asset_rejections += 1
			return
		}
		index, data, ok := decode_asset_chunk(reader)
		if !ok {return}


		if index != service.asset_pending_next {
			fmt.eprintf(
				"[Replication] refused an out of order asset chunk for %s: got %d, wanted %d\n",
				service.asset_pending_id,
				index,
				service.asset_pending_next,
			)
			service.asset_rejections += 1
			replication_asset_pending_reset(service)
			return
		}


		if len(service.asset_pending_bytes) + len(data) > int(service.asset_pending_total) {
			fmt.eprintf(
				"[Replication] refused an oversized asset chunk for %s\n",
				service.asset_pending_id,
			)
			service.asset_rejections += 1
			replication_asset_pending_reset(service)
			return
		}
		append(&service.asset_pending_bytes, ..data)
		service.asset_pending_next += 1
		if len(service.asset_pending_bytes) == int(service.asset_pending_total) {
			replication_asset_commit(
				service,
				service.asset_pending_id,
				service.asset_pending_path,
				service.asset_pending_kind,
				service.asset_pending_bytes[:],
			)
			replication_asset_pending_reset(service)
		}
		return
	}

	if subtype != Replication_Asset_Subtype_Entry {reader.valid = false; return}

	id, path, kind, data, ok := decode_asset_entry_body(reader)
	if !ok {return}


	if service.asset_pending_id != "" {replication_asset_pending_reset(service)}
	replication_asset_commit(service, id, path, kind, data)
}

replication_warn_rpc_limit :: proc(connection: ^Replication_Peer) {
	if connection == nil || connection.rpc_rate_warning_sent {return}
	connection.rpc_rate_warning_sent = true
	user_id := connection.player.user_id if connection.player != nil else u32(0)
	fmt.eprintf(
		"[Replication] rejecting RPCs from user %d: limit %d calls or %d bytes per second; further warnings suppressed for this window\n",
		user_id,
		REPLICATION_MAX_RPC_PACKETS_PER_SECOND,
		REPLICATION_MAX_RPC_BYTES_PER_SECOND,
	)
}

replication_receive :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	packet: []u8,
) {
	data := packet
	if len(data) < 5 ||
	   len(data) > int(Replication_Max_Frame_Payload) + 5 ||
	   data[0] != 'K' ||
	   data[1] != 'R' ||
	   data[2] != 'P' ||
	   u32(data[3]) < Replication_Minimum_Framing_Version {
		service.malformed_packets += 1
		return
	}

	expanded_frame: []u8
	defer if expanded_frame != nil {delete(expanded_frame)}
	if data[4] == Replication_Kind_Remote_Zstd {
		if (remote_common_capabilities(service, peer) & Replication_Capability_Remote_Zstd) == 0 ||
		   (service.mode == .Client && !service.handshake_complete) {
			service.rejected_packets += 1
			return
		}
		if service.mode == .Server {
			connection := replication_peer_of(service, peer)
			if len(data) <= 5 ||
			   data[5] == Replication_Kind_Cloth_Config ||
			   data[5] == Replication_Kind_Deformable ||
			   connection == nil ||
			   !connection.handshake_complete {
				service.rejected_packets += 1
				return
			}
			now := transport_time_get()
			if now - connection.rpc_rate_window < 1000 &&
			   (connection.rpc_rate_count >= REPLICATION_MAX_RPC_PACKETS_PER_SECOND ||
					   connection.receive_rate_count >=
						   REPLICATION_MAX_CLIENT_PACKETS_PER_SECOND) {
				if connection.rpc_rate_count >= REPLICATION_MAX_RPC_PACKETS_PER_SECOND {
					replication_warn_rpc_limit(connection)
				}
				service.rejected_packets += 1
				return
			}
		}
		decoded, ok := replication_remote_zstd_decompress(data)
		if !ok {
			service.malformed_packets += 1
			return
		}
		expanded_frame = decoded
		data = expanded_frame
	}

	if service.mode == .Server {
		connection := replication_peer_of(service, peer)
		if connection == nil ||
		   (!connection.handshake_complete && data[4] != 1) {service.rejected_packets += 1; return}

		current_ms := transport_time_get()
		if current_ms - connection.rpc_rate_window >= 1000 {
			connection.rpc_rate_window = current_ms
			connection.rpc_rate_count = 0
			connection.rpc_rate_bytes = 0
			connection.rpc_rate_warning_sent = false
			connection.ownership_rate_count = 0
			connection.webrtc_offer_count = 0
			connection.receive_rate_count = 0
			connection.receive_rate_bytes = 0
		}
		if connection.receive_rate_count >= REPLICATION_MAX_CLIENT_PACKETS_PER_SECOND ||
		   u32(len(data)) >
			   REPLICATION_MAX_CLIENT_BYTES_PER_SECOND - connection.receive_rate_bytes {
			service.rejected_packets += 1
			return
		}
		connection.receive_rate_count += 1
		connection.receive_rate_bytes += u32(len(data))
		switch data[4] {
		case 12,
		     16,
		     17,
		     18,
		     Replication_Kind_Unreliable_Remote,
		     Replication_Kind_Webrtc_Signal,
		     Replication_Kind_Click_Detector,
		     Replication_Kind_Proximity_Prompt:
			if connection.rpc_rate_count >= REPLICATION_MAX_RPC_PACKETS_PER_SECOND ||
			   u32(len(data)) > REPLICATION_MAX_RPC_BYTES_PER_SECOND - connection.rpc_rate_bytes {
				replication_warn_rpc_limit(connection)
				service.rejected_packets += 1
				return
			}
			connection.rpc_rate_count += 1
			connection.rpc_rate_bytes += u32(len(data))
		case 13:
			if connection.ownership_rate_count >= 60 {service.rejected_packets += 1; return}
			connection.ownership_rate_count += 1
		}
	} else if service.mode == .Client {
		if peer == nil ||
		   peer != service.remote ||
		   (!service.handshake_complete && data[4] != 3) {service.rejected_packets += 1; return}
	} else {return}
	if expanded_frame != nil {service.remote_zstd_received += 1}
	reader := Replication_Reader {
		capabilities = remote_common_capabilities(service, peer),
		peer         = peer,
		data         = data[5:],
		valid        = true,
	}


	rejected := false
	switch data[4] {
	case Replication_Kind_Join_Batch:
		replication_receive_join_batch(service, L, peer, &reader)
	case Replication_Kind_Model_Pivot:
		replication_receive_model_pivot(service, peer, &reader)
	case Replication_Kind_Click_Detector:
		replication_receive_click_detector(service, L, peer, &reader)
	case Replication_Kind_Proximity_Prompt:
		replication_receive_proximity_prompt(service, L, peer, &reader)
	case Replication_Kind_Disconnect:
		replication_receive_disconnect(service, L, peer, &reader)
	case Replication_Kind_Join_Batch_Zstd:
		replication_receive_join_batch_zstd(service, L, peer, &reader)
	case Replication_Kind_Webrtc_Signal:
		replication_receive_webrtc_signal(service, peer, &reader)
	case Replication_Kind_Class_Schema:
		replication_receive_class_schema(service, L, peer, &reader)
	case Replication_Kind_Class_Undefine:
		replication_receive_class_undefine(service, L, peer, &reader)
	case Replication_Kind_Mod_Pack:
		replication_receive_mod_pack(service, L, peer, &reader)
	case Replication_Kind_Mod_Unload:
		replication_receive_mod_unload(service, L, peer, &reader)
	case 1:
		replication_receive_hello(service, L, peer, &reader)
	case 3:
		replication_receive_welcome(service, L, peer, &reader)
	case 19:
		replication_receive_time_sync(service, peer, &reader)
	case 20:
		replication_receive_time_sync_reply(service, peer, &reader)
	case Replication_Kind_Asset:
		replication_receive_asset(service, peer, &reader)
	case Replication_Kind_Terrain:
		replication_receive_terrain(service, peer, &reader)
	case Replication_Kind_Character_Pose:
		replication_receive_character_pose(service, peer, &reader)
	case Replication_Kind_Cloth_Config:
		replication_receive_cloth_config(service, peer, &reader)
	case Replication_Kind_Deformable:
		replication_receive_deformable(service, peer, &reader)
	case Replication_Kind_Script_Source:
		replication_receive_script_source(service, L, peer, &reader)
	case Replication_Kind_Scatter:
		replication_receive_scatter(service, peer, &reader)
	case Replication_Kind_Metadata:
		replication_receive_metadata(service, L, peer, &reader)
	case Replication_Kind_Scene_Ready:
		if service.mode != .Client || peer != service.remote {return}
		if !service.scene_ready {
			service.scene_ready = true
			CharacterService_Flush_Pending_Binds(service.data_model)
			fmt.println("Network scene ready; client may now build its character")
		}
	case Replication_Kind_Scene_Teleport:
		replication_receive_scene_teleport(service, L, peer, &reader)
	case Replication_Kind_Ownership_Policy:
		if service.mode != .Client ||
		   peer != service.remote ||
		   !service.handshake_complete {return}
		if len(reader.data) != 1 || reader.data[0] > 1 {reader.valid = false; break}
		service.remote_allow_client_ownership_requests = reader.data[0] != 0
		reader.offset = 1
	case Replication_Kind_Character_Ride:
		character_receive_ride(service, peer, &reader)
	case Replication_Kind_Instance_Ready:
		replication_receive_ready(service, L, peer, &reader)
	case Replication_Kind_Player_List:
		player_list_receive(service, L, peer, &reader)
	case Replication_Kind_Character_Assignment:
		character_receive_assignment(service, L, peer, &reader)
	case Replication_Kind_Log_Forward:
		replication_receive_log_forward(service, peer, &reader)
	case Replication_Kind_Character_Settings:
		if service.mode != .Client ||
		   peer != service.remote ||
		   !service.handshake_complete {return}
		if len(reader.data) != 1 || reader.data[0] > 3 {
			reader.valid = false
			break
		}
		flags := reader.data[0]
		reader.offset = 1
		characters := cast(^CharacterService)DataModel_Get_Service(
			service.data_model,
			"CharacterService",
		)
		if characters != nil {
			characters.character_auto_loads = (flags & 1) != 0
			if !characters.native_input_overridden {
				CharacterService_Set_Native_Input(characters, (flags & 2) != 0)
			}
		}
	case Replication_Kind_World_Gravity:
		if service.mode != .Client ||
		   peer != service.remote ||
		   !service.handshake_complete {return}
		gravity := replication_read_f32(&reader)
		if !reader.valid ||
		   reader.offset != len(reader.data) ||
		   !physics_finite_f32(gravity) ||
		   gravity < 0 {
			reader.valid = false
			break
		}
		Physics_Set_Gravity(
			cast(^Physics)DataModel_Get_Service(service.data_model, "Physics"),
			gravity,
		)
	case Replication_Kind_World_Dimension:
		if service.mode != .Client ||
		   peer != service.remote ||
		   !service.handshake_complete {return}
		dimension := enums.Dimension(replication_read_u8(&reader))
		if !reader.valid ||
		   reader.offset != len(reader.data) ||
		   (dimension != .D2 && dimension != .D3) {
			reader.valid = false
			break
		}
		if workspace := cast(^Workspace)DataModel_Get_Service(service.data_model, "Workspace");
		   workspace != nil {workspace.dimension = dimension}
	case Replication_Kind_Finished_Replicating:
		if service.mode != .Client || peer != service.remote {return}
		if service.replication_finished {return}
		service.replication_finished = true
		if players := cast(^Players)DataModel_Get_Service(service.data_model, "Players");
		   players != nil {
			PlayerGui_Prepare(players.local_player, L)
		}
		workspace_object := DataModel_Get_Service(service.data_model, "Workspace")
		workspace := cast(^Workspace)workspace_object
		Workspace_Fire_Finished_Replicating(L, workspace)
		DataModel_Mark_Loaded(service.data_model)
	case 2:
		if service.mode != .Client || peer != service.remote {return}
		id := replication_read_u32(&reader)
		name := replication_read_string(&reader)
		if !reader.valid || id == 0 || len(name) > 64 {break}
		players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
		if players != nil && players.local_player == nil {
			players.local_player = Players_Add(players, L, id, name)
		}
		service.connected = true
		fmt.printf("Network client connected as %s (user %d)\n", name, id)
	case 4:
		if service.mode != .Server {return}
		connection: ^Replication_Peer
		for &candidate in service.peers {if candidate.peer == peer {connection = &candidate; break}}
		if connection == nil {return}
		count := replication_read_u32(&reader)
		if !reader.valid ||
		   count > 8192 ||
		   int(count) * 16 != len(reader.data) - reader.offset {reader.valid = false; break}
		for _ in 0 ..< int(count) {
			id := replication_read_u32(&reader)
			state_token := replication_read_u32(&reader)
			property_token := replication_read_u32(&reader)
			extra_token := replication_read_u32(&reader)
			if !reader.valid {break}
			if connection.known[id] == 0 {continue}
			replication_confirm_appearance(connection, id, state_token)
			connection.acked_state[id] = state_token
			connection.acked_property[id] = property_token
			connection.acked_extra[id] = extra_token
		}
		if !reader.valid {break}
		service.acks_received += 1
	case 5:
		if service.mode != .Client || peer != service.remote {return}
		if reader.offset >= len(reader.data) {reader.valid = false; break}
		subtype := reader.data[reader.offset]
		reader.offset += 1
		id := replication_read_u32(&reader)
		tick := replication_read_u32(&reader)
		name := ""
		if subtype != REPLICATION_QUANT_SUBTYPE {name = replication_read_string(&reader)}
		entity := replication_entity_by_id(service, id)
		if entity == nil || entity.object == nil || entity.object.destroyed {return}
		object := entity.object
		if subtype == 2 {
			if entity.last_property_tick != 0 &&
			   transmute(i32)(tick - entity.last_property_tick) < 0 {return}
			schema := replication_schema(service, classes.Get_Class_Name(object))
			if name != "Name" &&
			   (name != "Value" || !classes.Is_A(object, "ValueBase")) &&
			   !replication_builtin_property(object, name) &&
			   !replication_schema_has(schema, name) {reader.valid = false; break}
			top := vm.StackTop(L)
			previous := vm.GetThreadSecurityCapabilities(L)
			vm.SetThreadSecurityCapabilities(L, vm.THREAD_SECURITY_DATA)
			defer vm.SetThreadSecurityCapabilities(L, previous)
			defer vm.SetStackTop(L, top)
			if name == "CFrame" || name == "Position" {
				players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
				if players != nil &&
				   players.local_player != nil &&
				   entity.owner_id == players.local_player.user_id &&
				   object.parent != nil &&
				   classes.Is_A(object.parent, "CharacterModel") &&
				   (cast(^classes.CharacterModel)object.parent).owner_user_id ==
					   players.local_player.user_id {
					break
				}
			}
			vm.PushString(L, name)
			vm.PushFunction(L, "replication_apply_property", replication_apply_property, 1)
			classes.Push_Object(L, object)
			replication_decode_value(L, &reader, service.signal_registry.datatypes, 0, service)
			if !reader.valid {break}
			stream := replication_read_u8(&reader)
			batch_token := replication_read_u32(&reader)
			member_index := replication_read_u8(&reader)
			member_count := replication_read_u8(&reader)
			if !reader.valid ||
			   reader.offset != len(reader.data) ||
			   stream > replication_property_stream_extra ||
			   member_count == 0 ||
			   member_count > replication_property_batch_limit ||
			   member_index >= member_count {
				reader.valid = false
				break
			}
			if ok, err := vm.ProtectedCall(L, 2, 0); !ok {
				fmt.eprintf(
					"[Replication] failed to apply property %q to %s: %s\n",
					name,
					classes.Get_Class_Name(object),
					err,
				)
				if err != "" {delete(err)}
				break
			}
			entity.last_property_tick = tick
			channel := int(stream)
			if entity.property_batch_token[channel] != batch_token ||
			   entity.property_batch_size[channel] != member_count {


				entity.property_batch_token[channel] = batch_token
				entity.property_batch_size[channel] = member_count
				entity.property_batch_mask[channel] = 0
			}
			entity.property_batch_mask[channel] |= u64(1) << member_index


			full := (u64(1) << member_count) - 1
			if entity.property_batch_mask[channel] == full {
				if stream == replication_property_stream_extra {
					entity.applied_extra_token = batch_token
				} else {
					entity.applied_property_token = batch_token
				}


				service.ack_elapsed = 1.0
			}
			break
		}
		if entity.last_state_tick != 0 &&
		   transmute(i32)(tick - entity.last_state_tick) < 0 {return}
		compact := subtype == 3
		quantized := subtype == REPLICATION_QUANT_SUBTYPE
		if (subtype != 1 && !compact && !quantized) ||
		   (quantized && (reader.capabilities & Replication_Capability_Quantized_Physics) == 0) ||
		   !classes.Is_A(object, "Part") ||
		   (compact &&
				   (reader.capabilities & Replication_Capability_Compact_Physics) ==
					   0) {reader.valid = false; break}
		part := cast(^classes.Part)object
		watched := replication_property_watched(object)
		before: Replication_Part_Values
		if watched {before = replication_part_values(part)}
		frame: datatypes.CFrame
		size: datatypes.Vector3
		color: datatypes.Color3
		transparency: f32
		anchored, can_collide: bool
		material: enums.Material
		shape: enums.PartType
		sample: Replication_Sample
		if quantized {
			decoded, decoded_ok := replication_read_quantized_state(&reader, part, tick)
			if !decoded_ok {reader.valid = false; break}
			frame = decoded.frame
			size = decoded.size
			color = decoded.color
			transparency = decoded.transparency
			anchored = decoded.anchored
			can_collide = decoded.can_collide
			material = decoded.material
			shape = decoded.shape
			sample = decoded.sample
			name = decoded.name
		} else {
			if compact {
				values: [15]f64
				replication_read_compact_f64s(&reader, values[:])
				frame = replication_frame_from_values(values[:12])
				size = {values[12], values[13], values[14]}
			} else {
				frame = replication_read_cframe(&reader)
				size = {
					replication_read_f64(&reader),
					replication_read_f64(&reader),
					replication_read_f64(&reader),
				}
			}
			color = datatypes.Color3 {
				R = replication_read_f32(&reader),
				G = replication_read_f32(&reader),
				B = replication_read_f32(&reader),
			}
			transparency = replication_read_f32(&reader)
			if reader.offset + 8 > len(reader.data) {reader.valid = false; break}
			anchored = reader.data[reader.offset] != 0
			can_collide = reader.data[reader.offset + 1] != 0
			material = enums.Material(reader.data[reader.offset + 2])
			shape = enums.PartType(reader.data[reader.offset + 3])
			reader.offset += 4
			sample = Replication_Sample {
				tick  = tick,
				frame = frame,
			}
			remaining := len(reader.data) - reader.offset
			if compact {
				flag := replication_read_u8(&reader)
				if flag > 1 {reader.valid = false; break}
				if flag == 1 {
					if (reader.capabilities & Replication_Capability_Body_Velocity) ==
					   0 {reader.valid = false; break}
					velocity: [6]f64
					replication_read_compact_f64s(&reader, velocity[:])
					sample.linear_velocity = {velocity[0], velocity[1], velocity[2]}
					sample.angular_velocity = {velocity[3], velocity[4], velocity[5]}
					sample.has_velocity =
						replication_vector3_finite(sample.linear_velocity) &&
						replication_vector3_finite(sample.angular_velocity)
					if !sample.has_velocity {reader.valid = false; break}
				}
				if !reader.valid ||
				   len(reader.data) - reader.offset != 4 {reader.valid = false; break}
			} else if remaining == 52 &&
			   (service.client_capabilities &
					   service.server_capabilities &
					   Replication_Capability_Body_Velocity) !=
				   0 {
				sample.linear_velocity = {
					replication_read_f64(&reader),
					replication_read_f64(&reader),
					replication_read_f64(&reader),
				}
				sample.angular_velocity = {
					replication_read_f64(&reader),
					replication_read_f64(&reader),
					replication_read_f64(&reader),
				}
				sample.has_velocity =
					replication_vector3_finite(sample.linear_velocity) &&
					replication_vector3_finite(sample.angular_velocity)
				if !sample.has_velocity {reader.valid = false; break}
			} else if remaining != 4 {
				reader.valid = false
				break
			}
		}
		if !reader.valid ||
		   !replication_frame_finite(frame) ||
		   !replication_vector3_finite(size) ||
		   !physics_finite_f32(color.R) ||
		   !physics_finite_f32(color.G) ||
		   !physics_finite_f32(color.B) ||
		   !physics_finite_f32(transparency) {
			reader.valid = false
			break
		}
		if reader.valid {
			players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
			character := object.parent
			for character != nil && !classes.Is_A(character, "CharacterModel") {
				character = character.parent
			}
			local_character :=
				players != nil &&
				players.local_player != nil &&
				character != nil &&
				(cast(^classes.CharacterModel)character).owner_user_id ==
					players.local_player.user_id
			owned :=
				players != nil &&
				players.local_player != nil &&
				entity.owner_id == players.local_player.user_id
			local_root :=
				local_character && object.parent == character && object.name == "HumanoidRootPart"
			if local_root {


				entity.server_frame = frame
				entity.server_frame_valid = true
			}
			if local_character && !service.scene_ready {
				part.cframe = frame
				part.position = datatypes.CFrame_Position(frame)
			} else if local_root && owned {
				characters := cast(^CharacterService)Ensure_Service(
					service.data_model.registry,
					"CharacterService",
				)
				if entity.force_correction {
					character_set_root_frame(part, frame)
					entity.force_correction = false
				}
				if characters != nil && !characters.authoritative_received {
					character_translate(
						cast(^classes.CharacterModel)object.parent,
						f32(frame.x - part.cframe.x),
						f32(frame.y - part.cframe.y),
						f32(frame.z - part.cframe.z),
					)
					characters.authoritative_received = true
				}
			} else if local_character && !local_root {


				if entity.last_state_tick == 0 {
					part.cframe = frame
					part.position = datatypes.Vector3{frame.x, frame.y, frame.z}
				}
			} else if owned && !entity.has_transform {
				part.cframe = frame
				part.position = datatypes.CFrame_Position(frame)
			} else if entity.force_correction || !owned {
				snap := entity.force_correction || len(entity.samples) == 0
				if len(entity.samples) > 0 {
					last := entity.samples[len(entity.samples) - 1].frame
					dx := frame.x - last.x
					dy := frame.y - last.y
					dz := frame.z - last.z
					if dx * dx + dy * dy + dz * dz >
					   f64(service.teleport_threshold) * f64(service.teleport_threshold) {
						snap = true
					}
				}
				if snap {


					clear(&entity.samples)
					entity.frame_seeded = false
				}
				if len(entity.samples) > 0 &&
				   entity.samples[len(entity.samples) - 1].tick == tick {
					entity.samples[len(entity.samples) - 1] = sample
				} else {
					append(&entity.samples, sample)
				}
				if len(entity.samples) > 32 {ordered_remove(&entity.samples, 0)}
				entity.sample_age = 0
				if snap {
					part.cframe = frame
					part.position = datatypes.Vector3{frame.x, frame.y, frame.z}
				}
				entity.force_correction = false
			}
			body_changed :=
				part.size != size || part.anchored != anchored || part.can_collide != can_collide
			part.size = size
			part.color = color
			part.transparency = f64(transparency)
			part.anchored = anchored
			part.can_collide = can_collide
			if enums.Material_Is_Valid(int(material)) {
				body_changed = body_changed || part.material != material
				part.material = material
			}
			if int(shape) >= 0 && int(shape) <= int(enums.PartType.Capsule) {
				body_changed = body_changed || part.shape != shape
				part.shape = shape
			}

			classes.Render_Static_Part_Changed(part)
			renamed := object.name != name
			classes.Set_Name(object, name)
			entity.last_state_tick = tick


			if !entity.has_transform || body_changed {
				entity.has_transform = true
				Physics_Request_Sync_For_Data_Model(service.data_model)
			}
			entity.applied_state_token = replication_read_u32(&reader)
			service.states_applied += 1
			if watched {replication_fire_part_changes(service, L, id, before, renamed)}
		}
	case 7:
		if service.mode != .Client || peer != service.remote {return}
		id := replication_read_u32(&reader)
		parent_id := replication_read_u32(&reader)
		class_name := replication_read_string(&reader)
		name := replication_read_string(&reader)
		root_name := replication_read_string(&reader)
		owner_user_id := replication_read_u32(&reader)
		only_moved := reader.offset < len(reader.data) && replication_read_u8(&reader) != 0
		target := Replication_Parent {
			id      = parent_id,
			user_id = owner_user_id,
		}
		if parent_id == 0 {
			target.root = replication_parent_root(root_name)
			if target.root == 0 {break}
			if int(target.root) <= len(REPLICATION_ROOT_NAMES) {target.user_id = 0}
		} else if root_name != "" {break}
		if reader.valid && id != 0 {
			if moved := replication_entity_by_id(service, id); moved != nil {
				if moved.object != nil && classes.Get_Class_Name(moved.object) == class_name {
					replication_receive_move(service, L, moved, target)
				}
				break
			}
			// A script on this client destroyed it.
			if only_moved {break}
		}
		if !reader.valid ||
		   id == 0 ||
		   service.data_model == nil ||
		   len(service.entity_list) >= REPLICATION_MAX_ENTITIES {break}
		if !replication_class_known(service, class_name) {break}
		parent := replication_resolve_parent(service, L, target)
		if parent == nil || service.data_model.registry == nil {break}
		depth := 0
		for ancestor := parent; ancestor != nil; ancestor = ancestor.parent {
			depth += 1
			if depth > 256 {break}
		}
		if depth > 256 {break}


		if classes.Is_A(parent, "StarterPlayer") {
			if existing := classes.Find_First_Child(parent, name); existing != nil {


				existing.network_id = id
				_ = replication_entity_new(service, id, existing)
				return
			}
		}
		if character_subtree_class(class_name) {


			if existing := classes.Find_First_Child_Of_Class(parent, class_name); existing != nil {
				existing.network_id = id
				_ = replication_entity_new(service, id, existing)
				return
			}
		}
		object, ok := classes.Push_New(
			service.data_model.registry.classes,
			service.data_model.registry.vm_state,
			class_name,
			require_creatable = class_name != "PlayerScripts" &&
			class_name != "PlayerGui" &&
			class_name != "StarterCharacterScripts" &&
			class_name != "UnionOperation" &&
			class_name != "NegateOperation" &&
			class_name != "IntersectOperation",
		)
		if !ok || object == nil {break}
		classes.Set_Name(object, name)
		if classes.Is_A(object, "CharacterModel") {
			(cast(^classes.CharacterModel)object).owner_user_id = owner_user_id
		}
		object.network_id = id
		created := replication_entity_new(service, id, object)
		if replication_in_character(object) || replication_in_character(parent) {
			classes.Set_Parent(object, parent)
		} else {
			replication_hold_parent(service, created, target)
		}
		vm.Pop(L)
		if parent != nil &&
		   classes.Is_A(parent, "CharacterModel") &&
		   object.name == "HumanoidRootPart" {
			CharacterService_Bind(service.data_model, cast(^classes.CharacterModel)parent, L)
		}
	case 8:
		if service.mode != .Client || peer != service.remote {return}
		id := replication_read_u32(&reader)
		// Reserved root-service ids must never despawn the local singleton.
		if id >= 1 && int(id) <= len(REPLICATION_ROOT_NAMES) {break}
		entity := replication_entity_by_id(service, id)
		if entity != nil {
			object := entity.object
			if object != nil && classes.Is_A(object, "CharacterModel") {
				CharacterService_Unbind(service.data_model, cast(^classes.CharacterModel)object, L)
			}


			_ = replication_entity_remove(service, id)
			if object != nil && !object.destroyed {
				replication_keep_entities(service, object)
				classes.Destroy_Hierarchy(object)
			}
		}
	case 9:
		character_receive_input(service, peer, &reader)
	case 10:
		if service.mode != .Client || peer != service.remote {return}
		id := replication_read_u32(&reader)
		owner_id := replication_read_u32(&reader)
		has_extended := reader.offset + 49 == len(reader.data)
		model_flag := false
		linear := datatypes.Vector3{}
		angular := datatypes.Vector3{}
		if has_extended {
			model_flag = replication_read_u8(&reader) != 0
			linear = datatypes.Vector3 {
				replication_read_f64(&reader),
				replication_read_f64(&reader),
				replication_read_f64(&reader),
			}
			angular = datatypes.Vector3 {
				replication_read_f64(&reader),
				replication_read_f64(&reader),
				replication_read_f64(&reader),
			}
		}
		changed := false
		for item in service.entity_list {
			if item.id == id {
				if item.owner_id != owner_id || item.owned_request_pending {
					clear(&item.samples)
					item.sample_age = 0
					item.frame_seeded = false
					item.owned_rest_upload_tick = 0
					item.owned_request_pending = false
					changed = true
				}
				item.owner_id = owner_id
				if has_extended {item.owned_as_model = model_flag}
				if changed {
					item.pending_linear_velocity = linear
					item.pending_angular_velocity = angular
					item.pending_velocity_valid = true
				}
				break
			}
		}


		if changed {Physics_Request_Sync_For_Data_Model(service.data_model)}
		if changed {
			ownership_fire_changed(service, replication_entity_by_id(service, id), owner_id)
		}
	case Replication_Kind_Group_Ownership:
		if service.mode == .Client && peer == service.remote {
			replication_receive_group_ownership(service, &reader)
		}
	case Replication_Kind_Owned_State:
		if service.mode != .Server {return}
		id := replication_read_u32(&reader)
		upload_tick := replication_read_u32(&reader)
		entity := replication_entity_by_id(service, id)
		connection: ^Replication_Peer
		for &candidate in service.peers {if candidate.peer == peer {connection = &candidate; break}}
		if !reader.valid ||
		   entity == nil ||
		   connection == nil ||
		   connection.player == nil ||
		   entity.owner_id != connection.player.user_id ||
		   entity.object == nil ||
		   classes.PhysicsModel_Server_Authoritative(entity.object) ||
		   !classes.Is_A(entity.object, "Part") {
			service.owned_states_rejected += 1
			return
		}
		part := cast(^classes.Part)entity.object
		if part.parent != nil &&
		   classes.Is_A(part.parent, "CharacterModel") &&
		   !connection.scene_ready_sent &&
		   (connection.client_capabilities & Replication_Capability_Scene_Ready) != 0 {return}
		if entity.pivot_pending ||
		   (entity.pivot_upload_guard &&
				   transmute(i32)(upload_tick - entity.pivot_upload_after) <= 0) {return}
		if entity.last_upload_owner == entity.owner_id &&
		   transmute(i32)(upload_tick - entity.last_upload_tick) <= 0 {return}
		values: [18]f64
		remaining := len(reader.data) - reader.offset
		if remaining == 144 {
			for &value in values {value = replication_read_f64(&reader)}
		} else if remaining < 144 &&
		   (reader.capabilities & Replication_Capability_Compact_Physics) != 0 {
			replication_read_compact_f64s(&reader, values[:])
		} else {reader.valid = false}
		if !reader.valid || reader.offset != len(reader.data) {
			service.owned_states_rejected += 1
			return
		}
		frame := replication_frame_from_values(values[:12])
		linear := datatypes.Vector3{values[12], values[13], values[14]}
		angular := datatypes.Vector3{values[15], values[16], values[17]}


		if !reader.valid ||
		   !replication_frame_finite(frame) ||
		   !replication_vector3_finite(linear) ||
		   !replication_vector3_finite(angular) {
			service.owned_states_rejected += 1
			return
		}


		if !replication_frame_rotation_valid(frame) {
			service.owned_states_rejected += 1
			return
		}
		now := service.clock


		if entity.owned_rate_window_time == 0 || now - entity.owned_rate_window_time >= 1 {
			entity.owned_rate_window_time = now
			entity.owned_updates_window = 0
		}
		if entity.owned_updates_window >= service.owned_max_updates_per_second {
			service.owned_states_rejected += 1
			return
		}
		dx := frame.x - part.cframe.x
		dy := frame.y - part.cframe.y
		dz := frame.z - part.cframe.z
		if dx * dx + dy * dy + dz * dz >
		   f64(service.owned_teleport_tolerance) * f64(service.owned_teleport_tolerance) {
			service.owned_states_rejected += 1
			replication_send_owned_correction(service, connection, id, part.cframe)
			return
		}


		accepted_ms := transport_time_get()
		elapsed := min(f64(accepted_ms - entity.last_accepted_ms) / 1000.0, 1.0)
		delta_x := frame.x - entity.last_accepted_position.x
		delta_y := frame.y - entity.last_accepted_position.y
		delta_z := frame.z - entity.last_accepted_position.z
		max_displacement := f64(service.owned_max_speed) * elapsed + 2.0
		if !character_rides(part) &&
		   delta_x * delta_x + delta_y * delta_y + delta_z * delta_z >
			   max_displacement * max_displacement {
			service.owned_states_rejected += 1
			replication_send_owned_correction(service, connection, id, part.cframe)
			return
		}
		if entity.owned_window_time == 0 || now - entity.owned_window_time >= 1 {
			entity.owned_window_time = now
			entity.owned_window_origin = datatypes.Vector3 {
				part.cframe.x,
				part.cframe.y,
				part.cframe.z,
			}
		} else {
			ox := frame.x - entity.owned_window_origin.x
			oy := frame.y - entity.owned_window_origin.y
			oz := frame.z - entity.owned_window_origin.z
			if ox * ox + oy * oy + oz * oz >
			   f64(f64(service.owned_max_speed) * f64(service.owned_max_speed)) {
				service.owned_states_rejected += 1
				replication_send_owned_correction(service, connection, id, part.cframe)
				return
			}
		}


		if linear.x * linear.x + linear.y * linear.y + linear.z * linear.z >
			   f64(service.owned_max_speed) * f64(service.owned_max_speed) ||
		   angular.x * angular.x + angular.y * angular.y + angular.z * angular.z >
			   f64(service.owned_max_speed) * f64(service.owned_max_speed) {
			service.owned_states_rejected += 1
			return
		}
		if !character_stays_on_ride(part) &&
		   !character_speed_allowed(
				   service,
				   entity,
				   part,
				   datatypes.CFrame_Position(frame),
				   accepted_ms,
			   ) {
			service.owned_states_rejected += 1
			replication_send_owned_correction(service, connection, id, part.cframe)
			return
		}
		entity.owned_updates_window += 1
		entity.last_upload_owner = entity.owner_id
		entity.last_upload_tick = upload_tick
		entity.last_accepted_ms = accepted_ms
		entity.last_accepted_position = {frame.x, frame.y, frame.z}
		if !character_keeps_ride(part) {character_set_root_frame(part, frame)}
		entity.owned_linear_velocity = linear
		entity.owned_angular_velocity = angular
		service.owned_states_accepted += 1


		Physics_Request_Sync_For_Data_Model(service.data_model)
	case 13:
		replication_receive_ownership_request(service, peer, &reader)
	case 14:
		if service.mode != .Client || peer != service.remote {return}
		id := replication_read_u32(&reader)
		ack := replication_read_u32(&reader)
		if !reader.valid || id == 0 {break}
		entity := replication_entity_by_id(service, id)
		if entity == nil || !entity.server_frame_valid {break}
		character_reconcile(service, entity, entity.server_frame, ack)
		service.char_acks_received += 1
	case Replication_Kind_Owned_Correction:
		if service.mode != .Client || peer != service.remote {return}
		id := replication_read_u32(&reader)
		if !reader.valid {break}
		entity := replication_entity_by_id(service, id)
		if entity == nil ||
		   entity.object == nil ||
		   entity.object.destroyed ||
		   !classes.Is_A_Class(entity.object, &classes.Part_Class) {return}
		if reader.offset == len(reader.data) {

			entity.force_correction = true
			break
		}
		frame := replication_read_cframe(&reader)
		if !reader.valid ||
		   reader.offset != len(reader.data) ||
		   !replication_frame_finite(frame) ||
		   !replication_frame_rotation_valid(frame) {
			reader.valid = false
			break
		}
		if entity.owner_id == 0 || entity.owner_id != ownership_local_user_id(service) {return}
		character_set_root_frame(cast(^classes.Part)entity.object, frame)
		entity.server_frame = frame
		entity.server_frame_valid = true
		entity.force_correction = false
		entity.owned_rest_upload_tick = 0
		clear(&entity.samples)
		entity.frame_seeded = false
		Physics_Request_Sync_For_Data_Model(service.data_model)
	case 12:
		name := replication_read_string(&reader)
		if !reader.valid || len(name) == 0 || len(name) > 256 {break}
		if service.mode == .Server {
			allowed, explicit := service.client_event_policy[name]
			if !explicit {
				for callback in service.event_callbacks {
					if callback.name == name {allowed = true; break}
				}
			}
			if !allowed {service.rejected_packets += 1; return}
			known := false
			for connection in service.peers {if connection.peer == peer {known = true; break}}
			if !known {return}
		} else if peer != service.remote {return}
		top := vm.StackTop(L)
		defer vm.SetStackTop(L, top)
		replication_decode_value(L, &reader, service.signal_registry.datatypes, 0, service)
		if !reader.valid || reader.offset != len(reader.data) {reader.valid = false; break}
		payload_ref := vm.RetainValue(L)
		vm.Pop(L)
		sender: ^classes.Object
		if service.mode == .Server {
			connection := replication_peer_of(service, peer)
			if connection == nil ||
			   connection.player == nil {vm.ReleaseValue(L, payload_ref); return}
			sender = &connection.player.object
		}
		if service.event_signal != nil {
			vm.PushString(L, name)
			vm.PushRegistryReference(L, payload_ref)
			if sender != nil {classes.Push_Object(L, sender)}
			signals.Fire(L, service.event_signal, 3 if sender != nil else 2)
		}
		for callback in service.event_callbacks {
			if callback.name != name {continue}
			vm.PushRegistryReference(L, callback.reference)
			vm.PushRegistryReference(L, payload_ref)
			if sender != nil {classes.Push_Object(L, sender)}
			ok, err := vm.ProtectedCall(L, 2 if sender != nil else 1, 0)
			if !ok && err != "" {delete(err)}
		}
		vm.ReleaseValue(L, payload_ref)
	case 16, Replication_Kind_Unreliable_Remote:
		unreliable := data[4] == Replication_Kind_Unreliable_Remote
		if unreliable {
			if len(reader.data) > 4 + UNRELIABLE_REMOTE_MAX_PAYLOAD {reader.valid = false; break}
			if (remote_common_capabilities(service, peer) &
				   Replication_Capability_Unreliable_Remote) ==
			   0 {return}
			if service.mode == .Server {
				connection := replication_peer_of(service, peer)
				if connection == nil || !connection.handshake_complete {return}
			} else if service.mode != .Client ||
			   !service.handshake_complete ||
			   peer != service.remote {return}
		}
		if service.mode == .Server {
			known := false
			for connection in service.peers {if connection.peer == peer {known = true; break}}
			if !known {return}
		} else if peer != service.remote {return}
		id := replication_read_u32(&reader)
		if !reader.valid || id == 0 {break}
		remote_receive_fire(service, L, peer, id, &reader, unreliable)
		if !reader.valid {break}
	case 17:
		if service.mode == .Server {
			known := false
			for connection in service.peers {if connection.peer == peer {known = true; break}}
			if !known {return}
		} else if peer != service.remote {return}
		id := replication_read_u32(&reader)
		invoke_id := replication_read_u32(&reader)
		if !reader.valid || id == 0 {break}
		remote_run_invoke(service, L, peer, id, invoke_id, &reader)
		if !reader.valid {break}
	case 18:
		if service.mode == .Server {
			known := false
			for connection in service.peers {if connection.peer == peer {known = true; break}}
			if !known {return}
		} else if peer != service.remote {return}
		remote_receive_invoke_response(service, L, peer, &reader)
		if !reader.valid {break}
	case:
		service.rejected_packets += 1
		rejected = true
		if service.rejected_packets == 1 || service.rejected_packets % 100 == 0 {
			fmt.eprintf(
				"[Replication] ignored %d packets of unknown or reserved kind (first was kind %d)\n",
				service.rejected_packets,
				data[4],
			)
		}
	}
	if !rejected && (!reader.valid || reader.offset != len(reader.data)) {
		service.malformed_packets += 1
	}
}


replication_send_acks :: proc(service: ^ReplicatorService) {
	if service.mode != .Client || service.remote == nil || !service.connected {return}
	bytes: [dynamic]u8
	defer delete(bytes)
	count: u32


	force := service.ack_full_elapsed >= 0.3
	for entity in service.entity_list {
		if entity == nil {continue}
		changed :=
			entity.applied_state_token != entity.reported_state_token ||
			entity.applied_property_token != entity.reported_property_token ||
			entity.applied_extra_token != entity.reported_extra_token
		if !changed && !force {continue}
		if entity.applied_state_token == 0 &&
		   entity.applied_property_token == 0 &&
		   entity.applied_extra_token == 0 {continue}
		replication_put_u32(&bytes, entity.id)
		replication_put_u32(&bytes, entity.applied_state_token)
		replication_put_u32(&bytes, entity.applied_property_token)
		replication_put_u32(&bytes, entity.applied_extra_token)
		entity.reported_state_token = entity.applied_state_token
		entity.reported_property_token = entity.applied_property_token
		entity.reported_extra_token = entity.applied_extra_token
		count += 1
	}
	if count == 0 {return}
	payload: [dynamic]u8
	defer delete(payload)
	replication_put_u32(&payload, count)
	append(&payload, ..bytes[:])
	_ = replication_send(service, service.remote, 4, payload[:], false)
	service.acks_sent += 1
	if force {service.ack_full_elapsed = 0}
}

Replication_Step :: proc(service: ^ReplicatorService, L: ^vm.State, delta_time: f32) {
	if service == nil {return}
	replication_p2p_signaling_server_step(service)
	if service.host == nil {return}
	tracy.ZoneN("Replication Step")
	remote_invoke_timeouts(service, L)
	events_processed := 0
	for events_processed < REPLICATION_MAX_EVENTS_PER_STEP {
		event, has_event := transport_host_service(service.host)
		if !has_event {break}
		events_processed += 1
		switch event.type {
		case .CONNECT:
			if service.mode == .Server {
				live_peers := 0
				for item in service.peers {
					if item.peer != nil && !item.detached {live_peers += 1}
				}
				if live_peers >= service.max_players {
					transport_peer_disconnect_now(event.peer)
				} else {
					append(
						&service.peers,
						Replication_Peer {
							peer = event.peer,
							accepted_at_ms = transport_time_get(),
							known = make(map[u32]u64),
							initialized = make(map[u32]bool),
							part_states = make(map[u32]Replication_Part_Send_State),
							property_hashes = make(map[u32]u32),
							extra_hashes = make(map[u32]u32),
							acked_state = make(map[u32]u32),
							acked_property = make(map[u32]u32),
							acked_extra = make(map[u32]u32),
							deformable = make(map[u32]u64),
							cloth_states = make(map[u32]Replication_Cloth_Send_State),
							attachment_generations = make(map[u32]u64),
						},
					)
				}
			} else if event.peer == service.remote {
				service.handshake_elapsed = 0
				replication_send_hello(service)
				fmt.println("Network transport connected; negotiating the protocol handshake")
			}
		case .DISCONNECT:
			if service.mode == .Server {
				for &item, index in service.peers {
					if item.peer == event.peer {
						if !replication_server_detach(service, &item) {
							replication_end_peer(service, L, index, false)
						}
						break
					}
				}
				service.connected = false
				for item in service.peers {
					if item.handshake_complete && !item.detached {service.connected = true; break}
				}
				fmt.println("Network server lost a client")
			} else if event.peer == service.remote {
				was_session := service.handshake_complete
				fmt.eprintln(
					service.connected ? "Network client disconnected from the server" : "Network client could not connect to the server",
				)
				service.connected = false
				service.handshake_complete = false
				service.remote = nil
				service.remote_allow_client_ownership_requests = false
				if was_session && !service.reconnecting {
					if replication_client_can_resume(service) {
						replication_client_begin_reconnect(service, L)
					} else {
						replication_client_session_over(service, L, .Connection_Lost, "")
					}
				}
			}
		case .RECEIVE:
			service.packets_received += 1
			service.bytes_received += u64(len(event.data))
			if len(event.data) <= 1048581 {
				replication_receive(service, L, event.peer, event.data)
			} else {service.malformed_packets += 1}
			transport_event_dispose(&event)
		case .NONE:
		}
	}
	replication_server_expire_sessions(service, L)
	replication_reconnect_step(service, L, delta_time)
	replication_update_connection_quality(service)
	replication_p2p_step(service)
	if service.mode == .Server {
		now_ms := transport_time_get()
		for &connection in service.peers {
			if connection.detached || connection.peer == nil {continue}
			if !connection.handshake_complete &&
			   transmute(i32)(now_ms - connection.accepted_at_ms) >=
				   REPLICATION_HANDSHAKE_TIMEOUT_MS {
				transport_peer_disconnect_now(connection.peer)
			}
		}
	}
	if service.mode == .Client &&
	   !service.connected &&
	   service.remote != nil &&
	   transport_peer_disconnected(service.remote) {
		fmt.eprintln("Network client could not connect to the server")
		service.remote = nil
		service.remote_allow_client_ownership_requests = false
	}
	service.clock += delta_time
	service.elapsed += delta_time
	if service.mode == .Server && service.elapsed >= 1 / service.snapshot_rate {


		service.elapsed -= 1 / service.snapshot_rate
		if service.elapsed >= 1 / service.snapshot_rate {service.elapsed = 0}
		replication_sync(service)
	} else if service.mode == .Client &&
	   !service.connected &&
	   service.remote != nil &&
	   service.elapsed >= 10 {
		if service.handshake_elapsed > 0 {


			fmt.eprintf(
				"[Replication] connected to %s but the handshake never completed; the server may be an incompatible build or may require a join token\n",
				service.p2p_identity if service.connect_kind == .P2p else service.join_address,
			)
		} else {
			fmt.eprintln("Network client connection timed out")
		}
		transport_peer_reset(service.remote)
		service.remote = nil
		service.remote_allow_client_ownership_requests = false
		service.elapsed = 0
		service.handshake_elapsed = 0
	} else if service.mode == .Client && service.connected && service.elapsed >= 1.0 / 30.0 {


		service.elapsed -= 1.0 / 30.0
		if service.elapsed >= 1.0 / 30.0 {service.elapsed = 0}
		service.tick += 1
		_ = character_send_input(service)
		players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
		if players != nil && players.local_player != nil {
			for entity in service.entity_list {
				if entity.owner_id ==
				   players.local_player.user_id {_ = replication_send_owned_state(service, entity)}
			}
		}
	}
	if service.mode == .Client {
		service.ack_elapsed += delta_time
		service.ack_full_elapsed += delta_time
		if service.ack_elapsed >= 1.0 / 10.0 {
			service.ack_elapsed = 0
			replication_send_acks(service)
		}
		if !service.handshake_complete {


			service.handshake_elapsed += delta_time
		} else {
			service.time_sync_elapsed += delta_time
			if service.time_sync_elapsed >= Replication_Time_Sync_Interval {
				service.time_sync_elapsed = 0
				replication_send_time_sync(service)
			}
		}
	}
	replication_character_pose_step(service, delta_time)
	replication_render_interpolated(service, delta_time)
	replication_attach_overdue(service, L)
	transport_host_flush(service.host)
}
