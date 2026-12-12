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
