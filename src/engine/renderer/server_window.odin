#+build !js
package renderer

import sdl3 "../platform"
import target "../target"
import native_compositor "compositor"
import native_sdl "vendor:sdl3"

server_window_step :: proc(
	renderer: ^RendererObject,
	window: ^native_sdl.Window,
	drawable: bool,
	last_draw, previous_ticks: ^u64,
) -> bool {
	if !target.is_server() {return false}
	focused := sdl3.GetKeyboardFocus() == window
	now := sdl3.GetTicksNS()
	if native_compositor.server_window_draws(focused, drawable, now, last_draw^) {
		last_draw^ = 0 if focused else now
		return false
	}
	elapsed := now - previous_ticks^
	if elapsed < native_compositor.SERVER_BACKGROUND_STEP_NS {
		sdl3.DelayPrecise(native_compositor.SERVER_BACKGROUND_STEP_NS - elapsed)
		now = sdl3.GetTicksNS()
	}
	delta_time := min(f32(now - previous_ticks^) / 1_000_000_000.0, 0.1)
	previous_ticks^ = now
	renderer.SkiaSurface = nil
	if renderer.Step != nil {renderer.Step(renderer.UserData, delta_time)}
	return true
}
