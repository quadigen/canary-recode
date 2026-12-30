package main

import kineffi "../src/engine/bindings"
import packages "../src/engine/packages"
import platform "../src/engine/platform"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "vendor:sdl3"

WIDTH :: 800
HEIGHT :: 600

window: ^sdl3.Window
environment: engine_runtime.Environment
script_vm: vm.VM
view: renderer.RendererObject
surface: ^kineffi.KineSkiaSurface
last: [4][2]f32

run :: proc(source: string) {
	ok, err := vm.RunInternal(&script_vm, source, "touch_camera_smoke")
	if !ok {
		fmt.eprintln(err)
		panic("touch camera smoke failed")
	}
}

touch :: proc(type: sdl3.EventType, id: int, x, y: f32) {
	event: sdl3.Event
	event.type = type
	event.tfinger.windowID = sdl3.GetWindowID(window)
	event.tfinger.fingerID = sdl3.FingerID(id + 1)
	event.tfinger.x, event.tfinger.y = x / WIDTH, y / HEIGHT
	if type == .FINGER_MOTION {
		event.tfinger.dx = (x - last[id].x) / WIDTH
		event.tfinger.dy = (y - last[id].y) / HEIGHT
	}
	last[id] = {x, y}
	engine_runtime.Environment_SetEvent(&environment, &script_vm, event)
}

step :: proc(frames: int) {
	for _ in 0 ..< frames {
		engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_2D(&environment, &script_vm, surface, WIDTH, HEIGHT, 1.0 / 60.0)
	}
}

main :: proc() {
	directory := #directory + "../../kinemium-editor/internal"
	if !os.is_directory(directory) {
		fmt.println("SKIP touch_camera_smoke: no kinemium-editor checkout")
		return
	}
	assert(sdl3.SetHint(sdl3.HINT_VIDEO_DRIVER, "dummy"))
	assert(sdl3.Init(sdl3.INIT_VIDEO | sdl3.INIT_EVENTS))
	window = sdl3.CreateWindow("Touch camera smoke", WIDTH, HEIGHT, {})
	assert(window != nil)
	script_vm = vm.New()
	surface = kineffi.Kine_Skia_Surface_Create(WIDTH, HEIGHT)
	engine_runtime.Environment_Init(&environment, &script_vm, &view, .Editor)
	assert(
		packages.Load_Internal_Modules_From_Directory(
			&environment.packages,
			directory,
		),
	)
	run(
		`
local TouchCamera = require("@internal/touch_camera")
assert(TouchCamera.stickVector(Vector2.new(2, 0), 50) == Vector2.zero)
assert(TouchCamera.stickVector(Vector2.new(500, 0), 50).X == 1)

camera = workspace.CurrentCamera or Instance.new("Camera", workspace)
workspace.CurrentCamera = camera
camera.InputEnabled = false
gui = Instance.new("ScreenGui", game.CoreGui)
gui.Size = Vector2.new(800, 600)
local overlay = Instance.new("Frame", gui)
overlay.Size = UDim2.fromOffset(800, 600)
covered = false
captured, flat, pressed, panned, zoomed = false, false, nil, Vector2.zero, 1
controls = TouchCamera.new({
	UI = {
		tokens = { color = { borderStrong = Color3.new(1, 1, 1), panel = Color3.new(1, 1, 1), accent = Color3.new(1, 1, 1), text = Color3.new(1, 1, 1) } },
		create = function(class, properties, parent)
			local object = Instance.new(class)
			for key, value in properties do object[key] = value end
			object.Parent = parent
			return object
		end,
		bindTheme = function() end,
		stroke = function() end,
	},
	overlay = overlay,
	isEnabled = function() return true end,
	is2D = function() return flat end,
	canStart = function() return true end,
	isCovered = function() return covered end,
	isCaptured = function() return captured end,
	longPress = function(point) pressed = point end,
	pan2D = function(delta) panned += delta end,
	zoom2D = function(_, factor) zoomed *= factor end,
})
function reset()
	camera.CFrame = CFrame.new(0, 10, 0)
	pressed = nil
end
function near(a, b, message) assert(math.abs(a - b) < 0.02, message .. ": " .. a .. " instead of " .. b) end
reset()
`,
	)
	touch(.FINGER_DOWN, 0, 600, 100)
	touch(.FINGER_UP, 0, 600, 100)
	step(3)
	run(
		`
assert(controls:IsTouch() and not controls:WasGesture(), "a tap counted as a drag")
local root = overlay or gui:FindFirstChild("TouchCameraControls", true)
assert(root and root.Visible, "the thumbstick did not appear")
stickX = root.AbsolutePosition.X + 52
stickY = root.AbsolutePosition.Y + 52
assert(stickX == 64 and stickY == 508, "stick center " .. stickX .. " " .. stickY)
`,
	)

	touch(.FINGER_DOWN, 0, 600, 100)
	touch(.FINGER_MOTION, 0, 610, 100)
	touch(.FINGER_MOTION, 0, 660, 100)
	step(1)
	run(
		`
near(math.atan2(-camera.CFrame.LookVector.X, -camera.CFrame.LookVector.Z), -0.3, "yaw")
near(camera.CFrame.Position.Y, 10, "height")
assert(controls:WasGesture(), "a drag counted as a tap")
`,
	)
	touch(.FINGER_UP, 0, 660, 100)

	run(`reset()`)
	touch(.FINGER_DOWN, 0, 64, 508)
	touch(.FINGER_MOTION, 0, 64, 400)
	step(60)
	run(
		`
local z = camera.CFrame.Position.Z
assert(z < -12 and z > -17, "stick forward moved to " .. z)
near(camera.CFrame.LookVector.Z, -1, "the stick rotated the camera")
`,
	)
	touch(.FINGER_DOWN, 1, 500, 200)
	touch(.FINGER_MOTION, 1, 500, 210)
	touch(.FINGER_MOTION, 1, 500, 260)
	touch(.FINGER_MOTION, 0, 60, 400)
	step(1)
	run(
		`
local look = camera.CFrame.LookVector
near(math.asin(look.Y), -0.3, "pitch while moving")
near(look.X, 0, "the stick finger rotated the camera")
`,
	)
	touch(.FINGER_UP, 0, 60, 400)
	touch(.FINGER_UP, 1, 500, 260)
	step(60)
	run(`stopped = camera.CFrame.Position`)
	step(10)
	run(`assert((camera.CFrame.Position - stopped).Magnitude < 0.01, "the camera kept moving")`)

	run(`reset()`)
	touch(.FINGER_DOWN, 0, 150, 478)
	step(30)
	touch(.FINGER_UP, 0, 150, 478)
	run(`assert(camera.CFrame.Position.Y > 13, "up button: " .. camera.CFrame.Position.Y)`)
	step(60)

	run(`reset()`)
	touch(.FINGER_DOWN, 0, 300, 200)
	touch(.FINGER_DOWN, 1, 400, 200)
	touch(.FINGER_MOTION, 1, 500, 200)
	step(1)
	run(`assert(camera.CFrame.Position.Z < -4, "pinching did not move the camera")`)
	touch(.FINGER_UP, 0, 300, 200)
	touch(.FINGER_UP, 1, 500, 200)

	run(`reset(); captured = true`)
	touch(.FINGER_DOWN, 0, 600, 100)
	touch(.FINGER_MOTION, 0, 660, 100)
	touch(.FINGER_MOTION, 0, 700, 100)
	step(1)
	run(`near(camera.CFrame.LookVector.Z, -1, "dragging a gizmo rotated the camera"); captured = false`)
	touch(.FINGER_UP, 0, 700, 100)

	touch(.FINGER_DOWN, 0, 600, 100)
	sdl3.Delay(560)
	step(1)
	run(`assert(pressed and pressed.X == 600, "long press did not fire")`)
	touch(.FINGER_MOTION, 0, 700, 100)
	run(`near(camera.CFrame.LookVector.Z, -1, "a long press rotated the camera")`)
	touch(.FINGER_UP, 0, 700, 100)

	run(`reset()`)
	touch(.FINGER_DOWN, 0, 600, 100)
	platform.Set_UI_Scale(2)
	touch(.FINGER_UP, 0, 600, 100)
	step(1)
	touch(.FINGER_DOWN, 0, 600, 100)
	touch(.FINGER_UP, 0, 600, 100)
	run(`assert(not controls:WasGesture(), "taps stopped selecting after the UI scale changed")`)
	touch(.FINGER_DOWN, 0, 600, 100)
	touch(.FINGER_MOTION, 0, 620, 100)
	touch(.FINGER_MOTION, 0, 720, 100)
	run(
		`near(math.atan2(-camera.CFrame.LookVector.X, -camera.CFrame.LookVector.Z), -0.3, "yaw after the UI scale changed")`,
	)
	touch(.FINGER_UP, 0, 720, 100)
	platform.Set_UI_Scale(1)
	step(1)

	run(`reset(); covered = true`)
	touch(.FINGER_DOWN, 0, 600, 100)
	touch(.FINGER_MOTION, 0, 620, 100)
	touch(.FINGER_MOTION, 0, 700, 100)
	run(`near(camera.CFrame.LookVector.Z, -1, "dragging in a window rotated the camera"); covered = false`)
	touch(.FINGER_UP, 0, 700, 100)

	run(`flat = true`)
	touch(.FINGER_DOWN, 0, 300, 200)
	touch(.FINGER_MOTION, 0, 340, 200)
	run(`assert(panned == Vector2.zero, "one finger panned the 2D view")`)
	touch(.FINGER_DOWN, 1, 440, 200)
	touch(.FINGER_MOTION, 1, 540, 200)
	run(`near(zoomed, 2, "2D zoom"); near(panned.X, 50, "2D pan"); controls:Destroy()`)
	fmt.println("touch camera smoke passed")
}
