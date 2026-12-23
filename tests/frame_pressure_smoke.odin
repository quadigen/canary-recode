package main

import renderer "../src/engine/renderer"
import "core:fmt"

main :: proc() {
	Case :: struct {
		gpu_ms, waited_ms: u64,
		expected_ms:       f32,
		name:              string,
	}
	for item in ([?]Case {
			{20, 1, 20, "a GPU over budget is pressure even when nothing waited on present"},
			{3, 1, 1, "a fast GPU adds no pressure"},
			{3, 9, 9, "time spent waiting still counts"},
			{0, 2, 2, "no GPU timing falls back to the wait"},
		}) {
		got := renderer.gpu_pressure_seconds(
			item.gpu_ms * 1_000_000,
			60,
			item.waited_ms * 1_000_000,
		)
		assert(abs(got * 1000 - item.expected_ms) < 0.001, item.name)
	}
	fmt.println("FRAME_PRESSURE_SMOKE_PASSED")
}
