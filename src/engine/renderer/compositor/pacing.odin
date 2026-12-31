package compositor

background_frame_delay :: proc(now, previous: u64, fps: int) -> u32 {
	if previous == 0 || fps <= 0 || now < previous {return 0}
	interval := u64(1_000_000_000 / fps)
	elapsed := now - previous
	if elapsed >= interval {return 0}
	return u32(clamp((interval - elapsed) / 1_000_000, 1, 4))
}

// frame_interval_ns returns the duration of one frame at a frame rate cap.
// A cap of zero (or below) disables pacing.
frame_interval_ns :: proc(fps: int) -> u64 {
	if fps <= 0 {return 0}
	return u64(1_000_000_000 / fps)
}

// next_frame_deadline advances a pacing deadline by one frame. A zero
// `previous` starts pacing from `now`. When frames fall behind the cap the
// deadline resynchronizes with `now` instead of bursting to catch up.
next_frame_deadline :: proc(previous, now: u64, interval_ns: u64) -> u64 {
	if interval_ns == 0 {return 0}
	if previous == 0 ||
	   previous > now + interval_ns ||
	   previous + interval_ns <= now {
		return now + interval_ns
	}
	return previous + interval_ns
}

// frame_wait_ns reports how long to wait before the frame at `deadline` is due.
frame_wait_ns :: proc(now, deadline: u64) -> u64 {
	if deadline <= now {return 0}
	return deadline - now
}

SERVER_BACKGROUND_FPS :: 10
SERVER_BACKGROUND_STEP_NS :: u64(1_000_000_000 / 60)

server_window_draws :: proc(focused, drawable: bool, now, last_draw: u64) -> bool {
	if !drawable {return false}
	if focused || last_draw == 0 || now < last_draw {return true}
	return now - last_draw >= frame_interval_ns(SERVER_BACKGROUND_FPS)
}

RESIZE_SETTLE_NS :: u64(32_000_000)

Resize_Settle_State :: struct {
	width, height: i32,
	since:        u64,
}

resize_settled :: proc(state: ^Resize_Settle_State, width, height: i32, now_ns: u64) -> bool {
	if state.width != width || state.height != height || now_ns < state.since {
		state.width = width
		state.height = height
		state.since = now_ns
		return false
	}
	return now_ns - state.since >= RESIZE_SETTLE_NS
}

resize_restart :: proc(state: ^Resize_Settle_State, now_ns: u64) {
	state.since = now_ns
}
