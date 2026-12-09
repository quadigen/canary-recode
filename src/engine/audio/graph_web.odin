#+build js
package audio

// The browser build plays sounds through the host page and has no node
// graph yet. These stubs keep the graph-based classes compiling there: nodes
// are never created, so effects and wires are inert, while Sound volume and
// distance attenuation still apply through set_volume.

Node :: struct {}

graph_sample_rate :: proc() -> f32 {return 48000}
node_create :: proc(kind: Node_Kind, sidechain := false) -> ^Node {return nil}
node_destroy :: proc(n: ^Node) {}
node_set_param :: proc(n: ^Node, index: int, value: f32) {}
node_commit :: proc(n: ^Node) {}
node_set_gain :: proc(n: ^Node, gain: f32) {}
node_set_pan :: proc(n: ^Node, pan: f32) {}
node_set_bypass :: proc(n: ^Node, bypass: bool) {}
node_meters :: proc(n: ^Node) -> (peak, rms: f32) {return}
node_analyzer_window :: proc(n: ^Node, out: []f32) -> bool {return false}
node_connect :: proc(source, target: ^Node, target_bus := 0) -> int {return -1}
node_connect_endpoint :: proc(source: ^Node) -> int {return -1}
node_disconnect :: proc(source: ^Node, bus: int) {}
node_disconnect_all :: proc(source: ^Node) {}
node_disconnect_from :: proc(source: ^Node, bus: int, expected: ^Node) {}
sound_route :: proc(sound: ^Sound, target: ^Node) -> bool {return false}
sound_route_endpoint :: proc(sound: ^Sound) -> bool {return true}
init_offline :: proc(sample_rate: u32 = 48000) -> bool {return false}
render :: proc(frames: int, allocator := context.temp_allocator) -> []f32 {return nil}

get_cursor_seconds :: proc(sound: ^Sound) -> f64 {
	if sound != nil && sound.pcm_id != 0 {return max(0.0, host_pcm_cursor(sound.pcm_id))}
	return 0
}

get_length_seconds :: proc(sound: ^Sound) -> f64 {
	if sound != nil && sound.pcm_rate != 0 {return f64(sound.pcm_frames) / f64(sound.pcm_rate)}
	return 0
}

seek_seconds :: proc(sound: ^Sound, seconds: f64) -> bool {
	if sound != nil && sound.pcm_id != 0 {host_pcm_seek(sound.pcm_id, max(seconds, 0)); return true}
	return false
}

set_playback_range :: proc(sound: ^Sound, begin, end: f64) {}
set_loop_region :: proc(sound: ^Sound, begin, end: f64) {}
