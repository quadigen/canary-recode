package main

import kineffi "../src/engine/bindings"
import platform "../src/engine/platform"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strconv"
import sdl "vendor:sdl3"

run :: proc(state: ^vm.VM, source: string) {
	ok, err := vm.Run(state, source, "high_density_smoke")
	if !ok {
		fmt.eprintln(err)
		panic("high density script failed")
	}
}

red_at :: proc(surface: ^kineffi.KineSkiaSurface, x, y: i32) -> u8 {
	r, g, b, a: u8
	kineffi.Kine_Skia_Surface_GetPixel(surface, x, y, &r, &g, &b, &a)
	return r
}

main :: proc() {
	expected := f32(1)
	if value, ok := strconv.parse_f32(os.get_env("KINE_EXPECT_DENSITY", context.allocator)); ok {
		expected = value
	}
	assert(platform.Init(platform.INIT_VIDEO | platform.INIT_EVENTS))
	window := platform.CreateWindow(
		"density",
		600,
		400,
		platform.WINDOW_HIGH_PIXEL_DENSITY,
	)
	assert(window != nil)
	event: platform.Event
	for _ in 0 ..< 30 {
		for platform.PollEvent(&event) {}
		if sdl.GetWindowSurface(window) != nil {_ = sdl.UpdateWindowSurface(window)}
		platform.Delay(10)
	}
	platform.Reset_UI_Scale()
	platform.Update_Pixel_Density(window)
	density := platform.Pixel_Density
	width, height: i32
	assert(platform.GetWindowSizeInPixels(window, &width, &height))
	fmt.println("density", density, "pixels", width, height, "ui scale", platform.UI_Scale)
	assert(abs(density - expected) < 0.001)
	assert(abs(platform.UI_Scale - density) < 0.001)
	platform.Set_UI_Scale(1.25)
	assert(abs(platform.UI_Scale - density * 1.25) < 0.001)
	platform.Set_UI_Scale(1)

	script_vm := vm.New()
	view: renderer.RendererObject
	view.Window = window
	view.MouseScale = {1, 1}
	view.Cache2D = true
	view.HasViewportRect = true
	view.ViewportRect = {0, 0, width, height}
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, &view)
	run(
		&script_vm,
		`
screen = Instance.new("ScreenGui")
button = Instance.new("TextButton", screen)
button.Text = ""
button.AutoButtonColor = false
button.BorderSizePixel = 0
button.BackgroundColor3 = Color3.new(1, 0, 0)
button.Position = UDim2.fromOffset(101, 51)
button.Size = UDim2.fromOffset(1, 33)
target = Instance.new("TextButton", screen)
target.Text = ""
target.Position = UDim2.fromOffset(301, 201)
target.Size = UDim2.fromOffset(20, 20)
target.BackgroundColor3 = Color3.new(0, 0, 1)
target.BorderSizePixel = 0
clicks = 0
target.MouseButton1Click:Connect(function() clicks += 1 end)
`,
	)
	surface := kineffi.Kine_Skia_Surface_Create(width, height)
	for frame in 0 ..< 6 {
		kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 255)
		engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_2D(&environment, &script_vm, surface, width, height, 1.0 / 60.0)
		kineffi.Kine_Skia_Surface_Flush(surface)
		full, partial: int
		row := i32(math.round(60 * density))
		for x in 0 ..< i32(150 * density) {
			value := red_at(surface, x, row)
			if value == 255 {full += 1} else if value > 0 {partial += 1}
		}
		fmt.println("frame", frame, "full columns", full, "partial columns", partial)
		assert(full >= 1 && full <= int(math.ceil(density)) && partial == 0)
	}

	send :: proc(environment: ^engine_runtime.Environment, state: ^vm.VM, event: ^sdl.Event) {
		assert(sdl.PushEvent(event))
		received: platform.Event
		for platform.PollEvent(&received) {
			if received.type == event.type {
				engine_runtime.Environment_SetEvent(environment, state, received)
			}
		}
	}
	motion: sdl.Event
	motion.type = .MOUSE_MOTION
	motion.motion.windowID = sdl.GetWindowID(window)
	motion.motion.x = 311
	motion.motion.y = 211
	send(&environment, &script_vm, &motion)
	press: sdl.Event
	press.type = .MOUSE_BUTTON_DOWN
	press.button.windowID = sdl.GetWindowID(window)
	press.button.button = sdl.BUTTON_LEFT
	press.button.down = true
	press.button.clicks = 1
	press.button.x = 311
	press.button.y = 211
	send(&environment, &script_vm, &press)
	press.type = .MOUSE_BUTTON_UP
	press.button.down = false
	send(&environment, &script_vm, &press)
	engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
	run(
		&script_vm,
		`
assert(clicks == 1, "the button under the pointer must be clicked once, got " .. clicks)
local location = game:GetService("UserInputService"):GetMouseLocation()
assert(math.abs(location.X - 311) < 0.51 and math.abs(location.Y - 211) < 0.51, tostring(location))
assert(math.abs(screen.AbsoluteSize.X - 600) <= 1, tostring(screen.AbsoluteSize))
`,
	)
	input := services.Find_Service(&environment.services, "UserInputService")
	mouse := (cast(^services.UserInputService)input.object).mouse
	fmt.println("mouse pixels", mouse.x, mouse.y)
	assert(abs(mouse.x - 311 * density) < 0.01 && abs(mouse.y - 211 * density) < 0.01)
	fmt.println("HIGH_DENSITY_SMOKE_PASSED")
}
