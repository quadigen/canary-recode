package main

import kineffi "../src/engine/bindings"
import sdl3 "../src/engine/platform"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import sdl "vendor:sdl3"

script_vm: vm.VM
environment: engine_runtime.Environment
view: renderer.RendererObject
surface: ^kineffi.KineSkiaSurface

run :: proc(source: string) {
	ok, err := vm.RunInternal(&script_vm, source, "scroll_drag_hit_smoke")
	if !ok {
		fmt.eprintln(err)
		panic("scroll drag hit smoke failed")
	}
}

mouse :: proc(type: sdl.EventType, x, y: f32) {
	event: sdl3.Event
	event.type = type
	if type == .MOUSE_MOTION {
		event.motion.x, event.motion.y = x, y
	} else {
		event.button.button = sdl3.BUTTON_LEFT
		event.button.clicks = 1
		event.button.x, event.button.y = x, y
	}
	engine_runtime.Environment_SetEvent(&environment, &script_vm, event)
}

step :: proc() {
	for _ in 0 ..< 3 {
		engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_2D(&environment, &script_vm, surface, 400, 200, 1.0 / 60.0)
	}
}

main :: proc() {
	assert(sdl.SetHint(sdl.HINT_VIDEO_DRIVER, "dummy"))
	assert(sdl.Init(sdl.INIT_VIDEO | sdl.INIT_EVENTS))
	script_vm = vm.New()
	surface = kineffi.Kine_Skia_Surface_Create(400, 200)
	engine_runtime.Environment_Init(&environment, &script_vm, &view)
	run(
		`
local gui = Instance.new("ScreenGui", game.CoreGui)
gui.Size = Vector2.new(400, 200)
list = Instance.new("ScrollingFrame", gui)
list.Size = UDim2.fromOffset(200, 200)
list.CanvasSize = UDim2.fromOffset(0, 1000)
list.ScrollBarThickness = 10
list.ScrollBarAutoHide = false
clicked = 0
_G.clicked = function() return clicked end
for index = 1, 20 do
	local row = Instance.new("TextButton", list)
	row.Size = UDim2.fromOffset(180, 50)
	row.Position = UDim2.fromOffset(0, (index - 1) * 50)
	row.MouseButton1Click:Connect(function() clicked = index end)
end
`,
	)
	step()
	mouse(.MOUSE_BUTTON_DOWN, 50, 25)
	mouse(.MOUSE_BUTTON_UP, 50, 25)
	run(`assert(clicked == 1, "before scrolling row " .. clicked .. " was clicked")`)
	mouse(.MOUSE_BUTTON_DOWN, 195, 10)
	mouse(.MOUSE_MOTION, 195, 90)
	step()
	mouse(.MOUSE_BUTTON_UP, 195, 90)
	step()
	run(`offset = list.CanvasPosition.Y; assert(offset > 100, "dragging scrolled to " .. offset)`)
	mouse(.MOUSE_BUTTON_DOWN, 50, 25)
	mouse(.MOUSE_BUTTON_UP, 50, 25)
	run(
		`
local expected = math.floor((offset + 25) / 50) + 1
assert(clicked == expected, "after scrolling row " .. clicked .. " was clicked instead of " .. expected)
`,
	)
	fmt.println("scroll drag hit smoke passed")
}
