package shared_library

import kineffi "../engine/bindings"
import native_api "../engine/native_api"
import sdl3 "../engine/platform"
import native_compositor "../engine/renderer/compositor"
import engine_runtime "../engine/runtime"
import target "../engine/target"
import vm "../engine/vm"
import odin_runtime "base:runtime"
import "core:os"

@(export)
Kinemium_CreateHeadlessRenderer :: proc "c" (width, height: i32, mode: i32) -> ^Context {
	ensure_runtime()
	context = odin_runtime.default_context()
	if width < 1 || height < 1 || width > 8192 || height > 8192 {return nil}
	if mode < i32(target.Mode.Editor) || mode > i32(target.Mode.Singleplayer) {return nil}
	filament := kineffi.Kine_Filament_Create(width, height)
	if filament == nil {return nil}
	ctx := create_owned(target.Mode(mode), filament, nil, width, height)
	owned := owned_context(ctx)
	if owned == nil {
		Kinemium_Destroy(ctx)
		return nil
	}
	surface := kineffi.Kine_Skia_Surface_Create(width, height)
	if surface == nil {
		Kinemium_Destroy(ctx)
		return nil
	}
	owned.headless_surface = surface
	owned.sdk_renderer.SkiaSurface = surface
	return ctx
}

native_sdk_cpu_work :: proc "c" (user: rawptr) {
	_ = user
}

draw_custom_framebuffer :: proc(
	owned: ^Owned_Context,
	surface: ^kineffi.KineSkiaSurface,
	target_width, target_height: i32,
) {
	if owned == nil ||
	   surface == nil ||
	   len(owned.framebuffer_pixels) == 0 ||
	   target_width <= 0 ||
	   target_height <= 0 {return}
	kineffi.Kine_Skia_Surface_DrawPixels(
		surface,
		&owned.framebuffer_pixels[0],
		owned.framebuffer_width,
		owned.framebuffer_height,
		owned.framebuffer_row_bytes,
		0,
		0,
		f32(target_width),
		f32(target_height),
		i32(owned.framebuffer_flip_y),
		owned.framebuffer_alpha,
	)
}

@(export)
Kinemium_RenderFrame :: proc "c" (ctx: ^Context, delta_seconds: f32) -> bool {
	context = odin_runtime.default_context()
	owned := owned_context(ctx)
	if owned == nil ||
	   owned.sdk_renderer.Filament == nil ||
	   delta_seconds < 0 ||
	   delta_seconds > 1 {return false}

	when #config(KINE_RENDERER_GL, false) {
		compositor := owned.gl_compositor
		if compositor != nil {
			surface := kineffi.Kine_GL_Compositor_BeginFrame(compositor)
			if surface == nil {
				native_api.SetError(
					ctx,
					string(kineffi.Kine_GL_Compositor_GetLastError(compositor)),
				)
				return false
			}
			skia_surface := cast(^kineffi.KineSkiaSurface)surface
			kineffi.Kine_Skia_Surface_Clear(skia_surface, 20, 28, 41, 255)
			engine_runtime.Environment_Render_2D(
				&owned.environment,
				ctx.script_vm,
				skia_surface,
				owned.sdk_renderer.ViewportRect[2],
				owned.sdk_renderer.ViewportRect[3],
				delta_seconds,
			)
			kineffi.Kine_Skia_Surface_Flush(skia_surface)
		} else if owned.headless_surface != nil {
			surface := owned.headless_surface
			width := kineffi.Kine_Skia_Surface_GetWidth(surface)
			height := kineffi.Kine_Skia_Surface_GetHeight(surface)
			kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
			draw_custom_framebuffer(owned, surface, width, height)
			engine_runtime.Environment_Render_2D(
				&owned.environment,
				ctx.script_vm,
				surface,
				width,
				height,
				delta_seconds,
			)
			engine_runtime.Environment_Render_Overlay(
				&owned.environment,
				ctx.script_vm,
				surface,
				width,
				height,
				delta_seconds,
			)
			kineffi.Kine_Skia_Surface_Flush(surface)
		}
		engine_runtime.Environment_Render_3D(&owned.environment, ctx.script_vm, delta_seconds)
		if compositor != nil {
			width := owned.sdk_renderer.ViewportRect[2]
			height := owned.sdk_renderer.ViewportRect[3]
			rendered_3d := owned.sdk_renderer.RenderFilament && owned.sdk_renderer.HasViewportRect
			if rendered_3d || kineffi.Kine_Filament_Viewport_HasWork(owned.sdk_renderer.Filament) {
				kineffi.Kine_Filament_Viewport_RenderFrame(
					owned.sdk_renderer.Filament,
					delta_seconds,
					rendered_3d,
				)
			}
			if rendered_3d {
				rect := owned.sdk_renderer.ViewportRect
				kineffi.Kine_GL_Compositor_SetViewportRect(
					compositor,
					rect[0],
					rect[1],
					rect[2],
					rect[3],
				)
				kineffi.Kine_GL_Compositor_SetSceneTexture(
					compositor,
					u32(kineffi.Kine_Filament_GetColorTextureId(owned.sdk_renderer.Filament)),
					width,
					height,
				)
			} else {
				kineffi.Kine_GL_Compositor_SetSceneTexture(compositor, 0, width, height)
			}
			overlay_surface := kineffi.Kine_GL_Compositor_BeginOverlay(compositor)
			if overlay_surface != nil {
				overlay := cast(^kineffi.KineSkiaSurface)overlay_surface
				draw_custom_framebuffer(owned, overlay, width, height)
				engine_runtime.Environment_Render_Overlay(
					&owned.environment,
					ctx.script_vm,
					overlay,
					width,
					height,
					delta_seconds,
				)
				kineffi.Kine_Skia_Surface_Flush(overlay)
			}
			if kineffi.Kine_GL_Compositor_EndFrame(compositor) == 0 {
				native_api.SetError(
					ctx,
					string(kineffi.Kine_GL_Compositor_GetLastError(compositor)),
				)
				return false
			}
		} else {
			kineffi.Kine_Filament_RenderFrame(owned.sdk_renderer.Filament, delta_seconds)
		}
	} else {
		compositor := owned.sdk_renderer.Compositor
		if compositor != nil {
			if kineffi.Kine_VulkanCompositor_NeedsResize(compositor) != 0 {
				width, height: i32
				if owned.sdk_renderer.Window != nil {
					_ = sdl3.GetWindowSizeInPixels(owned.sdk_renderer.Window, &width, &height)
				}
				if width <= 0 || height <= 0 {return true}
				if !Kinemium_ResizeRenderer(ctx, width, height) {return false}
			}
			surface := kineffi.Kine_VulkanCompositor_BeginFrame(compositor)
			if surface == nil {
				if kineffi.Kine_VulkanCompositor_NeedsResize(compositor) != 0 {return true}
				native_api.SetError(
					ctx,
					string(kineffi.Kine_VulkanCompositor_GetLastError(compositor)),
				)
				return false
			}
			skia_surface := cast(^kineffi.KineSkiaSurface)surface
			kineffi.Kine_Skia_Surface_Clear(skia_surface, 20, 28, 41, 255)
			engine_runtime.Environment_Render_2D(
				&owned.environment,
				ctx.script_vm,
				skia_surface,
				owned.sdk_renderer.ViewportRect[2],
				owned.sdk_renderer.ViewportRect[3],
				delta_seconds,
			)
		} else if owned.headless_surface != nil {
			surface := owned.headless_surface
			width := kineffi.Kine_Skia_Surface_GetWidth(surface)
			height := kineffi.Kine_Skia_Surface_GetHeight(surface)
			kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
			draw_custom_framebuffer(owned, surface, width, height)
			engine_runtime.Environment_Render_2D(
				&owned.environment,
				ctx.script_vm,
				surface,
				width,
				height,
				delta_seconds,
			)
			engine_runtime.Environment_Render_Overlay(
				&owned.environment,
				ctx.script_vm,
				surface,
				width,
				height,
				delta_seconds,
			)
			kineffi.Kine_Skia_Surface_Flush(surface)
		}
		engine_runtime.Environment_Render_3D(&owned.environment, ctx.script_vm, delta_seconds)
		if compositor != nil {
			kineffi.Kine_Filament_Viewport_RenderFrameWithCpuWork(
				owned.sdk_renderer.Filament,
				delta_seconds,
				true,
				native_sdk_cpu_work,
				nil,
			)
			overlay_surface := kineffi.Kine_VulkanCompositor_BeginOverlay(compositor)
			if overlay_surface != nil {
				draw_custom_framebuffer(
					owned,
					cast(^kineffi.KineSkiaSurface)overlay_surface,
					owned.sdk_renderer.ViewportRect[2],
					owned.sdk_renderer.ViewportRect[3],
				)
				engine_runtime.Environment_Render_Overlay(
					&owned.environment,
					ctx.script_vm,
					cast(^kineffi.KineSkiaSurface)overlay_surface,
					owned.sdk_renderer.ViewportRect[2],
					owned.sdk_renderer.ViewportRect[3],
					delta_seconds,
				)
			}
		} else {
			kineffi.Kine_Filament_RenderFrame(owned.sdk_renderer.Filament, delta_seconds)
		}
		if compositor != nil && kineffi.Kine_VulkanCompositor_EndFrame(compositor) == 0 {
			if kineffi.Kine_VulkanCompositor_NeedsResize(compositor) != 0 {return true}
			native_api.SetError(
				ctx,
				string(kineffi.Kine_VulkanCompositor_GetLastError(compositor)),
			)
			return false
		}
	}
	native_api.ClearError(ctx)
	return true
}

framebuffer_bytes_per_pixel :: proc(format: i32) -> i32 {
	switch format {
	case 0, 1, 2, 3, 6, 7, 8, 9, 14, 15, 16, 17:
		return 4
	case 4, 5:
		return 3
	case 10, 11, 12, 13:
		return 2
	case 18, 19, 20, 21:
		return 8
	case 22, 23:
		return 6
	}
	return 0
}

framebuffer_read_u16_channel :: proc(source: [^]u8, offset, channel_index: int) -> u8 {
	value :=
		u32(source[offset + channel_index * 2]) |
		(u32(source[offset + channel_index * 2 + 1]) << 8)
	return u8((value * 255 + 32767) / 65535)
}

framebuffer_read_pixel :: proc(
	source: [^]u8,
	offset: int,
	format, alpha_mode: i32,
) -> (
	r, g, b, a: u8,
) {
	a = 255
	switch format {
	case 0:
		r, g, b, a = source[offset], source[offset + 1], source[offset + 2], source[offset + 3]
	case 1:
		b, g, r, a = source[offset], source[offset + 1], source[offset + 2], source[offset + 3]
	case 2:
		a, r, g, b = source[offset], source[offset + 1], source[offset + 2], source[offset + 3]
	case 3:
		a, b, g, r = source[offset], source[offset + 1], source[offset + 2], source[offset + 3]
	case 4:
		r, g, b = source[offset], source[offset + 1], source[offset + 2]
	case 5:
		b, g, r = source[offset], source[offset + 1], source[offset + 2]
	case 6:
		r, g, b = source[offset], source[offset + 1], source[offset + 2]
	case 7:
		b, g, r = source[offset], source[offset + 1], source[offset + 2]
	case 8:
		r, g, b = source[offset + 1], source[offset + 2], source[offset + 3]
	case 9:
		b, g, r = source[offset + 1], source[offset + 2], source[offset + 3]
	case 10, 11, 12, 13:
		word: u16
		if format == 10 || format == 11 {
			word = u16(source[offset]) | (u16(source[offset + 1]) << 8)
		} else {
			word = (u16(source[offset]) << 8) | u16(source[offset + 1])
		}
		first := u8((u32((word >> 11) & 31) * 255 + 15) / 31)
		middle := u8((u32((word >> 5) & 63) * 255 + 31) / 63)
		last := u8((u32(word & 31) * 255 + 15) / 31)
		if format == 10 || format == 12 {
			r, g, b = first, middle, last
		} else {
			b, g, r = first, middle, last
		}
	case 14, 15, 16, 17:
		word :=
			u32(source[offset]) |
			(u32(source[offset + 1]) << 8) |
			(u32(source[offset + 2]) << 16) |
			(u32(source[offset + 3]) << 24)
		first := u8((((word >> 0) & 1023) * 255 + 511) / 1023)
		middle := u8((((word >> 10) & 1023) * 255 + 511) / 1023)
		last := u8((((word >> 20) & 1023) * 255 + 511) / 1023)
		if format == 14 || format == 16 {
			r, g, b = first, middle, last
		} else {
			b, g, r = first, middle, last
		}
		if format == 14 || format == 15 {
			a = u8(((word >> 30) & 3) * 85)
		}
	case 18, 19, 20, 21, 22, 23:
		c0 := framebuffer_read_u16_channel(source, offset, 0)
		c1 := framebuffer_read_u16_channel(source, offset, 1)
		c2 := framebuffer_read_u16_channel(source, offset, 2)
		if format == 18 || format == 19 || format == 20 || format == 21 {
			c3 := framebuffer_read_u16_channel(source, offset, 3)
			switch format {
			case 18:
				r, g, b, a = c0, c1, c2, c3
			case 19:
				b, g, r, a = c0, c1, c2, c3
			case 20:
				a, r, g, b = c0, c1, c2, c3
			case 21:
				a, b, g, r = c0, c1, c2, c3
			}
		} else if format == 22 {
			r, g, b = c0, c1, c2
		} else {
			b, g, r = c0, c1, c2
		}
	}

	if format >= 4 && format <= 13 ||
	   format == 16 ||
	   format == 17 ||
	   format == 22 ||
	   format == 23 ||
	   alpha_mode == 0 {
		a = 255
	}
	if alpha_mode == 2 {
		r = u8((u32(r) * u32(a) + 127) / 255)
		g = u8((u32(g) * u32(a) + 127) / 255)
		b = u8((u32(b) * u32(a) + 127) / 255)
	} else if alpha_mode == 1 {
		if r > a {r = a}
		if g > a {g = a}
		if b > a {b = a}
	}
	return
}

@(export)
Kinemium_SetFramebufferEx :: proc "c" (
	ctx: ^Context,
	pixels: rawptr,
	width, height: i32,
	row_bytes: u32,
	format, alpha_mode: i32,
	flip_y: bool,
	alpha: u8,
) -> bool {
	context = odin_runtime.default_context()
	owned := owned_context(ctx)
	if owned == nil ||
	   owned.sdk_renderer.Filament == nil ||
	   (owned.headless_surface == nil && owned.sdk_renderer.Compositor == nil) {
		return false
	}
	bytes_per_pixel := framebuffer_bytes_per_pixel(format)
	if bytes_per_pixel == 0 || alpha_mode < 0 || alpha_mode > 2 {
		native_api.SetError(ctx, "unsupported framebuffer format or alpha mode")
		return false
	}

	if pixels == nil {
		if width != 0 || height != 0 || row_bytes != 0 {
			native_api.SetError(
				ctx,
				"clearing a framebuffer requires NULL pixels and zero dimensions/stride",
			)
			return false
		}
		delete(owned.framebuffer_pixels)
		owned.framebuffer_pixels = nil
		owned.framebuffer_width = 0
		owned.framebuffer_height = 0
		owned.framebuffer_row_bytes = 0
		owned.framebuffer_flip_y = false
		owned.framebuffer_alpha = 255
		native_api.ClearError(ctx)
		return true
	}

	if width < 1 ||
	   height < 1 ||
	   width > 8192 ||
	   height > 8192 ||
	   row_bytes < u32(width) * u32(bytes_per_pixel) ||
	   u64(row_bytes) * u64(height) > 64 * 1024 * 1024 {
		native_api.SetError(
			ctx,
			"framebuffer dimensions, row stride, format, or 64 MiB size limit is invalid",
		)
		return false
	}

	packed_row_bytes := u32(width) * 4
	byte_count := int(u64(packed_row_bytes) * u64(height))
	if len(owned.framebuffer_pixels) != byte_count {
		delete(owned.framebuffer_pixels)
		owned.framebuffer_pixels = make([]u8, byte_count)
	}
	source := cast([^]u8)pixels
	for y in 0 ..< int(height) {
		source_row := y * int(row_bytes)
		destination_row := y * int(packed_row_bytes)
		for x in 0 ..< int(width) {
			r, g, b, a := framebuffer_read_pixel(
				source,
				source_row + x * int(bytes_per_pixel),
				format,
				alpha_mode,
			)
			d := destination_row + x * 4
			owned.framebuffer_pixels[d + 0] = r
			owned.framebuffer_pixels[d + 1] = g
			owned.framebuffer_pixels[d + 2] = b
			owned.framebuffer_pixels[d + 3] = a
		}
	}
	owned.framebuffer_width = width
	owned.framebuffer_height = height
	owned.framebuffer_row_bytes = packed_row_bytes
	owned.framebuffer_flip_y = flip_y
	owned.framebuffer_alpha = alpha
	native_api.ClearError(ctx)
	return true
}

@(export)
Kinemium_SetFramebuffer :: proc "c" (
	ctx: ^Context,
	pixels: rawptr,
	width, height: i32,
	row_bytes: u32,
	format: i32,
	flip_y: bool,
	alpha: u8,
) -> bool {

	return Kinemium_SetFramebufferEx(
		ctx,
		pixels,
		width,
		height,
		row_bytes,
		format,
		1,
		flip_y,
		alpha,
	)
}

@(export)
Kinemium_ResizeRenderer :: proc "c" (ctx: ^Context, width, height: i32) -> bool {
	context = odin_runtime.default_context()
	owned := owned_context(ctx)
	if owned == nil || owned.sdk_renderer.Filament == nil {return false}
	if width < 1 || height < 1 || width > 8192 || height > 8192 {return false}
	replacement: ^kineffi.KineSkiaSurface
	if owned.headless_surface != nil {
		replacement = kineffi.Kine_Skia_Surface_Create(width, height)
		if replacement == nil {return false}
	}
	when #config(KINE_RENDERER_GL, false) {
		if owned.gl_compositor != nil &&
		   kineffi.Kine_GL_Compositor_Resize(owned.gl_compositor, width, height) == 0 {
			return false
		}
	}
	kineffi.Kine_Filament_Resize(owned.sdk_renderer.Filament, width, height)
	owned.sdk_renderer.ViewportRect = [4]i32{0, 0, width, height}
	if replacement != nil {
		previous := owned.headless_surface
		owned.headless_surface = replacement
		owned.sdk_renderer.SkiaSurface = replacement
		kineffi.Kine_Skia_Surface_Destroy(previous)
	}
	return true
}

@(export)
Kinemium_GetRendererSize :: proc "c" (ctx: ^Context, width, height: ^i32) -> bool {
	context = odin_runtime.default_context()
	owned := owned_context(ctx)
	if owned == nil ||
	   owned.sdk_renderer.Filament == nil ||
	   width == nil ||
	   height == nil {return false}
	width^ = kineffi.Kine_Filament_GetWidth(owned.sdk_renderer.Filament)
	height^ = kineffi.Kine_Filament_GetHeight(owned.sdk_renderer.Filament)
	return true
}

@(export)
Kinemium_GetNativeRenderer :: proc "c" (ctx: ^Context) -> rawptr {
	context = odin_runtime.default_context()
	owned := owned_context(ctx)
	if owned == nil || owned.sdk_renderer.Filament == nil {return nil}
	return owned.sdk_renderer.Filament
}

@(export)
Kinemium_GetFilamentScene :: proc "c" (ctx: ^Context) -> rawptr {
	context = odin_runtime.default_context()
	owned := owned_context(ctx)
	if owned == nil || owned.sdk_renderer.Filament == nil {return nil}
	return cast(rawptr)kineffi.Kine_Filament_GetScene(owned.sdk_renderer.Filament)
}

@(export)
Kinemium_CopyHeadlessPixels :: proc "c" (
	ctx: ^Context,
	buffer: rawptr,
	capacity: u64,
	required_bytes: ^u64,
	row_bytes: ^u32,
) -> bool {
	context = odin_runtime.default_context()
	owned := owned_context(ctx)
	if owned == nil || owned.headless_surface == nil {return false}
	surface := owned.headless_surface
	stride := kineffi.Kine_Skia_Surface_GetRowBytes(surface)
	height := kineffi.Kine_Skia_Surface_GetHeight(surface)
	pixels := kineffi.Kine_Skia_Surface_GetPixels(surface)
	if stride == 0 || height <= 0 || pixels == nil {return false}
	byte_count := u64(stride) * u64(height)
	if required_bytes != nil {required_bytes^ = byte_count}
	if row_bytes != nil {row_bytes^ = stride}
	if buffer == nil {return capacity == 0 && (required_bytes != nil || row_bytes != nil)}
	if capacity < byte_count {return false}
	source := cast([^]u8)pixels
	destination := cast([^]u8)buffer
	for i in 0 ..< int(byte_count) {destination[i] = source[i]}
	return true
}

@(export)
Kinemium_CreateForSDLWindow :: proc "c" (window: rawptr, width, height, mode: i32) -> ^Context {
	ensure_runtime()
	context = odin_runtime.default_context()
	if window == nil || width < 1 || height < 1 || width > 8192 || height > 8192 {return nil}
	if mode < i32(target.Mode.Editor) || mode > i32(target.Mode.Singleplayer) {return nil}
	when #config(KINE_RENDERER_GL, false) {
		compositor := kineffi.Kine_GL_Compositor_CreateForSDLWindow(window, width, height)
		if compositor == nil || kineffi.Kine_GL_Compositor_IsReady(compositor) == 0 {
			if compositor != nil {kineffi.Kine_GL_Compositor_Destroy(compositor)}
			return nil
		}
		filament := kineffi.Kine_Filament_CreateForSDLWindow(window, width, height)
		if filament == nil {
			kineffi.Kine_GL_Compositor_Destroy(compositor)
			return nil
		}
		result := create_owned(
			target.Mode(mode),
			filament,
			cast(^sdl3.Window)window,
			width,
			height,
		)
		if owned := owned_context(result); owned != nil {
			owned.gl_compositor = compositor
			return result
		}
		kineffi.Kine_GL_Compositor_Destroy(compositor)
		kineffi.Kine_Filament_Destroy(filament)
		return nil
	} else {
		use_native := !#config(KINE_ANDROID, false)
		window_id := u32(sdl3.GetWindowID(cast(^sdl3.Window)window))
		registered :=
			use_native &&
			native_compositor.register_swapchain(
				window_id,
				os.get_env("KINE_VULKAN_OFFSCREEN", context.temp_allocator) == "1",
			)
		filament := kineffi.Kine_Filament_CreateForVulkanCompositorWindow(
			cast(^sdl3.Window)window,
			width,
			height,
		)
		if registered {native_compositor.unregister_swapchain(window_id)}
		if filament == nil {return nil}
		compositor := cast(^kineffi.KineVulkanCompositor)kineffi.Kine_Filament_GetVulkanCompositor(
			filament,
		)
		if compositor == nil || kineffi.Kine_VulkanCompositor_IsReady(compositor) == 0 {
			kineffi.Kine_Filament_Destroy(filament)
			return nil
		}
		result := create_owned(
			target.Mode(mode),
			filament,
			cast(^sdl3.Window)window,
			width,
			height,
		)
		owned := owned_context(result)
		if owned != nil {
			owned.sdk_renderer.Compositor = compositor
			if use_native {_ = native_compositor.attach(&owned.compositor_backend, compositor)}
		}
		return result
	}
}

@(export)
Kinemium_ProcessSDLEvent :: proc "c" (ctx: ^Context, event: rawptr) -> bool {
	context = odin_runtime.default_context()
	owned := owned_context(ctx)
	if owned == nil || event == nil {return false}
	engine_runtime.Environment_SetEvent(
		&owned.environment,
		ctx.script_vm,
		(cast(^sdl3.Event)event)^,
	)
	return true
}
