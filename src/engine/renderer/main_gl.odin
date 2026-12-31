#+build !js
package renderer

import "core:fmt"
import "core:strings"
import "core:time"

import kineffi "../bindings"
import sdl3 "../platform"
import profiling "../profiling"
import target "../target"
import tracy "../util/odin-tracy"
import native_compositor "compositor"

when !#config(KINE_ANDROID, false) || KINE_RENDERER_GL {

	when #config(KINE_ANDROID, false) {
		Filament_Context :: kineffi.KineFilamentContext
		Skia_Surface :: kineffi.KineSkiaSurface
	}

	// Shared with the Vulkan loop in main.odin (which is excluded on
	// Android, where only this file's loop is compiled).
	Overlay_Backdrop_Preparation :: struct {
		renderer: ^RendererObject,
		required: bool,
	}

	prepare_overlay_backdrop :: proc "c" (user: rawptr) {
		context = tracy.DefaultContext()
		state := cast(^Overlay_Backdrop_Preparation)user
		tracy.ZoneNC("Overlay Backdrop Preparation", 0x56B6C2)
		state.required =
			state.renderer.DrawOverlay != nil &&
			(state.renderer.OverlayNeedsBackdrop == nil ||
					state.renderer.OverlayNeedsBackdrop(state.renderer.UserData))

	}

	when #config(KINE_ANDROID, false) {
		RendererObject :: struct {
			KeyDown:                      proc(scancode: sdl3.Scancode),
			KeyUp:                        proc(scancode: sdl3.Scancode),
			MouseClick:                   proc(button: sdl3.MouseButtonEvent),
			OnClose:                      proc(user_data: rawptr),
			CanClose:                     proc(user_data: rawptr) -> bool,
			Step:                         proc(user_data: rawptr, delta_time: f32),
			UserData:                     rawptr,
			Draw3D:                       proc(
				user_data: rawptr,
				ctx: ^kineffi.KineFilamentContext,
				delta_time: f32,
			),
			Draw2D:                       proc(
				user_data: rawptr,
				surface: ^kineffi.KineSkiaSurface,
				width, height: i32,
				delta_time: f32,
			),
			DrawOverlay:                  proc(
				user_data: rawptr,
				surface: ^kineffi.KineSkiaSurface,
				width, height: i32,
				delta_time: f32,
			),
			DrawVRUI:                     proc(
				user_data: rawptr,
				surface: ^kineffi.KineSkiaSurface,
				width, height, panel_width, panel_height: i32,
			),
			OnEvent:                      proc(user_data: rawptr, event: sdl3.Event),
			OnResize:                     proc(user_data: rawptr, width, height: i32),
			Ready:                        bool,
			HasWorldToView:               bool,
			WorldToView:                  [12]f32,
			ActiveCamera:                 rawptr,
			SkiaSurface:                  ^kineffi.KineSkiaSurface,
			Filament:                     ^kineffi.KineFilamentContext,
			HasViewportRect:              bool,
			CameraProjection:             [3]f64,
			RenderFilament:               bool,
			ViewportRect:                 [4]i32,
			ViewportRect_Host:            bool,
			Cache2D:                      bool,
			FrameLimitFPS:                proc(user_data: rawptr) -> int,
			VSyncEnabled:                 proc(user_data: rawptr) -> bool,
			PresentPolicy:                proc(user_data: rawptr) -> u32,
			OverlayNeedsBackdrop:         proc(user_data: rawptr) -> bool,
			ViewportBackdropNeedsCapture: proc(user_data: rawptr) -> bool,
			Requested_Backend:            Backend,
			Active_Backend:               Backend,
			MouseScale:                   [2]f32,
			CurrentEvent:                 ^sdl3.Event,
			Window:                       ^sdl3.Window,
			Compositor:                   ^kineffi.KineVulkanCompositor,
			Window_Fullscreen:            bool,
			Window_Borderless:            bool,
			Window_Lock_Size:             bool,
			UI_Scale_Override:            f32,
		}
	}


	viewport_size_gl :: proc(renderer: ^RendererObject) -> (width, height: i32) {
		if renderer == nil {return 0, 0}
		if renderer.HasViewportRect {
			return renderer.ViewportRect[2], renderer.ViewportRect[3]
		}
		if renderer.Filament != nil {
			return kineffi.Kine_Filament_GetWidth(
				renderer.Filament,
			), kineffi.Kine_Filament_GetHeight(renderer.Filament)
		}
		return 0, 0
	}


	set_viewport_rect_gl :: proc(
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

		old := renderer.ViewportRect
		changed :=
			!renderer.HasViewportRect ||
			old[0] != x ||
			old[1] != y ||
			old[2] != width ||
			old[3] != height

		renderer.HasViewportRect = true
		renderer.ViewportRect = {x, y, width, height}

		if changed && renderer.Filament != nil {
			projection := renderer.CameraProjection
			if projection[0] <= 0 {projection = {60, 0.1, 1000}}
			kineffi.Kine_Filament_SetCameraPerspective(
				renderer.Filament,
				projection[0],
				f64(width) / f64(height),
				projection[1],
				projection[2],
			)
		}
		return true
	}

	update_mouse_scale_gl :: proc(renderer: ^RendererObject, window: ^sdl3.Window) -> bool {
		if renderer == nil || window == nil {return false}
		renderer.MouseScale = {1, 1}
		if !sdl3.Update_Pixel_Density(window) {return false}
		fmt.eprintln("Kinemium: pixel density ", sdl3.Pixel_Density)
		return true
	}

	apply_viewport_rect_gl :: proc(renderer: ^RendererObject) {
		if renderer.HasViewportRect && renderer.Filament != nil {
			rect := renderer.ViewportRect
			kineffi.Kine_Filament_SetViewport(
				renderer.Filament,
				rect[0],
				rect[1],
				rect[2],
				rect[3],
			)
		}
	}

	show_fatal_error_gl :: proc(message: string, window: ^sdl3.Window = nil) {
		fmt.eprintln("Kinemium: ", message, ": ", sdl3.GetError())
		title := strings.clone_to_cstring("Kinemium could not start")
		text := strings.clone_to_cstring(message)
		defer delete(title)
		defer delete(text)
		_ = sdl3.ShowSimpleMessageBox(sdl3.MessageBoxFlags{.ERROR}, title, text, window)
	}

	init_gl :: proc(
		windowName: string,
		width: i32,
		height: i32,
		renderer: ^RendererObject,
		quiet := false,
	) -> bool {
		width, height := width, height
		startup_started := time.tick_now()
		first_frame := true
		if !sdl3.Init(sdl3.INIT_VIDEO | sdl3.INIT_EVENTS | sdl3.INIT_GAMEPAD) {
			if quiet {
				fmt.eprintln("Kinemium: Failed to initialize SDL")
			} else {
				show_fatal_error_gl("Failed to initialize SDL")
			}
			return false
		}
		sdl3.Reset_UI_Scale()
		if renderer.UI_Scale_Override > 0 {
			sdl3.Set_UI_Scale(clamp(renderer.UI_Scale_Override, f32(0.5), f32(3)))
		}
		fmt.eprintln("Kinemium: UI scale ", sdl3.UI_Scale)
		defer sdl3.Quit()


		kineffi.Kine_GL_Compositor_SetDefaultAttributes()

		window_flags := sdl3.WINDOW_OPENGL | sdl3.WINDOW_HIGH_PIXEL_DENSITY
		if !renderer.Window_Lock_Size {window_flags |= sdl3.WINDOW_RESIZABLE}
		if renderer.Window_Fullscreen {window_flags |= sdl3.WINDOW_FULLSCREEN}
		if renderer.Window_Borderless {window_flags |= sdl3.WINDOW_BORDERLESS}
		window := sdl3.CreateWindow(
			strings.clone_to_cstring(windowName),
			width,
			height,
			window_flags,
		)
		if window == nil {
			if quiet {
				fmt.eprintln("Kinemium: Failed to create the OpenGL window")
			} else {
				show_fatal_error_gl("Failed to create the OpenGL window")
			}
			return false
		}
		renderer.Window = window
		defer sdl3.DestroyWindow(window)

		fmt.eprintf(
			"[Startup] SDL window created: %.1f ms after renderer entry\n",
			time.duration_milliseconds(time.tick_since(startup_started)),
		)
		_ = sdl3.GetWindowSizeInPixels(window, &width, &height)
		_ = update_mouse_scale_gl(renderer, window)

		compositor := kineffi.Kine_GL_Compositor_CreateForSDLWindow(window, width, height)
		if compositor == nil || kineffi.Kine_GL_Compositor_IsReady(compositor) == 0 {
			if quiet {
				detail := ""
				if compositor != nil {
					detail = string(kineffi.Kine_GL_Compositor_GetLastError(compositor))
				}
				fmt.eprintln("Kinemium: Failed to create the OpenGL compositor:", detail)
			} else {
				show_fatal_error_gl("Failed to create the OpenGL compositor", window)
			}
			if compositor != nil {kineffi.Kine_GL_Compositor_Destroy(compositor)}
			return false
		}
		defer kineffi.Kine_GL_Compositor_Destroy(compositor)
		report_gl_gpu()


		filament := kineffi.Kine_Filament_CreateForSDLWindowGL(window, width, height)
		if filament == nil {
			if quiet {
				fmt.eprintln("Kinemium: Failed to create the Filament OpenGL renderer")
			} else {
				show_fatal_error_gl("Failed to create the Filament OpenGL renderer", window)
			}
			return false
		}
		renderer.Active_Backend = .OpenGL
		renderer.Filament = filament
		defer {


			kineffi.Kine_Filament_Destroy(filament)
			renderer.Filament = nil
		}

		frame_width, frame_height := width, height
		resize_state: native_compositor.Resize_Settle_State
		previous_ticks := sdl3.GetTicksNS()
		server_last_draw: u64
		running := true
		drawable := true
		frame_deadline: u64
		applied_fps := -1
		motion_reader: Motion_Reader

		tracy.SetThreadName("Main/Render")

		for running {
			{
				tracy.ZoneNC("Polling Events", 0x61AFEF)
				z := profiling.Begin("Polling Events", 0x61AFEF)
				event: sdl3.Event
				poll :: proc(event: ^sdl3.Event) -> bool {return sdl3.PollEvent(event)}

				for motion_reader_next(&motion_reader, &event, target.is_editor(), poll) {
					sdl3.Gamepad_Open(event)
					if renderer.OnEvent != nil {
						renderer.OnEvent(renderer.UserData, event)
					}
					sdl3.Gamepad_Close(event)
					renderer.CurrentEvent = &event
					defer renderer.CurrentEvent = nil
					#partial switch event.type {
					case .QUIT, .WINDOW_CLOSE_REQUESTED:
						if renderer.CanClose == nil ||
						   renderer.CanClose(renderer.UserData) {running = false}
					case .KEY_DOWN:
						if renderer.KeyDown != nil {
							renderer.KeyDown(event.key.scancode)
						}
					case .KEY_UP:
						if renderer.KeyUp != nil {
							renderer.KeyUp(event.key.scancode)
						}
					case .WINDOW_DESTROYED:
						running = false
					case .MOUSE_BUTTON_DOWN:
						if renderer.MouseClick != nil {
							renderer.MouseClick(event.button)
						}
					case .WINDOW_MINIMIZED:
						drawable = false
					case .WINDOW_RESTORED:
						drawable = true
					case .WINDOW_RESIZED, .WINDOW_PIXEL_SIZE_CHANGED:
						drawable = true
					}
				}
			}

			if running &&
			   server_window_step(renderer, window, drawable, &server_last_draw, &previous_ticks) {
				continue
			}

			if !running || !drawable {
				previous_ticks = sdl3.GetTicksNS()
				sdl3.Delay(10)
				continue
			}

			pixel_width, pixel_height: i32
			_ = sdl3.GetWindowSizeInPixels(window, &pixel_width, &pixel_height)
			if pixel_width <= 0 || pixel_height <= 0 {sdl3.Delay(10); continue}
			if update_mouse_scale_gl(renderer, window) && renderer.OnResize != nil {
				renderer.OnResize(renderer.UserData, frame_width, frame_height)
			}
			if pixel_width != frame_width || pixel_height != frame_height {
				if !native_compositor.resize_settled(
					&resize_state,
					pixel_width,
					pixel_height,
					sdl3.GetTicksNS(),
				) {
					sdl3.Delay(2)
					continue
				}
				size_changed := pixel_width != frame_width || pixel_height != frame_height

				frame_width, frame_height = pixel_width, pixel_height

				_ = kineffi.Kine_GL_Compositor_Resize(compositor, frame_width, frame_height)
				kineffi.Kine_Filament_Resize(filament, frame_width, frame_height)

				if size_changed && renderer.OnResize != nil {
					renderer.OnResize(renderer.UserData, frame_width, frame_height)
				}

				previous_ticks = sdl3.GetTicksNS()
			}

			pending_deadline: u64
			frame_interval: u64
			{
				// Frame-rate cap only; VSync (swap interval) is not
				// changed live on the GL path.
				fps := 0
				if renderer.FrameLimitFPS != nil {
					fps = renderer.FrameLimitFPS(renderer.UserData)
				}
				if fps != applied_fps {
					applied_fps = fps
					kineffi.Kine_Filament_SetTargetFrameRate(filament, f32(fps))
					kineffi.Kine_GL_Compositor_SetFrameRate(compositor, f32(fps))
				}
				refresh := kineffi.Kine_Filament_GetDisplayRefreshRate(filament)
				if refresh >= 20 && f32(fps) >= refresh * 0.97 && f32(fps) <= refresh * 1.03 {
					when #config(KINE_ANDROID, false) {fps = 0}
				}
				frame_interval = native_compositor.frame_interval_ns(fps)
				if frame_interval > 0 {
					wait_ns := native_compositor.frame_wait_ns(sdl3.GetTicksNS(), frame_deadline)
					if wait_ns > 0 {
						if wait_ns > 1_000_000 {
							sdl3.DelayPrecise(wait_ns - 500_000)
						} else {
							sdl3.DelayPrecise(wait_ns)
						}
					}
					pending_deadline = native_compositor.next_frame_deadline(
						frame_deadline,
						sdl3.GetTicksNS(),
						frame_interval,
					)
				} else {
					frame_deadline = 0
				}
			}

			if !renderer.ViewportRect_Host {
				set_viewport_rect_gl(renderer, 0, 0, frame_width, frame_height, false)
			}
			sdl3.update_ui_safe_area(window)

			now := sdl3.GetTicksNS()
			delta_time := min(f32(now - previous_ticks) / 1_000_000_000.0, 0.1)
			previous_ticks = now
			renderer.SkiaSurface = nil

			{
				tracy.ZoneNC("Engine Step", 0xD08770)
				z := profiling.Begin("Engine Step", 0xD08770)
				if renderer.Step != nil {
					renderer.Step(renderer.UserData, delta_time)
				}
			}

			base_surface := kineffi.Kine_GL_Compositor_BeginFrame(compositor)
			if base_surface == nil {
				fmt.eprintf(
					"OpenGL frame acquisition failed: %s\n",
					kineffi.Kine_GL_Compositor_GetLastError(compositor),
				)
				break
			}

			kineffi.Kine_Skia_Surface_Clear(
				cast(^kineffi.KineSkiaSurface)base_surface,
				20,
				28,
				41,
				255,
			)

			renderer.SkiaSurface = cast(^kineffi.KineSkiaSurface)base_surface
			if renderer.ViewportBackdropNeedsCapture != nil &&
			   renderer.ViewportBackdropNeedsCapture(renderer.UserData) {
				if backdrop := kineffi.Kine_GL_Compositor_GetBackdropSurface(compositor);
				   backdrop != nil {
					kineffi.Kine_Skia_Surface_SetBackdropFromSurface(
						renderer.SkiaSurface,
						cast(^kineffi.KineSkiaSurface)backdrop,
					)
				}
			} else {
				kineffi.Kine_Skia_Surface_ClearBackdrop(renderer.SkiaSurface)
			}

			if renderer.Draw2D != nil {
				renderer.Draw2D(
					renderer.UserData,
					renderer.SkiaSurface,
					frame_width,
					frame_height,
					delta_time,
				)
			}
			kineffi.Kine_Skia_Surface_ClearBackdrop(renderer.SkiaSurface)

			if renderer.Draw3D != nil {
				renderer.Draw3D(renderer.UserData, filament, delta_time)
			}

			kineffi.Kine_Skia_Surface_Flush(renderer.SkiaSurface)
			renderer.SkiaSurface = nil
			apply_viewport_rect_gl(renderer)

			rendered_3d := renderer.RenderFilament && renderer.HasViewportRect
			backdrop_preparation := Overlay_Backdrop_Preparation {
				renderer = renderer,
			}
			if rendered_3d || kineffi.Kine_Filament_Viewport_HasWork(filament) {
				kineffi.Kine_Filament_Viewport_RenderFrameWithCpuWork(
					filament,
					delta_time,
					rendered_3d,
					prepare_overlay_backdrop,
					&backdrop_preparation,
				)
			}
			if rendered_3d {
				rect := renderer.ViewportRect
				kineffi.Kine_GL_Compositor_SetViewportRect(
					compositor,
					rect[0],
					rect[1],
					rect[2],
					rect[3],
				)
				kineffi.Kine_GL_Compositor_SetSceneTexture(
					compositor,
					u32(kineffi.Kine_Filament_GetColorTextureId(filament)),
					frame_width,
					frame_height,
				)
			} else {
				kineffi.Kine_GL_Compositor_SetSceneTexture(
					compositor,
					0,
					frame_width,
					frame_height,
				)
			}

			if renderer.DrawOverlay != nil {
				overlay_surface := kineffi.Kine_GL_Compositor_BeginOverlay(compositor)
				if overlay_surface != nil {
					skia_overlay := cast(^kineffi.KineSkiaSurface)overlay_surface
					needs_backdrop :=
						backdrop_preparation.required if rendered_3d else (renderer.OverlayNeedsBackdrop == nil || renderer.OverlayNeedsBackdrop(renderer.UserData))
					if needs_backdrop {
						backdrop_source: ^kineffi.KineSkiaSurface
						if rendered_3d {
							backdrop_source = cast(^kineffi.KineSkiaSurface)kineffi.Kine_GL_Compositor_BeginBackdrop(
								compositor,
							)
						} else {
							backdrop_source = cast(^kineffi.KineSkiaSurface)base_surface
						}
						if backdrop_source != nil {
							kineffi.Kine_Skia_Surface_SetBackdropFromSurface(
								skia_overlay,
								backdrop_source,
							)
						}
					}

					renderer.SkiaSurface = skia_overlay

					renderer.DrawOverlay(
						renderer.UserData,
						renderer.SkiaSurface,
						frame_width,
						frame_height,
						delta_time,
					)

					if needs_backdrop {kineffi.Kine_Skia_Surface_ClearBackdrop(skia_overlay)}
					kineffi.Kine_Skia_Surface_Flush(renderer.SkiaSurface)
					renderer.SkiaSurface = nil
				}
			}

			if kineffi.Kine_GL_Compositor_EndFrame(compositor) == 0 {
				fmt.eprintf(
					"OpenGL presentation failed: %s\n",
					kineffi.Kine_GL_Compositor_GetLastError(compositor),
				)
				break
			}
			if frame_interval > 0 && pending_deadline != 0 {
				frame_deadline = pending_deadline
			}
			if first_frame {
				first_frame = false
				fmt.eprintf(
					"[Startup] first frame presented: %.1f ms after renderer entry\n",
					time.duration_milliseconds(time.tick_since(startup_started)),
				)
			}
			renderer.Ready = true
			renderer.SkiaSurface = nil
			if rendered_3d {
				kineffi.Kine_Filament_ReportFrameTiming(
					filament,
					f32(sdl3.GetTicksNS() - now) / 1_000_000_000.0,
					0,
				)
			}

			tracy.FrameMark()
		}

		if renderer.OnClose != nil {
			renderer.OnClose(renderer.UserData)
		}
		return true
	}

	close_gl :: proc(renderer: RendererObject, running: ^bool) {
		renderer.OnClose(renderer.UserData)
		running^ = false
	}


	when #config(KINE_ANDROID, false) {
		init :: proc(windowName: string, width: i32, height: i32, renderer: ^RendererObject) {
			_ = init_gl(windowName, width, height, renderer, false)
		}
		close :: close_gl
		viewport_size :: viewport_size_gl
		set_viewport_rect :: set_viewport_rect_gl
		update_mouse_scale :: update_mouse_scale_gl
		apply_viewport_rect :: apply_viewport_rect_gl
		show_fatal_error :: show_fatal_error_gl
	}

}
