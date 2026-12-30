#+build !js
package renderer

import sdl3 "../platform"

Motion_Reader :: struct {
	queue:    [8]sdl3.Event,
	count:    int,
	cursor:   int,
	held:     sdl3.Event,
	has_held: bool,
}

motion_merge :: proc(target: ^sdl3.Event, next: sdl3.Event) -> bool {
	if target.type != next.type {return false}
	#partial switch next.type {
	case .MOUSE_MOTION:
		if target.motion.windowID != next.motion.windowID ||
		   target.motion.which != next.motion.which ||
		   target.motion.state != next.motion.state {return false}
		x, y := target.motion.xrel, target.motion.yrel
		target^ = next
		target.motion.xrel += x
		target.motion.yrel += y
	case .FINGER_MOTION:
		if target.tfinger.windowID != next.tfinger.windowID ||
		   target.tfinger.touchID != next.tfinger.touchID ||
		   target.tfinger.fingerID != next.tfinger.fingerID {return false}
		x, y := target.tfinger.dx, target.tfinger.dy
		target^ = next
		target.tfinger.dx += x
		target.tfinger.dy += y
	case:
		return false
	}
	return true
}

motion_reader_next :: proc(
	reader: ^Motion_Reader,
	event: ^sdl3.Event,
	coalesce: bool,
	poll: proc(event: ^sdl3.Event) -> bool,
) -> bool {
	if reader.count == 0 && !reader.has_held {
		next: sdl3.Event
		polling: for poll(&next) {
			if !coalesce || (next.type != .MOUSE_MOTION && next.type != .FINGER_MOTION) {
				reader.held = next
				reader.has_held = true
				break
			}
			for &queued in reader.queue[:reader.count] {
				if motion_merge(&queued, next) {continue polling}
			}
			if reader.count == len(reader.queue) {
				reader.held = next
				reader.has_held = true
				break
			}
			reader.queue[reader.count] = next
			reader.count += 1
		}
	}
	if reader.cursor < reader.count {
		event^ = reader.queue[reader.cursor]
		reader.cursor += 1
		if reader.cursor == reader.count {reader.cursor, reader.count = 0, 0}
		return true
	}
	if reader.has_held {
		event^ = reader.held
		reader.has_held = false
		return true
	}
	return false
}
