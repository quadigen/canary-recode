package main

import "core:fmt"
import "core:os"
import sdl3 "vendor:sdl3"
import renderer "../src/engine/renderer"

pending: [dynamic]sdl3.Event

poll :: proc(event: ^sdl3.Event) -> bool {
	if len(pending) == 0 {return false}
	event^ = pending[0]
	ordered_remove(&pending, 0)
	return true
}

finger :: proc(type: sdl3.EventType, id: u64, x, dx: f32) -> (event: sdl3.Event) {
	event.type = type
	event.tfinger.fingerID = sdl3.FingerID(id)
	event.tfinger.x = x
	event.tfinger.dx = dx
	return
}

mouse :: proc(x, xrel: f32) -> (event: sdl3.Event) {
	event.type = .MOUSE_MOTION
	event.motion.x = x
	event.motion.xrel = xrel
	return
}

fill :: proc() {
	append(&pending, finger(.FINGER_DOWN, 1, 0, 0))
	for i in 1 ..= 5 {
		append(&pending, mouse(f32(i), 1))
		append(&pending, finger(.FINGER_MOTION, 1, f32(i), 1))
		append(&pending, finger(.FINGER_MOTION, 2, f32(-i), -1))
	}
	append(&pending, finger(.FINGER_UP, 1, 5, 0))
	append(&pending, finger(.FINGER_MOTION, 2, -6, -1))
}

drain :: proc(coalesce: bool) -> (events: [dynamic]sdl3.Event) {
	reader: renderer.Motion_Reader
	event: sdl3.Event
	for renderer.motion_reader_next(&reader, &event, coalesce, poll) {append(&events, event)}
	return
}

main :: proc() {
	fill()
	merged := drain(true)
	expected := [?]sdl3.EventType {
		.FINGER_DOWN,
		.MOUSE_MOTION,
		.FINGER_MOTION,
		.FINGER_MOTION,
		.FINGER_UP,
		.FINGER_MOTION,
	}
	ok := len(merged) == len(expected)
	if ok {for type, i in expected {ok &&= merged[i].type == type}}
	ok =
		ok &&
		merged[1].motion.x == 5 &&
		merged[1].motion.xrel == 5 &&
		merged[2].tfinger.x == 5 &&
		merged[2].tfinger.dx == 5 &&
		merged[3].tfinger.x == -5 &&
		merged[3].tfinger.dx == -5 &&
		merged[5].tfinger.x == -6
	fill()
	ok &&= len(drain(false)) == 18
	if !ok {
		fmt.eprintln("motion events were merged incorrectly", len(merged))
		os.exit(1)
	}
	fmt.println("motion reader smoke passed")
}
