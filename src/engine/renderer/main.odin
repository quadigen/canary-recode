#+build !js
package renderer

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:time"

import kineffi "../bindings"
import crash "../crash"
import sdl3 "../platform"
import profiling "../profiling"
import target "../target"
import tracy "../util/odin-tracy"
import native_compositor "compositor"


KINE_RENDERER_GL :: #config(KINE_RENDERER_GL, false)

// Backend selects which rendering loop owns the window. Desktop builds
// compile both loops and dispatch at startup (see init); Android builds
// compile only the OpenGL loop. Switching backends requires a restart.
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

when !#config(KINE_ANDROID, false) {
	poll_sdl_event :: proc(event: ^sdl3.Event) -> bool {
		tracy.ZoneNC("SDL PollEvent", 0x61AFEF)
		return sdl3.PollEvent(event)
	}

	Filament_Profile_State :: struct {
		zones:   [8]tracy.ZoneCtx,
		metrics: [8]profiling.Zone,
		depth:   int,
	}

	filament_profile_callback :: proc "c" (user: rawptr, phase: cstring, begin: bool) {
		context = tracy.DefaultContext()
		state := cast(^Filament_Profile_State)user
		if state == nil {return}
		if begin {

			if state.depth >= 0 && state.depth < len(state.zones) {
				when tracy.TRACY_ENABLE {state.zones[state.depth] = tracy.ZoneBegin(true, 0, string(phase), 0xC678DD)}
				state.metrics[state.depth] = profiling.Begin_Manual(string(phase), 0xC678DD)
			}
			state.depth += 1
		} else if state.depth > 0 {
			state.depth -= 1
			if state.depth < len(state.zones) {
				when tracy.TRACY_ENABLE {tracy.ZoneEnd(state.zones[state.depth])}
				profiling.End(state.metrics[state.depth])
			}
		}
	}


	Filament_Context :: kineffi.KineFilamentContext
	Skia_Surface :: kineffi.KineSkiaSurface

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
		BackgroundPlaytest:           proc(user_data: rawptr) -> bool,
		UnfocusedFPS:                 proc(user_data: rawptr) -> int,
		FocusRecoveryDelayMS:         proc(user_data: rawptr) -> int,
		FrameLimitFPS:                proc(user_data: rawptr) -> int,
		VSyncEnabled:                 proc(user_data: rawptr) -> bool,
		PresentPolicy:                proc(user_data: rawptr) -> u32,
		Requested_Backend:            Backend,
		Active_Backend:               Backend,
		OverlayNeedsBackdrop:         proc(user_data: rawptr) -> bool,
		ViewportBackdropNeedsCapture: proc(user_data: rawptr) -> bool,
		FrameMaintenance:             proc(user_data: rawptr, budget_ns: u64),
		MouseScale:                   [2]f32,
		CurrentEvent:                 ^sdl3.Event,
		Window:                       ^sdl3.Window,
		Compositor:                   ^kineffi.KineVulkanCompositor,
		Window_Fullscreen:            bool,
		Window_Borderless:            bool,
		Window_Lock_Size:             bool,
		UI_Scale_Override:            f32,
	}


	viewport_size :: proc(renderer: ^RendererObject) -> (width, height: i32) {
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


	update_mouse_scale :: proc(renderer: ^RendererObject, window: ^sdl3.Window) {
		if renderer == nil || window == nil {return}

		pixel_width, pixel_height: i32
		if !sdl3.GetWindowSizeInPixels(window, &pixel_width, &pixel_height) {return}

		logical_width, logical_height: i32
		if !sdl3.GetWindowSize(window, &logical_width, &logical_height) {return}
		if logical_width <= 0 || logical_height <= 0 {return}

		scale := [2]f32 {
			f32(pixel_width) / f32(logical_width),
			f32(pixel_height) / f32(logical_height),
		}
		if renderer.MouseScale == scale {return}

		renderer.MouseScale = scale
		fmt.eprintln(
			"Kinemium: mouse density ",
			scale[0],
			"x",
			scale[1],
			" (logical ",
			logical_width,
			"x",
			logical_height,
			", pixels ",
			pixel_width,
			"x",
			pixel_height,
			")",
		)
	}

	apply_viewport_rect :: proc(renderer: ^RendererObject) {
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

	show_fatal_error :: proc(message: string, window: ^sdl3.Window = nil) {
		fmt.eprintln("Kinemium: ", message, ": ", sdl3.GetError())
		title := strings.clone_to_cstring("Kinemium could not start")
		text := strings.clone_to_cstring(message)
		defer delete(title)
		defer delete(text)
		_ = sdl3.ShowSimpleMessageBox(sdl3.MessageBoxFlags{.ERROR}, title, text, window)
	}

	init_vulkan :: proc(
		windowName: string,
		width: i32,
		height: i32,
		renderer: ^RendererObject,
		quiet := false,
	) -> bool {
		renderer.Active_Backend = .Vulkan
		width, height := width, height
		startup_started := time.tick_now()
		first_frame := true
		_ = sdl3.SetAppMetadata("Kinemium", "", "kinemium")
		if !sdl3.Init(sdl3.INIT_VIDEO | sdl3.INIT_EVENTS | sdl3.INIT_GAMEPAD) {
			if quiet {
				fmt.eprintln("Kinemium: Failed to initialize SDL")
			} else {
				show_fatal_error("Failed to initialize SDL")
			}
			return false
		}
		sdl3.Reset_UI_Scale()
		if renderer.UI_Scale_Override > 0 {
			sdl3.UI_Scale = clamp(renderer.UI_Scale_Override, f32(0.5), f32(3))
		}
		defer sdl3.Quit()

		name := strings.clone_to_cstring(windowName)
		defer delete(name)

		window_flags := sdl3.WINDOW_VULKAN
		if !renderer.Window_Lock_Size {window_flags |= sdl3.WINDOW_RESIZABLE}
		if renderer.Window_Fullscreen {window_flags |= sdl3.WINDOW_FULLSCREEN}
		if renderer.Window_Borderless {window_flags |= sdl3.WINDOW_BORDERLESS}
		window := sdl3.CreateWindow(name, width, height, window_flags)

		renderer.Window = window
		defer {
			renderer.Window = nil
		}

		if window == nil {
			if quiet {
				fmt.eprintln("Kinemium: Failed to create the Vulkan window")
			} else {
				show_fatal_error("Failed to create the Vulkan window")
			}
			return false
		}
		defer sdl3.DestroyWindow(window)
		fmt.eprintf(
			"[Startup] SDL window created: %.1f ms after renderer entry\n",
			time.duration_milliseconds(time.tick_since(startup_started)),
		)
		_ = sdl3.GetWindowSizeInPixels(window, &width, &height)

		use_native_compositor := !#config(KINE_ANDROID, false)
		window_id := u32(sdl3.GetWindowID(window))
		if renderer.PresentPolicy != nil {
			native_compositor.Set_Swapchain_Present_Policy(
				native_compositor.Present_Policy(renderer.PresentPolicy(renderer.UserData)),
			)
		} else if env_present := os.get_env("KINE_VULKAN_PRESENT", context.temp_allocator);
		   env_present != "" {
			if env_policy, env_ok := native_compositor.parse_present_policy(env_present); env_ok {
				native_compositor.Set_Swapchain_Present_Policy(env_policy)
			}
		} else if renderer.VSyncEnabled != nil && renderer.VSyncEnabled(renderer.UserData) {
			native_compositor.Set_Swapchain_Present_Policy(.Fifo)
		}
		native_swapchain_registered :=
			use_native_compositor &&
			native_compositor.register_swapchain(
				window_id,
				os.get_env("KINE_VULKAN_OFFSCREEN", context.temp_allocator) == "1",
			)
		if use_native_compositor && !native_swapchain_registered {
			if quiet {
				fmt.eprintln("Kinemium: Odin compositor registration failed")
			} else {
				show_fatal_error("Odin compositor registration failed", window)
			}
			return false
		}
		filament := kineffi.Kine_Filament_CreateForVulkanCompositorWindow(window, width, height)
		if native_swapchain_registered {native_compositor.unregister_swapchain(window_id)}
		if filament == nil {
			if quiet {
				fmt.eprintln("Kinemium: Failed to create the Filament Vulkan renderer")
			} else {
				show_fatal_error("Failed to create the Filament Vulkan renderer", window)
			}
			return false
		}
		defer kineffi.Kine_Filament_Destroy(filament)

		renderer.Filament = filament
		renderer.Ready = false
		renderer.HasWorldToView = false
		defer {
			renderer.Ready = false
			renderer.HasWorldToView = false
			renderer.SkiaSurface = nil
			renderer.Filament = nil
			renderer.Compositor = nil
		}

		compositor := cast(^kineffi.KineVulkanCompositor)kineffi.Kine_Filament_GetVulkanCompositor(
			filament,
		)
		if compositor == nil || kineffi.Kine_VulkanCompositor_IsReady(compositor) == 0 {
			if quiet {
				fmt.eprintln("Kinemium: Failed to create the Vulkan compositor")
			} else {
				show_fatal_error("Failed to create the Vulkan compositor", window)
			}
			return false
		}
		if use_native_compositor &&
		   kineffi.Kine_VulkanCompositor_UsesOdinBackend(compositor) == 0 {
			if quiet {
				fmt.eprintln(
					"Kinemium: The Vulkan renderer did not initialize the Odin compositor",
				)
			} else {
				show_fatal_error(
					"The Vulkan renderer did not initialize the Odin compositor",
					window,
				)
			}
			return false
		}
		renderer.Compositor = compositor
		report_vulkan_gpu(compositor)
		wsi: native_compositor.Backend
		if use_native_compositor {
			if !native_compositor.attach(&wsi, compositor) {
				if quiet {
					fmt.eprintln("Kinemium: Failed to attach Odin Vulkan presentation")
				} else {
					show_fatal_error("Failed to attach Odin Vulkan presentation", window)
				}
				return false
			}
			fmt.eprintln("[Kine] Odin compositor and Vulkan presentation enabled")
		}
		if kineffi.Kine_VulkanCompositor_IsOffscreen(compositor) == 0 {
			images := kineffi.Kine_VulkanCompositor_GetSwapchainImages(compositor, nil, 0)
			if images > 0 {crash.set_swapchain_image_count(images)}
		}
		defer {
			native_compositor.detach(&wsi)
			profiling.record_present_metrics({})
			profiling.latest_render_work = {}
			profiling.latest_queue_stages = {}
			profiling.latest_queue_detail = {}
		}

		running := true
		drawable := true
		frame_width, frame_height := width, height
		requested_width, requested_height := width, height
		resize_state: native_compositor.Resize_Settle_State
		previous_ticks := sdl3.GetTicksNS()
		background_fps := 10
		background_override := -1
		if value := os.get_env("KINE_PLAYTEST_BACKGROUND_FPS", context.temp_allocator);
		   value != "" {
			if parsed, ok := strconv.parse_int(value); ok && parsed >= 0 && parsed <= 240 {
				background_override = parsed
			}
		}
		last_background_frame: u64
		was_unfocused := false
		focus_restored_at: u64
		frame_deadline: u64
		applied_policy := native_compositor.Present_Policy.Performance
		vsync_applied := false

		tracy.SetThreadName("Main/Render")

		for running {
			{
				tracy.ZoneNC("Polling Events", 0x61AFEF)
				z := profiling.Begin("Polling Events", 0x61AFEF)
				event, next: sdl3.Event
				has_event := poll_sdl_event(&event)
				for has_event {
					has_event = false
					coalesce_motion := event.type == .MOUSE_MOTION && target.is_editor()
					if coalesce_motion {

						for poll_sdl_event(&next) {
							if next.type != .MOUSE_MOTION ||
							   next.motion.windowID != event.motion.windowID ||
							   next.motion.which != event.motion.which ||
							   next.motion.state != event.motion.state {
								has_event = true
								break
							}
							next.motion.xrel += event.motion.xrel
							next.motion.yrel += event.motion.yrel
							event = next
						}
					}
					event_zone := tracy.ZoneNC("Dispatch SDL Event", 0x61AFEF)
					tracy.ZoneValue(event_zone, u64(event.type))
					sdl3.Gamepad_Open(event)
					if renderer.OnEvent != nil {
						renderer.OnEvent(renderer.UserData, event)
					}
					sdl3.Gamepad_Close(event)
					renderer.CurrentEvent = &event
					defer renderer.CurrentEvent = nil
					#partial switch event.type {
					case .QUIT:
						if renderer.CanClose == nil ||
						   renderer.CanClose(renderer.UserData) {running = false}
					case .WINDOW_CLOSE_REQUESTED:
						if event.window.windowID == sdl3.GetWindowID(window) &&
						   (renderer.CanClose == nil || renderer.CanClose(renderer.UserData)) {
							running = false
						}
					case .KEY_DOWN:
						if renderer.KeyDown != nil {
							renderer.KeyDown(event.key.scancode)
						}
					case .KEY_UP:
						if renderer.KeyUp != nil {
							renderer.KeyUp(event.key.scancode)
						}
					case .WINDOW_DESTROYED:
						if event.window.windowID == sdl3.GetWindowID(window) {running = false}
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
					renderer.CurrentEvent = nil
					if has_event {
						event = next
					} else if !coalesce_motion {
						has_event = poll_sdl_event(&event)
					}
				}
			}

			if kineffi.Kine_VulkanCompositor_IsDeviceLost(compositor) != 0 {
				fmt.eprintln(
					"[Kine] Vulkan device lost; stopping renderer to avoid repeated GPU submissions",
				)
				break
			}

			if !running || !drawable {
				previous_ticks = sdl3.GetTicksNS()
				sdl3.Delay(10)
				continue
			}

			when !#config(KINE_ANDROID, false) {
				desired_policy: native_compositor.Present_Policy
				if renderer.PresentPolicy != nil {
					desired_policy = native_compositor.Present_Policy(
						renderer.PresentPolicy(renderer.UserData),
					)
				} else if env_present := os.get_env("KINE_VULKAN_PRESENT", context.temp_allocator);
				   env_present != "" {
					desired_policy, _ = native_compositor.parse_present_policy(env_present)
				} else {
					desired_policy = native_compositor.Present_Policy.Performance
					if renderer.VSyncEnabled != nil && renderer.VSyncEnabled(renderer.UserData) {
						desired_policy = native_compositor.Present_Policy.Fifo
					}
				}
				if !vsync_applied {
					applied_policy = desired_policy
					vsync_applied = true
				}
				if desired_policy != applied_policy {
					kineffi.Kine_VulkanCompositor_SetPresentPolicy(compositor, u32(desired_policy))
					applied_policy = desired_policy
					frame_deadline = 0
				}
			}

			when !#config(KINE_ANDROID, false) {
				if target.is_editor() {
					fps := background_fps
					if renderer.UnfocusedFPS != nil {
						fps = renderer.UnfocusedFPS(renderer.UserData)
					}
					if background_override >= 0 {fps = background_override}
					unfocused := sdl3.GetKeyboardFocus() != window
					now := sdl3.GetTicksNS()
					if unfocused {
						focus_restored_at = 0
					} else if was_unfocused {

						last_background_frame = 0
						previous_ticks = now
						focus_restored_at = now
					}
					was_unfocused = unfocused
					recovery_ms := 0
					if renderer.FocusRecoveryDelayMS != nil {
						recovery_ms = renderer.FocusRecoveryDelayMS(renderer.UserData)
					}
					recovering :=
						!unfocused &&
						focus_restored_at != 0 &&
						recovery_ms > 0 &&
						now >= focus_restored_at &&
						now - focus_restored_at < u64(recovery_ms) * 1_000_000
					if fps > 0 && (unfocused || recovering) {
						delay := native_compositor.background_frame_delay(
							now,
							last_background_frame,
							fps,
						)
						if delay > 0 {
							sdl3.Delay(delay)
							continue
						}
						last_background_frame = now
					} else {
						last_background_frame = 0
						focus_restored_at = 0
					}
				}
			}

			pixel_width, pixel_height: i32
			_ = sdl3.GetWindowSizeInPixels(window, &pixel_width, &pixel_height)
			if pixel_width <= 0 || pixel_height <= 0 {sdl3.Delay(10); continue}
			if pixel_width != requested_width ||
			   pixel_height != requested_height ||
			   kineffi.Kine_VulkanCompositor_NeedsResize(compositor) != 0 {
				if !native_compositor.resize_settled(
					&resize_state,
					pixel_width,
					pixel_height,
					sdl3.GetTicksNS(),
				) {
					sdl3.Delay(2)
					continue
				}
				kineffi.Kine_Filament_Resize(filament, pixel_width, pixel_height)
				if use_native_compositor &&
				   kineffi.Kine_VulkanCompositor_UsesOdinBackend(compositor) == 0 {
					show_fatal_error("Odin compositor unavailable after Vulkan resize", window)
					break
				}
				if kineffi.Kine_VulkanCompositor_NeedsResize(compositor) != 0 ||
				   kineffi.Kine_VulkanCompositor_IsReady(compositor) == 0 {
					fmt.eprintf(
						"Vulkan resize failed: %s\n",
						kineffi.Kine_VulkanCompositor_GetLastError(compositor),
					)
					previous_ticks = sdl3.GetTicksNS()
					native_compositor.resize_restart(&resize_state, sdl3.GetTicksNS())
					sdl3.Delay(10)
					continue
				}

				info: kineffi.KineVulkanCompositorInfo
				_ = kineffi.Kine_VulkanCompositor_GetInfo(compositor, &info)
				size_changed := i32(info.width) != frame_width || i32(info.height) != frame_height
				frame_width, frame_height = i32(info.width), i32(info.height)
				requested_width, requested_height = pixel_width, pixel_height

				if size_changed && renderer.OnResize != nil {
					renderer.OnResize(renderer.UserData, frame_width, frame_height)
				}

				previous_ticks = sdl3.GetTicksNS()
			}


			pending_deadline: u64
			frame_interval: u64
			{
				fps := 0
				if renderer.FrameLimitFPS != nil {
					fps = renderer.FrameLimitFPS(renderer.UserData)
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
				set_viewport_rect(renderer, 0, 0, frame_width, frame_height, false)
			}
			update_mouse_scale(renderer, window)

			now := sdl3.GetTicksNS()
			delta_time := min(f32(now - previous_ticks) / 1_000_000_000.0, 0.1)
			previous_ticks = now
			renderer.SkiaSurface = nil
			xr_active := false
			when ODIN_OS == .Linux && !#config(KINE_ANDROID, false) {
				kineffi.Kine_Filament_XR_Poll(filament)
				xr_active = kineffi.Kine_Filament_XR_Active(filament)
			}

			{
				tracy.ZoneNC("Engine Step", 0xD08770)
				z := profiling.Begin("Engine Step", 0xD08770)
				if renderer.Step != nil {
					renderer.Step(renderer.UserData, delta_time)
				}
			}

			frame_profile: Filament_Profile_State
			capture_native := tracy.TRACY_ENABLE || profiling.is_collection_enabled()
			if capture_native {
				kineffi.Kine_VulkanCompositor_SetFrameProfileCallback(
					compositor,
					filament_profile_callback,
					&frame_profile,
				)
			}
			defer {if capture_native {kineffi.Kine_VulkanCompositor_SetFrameProfileCallback(compositor, nil, nil)}}
			base_surface: rawptr
			{
				tracy.ZoneNC("Vulkan BeginFrame", 0x56B6C2)
				z := profiling.Begin("Vulkan BeginFrame", 0x56B6C2)
				base_surface = kineffi.Kine_VulkanCompositor_BeginFrame(compositor)
				if base_surface == nil {
					if kineffi.Kine_VulkanCompositor_IsDeviceLost(compositor) != 0 {
						fmt.eprintln(
							"[Kine] Vulkan device lost during acquisition; stopping renderer",
						)
						break
					}
					if kineffi.Kine_VulkanCompositor_NeedsResize(compositor) != 0 {continue}
					error := kineffi.Kine_VulkanCompositor_GetLastError(compositor)
					fmt.eprintf("Vulkan frame acquisition failed: %s\n", error)
					previous_ticks = sdl3.GetTicksNS()
					sdl3.Delay(10)
					continue
				}
			}

			{
				tracy.ZoneNC("Skia Clear", 0xA3BE8C)
				z := profiling.Begin("Skia Clear", 0xA3BE8C)
				kineffi.Kine_Skia_Surface_Clear(
					cast(^kineffi.KineSkiaSurface)base_surface,
					20,
					28,
					41,
					255,
				)
			}

			renderer.SkiaSurface = cast(^kineffi.KineSkiaSurface)base_surface
			if renderer.ViewportBackdropNeedsCapture != nil &&
			   renderer.ViewportBackdropNeedsCapture(renderer.UserData) {
				kineffi.Kine_VulkanCompositor_SetBackdropFromLastOverlay(
					compositor,
					renderer.SkiaSurface,
				)
			} else {
				kineffi.Kine_Skia_Surface_ClearBackdrop(renderer.SkiaSurface)
			}

			{
				tracy.ZoneNC("Draw2D", 0x61AFEF)
				z := profiling.Begin("Draw2D", 0x61AFEF)
				if renderer.Draw2D != nil {
					renderer.Draw2D(
						renderer.UserData,
						renderer.SkiaSurface,
						frame_width,
						frame_height,
						delta_time,
					)
				}
			}
			kineffi.Kine_Skia_Surface_ClearBackdrop(renderer.SkiaSurface)

			{
				tracy.ZoneNC("Draw3D", 0x98C379)
				z := profiling.Begin("Draw3D", 0x98C379)
				if renderer.Draw3D != nil {
					renderer.Draw3D(renderer.UserData, filament, delta_time)
				}
			}


			renderer.SkiaSurface = nil
			apply_viewport_rect(renderer)

			world_eligible := renderer.RenderFilament && renderer.HasViewportRect
			world_3d := world_eligible


			rendered_3d := world_3d || kineffi.Kine_Filament_Viewport_HasWork(filament)
			when ODIN_OS == .Linux && !#config(KINE_ANDROID, false) {
				if xr_active && !rendered_3d {
					kineffi.Kine_Filament_XR_IdleFrame(filament)
				}
			}
			backdrop_preparation := Overlay_Backdrop_Preparation {
				renderer = renderer,
			}
			if rendered_3d {
				tracy.ZoneNC("Filament RenderFrame", 0xC678DD)
				z := profiling.Begin("Filament RenderFrame", 0xC678DD)
				if capture_native {
					kineffi.Kine_Filament_SetFrameProfileCallback(
						filament,
						filament_profile_callback,
						&frame_profile,
					)
				}
				kineffi.Kine_Filament_Viewport_RenderFrameWithCpuWork(
					filament,
					delta_time,
					world_3d,
					prepare_overlay_backdrop,
					&backdrop_preparation,
				)
				if capture_native {kineffi.Kine_Filament_SetFrameProfileCallback(filament, nil, nil)}
				if profiling.is_collection_enabled() {
					frame_id: u32
					gpu_ns: u64
					if kineffi.Kine_Filament_GetLatestGpuFrameTime(
						filament,
						&frame_id,
						&gpu_ns,
					) {profiling.record_gpu_frame(frame_id, gpu_ns)}
				}
			}

			viewport_backdrop_source: ^kineffi.KineSkiaSurface = nil
			if renderer.DrawOverlay != nil {
				tracy.ZoneNC("Overlay", 0xE06C75)
				z := profiling.Begin("Overlay", 0xE06C75)

				overlay_surface: rawptr
				{
					tracy.ZoneNC("Vulkan Overlay Acquire", 0x56B6C2)
					zone := profiling.Begin("Vulkan Overlay Acquire", 0x56B6C2)
					overlay_surface = kineffi.Kine_VulkanCompositor_BeginOverlay(compositor)
				}
				if overlay_surface != nil {
					skia_overlay := cast(^kineffi.KineSkiaSurface)overlay_surface
					needs_backdrop :=
						backdrop_preparation.required if rendered_3d else (renderer.OverlayNeedsBackdrop == nil || renderer.OverlayNeedsBackdrop(renderer.UserData))
					if needs_backdrop {
						zone := profiling.Begin("Vulkan Backdrop Snapshot", 0x56B6C2)
						kineffi.Kine_Skia_Surface_SetBackdropFromSurface(
							skia_overlay,
							skia_overlay if rendered_3d else cast(^kineffi.KineSkiaSurface)base_surface,
						)
						if rendered_3d {
							viewport_backdrop_source = skia_overlay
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
					renderer.SkiaSurface = nil
				}
			}

			when ODIN_OS == .Linux && !#config(KINE_ANDROID, false) {
				if renderer.DrawVRUI != nil {
					panel_width, panel_height: i32
					surface: ^kineffi.KineSkiaSurface
					if xr_active {
						surface = kineffi.Kine_Filament_XR_BeginUI(
							filament,
							frame_width,
							frame_height,
							&panel_width,
							&panel_height,
						)
					}
					renderer.DrawVRUI(
						renderer.UserData,
						surface,
						frame_width,
						frame_height,
						panel_width,
						panel_height,
					)
				}
				if xr_active {kineffi.Kine_Filament_XR_FinishFrame(filament)}
			}

			present_ok: bool
			present_started := sdl3.GetTicksNS()
			begin_present_wait := kineffi.Kine_VulkanCompositor_GetPresentWaitNs(compositor)
			{
				tracy.ZoneNC("Vulkan Present", 0xD19A66)
				z := profiling.Begin("Vulkan Present", 0xD19A66)
				present_ok = kineffi.Kine_VulkanCompositor_EndFrame(compositor) != 0
			}
			if !present_ok {
				if kineffi.Kine_VulkanCompositor_IsDeviceLost(compositor) != 0 {
					fmt.eprintln(
						"[Kine] Vulkan device lost during presentation; stopping renderer",
					)
					break
				}
				error := kineffi.Kine_VulkanCompositor_GetLastError(compositor)
				fmt.eprintf("Vulkan presentation failed: %s\n", error)

				if kineffi.Kine_VulkanCompositor_NeedsResize(compositor) != 0 {
					continue
				}

				previous_ticks = sdl3.GetTicksNS()
				sdl3.Delay(10)
				continue
			}
			if viewport_backdrop_source != nil {
				kineffi.Kine_VulkanCompositor_SetLastViewportBackdropSource(
					compositor,
					viewport_backdrop_source,
				)
			}
			if rendered_3d && world_3d && !xr_active {
				finished := sdl3.GetTicksNS()
				kineffi.Kine_Filament_ReportFrameTiming(
					filament,
					f32(finished - now) / 1_000_000_000.0,
					frame_pressure_seconds(
						compositor,
						kineffi.Kine_Filament_GetDisplayRefreshRate(filament),
						finished - present_started + begin_present_wait,
					),
				)
			}
			if rendered_3d && world_3d && !xr_active && renderer.FrameMaintenance != nil {
				hz := kineffi.Kine_Filament_GetDisplayRefreshRate(filament)
				if hz >= 20 && hz <= 1000 {
					frame_budget := u64(1_000_000_000.0 / f64(hz))
					elapsed := sdl3.GetTicksNS() - now
					if elapsed + 500_000 < frame_budget {
						budget := min(u64(450_000), (frame_budget - elapsed - 500_000) / 2)
						renderer.FrameMaintenance(renderer.UserData, budget)
					}
				}
			}
			if profiling.is_collection_enabled() {
				if wsi.attached {
					completed, call_ns := native_compositor.present_latest(&wsi.presentation)
					hits, misses: u64
					kineffi.Kine_VulkanCompositor_GetPrefetchStats(compositor, &hits, &misses)
					profiling.record_present_metrics(
						{
							completed = completed,
							call_ns = call_ns,
							drain_ns = kineffi.Kine_VulkanCompositor_GetPresentWaitNs(compositor),
							prefetch_hits = hits,
							prefetch_misses = misses,
							active = true,
							asynchronous = wsi.presentation.worker != nil,
						},
					)
				}
				queue_id, queue_ns: u64
				if kineffi.Kine_VulkanCompositor_GetLatestQueueTiming(
					   compositor,
					   &queue_id,
					   &queue_ns,
				   ) !=
				   0 {
					profiling.record_queue_frame(queue_id, queue_ns)
				}
				stages: profiling.Queue_Stages
				if kineffi.Kine_VulkanCompositor_GetLatestQueueStages(
					   compositor,
					   &stages.id,
					   &stages.base_ns,
					   &stages.render_ns,
				   ) !=
				   0 {
					profiling.latest_queue_stages = stages
				} else {
					profiling.latest_queue_stages = {}
				}
				detail: profiling.Queue_Detail
				if kineffi.Kine_VulkanCompositor_GetLatestQueueDetail(
					   compositor,
					   &detail.id,
					   &detail.filament_ns,
					   &detail.overlay_ns,
				   ) !=
				   0 {
					profiling.latest_queue_detail = detail
				} else {
					profiling.latest_queue_detail = {}
				}
			}
			if profiling.is_collection_enabled() {
				handles, pages: u32
				renders: u64
				kineffi.Kine_Filament_Viewport_Stats(filament, &handles, &pages, &renders)
				profiling.record_render_work(
					world_3d,
					world_eligible,
					handles,
					pages,
					renders,
					kineffi.Kine_Filament_Viewport_ReusedRenders(filament),
					kineffi.Kine_Filament_Viewport_PersistentReuses(filament),
				)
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

			tracy.FrameMark()
		}

		if renderer.OnClose != nil {
			renderer.OnClose(renderer.UserData)
		}
		return true
	}

	// init dispatches to the requested backend loop. On desktop both loops
	// are compiled in; an OpenGL start that fails falls back to Vulkan.
	init :: proc(windowName: string, width: i32, height: i32, renderer: ^RendererObject) {
		if renderer.Requested_Backend == .OpenGL {
			if init_gl(windowName, width, height, renderer, true) {return}
			fmt.eprintln("[Kine] OpenGL renderer unavailable; falling back to Vulkan")
			_ = init_vulkan(windowName, width, height, renderer, false)
			return
		}
		if init_vulkan(windowName, width, height, renderer, true) {return}
		fmt.eprintln("[Kine] Vulkan renderer unavailable; falling back to OpenGL")
		_ = init_gl(windowName, width, height, renderer, false)
	}

	close :: proc(renderer: RendererObject, running: ^bool) {
		renderer.OnClose(renderer.UserData)
		running^ = false
	}

}
