#+build !js
package services

import kineffi "../bindings"
import "core:encoding/base64"
import "core:fmt"
import "core:net"
import "core:strings"

WS_HANDSHAKE_MAGIC :: "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
WS_MAX_MESSAGE :: 1024 * 1024 + 5
WS_MAX_SEND_QUEUE :: 8 * 1024 * 1024
WS_MAX_HANDSHAKE :: 16 * 1024
WS_MAX_CONNECTIONS :: 32
WS_MAX_READ_CHUNKS_PER_PUMP :: 32
WS_HANDSHAKE_TIMEOUT_MS :: 5000
WS_MAX_FRAME_BUFFER :: WS_MAX_MESSAGE + 14
WS_OP_CONTINUATION :: 0x0
WS_OP_TEXT :: 0x1
WS_OP_BINARY :: 0x2
WS_OP_CLOSE :: 0x8
WS_OP_PING :: 0x9
WS_OP_PONG :: 0xA

replication_ws_listen :: proc(host: ^Replication_Transport_Host, address: string, port: u16) {
	endpoint := net.Endpoint {
		address = net.IP4_Any,
		port    = int(port),
	}
	if address != "" && address != "0.0.0.0" {
		if resolved, err := net.resolve_ip4(address); err == nil {
			endpoint.address = resolved.address
		} else {
			fmt.eprintf("[WebSocket] could not resolve bind address %s\n", address)
			return
		}
	}
	socket, err := net.listen_tcp(endpoint)
	if err != nil {
		fmt.eprintf("[WebSocket] could not listen on tcp %d: %v\n", port, err)
		return
	}
	net.set_blocking(socket, false)
	host.ws_listener = new(net.TCP_Socket)
	host.ws_listener^ = socket
	fmt.printf("[WebSocket] listening on tcp %d\n", port)
}


replication_ws_pump :: proc(host: ^Replication_Transport_Host) {
	replication_ws_reap(host)
	if host.ws_listener != nil {
		for {
			client, _, err := net.accept_tcp(host.ws_listener^)
			if err != nil {
				if err != .Would_Block {
					fmt.eprintf("[WebSocket] accept failed: %v\n", err)
				}
				break
			}
			if len(host.ws_connections) >= WS_MAX_CONNECTIONS {
				net.close(client)
				continue
			}
			net.set_blocking(client, false)
			conn := new(Replication_Ws_Connection)
			conn.host = host
			conn.connected_at_ms = transport_time_get()
			conn.socket = client
			if host.tls_context != nil {
				conn.tls = kineffi.Kine_Tls_SessionCreate(host.tls_context, nil)
				if conn.tls == nil {
					net.close(client)
					free(conn)
					continue
				}
			}
			peer := new(Replication_Transport_Peer)
			peer.kind = .WebSocket
			peer.ws = conn
			conn.peer = peer
			append(&host.ws_connections, conn)
		}
	}
	now_ms := transport_time_get()
	for conn in host.ws_connections {
		if conn.closing {continue}
		if !conn.handshake_done &&
		   transmute(i32)(now_ms - conn.connected_at_ms) >= WS_HANDSHAKE_TIMEOUT_MS {
			replication_ws_begin_close(host, conn)
			continue
		}
		replication_ws_read(host, conn)
		if conn.handshake_done && !conn.closing {replication_ws_ping(conn, now_ms)}
	}
}

WS_PING_INTERVAL_MS :: 1000

replication_ws_ping :: proc(conn: ^Replication_Ws_Connection, now_ms: u32) {
	if conn.ping_pending && transmute(i32)(now_ms - conn.ping_sent_ms) < 10_000 {return}
	if !conn.ping_pending &&
	   conn.ping_sent_ms != 0 &&
	   transmute(i32)(now_ms - conn.ping_sent_ms) < WS_PING_INTERVAL_MS {return}
	payload: [4]u8
	for i in 0 ..< 4 {payload[i] = u8(now_ms >> u32(i * 8))}
	replication_ws_enqueue(conn, WS_OP_PING, payload[:])
	conn.ping_sent_ms = now_ms
	conn.ping_pending = true
}

replication_ws_receive_pong :: proc(conn: ^Replication_Ws_Connection, payload: []u8) {
	if !conn.ping_pending || len(payload) != 4 {return}
	stamp := u32(payload[0]) | u32(payload[1]) << 8 | u32(payload[2]) << 16 | u32(payload[3]) << 24
	if stamp != conn.ping_sent_ms {return}
	conn.ping_pending = false
	sample := f32(transport_time_get() - stamp)
	if !conn.rtt_measured {
		conn.rtt_ms = sample
		conn.rtt_measured = true
	} else {
		conn.rtt_ms += (sample - conn.rtt_ms) * 0.25
	}
}

replication_ws_pump_rtc :: proc(host: ^Replication_Transport_Host) {
	for conn in host.ws_connections {
		if conn.closing || conn.rtc == nil {continue}
		for {
			size := kineffi.Kine_Rtc_MessageSize(conn.rtc)
			if size <= 0 || size > i32(WS_MAX_MESSAGE) {break}
			data := make([]u8, int(size))
			got := kineffi.Kine_Rtc_Receive(conn.rtc, raw_data(data), size)
			if got != size {
				delete(data)
				break
			}
			append(
				&host.pending,
				Replication_Transport_Event {
					type = .RECEIVE,
					peer = conn.peer,
					channel = Replication_Transport_Channel_Unreliable,
					data = data,
				},
			)
		}
	}
}


replication_ws_reap :: proc(host: ^Replication_Transport_Host) {
	for index := len(host.ws_connections) - 1; index >= 0; index -= 1 {
		conn := host.ws_connections[index]
		if !conn.closing || !conn.disconnect_fired {continue}
		replication_ws_flush_connection(conn)
		drained := len(conn.write_buffer) == 0 && len(conn.tls_out) == 0
		if !drained && transmute(i32)(transport_time_get() - conn.closing_at_ms) < 2000 {continue}
		replication_ws_free_connection(conn)
		ordered_remove(&host.ws_connections, index)
	}
}

replication_ws_free_connection :: proc(conn: ^Replication_Ws_Connection) {
	net.close(conn.socket)
	if conn.tls != nil {kineffi.Kine_Tls_SessionDestroy(conn.tls)}
	if conn.rtc != nil {kineffi.Kine_Rtc_Destroy(conn.rtc)}
	free(conn.peer)
	delete(conn.read_buffer)
	delete(conn.write_buffer)
	delete(conn.tls_out)
	delete(conn.fragment)
	free(conn)
}

replication_ws_accept_bytes :: proc(
	host: ^Replication_Transport_Host,
	conn: ^Replication_Ws_Connection,
	bytes: []u8,
) -> bool {
	limit := WS_MAX_FRAME_BUFFER if conn.handshake_done else WS_MAX_HANDSHAKE
	if conn.tls == nil {
		if len(bytes) > limit - len(conn.read_buffer) {return false}
		append(&conn.read_buffer, ..bytes)
		return true
	}
	if kineffi.Kine_Tls_Feed(conn.tls, raw_data(bytes), i32(len(bytes))) != i32(len(bytes)) {
		return false
	}
	if kineffi.Kine_Tls_Drive(conn.tls) < 0 {return false}
	plain: [16384]u8
	for {
		count := kineffi.Kine_Tls_Read(conn.tls, raw_data(plain[:]), i32(len(plain)))
		if count < 0 {return false}
		if count == 0 {break}
		if int(count) > limit - len(conn.read_buffer) {return false}
		append(&conn.read_buffer, ..plain[:count])
	}
	replication_ws_flush_connection(conn)
	return true
}

replication_ws_read :: proc(host: ^Replication_Transport_Host, conn: ^Replication_Ws_Connection) {
	buffer: [8192]u8
	chunks := 0
	for chunks < WS_MAX_READ_CHUNKS_PER_PUMP {
		chunks += 1
		count, err := net.recv_tcp(conn.socket, buffer[:])
		if count > 0 {
			if !replication_ws_accept_bytes(host, conn, buffer[:count]) {
				replication_ws_begin_close(host, conn)
				return
			}
			if !conn.handshake_done {replication_ws_try_handshake(host, conn)}
			if conn.closing {return}
			if conn.handshake_done {replication_ws_process_frames(host, conn)}
			if conn.closing {return}
		}
		if err != nil {
			if err == .Would_Block {return}
			replication_ws_begin_close(host, conn)
			return
		}
		if count == 0 {
			replication_ws_begin_close(host, conn)
			return
		}
		if count < len(buffer) {break}
	}
}

replication_ws_try_handshake :: proc(
	host: ^Replication_Transport_Host,
	conn: ^Replication_Ws_Connection,
) {
	text := string(conn.read_buffer[:])
	header_end := strings.index(text, "\r\n\r\n")
	if header_end < 0 {
		if len(conn.read_buffer) > WS_MAX_HANDSHAKE {
			fmt.eprintln("[WebSocket] closing a connection whose handshake never completed")
			replication_ws_begin_close(host, conn)
		}
		return
	}
	if header_end + 4 > WS_MAX_HANDSHAKE ||
	   !strings.has_prefix(text, "GET ") ||
	   !strings.equal_fold(replication_ws_header_value(text, "upgrade"), "websocket") ||
	   replication_ws_header_value(text, "sec-websocket-version") != "13" {
		replication_ws_begin_close(host, conn)
		return
	}
	key := replication_ws_header_value(text, "sec-websocket-key")
	if key == "" {
		fmt.eprintln("[WebSocket] closing a connection with no Sec-WebSocket-Key")
		replication_ws_begin_close(host, conn)
		return
	}
	accept_input := strings.concatenate({key, WS_HANDSHAKE_MAGIC})
	digest := ws_sha1(transmute([]u8)accept_input)
	encoded := base64.encode(digest[:])
	response := strings.concatenate(
		{
			"HTTP/1.1 101 Switching Protocols\r\n",
			"Upgrade: websocket\r\n",
			"Connection: Upgrade\r\n",
			"Sec-WebSocket-Accept: ",
			encoded,
			"\r\n\r\n",
		},
	)
	append(&conn.write_buffer, ..transmute([]u8)response)
	delete(accept_input)
	delete(encoded)
	delete(response)

	remaining := conn.read_buffer[header_end + 4:]
	tail := make([]u8, len(remaining))
	copy(tail, remaining)
	clear(&conn.read_buffer)
	append(&conn.read_buffer, ..tail)
	delete(tail)
	conn.handshake_done = true
	append(
		&host.pending,
		Replication_Transport_Event {
			type = .CONNECT,
			peer = conn.peer,
			channel = Replication_Transport_Channel_Reliable,
		},
	)


}

replication_ws_header_value :: proc(headers: string, lower_name: string) -> string {
	text := headers
	for line in strings.split_lines_iterator(&text) {
		colon := strings.index_byte(line, ':')
		if colon < 0 {continue}
		name := strings.trim_space(line[:colon])
		if !strings.equal_fold(name, lower_name) {continue}
		return strings.trim_space(line[colon + 1:])
	}
	return ""
}

replication_ws_begin_close :: proc(
	host: ^Replication_Transport_Host,
	conn: ^Replication_Ws_Connection,
) {
	if conn.closing {return}
	conn.closing = true
	conn.closing_at_ms = transport_time_get()
	replication_ws_enqueue(conn, WS_OP_CLOSE, nil)
	replication_ws_flush_connection(conn)
	if !conn.disconnect_fired {
		conn.disconnect_fired = true
		append(
			&host.pending,
			Replication_Transport_Event {
				type = .DISCONNECT,
				peer = conn.peer,
				channel = Replication_Transport_Channel_Reliable,
			},
		)
	}
}

Ws_Frame_Status :: enum {
	Full,
	Need_More,
	Error,
}


replication_ws_process_frames :: proc(
	host: ^Replication_Transport_Host,
	conn: ^Replication_Ws_Connection,
) {
	for {
		opcode, fin, payload, total, status := replication_ws_parse_frame(conn.read_buffer[:])
		switch status {
		case .Need_More:
			return
		case .Error:
			fmt.eprintln("[WebSocket] closing a connection that sent a malformed frame")
			replication_ws_begin_close(host, conn)
			return
		case .Full:
		}

		switch opcode {
		case WS_OP_CLOSE:
			replication_ws_consume(conn, total)
			replication_ws_begin_close(host, conn)
			return
		case WS_OP_PING:
			if len(payload) + 14 > WS_MAX_SEND_QUEUE - len(conn.write_buffer) {
				replication_ws_begin_close(host, conn)
				return
			}
			replication_ws_enqueue(conn, WS_OP_PONG, payload)
		case WS_OP_PONG:
			replication_ws_receive_pong(conn, payload)
		case WS_OP_BINARY:
			if conn.fragment_opcode != 0 {
				replication_ws_begin_close(host, conn)
				return
			}
			if fin {
				replication_ws_deliver(host, conn, payload)
			} else {
				conn.fragment_opcode = WS_OP_BINARY
				append(&conn.fragment, ..payload)
			}
		case WS_OP_CONTINUATION:
			if conn.fragment_opcode != WS_OP_BINARY ||
			   !replication_ws_fragment_fits(len(conn.fragment), len(payload)) {
				replication_ws_begin_close(host, conn)
				return
			}
			append(&conn.fragment, ..payload)
			if fin {
				replication_ws_deliver(host, conn, conn.fragment[:])
				clear(&conn.fragment)
				conn.fragment_opcode = 0
			}
		case WS_OP_TEXT:
			replication_ws_begin_close(host, conn)
			return
		case:
			replication_ws_consume(conn, total)
			fmt.eprintln("[WebSocket] closing a connection that sent an unknown opcode")
			replication_ws_begin_close(host, conn)
			return
		}
		replication_ws_consume(conn, total)
	}
}

replication_ws_fragment_fits :: proc(current, added: int) -> bool {
	return(
		current >= 0 &&
		added >= 0 &&
		current <= WS_MAX_MESSAGE &&
		added <= WS_MAX_MESSAGE - current \
	)
}

replication_ws_consume :: proc(conn: ^Replication_Ws_Connection, total: int) {
	remaining := len(conn.read_buffer) - total
	copy(conn.read_buffer[:], conn.read_buffer[total:])
	resize(&conn.read_buffer, remaining)
}

replication_ws_deliver :: proc(
	host: ^Replication_Transport_Host,
	conn: ^Replication_Ws_Connection,
	data: []u8,
) {
	clone := make([]u8, len(data))
	copy(clone, data)
	append(
		&host.pending,
		Replication_Transport_Event {
			type = .RECEIVE,
			peer = conn.peer,
			channel = Replication_Transport_Channel_Reliable,
			data = clone,
		},
	)
}

replication_ws_parse_frame :: proc(
	data: []u8,
) -> (
	opcode: u8,
	fin: bool,
	payload: []u8,
	total: int,
	status: Ws_Frame_Status,
) {
	if len(data) < 2 {return 0, false, nil, 0, .Need_More}
	b0 := data[0]
	b1 := data[1]
	fin = (b0 & 0x80) != 0
	opcode = b0 & 0x0F
	masked := (b1 & 0x80) != 0
	if !masked || (b0 & 0x70) != 0 {return 0, false, nil, 0, .Error}
	length := u64(b1 & 0x7F)
	offset := 2

	switch length {
	case 126:
		if len(data) < offset + 2 {return 0, false, nil, 0, .Need_More}
		length = u64(data[offset]) << 8 | u64(data[offset + 1])
		offset += 2
	case 127:
		if len(data) < offset + 8 {return 0, false, nil, 0, .Need_More}
		length = 0
		for i in 0 ..< 8 {length = (length << 8) | u64(data[offset + i])}
		offset += 8
	}
	if length > WS_MAX_MESSAGE || (opcode & 0x08) != 0 && (!fin || length > 125) {
		return 0, false, nil, 0, .Error
	}

	mask: [4]u8
	if masked {
		if len(data) < offset + 4 {return 0, false, nil, 0, .Need_More}
		copy(mask[:], data[offset:offset + 4])
		offset += 4
	}
	if u64(len(data) - offset) < length {return 0, false, nil, 0, .Need_More}

	payload = data[offset:offset + int(length)]
	if masked {
		for i in 0 ..< len(payload) {payload[i] ~= mask[i % 4]}
	}
	total = offset + int(length)
	return opcode, fin, payload, total, .Full
}


replication_ws_enqueue :: proc(conn: ^Replication_Ws_Connection, opcode: u8, payload: []u8) {
	append(&conn.write_buffer, 0x80 | opcode)
	length := len(payload)
	switch {
	case length < 126:
		append(&conn.write_buffer, u8(length))
	case length <= 0xFFFF:
		append(&conn.write_buffer, 126, u8(length >> 8), u8(length))
	case:
		append(&conn.write_buffer, 127)
		for i := 7; i >= 0; i -= 1 {
			append(&conn.write_buffer, u8(u64(length) >> (8 * u32(i))))
		}
	}
	append(&conn.write_buffer, ..payload)
}

replication_ws_send :: proc(peer: ^Replication_Transport_Peer, data: []u8) -> bool {
	if peer == nil ||
	   peer.ws == nil ||
	   peer.ws.closing ||
	   len(data) > WS_MAX_MESSAGE ||
	   len(data) + 14 >
		   WS_MAX_SEND_QUEUE - len(peer.ws.write_buffer) - len(peer.ws.tls_out) {return false}
	replication_ws_enqueue(peer.ws, WS_OP_BINARY, data)
	return true
}

replication_ws_close :: proc(peer: ^Replication_Transport_Peer) {
	if peer == nil || peer.ws == nil || peer.ws.host == nil {return}
	replication_ws_begin_close(peer.ws.host, peer.ws)
}

replication_ws_flush :: proc(host: ^Replication_Transport_Host) {
	if host == nil {return}
	for conn in host.ws_connections {
		replication_ws_flush_connection(conn)
	}
}

replication_ws_send_raw :: proc(conn: ^Replication_Ws_Connection, buffer: ^[dynamic]u8) {
	if len(buffer^) == 0 {return}
	sent := 0
	for sent < len(buffer^) {
		count, err := net.send_tcp(conn.socket, buffer^[sent:])
		if count > 0 {sent += count}
		if err != nil || count == 0 {break}
	}
	if sent > 0 {
		remaining := len(buffer^) - sent
		copy(buffer^[:], buffer^[sent:])
		resize(buffer, remaining)
	}
}

replication_ws_flush_connection :: proc(conn: ^Replication_Ws_Connection) {
	if conn.tls == nil {
		replication_ws_send_raw(conn, &conn.write_buffer)
		return
	}
	if kineffi.Kine_Tls_Drive(conn.tls) == 1 && len(conn.write_buffer) > 0 {
		written := 0
		for written < len(conn.write_buffer) {
			count := kineffi.Kine_Tls_Write(
				conn.tls,
				raw_data(conn.write_buffer[written:]),
				i32(min(len(conn.write_buffer) - written, 16384)),
			)
			if count <= 0 {break}
			written += int(count)
		}
		if written > 0 {
			remaining := len(conn.write_buffer) - written
			copy(conn.write_buffer[:], conn.write_buffer[written:])
			resize(&conn.write_buffer, remaining)
		}
	}
	cipher: [16384]u8
	for len(conn.tls_out) < WS_MAX_SEND_QUEUE {
		count := kineffi.Kine_Tls_TakeOutput(conn.tls, raw_data(cipher[:]), i32(len(cipher)))
		if count <= 0 {break}
		append(&conn.tls_out, ..cipher[:count])
	}
	replication_ws_send_raw(conn, &conn.tls_out)
}

replication_ws_shutdown :: proc(host: ^Replication_Transport_Host) {
	if host == nil {return}
	if host.ws_listener != nil {
		net.close(host.ws_listener^)
		free(host.ws_listener)
		host.ws_listener = nil
	}
	for conn in host.ws_connections {
		replication_ws_flush_connection(conn)
		replication_ws_free_connection(conn)
	}
	delete(host.ws_connections)
	host.ws_connections = nil
}
