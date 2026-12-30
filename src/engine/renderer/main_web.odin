#+build js
package renderer

import target "../target"
import "core:strings"

import kineffi "../bindings"
import sdl3 "../platform"

Filament_Context :: kineffi.KineFilamentContext
Skia_Surface :: kineffi.KineSkiaSurface

// Mirrors renderer.Backend in main.odin (excluded on JS).
Backend :: enum {
	Vulkan,
	OpenGL,
}

backend_name :: proc(backend: Backend) -> string {
	switch backend {
	case .Vulkan:
		return "Vulkan"
	case .OpenGL:
		return "OpenGL"
	}
	return "Vulkan"
}

RendererObject :: struct {
	KeyDown:           proc(scancode: sdl3.Scancode),
	KeyUp:             proc(scancode: sdl3.Scancode),
	MouseClick:        proc(button: sdl3.MouseButtonEvent),
	OnClose:           proc(),
	Step:              proc(user_data: rawptr, delta_time: f32),
	UserData:          rawptr,
	Draw3D:            proc(user_data: rawptr, ctx: ^kineffi.KineFilamentContext, delta_time: f32),
	Draw2D:            proc(
		user_data: rawptr,
		surface: ^kineffi.KineSkiaSurface,
		width, height: i32,
		delta_time: f32,
	),
	DrawOverlay:       proc(
		user_data: rawptr,
		surface: ^kineffi.KineSkiaSurface,
		width, height: i32,
		delta_time: f32,
	),
	DrawVRUI:          proc(
		user_data: rawptr,
		surface: ^kineffi.KineSkiaSurface,
		width, height, panel_width, panel_height: i32,
	),
	OnEvent:           proc(user_data: rawptr, event: sdl3.Event),
	Ready:             bool,
	RenderFilament:    bool,
	HasWorldToView:    bool,
	WorldToView:       [12]f32,
	ActiveCamera:      rawptr,
	SkiaSurface:       ^kineffi.KineSkiaSurface,
	Filament:          ^kineffi.KineFilamentContext,
	HasViewportRect:   bool,
	CameraProjection:  [3]f64,
	ViewportRect:      [4]i32,
	ViewportRect_Host: bool,
	FrameLimitFPS:     proc(user_data: rawptr) -> int,
	VSyncEnabled:      proc(user_data: rawptr) -> bool,
	PresentPolicy:     proc(user_data: rawptr) -> u32,
	Requested_Backend: Backend,
	Active_Backend:    Backend,
	Window:            ^sdl3.Window,
	MouseScale:        [2]f32,
	Compositor:        ^kineffi.KineVulkanCompositor,
	Window_Fullscreen: bool,
	Window_Borderless: bool,
	Window_Lock_Size:  bool,
	UI_Scale_Override: f32,
}

Web_State :: struct {
	renderer:        ^RendererObject,
	window:          ^sdl3.Window,
	base_surface:    ^kineffi.KineSkiaSurface,
	overlay_surface: ^kineffi.KineSkiaSurface,
	width:           i32,
	height:          i32,
}

web_state: Web_State


viewport_size :: proc(renderer: ^RendererObject) -> (width, height: i32) {
	if renderer == nil {return 0, 0}
	if renderer.HasViewportRect {
		return renderer.ViewportRect[2], renderer.ViewportRect[3]
	}
	if web_state.width > 0 && web_state.height > 0 {
		return web_state.width, web_state.height
	}
	return 0, 0
}

set_viewport_rect :: proc(
	renderer: ^RendererObject,
	x, y, width, height: i32,
	from_host: bool,
) -> bool {
	if renderer == nil {return false}
	if width < 0 || height < 0 {return false}

	if from_host {renderer.ViewportRect_Host = true}

	if width == 0 || height == 0 {
		renderer.HasViewportRect = false
		return true
	}

	renderer.HasViewportRect = true
	renderer.ViewportRect = {x, y, width, height}
	return true
}

apply_viewport_rect :: proc(renderer: ^RendererObject) {
	if renderer.HasViewportRect && renderer.Filament != nil {
		rect := renderer.ViewportRect
		kineffi.Kine_Filament_SetViewport(renderer.Filament, rect[0], rect[1], rect[2], rect[3])
	}
}

resize_surfaces :: proc(width, height: i32) {
	if web_state.base_surface != nil {kineffi.Kine_Skia_Surface_Destroy(web_state.base_surface)}
	if web_state.overlay_surface !=
	   nil {kineffi.Kine_Skia_Surface_Destroy(web_state.overlay_surface)}
	web_state.base_surface = kineffi.Kine_Skia_Surface_CreateWindow(width, height, 0)
	web_state.overlay_surface = kineffi.Kine_Skia_Surface_CreateWindow(width, height, 1)
	if web_state.renderer != nil && web_state.renderer.Filament != nil {
		kineffi.Kine_Filament_Resize(web_state.renderer.Filament, width, height)
		projection := web_state.renderer.CameraProjection
		if projection[0] <= 0 {projection = {60, 0.1, 1000}}
		kineffi.Kine_Filament_SetCameraPerspective(
			web_state.renderer.Filament,
			projection[0],
			f64(width) / f64(height),
			projection[1],
			projection[2],
		)
	}
	web_state.width, web_state.height = width, height
}

init :: proc(window_name: string, width, height: i32, renderer: ^RendererObject) {
	assert(renderer != nil)
	frame_width, frame_height := width, height
	_ = sdl3.Init(sdl3.INIT_VIDEO | sdl3.INIT_EVENTS)
	name := strings.clone_to_cstring(window_name)
	defer delete(name)
	window := sdl3.CreateWindow(name, frame_width, frame_height, sdl3.WINDOW_RESIZABLE)
	_ = sdl3.GetWindowSizeInPixels(window, &frame_width, &frame_height)
	if !target.is_editor() {_ = sdl3.Update_Pixel_Density(window)}
	filament := kineffi.Kine_Filament_CreateForSDLWindow(window, frame_width, frame_height)
	if filament == nil {panic("Failed to create the Filament WebGL 2 renderer")}

	renderer.Filament = filament
	renderer.Active_Backend = .OpenGL
	renderer.Ready = true
	renderer.RenderFilament = !target.is_editor()
	renderer.Window = window
	web_state = {
		renderer = renderer,
		window   = window,
	}
	resize_surfaces(frame_width, frame_height)
}

frame :: proc(delta_time: f64) -> bool {
	renderer := web_state.renderer
	if renderer == nil {return false}
	dt := min(f32(max(delta_time, 0)), 0.1)

	event: sdl3.Event
	for sdl3.PollEvent(&event) {
		if renderer.OnEvent != nil {renderer.OnEvent(renderer.UserData, event)}
		#partial switch event.type {
		case .QUIT, .WINDOW_CLOSE_REQUESTED, .WINDOW_DESTROYED:
			if renderer.OnClose != nil {renderer.OnClose()}
			return false
		case .KEY_DOWN:
			if renderer.KeyDown != nil {renderer.KeyDown(event.key.scancode)}
		case .KEY_UP:
			if renderer.KeyUp != nil {renderer.KeyUp(event.key.scancode)}
		case .MOUSE_BUTTON_DOWN:
			if renderer.MouseClick != nil {renderer.MouseClick(event.button)}
		case:
		}
	}

	width, height: i32
	_ = sdl3.GetWindowSizeInPixels(web_state.window, &width, &height)
	if !target.is_editor() {_ = sdl3.Update_Pixel_Density(web_state.window)}
	if width <= 0 || height <= 0 {return true}
	if width != web_state.width || height != web_state.height {resize_surfaces(width, height)}


	if !renderer.ViewportRect_Host {
		set_viewport_rect(renderer, 0, 0, width, height, false)
	}

	renderer.SkiaSurface = nil
	if renderer.Step != nil {renderer.Step(renderer.UserData, dt)}

	kineffi.Kine_Skia_Surface_Clear(web_state.base_surface, 20, 28, 41, 255)
	renderer.SkiaSurface = web_state.base_surface
	if renderer.Draw2D !=
	   nil {renderer.Draw2D(renderer.UserData, web_state.base_surface, width, height, dt)}
	renderer.SkiaSurface = nil

	if renderer.Draw3D != nil {renderer.Draw3D(renderer.UserData, renderer.Filament, dt)}
	apply_viewport_rect(renderer)

	if renderer.RenderFilament && renderer.HasViewportRect {
		rect := renderer.ViewportRect
		surface := web_state.base_surface
		kineffi.Kine_Skia_Surface_Save(surface)
		kineffi.Kine_Skia_Surface_ClipRect(
			surface,
			f32(rect[0]),
			f32(rect[1]),
			f32(rect[2]),
			f32(rect[3]),
		)
		kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
		kineffi.Kine_Skia_Surface_Restore(surface)
	}
	kineffi.Kine_Skia_Surface_Flush(web_state.base_surface)

	world_3d := renderer.RenderFilament && renderer.HasViewportRect
	rendered_3d := world_3d || kineffi.Kine_Filament_Viewport_HasWork(renderer.Filament)
	if rendered_3d {
		kineffi.Kine_Filament_Viewport_RenderFrame(renderer.Filament, dt, world_3d)
	}

	kineffi.Kine_Skia_Surface_Clear(web_state.overlay_surface, 0, 0, 0, 0)
	kineffi.Kine_Skia_Surface_SetBackdropFromSurface(
		web_state.overlay_surface,
		web_state.base_surface,
	)
	renderer.SkiaSurface = web_state.overlay_surface
	if renderer.DrawOverlay !=
	   nil {renderer.DrawOverlay(renderer.UserData, web_state.overlay_surface, width, height, dt)}
	kineffi.Kine_Skia_Surface_Flush(web_state.overlay_surface)
	kineffi.Kine_Skia_Surface_ClearBackdrop(web_state.overlay_surface)
	renderer.SkiaSurface = nil
	return true
}

shutdown :: proc() {
	if web_state.base_surface != nil {kineffi.Kine_Skia_Surface_Destroy(web_state.base_surface)}
	if web_state.overlay_surface !=
	   nil {kineffi.Kine_Skia_Surface_Destroy(web_state.overlay_surface)}
	if web_state.renderer != nil && web_state.renderer.Filament != nil {
		kineffi.Kine_Filament_Destroy(web_state.renderer.Filament)
		web_state.renderer.Filament = nil
	}
	web_state = {}
	sdl3.Quit()
}

close :: proc(renderer: RendererObject, running: ^bool) {
	if renderer.OnClose != nil {renderer.OnClose()}
	if running != nil {running^ = false}
}
