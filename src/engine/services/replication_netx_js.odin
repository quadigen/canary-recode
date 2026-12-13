#+build js
package services

import "core:strings"

P2P_Signaling_Client :: struct {}
P2P_Signaling_Server :: struct {}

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

replication_apply_env_join_token :: proc(service: ^ReplicatorService) {}

transport_peer_status :: proc(
	peer: ^Replication_Transport_Peer,
) -> (
	Replication_Transport_Status,
	bool,
) {
	return {}, false
}

transport_host_configure_tls :: proc(
	host: ^Replication_Transport_Host,
	certificate, private_key: string,
) -> bool {
	return len(certificate) == 0 && len(private_key) == 0
}

transport_host_set_ice_servers :: proc(host: ^Replication_Transport_Host, servers: string) {}

transport_peer_accept_webrtc_offer :: proc(
	host: ^Replication_Transport_Host,
	peer: ^Replication_Transport_Peer,
	sdp: string,
) -> bool {
	return false
}

replication_webrtc_client_begin :: proc(service: ^ReplicatorService) {
	if service.remote == nil ||
	   service.webrtc_signal_sent ||
	   (service.server_capabilities &
			   service.client_capabilities &
			   Replication_Capability_Webrtc) ==
		   0 {return}
	servers := strings.clone_to_cstring(service.ice_servers, context.temp_allocator)
	_ = host_net_rtc_begin(service.remote.handle, servers)
}

replication_webrtc_client_step :: proc(service: ^ReplicatorService) {
	if service.remote == nil || service.webrtc_signal_sent || !service.handshake_complete {return}
	size := host_net_rtc_offer(service.remote.handle, nil, 0)
	if size <= 0 {return}
	buffer := make([]u8, int(size), context.temp_allocator)
	got := host_net_rtc_offer(service.remote.handle, raw_data(buffer), size)
	if got != size {return}
	bytes: [dynamic]u8
	defer delete(bytes)
	append(&bytes, 0)
	replication_put_string(&bytes, string(buffer))
	service.webrtc_signal_sent = replication_send(
		service,
		service.remote,
		Replication_Kind_Webrtc_Signal,
		bytes[:],
		true,
	)
}

replication_webrtc_client_answer :: proc(service: ^ReplicatorService, sdp: string) {
	if service.remote == nil {return}
	_ = host_net_rtc_answer(
		service.remote.handle,
		strings.clone_to_cstring(sdp, context.temp_allocator),
	)
}

replication_p2p_connect :: proc(
	service: ^ReplicatorService,
) -> ^Replication_Transport_Peer {return nil}
replication_p2p_step :: proc(service: ^ReplicatorService) {}
replication_p2p_stop :: proc(service: ^ReplicatorService) {}
replication_p2p_signaling_server_step :: proc(service: ^ReplicatorService) {}
