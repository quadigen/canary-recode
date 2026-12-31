#+build !js
package compositor

import "core:testing"

@(test)
background_frame_pacing_is_bounded :: proc(t: ^testing.T) {
	testing.expect(t, background_frame_delay(1, 0, 15) == 0)
	testing.expect(t, background_frame_delay(1_000_000, 1, 0) == 0)
	testing.expect(t, background_frame_delay(1, 2, 15) == 0)
	testing.expect(t, background_frame_delay(1_000_001, 1, 15) == 4)
	testing.expect(t, background_frame_delay(66_000_001, 1, 15) == 1)
	testing.expect(t, background_frame_delay(67_000_001, 1, 15) == 0)
}

@(test)
frame_caps_preserve_their_interval :: proc(t: ^testing.T) {
	testing.expect(t, frame_interval_ns(0) == 0)
	testing.expect(t, frame_interval_ns(-1) == 0)
	testing.expect(t, frame_interval_ns(60) == 16_666_666)
	testing.expect(t, frame_interval_ns(30) == 33_333_333)
}

@(test)
frame_deadlines_advance_without_drift :: proc(t: ^testing.T) {
	interval := frame_interval_ns(60)
	// A first frame starts the schedule one interval from now.
	testing.expect(t, next_frame_deadline(0, 1_000, interval) == 1_000 + interval)
	// An on-time frame advances exactly one interval.
	testing.expect(
		t,
		next_frame_deadline(1_000 + interval, 1_200, interval) == 1_000 + 2 * interval,
	)
	// A late frame resynchronizes instead of bursting to catch up.
	testing.expect(
		t,
		next_frame_deadline(1_000, 1_000 + 2 * interval, interval) ==
		1_000 + 2 * interval + interval,
	)
	// A backwards clock keeps the schedule instead of stalling.
	testing.expect(t, next_frame_deadline(5_000, 1_000, interval) == 5_000 + interval)
	// A deadline further than one frame ahead is resynchronized.
	testing.expect(
		t,
		next_frame_deadline(1_000 + 10 * interval, 1_000, interval) == 1_000 + interval,
	)
	testing.expect(t, next_frame_deadline(5_000, 1_000, 0) == 0)
}

@(test)
resize_settles_only_after_size_is_stable :: proc(t: ^testing.T) {
	state: Resize_Settle_State
	testing.expect(t, !resize_settled(&state, 800, 600, 1_000_000))
	testing.expect(t, !resize_settled(&state, 800, 600, 1_000_000 + RESIZE_SETTLE_NS - 1))
	testing.expect(t, resize_settled(&state, 800, 600, 1_000_000 + RESIZE_SETTLE_NS))
	testing.expect(t, !resize_settled(&state, 1024, 768, 50_000_000))
	testing.expect(t, !resize_settled(&state, 800, 600, 51_000_000))
	testing.expect(t, resize_settled(&state, 800, 600, 51_000_000 + RESIZE_SETTLE_NS))
	resize_restart(&state, 90_000_000)
	testing.expect(t, !resize_settled(&state, 800, 600, 90_000_000 + RESIZE_SETTLE_NS - 1))
	testing.expect(t, resize_settled(&state, 800, 600, 90_000_000 + RESIZE_SETTLE_NS))
	testing.expect(t, !resize_settled(&state, 800, 600, 1_000))
	testing.expect(t, resize_settled(&state, 800, 600, 1_000 + RESIZE_SETTLE_NS))
}

@(test)
frame_waits_are_clamped_to_the_deadline :: proc(t: ^testing.T) {
	testing.expect(t, frame_wait_ns(1_000, 1_000) == 0)
	testing.expect(t, frame_wait_ns(1_001, 1_000) == 0)
	testing.expect(t, frame_wait_ns(1_000, 1_500) == 500)
}

@(test)
server_window_draws_less_in_the_background :: proc(t: ^testing.T) {
	interval := frame_interval_ns(SERVER_BACKGROUND_FPS)
	testing.expect(t, server_window_draws(true, true, 1_001, 1_000))
	testing.expect(t, server_window_draws(false, true, 1_000, 0))
	testing.expect(t, !server_window_draws(false, true, 1_000 + interval - 1, 1_000))
	testing.expect(t, server_window_draws(false, true, 1_000 + interval, 1_000))
	testing.expect(t, server_window_draws(false, true, 500, 1_000))
	testing.expect(t, !server_window_draws(true, false, 1_000, 0))
}
