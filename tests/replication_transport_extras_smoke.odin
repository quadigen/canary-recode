package main

import kineffi "../src/engine/bindings"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:c/libc"
import "core:fmt"
import "core:net"
import "core:os"
import "core:strings"
import "core:time"

Peer :: struct {
	env:       engine_runtime.Environment,
	script_vm: vm.VM,
}

run_script :: proc(p: ^Peer, source, name: string) {
	ok, err := vm.Run(&p.script_vm, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("replication transport extras smoke failed")
	}
}

rep :: proc(p: ^Peer) -> ^services.ReplicatorService {
	return cast(^services.ReplicatorService)services.Ensure_Service(&p.env.services, "ReplicatorService")
}

new_peer :: proc(p: ^Peer, mode: target.Mode) {
	p.script_vm = vm.New()
	engine_runtime.Environment_Init(&p.env, &p.script_vm, nil, mode)
}

free_peer :: proc(p: ^Peer) {
	vm.Close(&p.script_vm)
	engine_runtime.Environment_Destroy(&p.env)
}

Tls_Client :: struct {
	socket:   net.TCP_Socket,
	session:  kineffi.KineTlsSession,
	context_: kineffi.KineTlsContext,
	plain:    [dynamic]u8,
	server:   ^Peer,
}

tls_pump :: proc(client: ^Tls_Client) {
	services.Replication_Step(rep(client.server), client.server.script_vm.L, 1.0 / 60.0)
	buffer: [16384]u8
	for {
		got, err := net.recv_tcp(client.socket, buffer[:])
		if err != nil || got <= 0 {break}
		kineffi.Kine_Tls_Feed(client.session, raw_data(buffer[:]), i32(got))
	}
	kineffi.Kine_Tls_Drive(client.session)
	for {
		got := kineffi.Kine_Tls_Read(client.session, raw_data(buffer[:]), i32(len(buffer)))
		if got <= 0 {break}
		append(&client.plain, ..buffer[:got])
	}
	for kineffi.Kine_Tls_PendingOutput(client.session) > 0 {
		got := kineffi.Kine_Tls_TakeOutput(client.session, raw_data(buffer[:]), i32(len(buffer)))
		if got <= 0 {break}
		sent := 0
		for sent < int(got) {
			n, err := net.send_tcp(client.socket, buffer[sent:got])
			if err != nil && err != .Would_Block {break}
			sent += n
		}
	}
	time.sleep(time.Millisecond)
}

tls_write :: proc(client: ^Tls_Client, data: []u8) {
	assert(kineffi.Kine_Tls_Write(client.session, raw_data(data), i32(len(data))) == i32(len(data)))
	tls_pump(client)
}

ws_send :: proc(client: ^Tls_Client, payload: []u8, opcode: u8 = 0x2) {
	frame: [dynamic]u8
	defer delete(frame)
	append(&frame, 0x80 | opcode)
	if len(payload) < 126 {
		append(&frame, 0x80 | u8(len(payload)))
	} else {
		append(&frame, 0x80 | 126, u8(len(payload) >> 8), u8(len(payload)))
	}
	mask := [4]u8{0x11, 0x22, 0x33, 0x44}
	append(&frame, ..mask[:])
	for b, i in payload {append(&frame, b ~ mask[i % 4])}
	tls_write(client, frame[:])
}

ws_take :: proc(client: ^Tls_Client) -> ([]u8, bool) {
	for {
		data := client.plain[:]
		if len(data) < 2 || data[0] & 0x0F != 0x9 || len(data) < 2 + int(data[1] & 0x7F) {break}
		length := int(data[1] & 0x7F)
		ping := make([]u8, length)
		copy(ping, data[2:2 + length])
		remove_range(&client.plain, 0, 2 + length)
		ws_send(client, ping, 0xA)
		delete(ping)
	}
	data := client.plain[:]
	if len(data) < 2 {return nil, false}
	length := int(data[1] & 0x7F)
	offset := 2
	if length == 126 {
		if len(data) < 4 {return nil, false}
		length = int(data[2]) << 8 | int(data[3])
		offset = 4
	} else if length == 127 {
		if len(data) < 10 {return nil, false}
		length = 0
		for i in 2 ..< 10 {length = length << 8 | int(data[i])}
		offset = 10
	}
	if len(data) < offset + length {return nil, false}
	payload := make([]u8, length)
	copy(payload, data[offset:offset + length])
	remove_range(&client.plain, 0, offset + length)
	return payload, true
}

wait_frame :: proc(client: ^Tls_Client, kind: u8, label: string) -> []u8 {
	started := time.tick_now()
	for {
		for {
			payload, ok := ws_take(client)
			if !ok {break}
			if len(payload) >= 5 && payload[0] == 'K' && payload[4] == kind {return payload}
			delete(payload)
		}
		if time.tick_since(started) > 15 * time.Second {
			fmt.eprintln("timed out waiting for", label)
			panic("replication transport extras smoke timed out")
		}
		tls_pump(client)
	}
}

krp :: proc(kind: u8, body: []u8) -> [dynamic]u8 {
	out: [dynamic]u8
	append(&out, 'K', 'R', 'P', u8(services.Replication_Protocol_Version), kind)
	append(&out, ..body)
	return out
}

make_certificate :: proc(directory: string) -> (string, string, bool) {
	certificate := strings.concatenate({directory, "/kine_test_cert.pem"})
	key := strings.concatenate({directory, "/kine_test_key.pem"})
	command := fmt.ctprintf(
		"openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost -keyout %s -out %s >/dev/null 2>&1",
		key,
		certificate,
	)
	return certificate, key, libc.system(command) == 0
}

secure_websocket_flow :: proc() {
	if !kineffi.Kine_Tls_Available() {
		fmt.println("SKIP wss: OpenSSL could not be loaded")
		return
	}
	directory := os.get_env("KINE_TEST_BIN", context.temp_allocator)
	if directory == "" {directory = "/tmp"}
	certificate, key, ok := make_certificate(directory)
	if !ok {
		fmt.println("SKIP wss: the openssl command is unavailable")
		return
	}
	server: Peer
	new_peer(&server, .Server)
	setup := strings.concatenate(
		{
			`
game:GetService("CharacterService").CharacterAutoLoads = false
local rs = game:GetService("ReplicatorService")
local ok = pcall(function() rs:StartServer("127.0.0.1", 39451, { tlsCertificate = "/nonexistent.pem", tlsPrivateKey = "/nonexistent.key" }) end)
assert(not rs.Connected, "a server started with a missing certificate")
assert(rs:StartServer("127.0.0.1", 39451, { tlsCertificate = "`,
			certificate,
			`", tlsPrivateKey = "`,
			key,
			`", iceServers = "" }))
`,
		},
		context.temp_allocator,
	)
	run_script(&server, setup, "wss_server")
	client := Tls_Client {
		server = &server,
	}
	socket, err := net.dial_tcp(net.Endpoint{net.IP4_Loopback, 39451})
	assert(err == nil, "could not reach the secure WebSocket listener")
	client.socket = socket
	net.set_blocking(socket, false)
	client.context_ = kineffi.Kine_Tls_ClientContext()
	client.session = kineffi.Kine_Tls_SessionCreate(client.context_, "localhost")
	assert(client.session != nil)
	started := time.tick_now()
	for kineffi.Kine_Tls_Drive(client.session) != 1 {
		assert(time.tick_since(started) < 10 * time.Second, "the TLS handshake never finished")
		tls_pump(&client)
	}
	request := "GET / HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n"
	tls_write(&client, transmute([]u8)request)
	for {
		text := string(client.plain[:])
		if end := strings.index(text, "\r\n\r\n"); end >= 0 {
			assert(strings.has_prefix(text, "HTTP/1.1 101"), text)
			assert(strings.contains(text, "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="), "wrong Sec-WebSocket-Accept")
			remove_range(&client.plain, 0, end + 4)
			break
		}
		assert(time.tick_since(started) < 10 * time.Second, "no upgrade response over TLS")
		tls_pump(&client)
	}
	hello: [dynamic]u8
	defer delete(hello)
	services.replication_put_u32(&hello, services.Replication_Protocol_Version)
	services.replication_put_u32(
		&hello,
		services.Replication_Capability_Webrtc | services.Replication_Capability_Disconnect_Reason,
	)
	services.replication_put_u64(&hello, services.replication_schema_hash(rep(&server)))
	services.replication_put_string(&hello, "")
	services.replication_put_string(&hello, "SecureClient")
	packet := krp(1, hello[:])
	ws_send(&client, packet[:])
	delete(packet)
	welcome := wait_frame(&client, 3, "welcome over wss")
	assert(welcome[5] == services.Replication_Handshake_Ok, "the server refused the secure client")
	delete(welcome)
	assert(len(rep(&server).peers) == 1 && rep(&server).peers[0].handshake_complete)
	for {
		if _, measured := services.transport_peer_status(rep(&server).peers[0].peer); measured {break}
		if dropped, took := ws_take(&client); took {delete(dropped)}
		assert(time.tick_since(started) < 15 * time.Second, "the server never measured WebSocket ping")
		tls_pump(&client)
	}
	run_script(
		&server,
		`
local stats = game:GetService("ReplicatorService"):GetConnectionStats(game:GetService("Players"):GetPlayers()[1])
assert(stats.transport == "WebSocketTls" and stats.encrypted and stats.measured, tostring(stats.transport))
`,
		"wss_stats",
	)
	webrtc_flow(&server, &client)
	kick := `game:GetService("Players"):GetPlayers()[1]:Kick("done")`
	run_script(&server, kick, "wss_kick")
	disconnect := wait_frame(&client, services.Replication_Kind_Disconnect, "disconnect over wss")
	assert(disconnect[5] == u8(services.Replication_Disconnect_Code.Kicked))
	delete(disconnect)
	net.close(client.socket)
	kineffi.Kine_Tls_SessionDestroy(client.session)
	kineffi.Kine_Tls_ContextDestroy(client.context_)
	delete(client.plain)
	run_script(&server, `game:GetService("ReplicatorService"):Stop()`, "wss_stop")
	free_peer(&server)
	os.remove(certificate)
	os.remove(key)
	delete(certificate)
	delete(key)
}

webrtc_flow :: proc(server: ^Peer, client: ^Tls_Client) {
	if !kineffi.Kine_Rtc_Available() {
		fmt.println("SKIP WebRTC: libdatachannel could not be loaded")
		return
	}
	rtc := kineffi.Kine_Rtc_Create("", true)
	assert(rtc != nil)
	defer kineffi.Kine_Rtc_Destroy(rtc)
	started := time.tick_now()
	size: i32
	for {
		size = kineffi.Kine_Rtc_LocalDescription(rtc, nil, 0)
		if size > 0 {break}
		assert(time.tick_since(started) < 10 * time.Second, "no local WebRTC offer")
		tls_pump(client)
	}
	offer := make([]u8, size + 1)
	defer delete(offer)
	written := kineffi.Kine_Rtc_LocalDescription(rtc, raw_data(offer), size + 1)
	assert(written > 0)
	body: [dynamic]u8
	defer delete(body)
	append(&body, 0)
	services.replication_put_string(&body, string(offer[:written]))
	packet := krp(services.Replication_Kind_Webrtc_Signal, body[:])
	ws_send(client, packet[:])
	delete(packet)
	answer := wait_frame(client, services.Replication_Kind_Webrtc_Signal, "WebRTC answer")
	defer delete(answer)
	assert(answer[5] == 1, "the server did not answer the offer")
	sdp_length := int(answer[6]) | int(answer[7]) << 8 | int(answer[8]) << 16 | int(answer[9]) << 24
	sdp := strings.clone_to_cstring(string(answer[10:10 + sdp_length]))
	defer delete(sdp)
	assert(kineffi.Kine_Rtc_SetRemote(rtc, sdp, "answer") == 1)
	for kineffi.Kine_Rtc_State(rtc) != 1 {
		assert(time.tick_since(started) < 15 * time.Second, "the WebRTC channel never opened")
		tls_pump(client)
	}
	connection := &rep(server).peers[0]
	for {
		status, ok := services.transport_peer_status(connection.peer)
		if ok && status.webrtc {break}
		assert(time.tick_since(started) < 15 * time.Second, "the server never saw the channel open")
		tls_pump(client)
	}
	probe := krp(250, []u8{9, 8, 7})
	defer delete(probe)
	reliable_before := len(client.plain)
	assert(services.transport_peer_send(connection.peer, services.Replication_Transport_Channel_Unreliable, probe[:], false))
	got := false
	for !got {
		assert(time.tick_since(started) < 15 * time.Second, "an unreliable send never arrived on the data channel")
		tls_pump(client)
		message_size := kineffi.Kine_Rtc_MessageSize(rtc)
		if message_size <= 0 {continue}
		buffer := make([]u8, message_size)
		kineffi.Kine_Rtc_Receive(rtc, raw_data(buffer), message_size)
		got = len(buffer) == len(probe) && buffer[4] == 250 && buffer[7] == 7
		delete(buffer)
	}
	assert(len(client.plain) == reliable_before, "an unreliable send also went over the WebSocket")
	received_before := rep(server).packets_received
	ack := krp(4, []u8{0, 0, 0, 0})
	defer delete(ack)
	assert(kineffi.Kine_Rtc_Send(rtc, raw_data(ack), i32(len(ack))))
	for rep(server).packets_received == received_before {
		assert(time.tick_since(started) < 15 * time.Second, "the server ignored the data channel")
		tls_pump(client)
	}
	fmt.println("WebRTC unreliable channel verified in both directions")
}

P2P_SIGNALING_PORT :: 39461

p2p_client_role :: proc() -> int {
	client: Peer
	new_peer(&client, .Client)
	run_script(
		&client,
		fmt.tprintf(`assert(game:GetService("ReplicatorService"):ConnectP2P("kine-host", "127.0.0.1", %d))`, P2P_SIGNALING_PORT),
		"p2p_connect",
	)
	started := time.tick_now()
	for !(rep(&client).handshake_complete && rep(&client).replication_finished) {
		if time.tick_since(started) > 30 * time.Second {
			fmt.eprintln("P2P client timed out")
			return 2
		}
		services.Replication_Step(rep(&client), client.script_vm.L, 1.0 / 60.0)
		time.sleep(5 * time.Millisecond)
	}
	for _ in 0 ..< 60 {
		services.Replication_Step(rep(&client), client.script_vm.L, 1.0 / 60.0)
		time.sleep(5 * time.Millisecond)
	}
	run_script(
		&client,
		`
assert(workspace:FindFirstChild("P2PMarker"), "the P2P world never arrived")
local stats = game:GetService("ReplicatorService"):GetConnectionStats()
assert(stats and stats.transport == "P2P" and stats.measured, tostring(stats and stats.transport))
assert(game:GetService("ReplicatorService").P2PIdentity == "kine-host")
`,
		"p2p_verify",
	)
	run_script(&client, `game:GetService("ReplicatorService"):Stop()`, "p2p_stop")
	free_peer(&client)
	fmt.println("P2P_CLIENT_OK")
	return 0
}

p2p_flow :: proc() {
	host: Peer
	new_peer(&host, .Server)
	run_script(
		&host,
		fmt.tprintf(
			`
game:GetService("CharacterService").CharacterAutoLoads = false
local marker = Instance.new("Part")
marker.Name = "P2PMarker"
marker.Anchored = true
marker.Parent = workspace
local rs = game:GetService("ReplicatorService")
assert(rs:StartSignalingServer("127.0.0.1", %d))
assert(rs:StartP2PHost("kine-host", "127.0.0.1", %d))
assert(rs.P2PIdentity == "kine-host")
assert(not pcall(function() rs:StartP2PHost("bad name!", "127.0.0.1", 1) end))
`,
			P2P_SIGNALING_PORT,
			P2P_SIGNALING_PORT,
		),
		"p2p_host",
	)
	child, err := os.process_start({command = {os.args[0], "p2p-client"}, stdout = os.stdout, stderr = os.stderr})
	assert(err == nil, "could not start the P2P client process")
	started := time.tick_now()
	exit_code := -1
	for {
		services.Replication_Step(rep(&host), host.script_vm.L, 1.0 / 60.0)
		state, wait_err := os.process_wait(child, 0)
		if wait_err == nil && state.exited {
			exit_code = state.exit_code
			break
		}
		if time.tick_since(started) > 45 * time.Second {
			_ = os.process_kill(child)
			panic("the P2P client process hung")
		}
		time.sleep(5 * time.Millisecond)
	}
	assert(exit_code == 0, fmt.tprintf("the P2P client failed with %d", exit_code))
	assert(rep(&host).packets_received > 0 && rep(&host).malformed_packets == 0)
	run_script(&host, `game:GetService("ReplicatorService"):Stop()`, "p2p_host_stop")
	free_peer(&host)
}

main :: proc() {
	if len(os.args) > 1 && os.args[1] == "p2p-client" {
		os.exit(p2p_client_role())
	}
	secure_websocket_flow()
	p2p_flow()
	fmt.println("REPLICATION_TRANSPORT_EXTRAS_SMOKE_PASSED")
}
