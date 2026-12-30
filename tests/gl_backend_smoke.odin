package main

import kineffi "../src/engine/bindings"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"
import sdl3 "vendor:sdl3"

WIDTH :: 320
HEIGHT :: 240
FRAME_BYTES :: WIDTH * HEIGHT * 4

run :: proc(script_vm: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(script_vm, source, "gl_backend_smoke")
	if !ok {
		fmt.eprintln(err)
		panic("OpenGL backend regression setup failed")
	}
}

assert_red :: proc(pixel: [4]u8, label: string) {
	r, g, b := int(pixel[0]), int(pixel[1]), int(pixel[2])
	assert(
		r > 100 && r > g + 45 && r > b + 45,
		fmt.aprintf("%s should be red, got rgba=%v", label, pixel),
	)
}

assert_green :: proc(pixel: [4]u8, label: string) {
	r, g, b := int(pixel[0]), int(pixel[1]), int(pixel[2])
	assert(
		g > 100 && g > r + 45 && g > b + 45,
		fmt.aprintf("%s should be green, got rgba=%v", label, pixel),
	)
}

main :: proc() {
	if !sdl3.Init({.VIDEO, .EVENTS}) {
		fmt.println("GL_BACKEND_SMOKE_SKIPPED (SDL video unavailable)")
		return
	}
	defer sdl3.Quit()

	kineffi.Kine_GL_Compositor_SetDefaultAttributes()
	window := sdl3.CreateWindow(
		"Kinemium OpenGL backend regression",
		WIDTH,
		HEIGHT,
		sdl3.WINDOW_OPENGL | sdl3.WINDOW_HIDDEN,
	)
	if window == nil {
		fmt.println("GL_BACKEND_SMOKE_SKIPPED (OpenGL window unavailable)")
		return
	}
	defer sdl3.DestroyWindow(window)

	window_id := u32(sdl3.GetWindowID(window))
	assert(native_compositor.Register_Swapchain(window_id))
	defer native_compositor.Unregister_Swapchain(window_id)

	compositor := kineffi.Kine_GL_Compositor_CreateForSDLWindow(window, WIDTH, HEIGHT)
	if compositor == nil || kineffi.Kine_GL_Compositor_IsReady(compositor) == 0 {
		detail := "unknown compositor error"
		if compositor != nil {
			detail = string(kineffi.Kine_GL_Compositor_GetLastError(compositor))
			kineffi.Kine_GL_Compositor_Destroy(compositor)
		}
		fmt.println("GL_BACKEND_SMOKE_SKIPPED (compositor unavailable):", detail)
		return
	}
	defer kineffi.Kine_GL_Compositor_Destroy(compositor)

	filament := kineffi.Kine_Filament_CreateForSDLWindowGL(window, WIDTH, HEIGHT)
	assert(filament != nil, "Filament could not create its OpenGL engine")
	assert(kineffi.Kine_Filament_IsOpenGL(filament), "Filament did not report OpenGL")
	defer kineffi.Kine_Filament_Destroy(filament)
	kineffi.Kine_Filament_SetPostProcessing(filament, false)
	kineffi.Kine_Filament_CreateSky(filament, 0.025, 0.035, 0.055, 1)

	view := renderer.RendererObject {
		Filament        = filament,
		HasViewportRect = true,
		ViewportRect    = {0, 0, WIDTH, HEIGHT},
		RenderFilament  = true,
	}
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm, &view)
	workspace_descriptor := services.Find_Service(&env.services, "Workspace")
	assert(workspace_descriptor != nil && workspace_descriptor.object != nil)
	workspace := cast(^services.Workspace)workspace_descriptor.object
	assert(workspace.current_camera != nil)
	view.ActiveCamera = rawptr(workspace.current_camera)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&env)
	}

	run(
		&script_vm,
		`
workspace.SimulatePhysics = false
local camera = workspace.CurrentCamera
camera.CameraType = Enum.CameraType.Scriptable
camera.CFrame = CFrame.lookAt(Vector3.new(0, 2.4, 8), Vector3.new(0, 2.4, 0))

local upper = Instance.new("Part", workspace)
upper.Name = "OpenGLUpperGreen"
upper.Anchored = true
upper.Size = Vector3.new(2, 2, 2)
upper.CFrame = CFrame.new(0, 2.4, 0)
upper.Color = Color3.new(0.01, 1, 0.01)
upper.Material = Enum.Material.Neon

local lower = Instance.new("Part", workspace)
lower.Name = "OpenGLLowerRed"
lower.Anchored = true
lower.Size = Vector3.new(2, 2, 2)
lower.CFrame = CFrame.new(0, 0, 0)
lower.Color = Color3.new(1, 0.01, 0.01)
lower.Material = Enum.Material.Neon
`,
	)

	kineffi.Kine_GL_Compositor_SetViewportRect(compositor, 0, 0, WIDTH, HEIGHT)
	pixels := make([]u8, FRAME_BYTES)
	defer delete(pixels)
	red_x, red_y, green_x, green_y: i32
	red_x, red_y, green_x, green_y = -1, -1, -1, -1
	valid_frames := 0
	// The lighting settles over the first frames, so the probes are chosen after that.
	PROBE_FRAME :: 20

	for frame in 0 ..< PROBE_FRAME + 35 {
		services.Prepare_3D(&env.services, &view)
		base := cast(^kineffi.KineSkiaSurface)kineffi.Kine_GL_Compositor_BeginFrame(compositor)
		assert(base != nil, "GL compositor failed to acquire its base frame")
		kineffi.Kine_Skia_Surface_Clear(base, 16, 20, 30, 255)
		engine_runtime.Environment_Render_2D(&env, &script_vm, base, WIDTH, HEIGHT, 1.0 / 60.0)
		kineffi.Kine_Skia_Surface_Flush(base)

		engine_runtime.Environment_Render_3D(&env, &script_vm, 1.0 / 60.0)
		kineffi.Kine_Filament_Viewport_RenderFrame(filament, 1.0 / 60.0, true)
		texture := kineffi.Kine_Filament_GetColorTextureId(filament)
		assert(texture != 0, "Filament OpenGL render target has no colour texture")
		assert(
			kineffi.Kine_GL_Compositor_ReadTexturePixels(
				compositor,
				u32(texture),
				raw_data(pixels),
				uintptr(len(pixels)),
			) !=
			0,
			"could not read Filament's OpenGL colour target",
		)

		if frame == PROBE_FRAME {
			red_count, green_count: int
			red_y_total, green_y_total: int
			red_best, green_best: int = -1, -1

			for sample_y := 0; sample_y < HEIGHT; sample_y += 2 {
				for sample_x := 0; sample_x < WIDTH; sample_x += 2 {
					offset := (sample_y * WIDTH + sample_x) * 4
					r := int(pixels[offset])
					g := int(pixels[offset + 1])
					b := int(pixels[offset + 2])
					red_score := r - max(g, b)
					green_score := g - max(r, b)

					if r > 100 && red_score > 60 {
						red_count += 1
						red_y_total += sample_y
						if red_score > red_best {
							red_best = red_score
							red_x, red_y = i32(sample_x), i32(sample_y)
						}
					}
					if g > 100 && green_score > 60 {
						green_count += 1
						green_y_total += sample_y
						if green_score > green_best {
							green_best = green_score
							green_x, green_y = i32(sample_x), i32(sample_y)
						}
					}
				}
			}

			assert(
				red_count > 8,
				fmt.aprintf("lower red Part missing from GL texture (pixels=%d)", red_count),
			)
			assert(
				green_count > 8,
				fmt.aprintf("upper green Part missing from GL texture (pixels=%d)", green_count),
			)
			red_mean_y := f64(red_y_total) / f64(red_count)
			green_mean_y := f64(green_y_total) / f64(green_count)
			assert(
				red_mean_y < green_mean_y,
				fmt.aprintf(
					"GL texture is vertically flipped: redY=%.1f greenY=%.1f",
					red_mean_y,
					green_mean_y,
				),
			)
		}

		kineffi.Kine_GL_Compositor_SetSceneTexture(compositor, u32(texture), WIDTH, HEIGHT)
		backdrop := cast(^kineffi.KineSkiaSurface)kineffi.Kine_GL_Compositor_BeginBackdrop(
			compositor,
		)
		assert(backdrop != nil, "GL compositor failed to compose the 3D scene")

		overlay := cast(^kineffi.KineSkiaSurface)kineffi.Kine_GL_Compositor_BeginOverlay(
			compositor,
		)
		assert(overlay != nil, "GL compositor failed to acquire its overlay frame")
		engine_runtime.Environment_Render_Overlay(
			&env,
			&script_vm,
			overlay,
			WIDTH,
			HEIGHT,
			1.0 / 60.0,
		)
		kineffi.Kine_Skia_Surface_Flush(overlay)
		assert(
			kineffi.Kine_GL_Compositor_EndFrame(compositor) != 0,
			"GL compositor failed to present a frame",
		)

		if frame > PROBE_FRAME {
			assert(red_x >= 0 && green_x >= 0, "GL object probes were not initialized")
			red_offset := (int(red_y) * WIDTH + int(red_x)) * 4
			green_offset := (int(green_y) * WIDTH + int(green_x)) * 4
			assert_red(
				{
					pixels[red_offset],
					pixels[red_offset + 1],
					pixels[red_offset + 2],
					pixels[red_offset + 3],
				},
				"lower object in GL texture",
			)
			assert_green(
				{
					pixels[green_offset],
					pixels[green_offset + 1],
					pixels[green_offset + 2],
					pixels[green_offset + 3],
				},
				"upper object in GL texture",
			)

			backdrop_red: [4]u8
			backdrop_green: [4]u8
			kineffi.Kine_Skia_Surface_GetPixel(
				backdrop,
				red_x,
				HEIGHT - 1 - red_y,
				&backdrop_red[0],
				&backdrop_red[1],
				&backdrop_red[2],
				&backdrop_red[3],
			)
			kineffi.Kine_Skia_Surface_GetPixel(
				backdrop,
				green_x,
				HEIGHT - 1 - green_y,
				&backdrop_green[0],
				&backdrop_green[1],
				&backdrop_green[2],
				&backdrop_green[3],
			)
			assert_red(backdrop_red, "lower object in compositor backdrop")
			assert_green(backdrop_green, "upper object in compositor backdrop")
			valid_frames += 1
		}
		time.sleep(4 * time.Millisecond)
	}

	assert(
		valid_frames == 34,
		fmt.aprintf("only %d steady-state GL frames were checked", valid_frames),
	)
	fmt.println("GL_BACKEND_SMOKE_PASSED (34 persistent, correctly oriented Workspace frames)")
}
