#+build !js
package services

import kineffi "../bindings"
import "core:fmt"
import "core:net"
import "core:os"
import "core:strings"

P2P_SIGNAL_LINE_MAX :: 64 * 1024 * 2 + 512
P2P_SIGNAL_QUEUE_MAX :: 1024 * 1024
P2P_SIGNAL_MAX_CLIENTS :: 1024

P2P_Signaling_Client :: struct {
	socket:      net.TCP_Socket,
	connected:   bool,
	identity:    string,
	address:     string,
	port:        u16,
	inbuf:       [dynamic]u8,
	outbuf:      [dynamic]u8,
	retry_at_ms: u32,
}

P2P_Signaling_Peer :: struct {
	socket:          net.TCP_Socket,
	identity:        string,
	inbuf:           [dynamic]u8,
	outbuf:          [dynamic]u8,
	closed:          bool,
	connected_at_ms: u32,
}

P2P_Signaling_Server :: struct {
	listener: net.TCP_Socket,
	port:     u16,
	clients:  [dynamic]^P2P_Signaling_Peer,
}

Replication_Transport_Status :: struct {
	transport:          string,
	ping_ms:            f32,
	quality_local:      f32,
	quality_remote:     f32,
	out_bytes:          f32,
	in_bytes:           f32,
	out_packets:        f32,
	in_packets:         f32,
	send_rate:          i32,
	pending_reliable:   i32,
	pending_unreliable: i32,
	unacked_reliable:   i32,
	queue_time:         f32,
	relayed:            bool,
	webrtc:             bool,
	encrypted:          bool,
}

replication_apply_env_join_token :: proc(service: ^ReplicatorService) {
	if len(service.join_token) == 0 {
		if env_token := os.get_env("KINEMIUM_JOIN_TOKEN", context.temp_allocator);
		   env_token != "" {
			replication_set_owned_string(&service.join_token, env_token)
		}
	}
}

transport_peer_status :: proc(
	peer: ^Replication_Transport_Peer,
) -> (
	Replication_Transport_Status,
	bool,
) {
	if peer == nil {return {}, false}
	switch peer.kind {
	case .SteamNetworkingSockets:
		raw: kineffi.KineGnsStatus
		if peer.gns_host == nil ||
		   peer.gns_peer == 0 ||
		   !kineffi.Kine_Gns_GetStatus(peer.gns_host, peer.gns_peer, &raw) {return {}, false}
		status := Replication_Transport_Status {
			transport          = "P2P" if peer.p2p else "SteamNetworkingSockets",
			ping_ms            = f32(max(raw.ping_ms, 0)),
			quality_local      = raw.quality_local,
			quality_remote     = raw.quality_remote,
			out_bytes          = raw.out_bytes_per_second,
			in_bytes           = raw.in_bytes_per_second,
			out_packets        = raw.out_packets_per_second,
			in_packets         = raw.in_packets_per_second,
			send_rate          = raw.send_rate_bytes_per_second,
			pending_reliable   = raw.pending_reliable,
			pending_unreliable = raw.pending_unreliable,
			unacked_reliable   = raw.unacked_reliable,
			queue_time         = f32(raw.queue_time_usec) / 1_000_000,
			relayed            = (raw.flags & kineffi.KINE_GNS_FLAG_RELAYED) != 0,
			encrypted          = true,
		}
		return status, raw.ping_ms >= 0
	case .WebSocket:
		conn := peer.ws
		if conn == nil || !conn.rtt_measured {return {}, false}
		return Replication_Transport_Status {
				transport = "WebSocketTls" if conn.tls != nil else "WebSocket",
				ping_ms = conn.rtt_ms,
				quality_local = 1,
				quality_remote = 1,
				pending_reliable = i32(len(conn.write_buffer) + len(conn.tls_out)),
				webrtc = conn.rtc != nil && kineffi.Kine_Rtc_State(conn.rtc) == 1,
				encrypted = conn.tls != nil,
			},
			true
	}
	return {}, false
}

transport_host_configure_tls :: proc(
	host: ^Replication_Transport_Host,
	certificate, private_key: string,
) -> bool {
	if host == nil {return false}
	if len(certificate) == 0 && len(private_key) == 0 {return true}
	if len(certificate) == 0 || len(private_key) == 0 {return false}
	if !kineffi.Kine_Tls_Available() {
		fmt.eprintln("[WebSocket] TLS needs OpenSSL, which could not be loaded")
		return false
	}
	cert := strings.clone_to_cstring(certificate, context.temp_allocator)
	key := strings.clone_to_cstring(private_key, context.temp_allocator)
	host.tls_context = kineffi.Kine_Tls_ServerContext(cert, key)
	if host.tls_context == nil {return false}
	fmt.println("[WebSocket] serving wss:// with the configured certificate")
	return true
}

transport_host_set_ice_servers :: proc(host: ^Replication_Transport_Host, servers: string) {
	if host == nil {return}
	if len(host.ice_servers) > 0 {delete(host.ice_servers)}
	host.ice_servers = strings.clone(servers) if len(servers) > 0 else ""
}

transport_peer_accept_webrtc_offer :: proc(
	host: ^Replication_Transport_Host,
	peer: ^Replication_Transport_Peer,
	sdp: string,
) -> bool {
	if host == nil || peer == nil || peer.kind != .WebSocket || peer.ws == nil {return false}
	if !kineffi.Kine_Rtc_Available() {return false}
	conn := peer.ws
	if conn.rtc != nil {
		kineffi.Kine_Rtc_Destroy(conn.rtc)
		conn.rtc = nil
	}
	servers := strings.clone_to_cstring(host.ice_servers, context.temp_allocator)
	conn.rtc = kineffi.Kine_Rtc_Create(servers, false)
	if conn.rtc == nil {return false}
	conn.rtc_answer_sent = false
	text := strings.clone_to_cstring(sdp, context.temp_allocator)
	if kineffi.Kine_Rtc_SetRemote(conn.rtc, text, "offer") != 1 {
		kineffi.Kine_Rtc_Destroy(conn.rtc)
		conn.rtc = nil
		return false
	}
	return true
}

transport_peer_take_webrtc_answer :: proc(peer: ^Replication_Transport_Peer) -> (string, bool) {
	if peer == nil || peer.kind != .WebSocket || peer.ws == nil {return "", false}
	conn := peer.ws
	if conn.rtc == nil || conn.rtc_answer_sent {return "", false}
	size := kineffi.Kine_Rtc_LocalDescription(conn.rtc, nil, 0)
	if size <= 0 {return "", false}
	capacity := size + 1
	buffer := make([]u8, int(capacity), context.temp_allocator)
	written := kineffi.Kine_Rtc_LocalDescription(conn.rtc, raw_data(buffer), capacity)
	if written <= 0 {return "", false}
	conn.rtc_answer_sent = true
	return string(buffer[:written]), true
}

replication_webrtc_client_begin :: proc(service: ^ReplicatorService) {}

replication_webrtc_client_step :: proc(service: ^ReplicatorService) {}

replication_webrtc_client_answer :: proc(service: ^ReplicatorService, sdp: string) {}

replication_p2p_render_identity :: proc(name: string, allocator := context.allocator) -> string {
	if strings.contains(name, ":") {return strings.clone(name, allocator)}
	return strings.concatenate({"str:", name}, allocator)
}

replication_p2p_valid_name :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > 30 {return false}
	for ch in transmute([]u8)name {
		ok :=
			(ch >= 'a' && ch <= 'z') ||
			(ch >= 'A' && ch <= 'Z') ||
			(ch >= '0' && ch <= '9') ||
			ch == '-' ||
			ch == '_' ||
			ch == '.'
		if !ok {return false}
	}
	return true
}

replication_p2p_configure :: proc(service: ^ReplicatorService) -> bool {
	stun: [dynamic]string
	turn: [dynamic]string
	users: [dynamic]string
	passwords: [dynamic]string
	defer delete(stun)
	defer delete(turn)
	defer delete(users)
	defer delete(passwords)
	for entry in strings.split(service.ice_servers, ",", context.temp_allocator) {
		item := strings.trim_space(entry)
		if strings.has_prefix(item, "stun:") {
			append(&stun, item[5:])
		} else if strings.has_prefix(item, "turn:") {
			rest := item[5:]
			user, password := "", ""
			if at := strings.last_index_byte(rest, '@'); at >= 0 {
				credentials := rest[:at]
				rest = rest[at + 1:]
				if colon := strings.index_byte(credentials, ':'); colon >= 0 {
					user, password = credentials[:colon], credentials[colon + 1:]
				} else {
					user = credentials
				}
			}
			append(&turn, strings.concatenate({"turn:", rest}, context.temp_allocator))
			append(&users, user)
			append(&passwords, password)
		}
	}
	join :: proc(items: []string) -> cstring {
		return strings.clone_to_cstring(
			strings.join(items, ",", context.temp_allocator),
			context.temp_allocator,
		)
	}
	return kineffi.Kine_Gns_SetP2PConfig(
		join(stun[:]),
		join(turn[:]),
		join(users[:]),
		join(passwords[:]),
	)
}

replication_p2p_signaling_open :: proc(
	address: string,
	port: u16,
	identity: string,
) -> ^P2P_Signaling_Client {
	client := new(P2P_Signaling_Client)
	client.address = strings.clone(address)
	client.port = port
	client.identity = strings.clone(identity)
	replication_p2p_signaling_dial(client)
	return client
}

replication_p2p_signaling_dial :: proc(client: ^P2P_Signaling_Client) {
	if client.connected {return}
	host := client.address
	if host == "" || host == "localhost" {host = "127.0.0.1"}
	endpoint: net.Endpoint
	if address := net.parse_address(host); address != nil {
		endpoint = {address, int(client.port)}
	} else if resolved, err := net.resolve_ip4(host); err == nil {
		endpoint = {resolved.address, int(client.port)}
	} else {
		client.retry_at_ms = transport_time_get() + 2000
		return
	}
	socket, err := net.dial_tcp_from_endpoint(endpoint)
	if err != nil {
		client.retry_at_ms = transport_time_get() + 2000
		return
	}
	net.set_blocking(socket, false)
	client.socket = socket
	client.connected = true
	clear(&client.inbuf)
	pending := client.outbuf
	client.outbuf = make([dynamic]u8)
	append(&client.outbuf, ..transmute([]u8)client.identity)
	append(&client.outbuf, '\n')
	append(&client.outbuf, ..pending[:])
	delete(pending)
}

replication_p2p_signaling_close :: proc(client: ^P2P_Signaling_Client) {
	if client == nil {return}
	if client.connected {net.close(client.socket)}
	delete(client.address)
	delete(client.identity)
	delete(client.inbuf)
	delete(client.outbuf)
	free(client)
}

p2p_hex_digit :: proc(ch: u8) -> (u8, bool) {
	switch ch {
	case '0' ..= '9':
		return ch - '0', true
	case 'a' ..= 'f':
		return ch - 'a' + 10, true
	case 'A' ..= 'F':
		return ch - 'A' + 10, true
	}
	return 0, false
}

p2p_flush_socket :: proc(socket: net.TCP_Socket, buffer: ^[dynamic]u8) -> bool {
	sent := 0
	alive := true
	for sent < len(buffer^) {
		count, err := net.send_tcp(socket, buffer^[sent:])
		if count > 0 {sent += count}
		if err != nil {
			alive = err == .Would_Block
			break
		}
		if count == 0 {break}
	}
	if sent > 0 {
		remaining := len(buffer^) - sent
		copy(buffer^[:], buffer^[sent:])
		resize(buffer, remaining)
	}
	return alive
}

p2p_read_socket :: proc(socket: net.TCP_Socket, buffer: ^[dynamic]u8) -> bool {
	chunk: [8192]u8
	for {
		count, err := net.recv_tcp(socket, chunk[:])
		if count > 0 {
			if len(buffer^) + count > P2P_SIGNAL_QUEUE_MAX {return false}
			append(buffer, ..chunk[:count])
		}
		if err != nil {return err == .Would_Block}
		if count == 0 {return false}
	}
}

p2p_take_line :: proc(buffer: ^[dynamic]u8) -> (string, bool) {
	for ch, index in buffer^ {
		if ch != '\n' {continue}
		line := strings.clone(string(buffer^[:index]), context.temp_allocator)
		remaining := len(buffer^) - index - 1
		copy(buffer^[:], buffer^[index + 1:])
		resize(buffer, remaining)
		return strings.trim_right(line, "\r"), true
	}
	return "", false
}

replication_p2p_signaling_pump :: proc(client: ^P2P_Signaling_Client) {
	if client == nil {return}
	peer: [256]u8
	data := make([]u8, 64 * 1024, context.temp_allocator)
	for {
		size := kineffi.Kine_Gns_PollSignal(
			raw_data(peer[:]),
			i32(len(peer)),
			raw_data(data),
			i32(len(data)),
		)
		if size <= 0 {break}
		name := string(cstring(raw_data(peer[:])))
		if len(client.outbuf) + len(name) + int(size) * 2 + 2 > P2P_SIGNAL_QUEUE_MAX {continue}
		append(&client.outbuf, ..transmute([]u8)name)
		append(&client.outbuf, ' ')
		digits := "0123456789abcdef"
		for byte in data[:size] {append(&client.outbuf, digits[byte >> 4], digits[byte & 15])}
		append(&client.outbuf, '\n')
	}
	if !client.connected {
		if transmute(i32)(transport_time_get() - client.retry_at_ms) >= 0 {
			replication_p2p_signaling_dial(client)
		}
		if !client.connected {return}
	}
	alive :=
		p2p_flush_socket(client.socket, &client.outbuf) &&
		p2p_read_socket(client.socket, &client.inbuf)
	for {
		line, ok := p2p_take_line(&client.inbuf)
		if !ok {break}
		space := strings.index_byte(line, ' ')
		if space < 0 {continue}
		hex := line[space + 1:]
		if len(hex) % 2 != 0 || len(hex) / 2 > len(data) {continue}
		valid := true
		for index in 0 ..< len(hex) / 2 {
			high, a := p2p_hex_digit(hex[index * 2])
			low, b := p2p_hex_digit(hex[index * 2 + 1])
			if !a || !b {valid = false; break}
			data[index] = high << 4 | low
		}
		if valid && len(hex) > 0 {
			_ = kineffi.Kine_Gns_ReceiveSignal(raw_data(data), u32(len(hex) / 2))
		}
	}
	if !alive || len(client.inbuf) > P2P_SIGNAL_LINE_MAX {
		net.close(client.socket)
		client.connected = false
		clear(&client.inbuf)
		client.retry_at_ms = transport_time_get() + 1000
	}
}

replication_p2p_signaling_server_start :: proc(
	address: string,
	port: u16,
) -> ^P2P_Signaling_Server {
	endpoint := net.Endpoint {
		address = net.IP4_Any,
		port    = int(port),
	}
	if address != "" && address != "0.0.0.0" {
		resolved, err := net.resolve_ip4(address)
		if err != nil {return nil}
		endpoint.address = resolved.address
	}
	socket, err := net.listen_tcp(endpoint)
	if err != nil {
		fmt.eprintf("[P2P] could not listen for signaling on tcp %d: %v\n", port, err)
		return nil
	}
	net.set_blocking(socket, false)
	server := new(P2P_Signaling_Server)
	server.listener = socket
	server.port = port
	fmt.printf("[P2P] signaling server listening on tcp %d\n", port)
	return server
}

replication_p2p_signaling_server_stop :: proc(server: ^P2P_Signaling_Server) {
	if server == nil {return}
	net.close(server.listener)
	for client in server.clients {
		net.close(client.socket)
		delete(client.identity)
		delete(client.inbuf)
		delete(client.outbuf)
		free(client)
	}
	delete(server.clients)
	free(server)
}

replication_p2p_signaling_server_pump :: proc(server: ^P2P_Signaling_Server) {
	for {
		socket, _, err := net.accept_tcp(server.listener)
		if err != nil {break}
		if len(server.clients) >= P2P_SIGNAL_MAX_CLIENTS {
			net.close(socket)
			continue
		}
		net.set_blocking(socket, false)
		client := new(P2P_Signaling_Peer)
		client.socket = socket
		client.connected_at_ms = transport_time_get()
		append(&server.clients, client)
	}
	for client in server.clients {
		if client.closed {continue}
		if !p2p_read_socket(client.socket, &client.inbuf) {client.closed = true}
		for {
			line, ok := p2p_take_line(&client.inbuf)
			if !ok {break}
			if len(client.identity) == 0 {
				name := strings.trim_space(line)
				if !replication_p2p_valid_name(strings.trim_prefix(name, "str:")) {
					client.closed = true
					break
				}
				identity_taken := false
				for other in server.clients {
					if other != client && !other.closed && other.identity == name {
						identity_taken = true
						break
					}
				}
				if identity_taken {
					client.closed = true
					break
				}
				client.identity = strings.clone(name)
				continue
			}
			space := strings.index_byte(line, ' ')
			if space <= 0 {continue}
			destination := line[:space]
			for other in server.clients {
				if other.closed || other.identity != destination {continue}
				if len(other.outbuf) + len(line) + len(client.identity) + 2 >
				   P2P_SIGNAL_QUEUE_MAX {break}
				append(&other.outbuf, ..transmute([]u8)client.identity)
				append(&other.outbuf, ..transmute([]u8)line[space:])
				append(&other.outbuf, '\n')
				break
			}
		}
		if len(client.identity) == 0 &&
		   transmute(i32)(transport_time_get() - client.connected_at_ms) >= 10000 {
			client.closed = true
		}
		if len(client.inbuf) > P2P_SIGNAL_LINE_MAX {client.closed = true}
	}
	for index := len(server.clients) - 1; index >= 0; index -= 1 {
		client := server.clients[index]
		if !client.closed &&
		   !p2p_flush_socket(client.socket, &client.outbuf) {client.closed = true}
		if !client.closed {continue}
		net.close(client.socket)
		delete(client.identity)
		delete(client.inbuf)
		delete(client.outbuf)
		free(client)
		ordered_remove(&server.clients, index)
	}
}

replication_p2p_signaling_server_step :: proc(service: ^ReplicatorService) {
	if service.p2p_signaling_server != nil {
		replication_p2p_signaling_server_pump(service.p2p_signaling_server)
	}
}

replication_p2p_step :: proc(service: ^ReplicatorService) {
	if service.p2p_signaling != nil {replication_p2p_signaling_pump(service.p2p_signaling)}
	if service.mode != .Server {return}
	for &connection in service.peers {
		if connection.peer == nil {continue}
		sdp, ok := transport_peer_take_webrtc_answer(connection.peer)
		if !ok {continue}
		bytes: [dynamic]u8
		append(&bytes, 1)
		replication_put_string(&bytes, sdp)
		_ = replication_send(
			service,
			connection.peer,
			Replication_Kind_Webrtc_Signal,
			bytes[:],
			true,
		)
		delete(bytes)
	}
}

replication_p2p_stop :: proc(service: ^ReplicatorService) {
	if service.p2p_signaling != nil {
		replication_p2p_signaling_close(service.p2p_signaling)
		service.p2p_signaling = nil
	}
}

transport_host_create_server_p2p :: proc(max_peers: int) -> ^Replication_Transport_Host {
	host := new(Replication_Transport_Host)
	host.gns_host = kineffi.Kine_Gns_CreateServerP2P(0, i32(max_peers))
	host.gns_peer_index = make(map[u32]^Replication_Transport_Peer)
	host.p2p = true
	if host.gns_host == nil {
		delete(host.gns_peer_index)
		free(host)
		return nil
	}
	return host
}

replication_p2p_connect :: proc(service: ^ReplicatorService) -> ^Replication_Transport_Peer {
	host := service.host
	if host == nil || host.gns_host == nil || len(service.p2p_identity) == 0 {return nil}
	remote := replication_p2p_render_identity(service.p2p_identity, context.temp_allocator)
	name := strings.clone_to_cstring(remote, context.temp_allocator)
	handle := kineffi.Kine_Gns_ConnectP2P(host.gns_host, name, 0)
	if handle == 0 {return nil}
	host.p2p = true
	host.client_peer = {
		kind     = .SteamNetworkingSockets,
		p2p      = true,
		gns_host = host.gns_host,
		gns_peer = handle,
	}
	return &host.client_peer
}

replication_p2p_begin :: proc(
	service: ^ReplicatorService,
	mode: Replication_Mode,
	identity: string,
	signaling_address: string,
	signaling_port: u16,
) -> bool {
	replication_stop(service)
	if !transport_init() {return false}
	service.transport_initialized = true
	local := identity
	if mode == .Client {
		local = fmt.tprintf("kc-%s", replication_make_session_token()[:16])
	}
	rendered := replication_p2p_render_identity(local, context.temp_allocator)
	if !kineffi.Kine_Gns_SetIdentity(strings.clone_to_cstring(rendered, context.temp_allocator)) {
		fmt.eprintln("[P2P] could not set the local identity")
		replication_stop(service)
		return false
	}
	if !replication_p2p_configure(service) {
		fmt.eprintln("[P2P] could not configure ICE")
		replication_stop(service)
		return false
	}
	replication_set_owned_string(&service.p2p_identity, identity)
	replication_set_owned_string(&service.p2p_signaling_address, signaling_address)
	service.p2p_signaling_port = signaling_port
	service.p2p_signaling = replication_p2p_signaling_open(
		signaling_address,
		signaling_port,
		rendered,
	)
	service.connect_kind = .P2p
	service.session_ended = false
	service.disconnect_code = .None
	replication_set_owned_string(&service.disconnect_reason, "")
	if mode == .Server {
		service.host = transport_host_create_server_p2p(REPLICATION_MAX_PLAYERS_LIMIT)
	} else {
		service.host = transport_host_create_client()
	}
	if service.host == nil {
		replication_stop(service)
		return false
	}
	_ = transport_host_set_send_rate(service.host, replication_get_send_rate(service))
	if mode == .Client {
		service.remote = replication_p2p_connect(service)
		if service.remote == nil {
			replication_stop(service)
			return false
		}
	}
	service.mode = mode
	replication_publish_mode(service, mode)
	if mode == .Server {
		fmt.printf(
			"[P2P] hosting as %s via signaling %s:%d\n",
			identity,
			signaling_address,
			signaling_port,
		)
	} else {
		fmt.printf(
			"[P2P] joining %s as %s via signaling %s:%d\n",
			identity,
			local,
			signaling_address,
			signaling_port,
		)
	}
	return true
}
