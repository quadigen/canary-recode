package main

// GL compositor backdrop smoke: composites base (blue) into the retained
// backdrop layer, snapshots it onto the overlay surface, draws a red-tint
// backdrop rect, and checks the sampled pixel mixes red over blue.
// Skips cleanly when no display/GL compositor is available (stub builds).

import kineffi "../src/engine/bindings"
import sdl3 "../src/engine/platform"
import "core:fmt"

main :: proc() {
	if !sdl3.Init(sdl3.INIT_VIDEO) {
		fmt.println("GL_BACKDROP_SMOKE_SKIPPED (no video)")
		return
	}
	defer sdl3.Quit()

	kineffi.Kine_GL_Compositor_SetDefaultAttributes()
	window := sdl3.CreateWindow("gl backdrop smoke", 64, 64, sdl3.WINDOW_OPENGL | sdl3.WINDOW_RESIZABLE)
	if window == nil {
		fmt.println("GL_BACKDROP_SMOKE_SKIPPED (no window)")
		return
	}
	defer sdl3.DestroyWindow(window)

	compositor := kineffi.Kine_GL_Compositor_CreateForSDLWindow(window, 64, 64)
	if compositor == nil || kineffi.Kine_GL_Compositor_IsReady(compositor) == 0 {
		fmt.println("GL_BACKDROP_SMOKE_SKIPPED (compositor unavailable)")
		return
	}
	defer kineffi.Kine_GL_Compositor_Destroy(compositor)

	base := cast(^kineffi.KineSkiaSurface)kineffi.Kine_GL_Compositor_BeginFrame(compositor)
	assert(base != nil)
	kineffi.Kine_Skia_Surface_Clear(base, 0, 0, 255, 255)
	kineffi.Kine_Skia_Surface_Flush(base)

	overlay := cast(^kineffi.KineSkiaSurface)kineffi.Kine_GL_Compositor_BeginOverlay(compositor)
	assert(overlay != nil)

	backdrop := cast(^kineffi.KineSkiaSurface)kineffi.Kine_GL_Compositor_BeginBackdrop(compositor)
	assert(backdrop != nil, "BeginBackdrop returned no surface")
	retained := kineffi.Kine_GL_Compositor_GetBackdropSurface(compositor)
	assert(retained != nil, "backdrop surface was not retained")

	kineffi.Kine_Skia_Surface_SetBackdropFromSurface(overlay, backdrop)
	kineffi.Kine_Skia_Surface_Clear(overlay, 0, 0, 0, 0)
	kineffi.Kine_Skia_Surface_DrawBackdropRect(
		overlay,
		0,
		0,
		64,
		64,
		0,
		0,
		2,
		0,
		0,
		0,
		0,
		1,
		1,
		0,
		0,
		0,
		0,
		1,
		255,
		255,
		0,
		0,
		128,
		0,
		0,
		0,
		0,
	)
	kineffi.Kine_Skia_Surface_ClearBackdrop(overlay)
	kineffi.Kine_Skia_Surface_Flush(overlay)

	r, g, b, a: u8
	kineffi.Kine_Skia_Surface_GetPixel(overlay, 32, 32, &r, &g, &b, &a)
	fmt.eprintf("GL backdrop pixel: r=%d g=%d b=%d a=%d\n", r, g, b, a)
	assert(
		r > 80 && b > 80 && g < 80,
		fmt.aprintf("backdrop tint did not mix red over blue: r=%d g=%d b=%d a=%d", r, g, b, a),
	)
	fmt.println("GL_BACKDROP_SMOKE_PASSED")
}
