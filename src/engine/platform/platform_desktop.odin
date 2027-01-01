#+build !js
package platform

import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

DebugPhase :: proc(code: i32) {}

Window :: sdl.Window
WindowID :: sdl.WindowID
Cursor :: sdl.Cursor
Event :: sdl.Event
Scancode :: sdl.Scancode
FingerID :: sdl.FingerID
MouseButtonEvent :: sdl.MouseButtonEvent
MouseButtonFlag :: sdl.MouseButtonFlag
MouseButtonFlags :: sdl.MouseButtonFlags
SystemCursor :: sdl.SystemCursor
SystemTheme :: sdl.SystemTheme
MessageBoxFlags :: sdl.MessageBoxFlags
MessageBoxFlag :: sdl.MessageBoxFlag
DialogFileCallback :: sdl.DialogFileCallback
ShowOpenFolderDialog :: sdl.ShowOpenFolderDialog
ShowOpenFileDialog :: sdl.ShowOpenFileDialog
ShowSaveFileDialog :: sdl.ShowSaveFileDialog

INIT_VIDEO :: sdl.INIT_VIDEO
INIT_EVENTS :: sdl.INIT_EVENTS
INIT_GAMEPAD :: sdl.INIT_GAMEPAD
Gamepad_Open :: proc(event: Event) {
	if event.type == .GAMEPAD_ADDED {
		if sdl.GetGamepadFromID(event.gdevice.which) == nil {
			_ = sdl.OpenGamepad(event.gdevice.which)
		}
	}
}
Gamepad_Close :: proc(event: Event) {
	if event.type == .GAMEPAD_REMOVED {
		if pad := sdl.GetGamepadFromID(event.gdevice.which); pad != nil {sdl.CloseGamepad(pad)}
	}
}
WINDOW_RESIZABLE :: sdl.WINDOW_RESIZABLE
WINDOW_VULKAN :: sdl.WINDOW_VULKAN
WINDOW_OPENGL :: sdl.WINDOW_OPENGL
WINDOW_FULLSCREEN :: sdl.WINDOW_FULLSCREEN
WINDOW_BORDERLESS :: sdl.WINDOW_BORDERLESS
WINDOW_HIGH_PIXEL_DENSITY :: sdl.WINDOW_HIGH_PIXEL_DENSITY

BUTTON_LEFT :: sdl.BUTTON_LEFT
BUTTON_MIDDLE :: sdl.BUTTON_MIDDLE
BUTTON_RIGHT :: sdl.BUTTON_RIGHT

GetError :: sdl.GetError
ShowSimpleMessageBox :: sdl.ShowSimpleMessageBox

Init :: sdl.Init
SetAppMetadata :: sdl.SetAppMetadata
Quit :: proc() {
	Set_GUI_Cursor_Override(false)
	sdl.Quit()
}
CreateWindow :: sdl.CreateWindow
DestroyWindow :: sdl.DestroyWindow
GetWindowID :: sdl.GetWindowID
GetWindowFromID :: sdl.GetWindowFromID
GetWindowSizeInPixels :: sdl.GetWindowSizeInPixels
GetWindowSize :: sdl.GetWindowSize
SetWindowSize :: sdl.SetWindowSize
GetWindowTitle :: sdl.GetWindowTitle
SetWindowTitle :: sdl.SetWindowTitle
PollEvent :: proc(event: ^Event) -> bool {
	if !sdl.PollEvent(event) {return false}
	if Pixel_Density != 1 {Event_To_Pixels(event)}
	return true
}
Event_To_Pixels :: proc(event: ^Event) {
	#partial switch event.type {
	case .MOUSE_MOTION:
		event.motion.x *= Pixel_Density
		event.motion.y *= Pixel_Density
		event.motion.xrel *= Pixel_Density
		event.motion.yrel *= Pixel_Density
	case .MOUSE_BUTTON_DOWN, .MOUSE_BUTTON_UP:
		event.button.x *= Pixel_Density
		event.button.y *= Pixel_Density
	case .MOUSE_WHEEL:
		event.wheel.mouse_x *= Pixel_Density
		event.wheel.mouse_y *= Pixel_Density
	}
}
GetTicksNS :: sdl.GetTicksNS
Delay :: sdl.Delay
DelayPrecise :: sdl.DelayPrecise
GetKeyboardFocus :: sdl.GetKeyboardFocus
GetMouseFocus :: sdl.GetMouseFocus
GetWindowDisplayScale :: sdl.GetWindowDisplayScale
GetDisplayContentScale :: sdl.GetDisplayContentScale
GetPrimaryDisplay :: sdl.GetPrimaryDisplay
GetSystemTheme :: sdl.GetSystemTheme
GetMouseState :: proc(x, y: ^f32) -> MouseButtonFlags {
	buttons := sdl.GetMouseState(x, y)
	if x != nil {x^ *= Pixel_Density}
	if y != nil {y^ *= Pixel_Density}
	return buttons
}
GetRelativeMouseState :: sdl.GetRelativeMouseState
GetKeyboardState :: sdl.GetKeyboardState
Keyboard_Name :: proc(scan: Scancode) -> string {
	return string(sdl.GetKeyName(sdl.GetKeyFromScancode(scan, {}, false)))
}
Keymod :: sdl.Keymod
GetModState :: sdl.GetModState
SetWindowRelativeMouseMode :: sdl.SetWindowRelativeMouseMode
ShowCursor :: sdl.ShowCursor
HideCursor :: sdl.HideCursor
WarpMouseInWindow :: proc(window: ^Window, x, y: f32) {
	sdl.WarpMouseInWindow(window, x / Pixel_Density, y / Pixel_Density)
}
CreateSystemCursor :: sdl.CreateSystemCursor
SetCursor :: sdl.SetCursor

gui_cursor: ^Cursor
gui_cursor_kind: SystemCursor
gui_cursor_override_active: bool
gui_cursor_override_kind: SystemCursor

Set_GUI_Cursor_Override :: proc(enabled: bool, kind: SystemCursor = .DEFAULT) {
	gui_cursor_override_active = enabled
	gui_cursor_override_kind = kind
	Set_GUI_Cursor(enabled ? kind : .DEFAULT)
}

Set_GUI_Cursor :: proc(kind: SystemCursor) {
	kind_to_use := gui_cursor_override_active ? gui_cursor_override_kind : kind
	if gui_cursor == nil && kind_to_use == .DEFAULT {return}
	if gui_cursor != nil &&
	   kind_to_use == gui_cursor_kind &&
	   sdl.GetCursor() == gui_cursor {return}
	next := sdl.GetDefaultCursor()
	if kind_to_use != .DEFAULT {
		if next == nil {return}
		next = sdl.CreateSystemCursor(kind_to_use)
	}
	if next == nil {return}
	if !sdl.SetCursor(next) {
		if kind_to_use != .DEFAULT {sdl.DestroyCursor(next)}
		return
	}
	if gui_cursor != nil {sdl.DestroyCursor(gui_cursor)}
	gui_cursor = nil
	if kind_to_use != .DEFAULT {gui_cursor = next}
	gui_cursor_kind = kind_to_use
}
StartTextInput :: sdl.StartTextInput
StopTextInput :: sdl.StopTextInput
SetClipboardText :: sdl.SetClipboardText
GetClipboardText :: sdl.GetClipboardText
strlen :: sdl.strlen
free :: sdl.free

UI_Scale: f32 = 1
Pixel_Density: f32 = 1

@(private = "file")
requested_ui_scale: f32 = 1

Set_UI_Scale :: proc(scale: f32) {
	requested_ui_scale = scale
	UI_Scale = scale * Pixel_Density
}

Update_Pixel_Density :: proc(window: ^Window) -> bool {
	width, height, pixel_width, pixel_height: i32
	if window == nil ||
	   !sdl.GetWindowSize(window, &width, &height) ||
	   !sdl.GetWindowSizeInPixels(window, &pixel_width, &pixel_height) ||
	   width <= 0 ||
	   height <= 0 ||
	   pixel_width <= 0 ||
	   pixel_height <= 0 {return false}
	ratio :=
		width >= height ? f32(pixel_width) / f32(width) : f32(pixel_height) / f32(height)
	density := max(math.round(ratio * 120) / 120, f32(0.5))
	if density == Pixel_Density {return false}
	Pixel_Density = density
	UI_Scale = requested_ui_scale * density
	return true
}

Get_UI_Mouse_Position :: proc() -> (x, y: f32) {
	_ = GetMouseState(&x, &y)
	return (x - UI_Safe_Left) / UI_Scale, (y - UI_Safe_Top) / UI_Scale
}

Reset_UI_Scale :: proc() {
	when #config(KINE_ANDROID, false) || ODIN_OS == .JS {
		get_ui_scale_from_display()
	} else {
		Set_UI_Scale(1)
	}
}

@(private = "file")
get_ui_scale_from_display :: proc() {
	when #config(KINE_ANDROID, false) {
		UI_SCALE_MULTIPLIER :: 0.6
		UI_SCALE_MIN :: 1
		UI_SCALE_MAX :: 3.5

		content_scale := GetDisplayContentScale(GetPrimaryDisplay())
		if content_scale > 0.0001 {
			Set_UI_Scale(clamp(content_scale * UI_SCALE_MULTIPLIER, UI_SCALE_MIN, UI_SCALE_MAX))
		} else {
			Set_UI_Scale(UI_SCALE_MIN)
		}
	} else {
		Set_UI_Scale(1)
	}
}


UI_Safe_Left: f32 = 0
UI_Safe_Top: f32 = 0
UI_Safe_Right: f32 = 0
UI_Safe_Bottom: f32 = 0

@(private = "file")
ui_safe_last := [4]f32{-1, -1, -1, -1}

update_ui_safe_area :: proc(window: ^sdl.Window) {
	when #config(KINE_ANDROID, false) || ODIN_OS == .JS {
		if window == nil {return}
		rect: sdl.Rect
		if sdl.GetWindowSafeArea(window, &rect) {
			window_width, window_height: i32
			if !sdl.GetWindowSize(window, &window_width, &window_height) {return}
			UI_Safe_Left = max(f32(rect.x), 0)
			UI_Safe_Top = max(f32(rect.y), 0)
			UI_Safe_Right = max(f32(window_width - rect.x - rect.w), 0)
			UI_Safe_Bottom = max(f32(window_height - rect.y - rect.h), 0)
			safe_area := [4]f32{UI_Safe_Left, UI_Safe_Top, UI_Safe_Right, UI_Safe_Bottom}
			if ui_safe_last != safe_area {
				ui_safe_last = safe_area
				fmt.eprintf(
					"[safe area] left=%.0f top=%.0f right=%.0f bottom=%.0f\n",
					UI_Safe_Left,
					UI_Safe_Top,
					UI_Safe_Right,
					UI_Safe_Bottom,
				)
			}
		}
	} else {
		_ = window
	}
}
