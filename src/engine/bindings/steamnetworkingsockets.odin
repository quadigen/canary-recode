#+build !js
package kineffi


when ODIN_OS == .Windows {
	foreign import kine_gns_lib {"../../../vendor/build/lib/kine_networking.lib", "../../../vendor/build/lib/GameNetworkingSockets.lib"}
} else when #config(KINE_ANDROID, false) {
	foreign import kine_gns_lib "../../../build/android-native/lib/kine_networking.a"
} else when ODIN_OS == .Linux {
	foreign import kine_gns_lib {"../../../vendor/build/lib/kine_networking.a", "system:GameNetworkingSockets", "system:stdc++"}
} else {
	foreign import kine_gns_lib {"../../../vendor/build/lib/kine_networking.a", "system:GameNetworkingSockets", "system:c++"}
}

KineGnsHost :: rawptr
KineGnsEvent :: struct {
	type:      i32,
	peer:      u32,
	channel:   u8,
	reserved:  [3]u8,
	data:      [^]u8,
	data_size: u32,
}

KineGnsStatus :: struct {
	state:                      i32,
	ping_ms:                    i32,
	quality_local:              f32,
	quality_remote:             f32,
	out_packets_per_second:     f32,
	out_bytes_per_second:       f32,
	in_packets_per_second:      f32,
	in_bytes_per_second:        f32,
	send_rate_bytes_per_second: i32,
	pending_unreliable:         i32,
	pending_reliable:           i32,
	unacked_reliable:           i32,
	queue_time_usec:            i64,
	flags:                      i32,
	reserved:                   i32,
}

KINE_GNS_FLAG_RELAYED :: 16
KINE_GNS_FLAG_FAST :: 8

KineTlsContext :: rawptr
KineTlsSession :: rawptr
KineRtcPeer :: rawptr

@(default_calling_convention = "c")
foreign kine_gns_lib {
	Kine_Gns_GetStatus :: proc(host: KineGnsHost, peer: u32, out_status: ^KineGnsStatus) -> bool ---
	Kine_Gns_SetIdentity :: proc(identity: cstring) -> bool ---
	Kine_Gns_GetIdentity :: proc(out: [^]u8, capacity: i32) -> i32 ---
	Kine_Gns_SetP2PConfig :: proc(stun_servers, turn_servers, turn_users, turn_passwords: cstring) -> bool ---
	Kine_Gns_CreateServerP2P :: proc(virtual_port: i32, max_peers: i32) -> KineGnsHost ---
	Kine_Gns_ConnectP2P :: proc(host: KineGnsHost, remote_identity: cstring, virtual_port: i32) -> u32 ---
	Kine_Gns_PollSignal :: proc(peer_out: [^]u8, peer_capacity: i32, data_out: [^]u8, data_capacity: i32) -> i32 ---
	Kine_Gns_ReceiveSignal :: proc(data: [^]u8, size: u32) -> bool ---
	Kine_Tls_Available :: proc() -> bool ---
	Kine_Tls_ServerContext :: proc(certificate_path, key_path: cstring) -> KineTlsContext ---
	Kine_Tls_ClientContext :: proc() -> KineTlsContext ---
	Kine_Tls_ContextDestroy :: proc(ctx: KineTlsContext) ---
	Kine_Tls_SessionCreate :: proc(ctx: KineTlsContext, server_name: cstring) -> KineTlsSession ---
	Kine_Tls_SessionDestroy :: proc(session: KineTlsSession) ---
	Kine_Tls_Feed :: proc(session: KineTlsSession, data: [^]u8, size: i32) -> i32 ---
	Kine_Tls_Read :: proc(session: KineTlsSession, out: [^]u8, capacity: i32) -> i32 ---
	Kine_Tls_Write :: proc(session: KineTlsSession, data: [^]u8, size: i32) -> i32 ---
	Kine_Tls_PendingOutput :: proc(session: KineTlsSession) -> i32 ---
	Kine_Tls_TakeOutput :: proc(session: KineTlsSession, out: [^]u8, capacity: i32) -> i32 ---
	Kine_Tls_Drive :: proc(session: KineTlsSession) -> i32 ---
	Kine_Rtc_Available :: proc() -> bool ---
	Kine_Rtc_Create :: proc(ice_servers: cstring, offerer: bool) -> KineRtcPeer ---
	Kine_Rtc_Destroy :: proc(peer: KineRtcPeer) ---
	Kine_Rtc_SetRemote :: proc(peer: KineRtcPeer, sdp, type: cstring) -> i32 ---
	Kine_Rtc_LocalDescription :: proc(peer: KineRtcPeer, out: [^]u8, capacity: i32) -> i32 ---
	Kine_Rtc_State :: proc(peer: KineRtcPeer) -> i32 ---
	Kine_Rtc_Send :: proc(peer: KineRtcPeer, data: [^]u8, size: i32) -> bool ---
	Kine_Rtc_MessageSize :: proc(peer: KineRtcPeer) -> i32 ---
	Kine_Rtc_Receive :: proc(peer: KineRtcPeer, out: [^]u8, capacity: i32) -> i32 ---
	Kine_Rtc_Buffered :: proc(peer: KineRtcPeer) -> i32 ---
	Kine_Gns_Init :: proc() -> bool ---
	Kine_Gns_Kill :: proc() ---
	Kine_Gns_TimeMs :: proc() -> u32 ---
	Kine_Gns_GetSendRate :: proc(host: KineGnsHost) -> i32 ---
	Kine_Gns_SetSendRate :: proc(host: KineGnsHost, bytes_per_second: i32) -> bool ---
	Kine_Gns_CreateServer :: proc(address: cstring, port: u16, max_peers: i32) -> KineGnsHost ---
	Kine_Gns_CreateClient :: proc() -> KineGnsHost ---
	Kine_Gns_Connect :: proc(host: KineGnsHost, address: cstring, port: u16) -> u32 ---
	Kine_Gns_Poll :: proc(host: KineGnsHost, out_event: ^KineGnsEvent) -> bool ---
	Kine_Gns_Send :: proc(host: KineGnsHost, peer: u32, channel: u8, data: [^]u8, size: u32, reliable, unsequenced: bool) -> bool ---
	Kine_Gns_IsConnected :: proc(host: KineGnsHost, peer: u32) -> bool ---
	Kine_Gns_IsActive :: proc(host: KineGnsHost, peer: u32) -> bool ---
	Kine_Gns_Flush :: proc(host: KineGnsHost) ---
	Kine_Gns_Close :: proc(host: KineGnsHost, peer: u32, immediate: bool) ---
	Kine_Gns_Destroy :: proc(host: KineGnsHost) ---
}
