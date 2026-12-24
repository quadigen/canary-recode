package services
// wire:service

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import sdl3 "../platform"
import signals "../signals"
import vm "../vm"

UserInputService_Class := classes.Class_Info {
	name   = "UserInputService",
	parent = &Service_Class,
}

UserInputService :: struct {
	using service:           Service,
	accelerometer_enabled:   bool,
	keyboard_enabled:        bool,
	mouse_enabled:           bool,
	touch_enabled:           bool,
	gamepad_enabled:         bool,
	gamepad_ids:             [8]u32,
	gamepad_axes:            [8][6]f32,
	gamepad_buttons:         [8][15]bool,
	gamepad_direction:       [8][2]i32,
	navigation_disabled:     [8]bool,
	mouse_icon_enabled:      bool,
	mouse_behavior:          enums.MouseBehavior,
	mouse_delta_sensitivity: f32,
	last_input_type:         enums.UserInputType,
	keys_down:               [dynamic]enums.KeyCode,
	proximity_current:       ^classes.ProximityPrompt,
	mouse_down:              [3]bool,
	mouse_location:          datatypes.Vector2,
	pending_mouse_delta:     datatypes.Vector2,
	frame_mouse_delta:       datatypes.Vector2,
	touches:                 [dynamic]UserInputTouch,
	input_began:             ^signals.Signal,
	input_changed:           ^signals.Signal,
	touch_moved:             ^signals.Signal,
	input_ended:             ^signals.Signal,
	gamepad_connected:       ^signals.Signal,
	gamepad_disconnected:    ^signals.Signal,
	mouse:                   ^Mouse,
	object_runtime:          ^classes.Registry,
}


UserInputTouch :: struct {
	id:    sdl3.FingerID,
	value: classes.InputObject_Value,
}

user_input_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(UserInputService)
	service.service = Service_Init(&UserInputService_Class, "UserInputService", data_model)
	service.keyboard_enabled = true
	service.mouse_enabled = true
	service.mouse_icon_enabled = true
	service.mouse_delta_sensitivity = 1
	service.touch_enabled = #config(KINE_ANDROID, false) || ODIN_OS == .JS
	model := cast(^DataModel)data_model
	if model != nil && model.registry != nil {
		service.signal_registry = model.registry.classes
		if model.registry.signal_registry != nil && model.registry.vm_state != nil {
			service.input_began = signals.Create(
				model.registry.signal_registry,
				model.registry.vm_state.L,
			)
			service.input_changed = signals.Create(
				model.registry.signal_registry,
				model.registry.vm_state.L,
			)
			service.touch_moved = signals.Create(
				model.registry.signal_registry,
				model.registry.vm_state.L,
			)
			service.input_ended = signals.Create(
				model.registry.signal_registry,
				model.registry.vm_state.L,
			)
			service.gamepad_connected = signals.Create(
				model.registry.signal_registry,
				model.registry.vm_state.L,
			)
			service.gamepad_disconnected = signals.Create(
				model.registry.signal_registry,
				model.registry.vm_state.L,
			)
		}
	}
	return &service.object
}

user_input_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^UserInputService)object
	switch key {
	case "AccelerometerEnabled":
		vm.PushBoolean(L, service.accelerometer_enabled)
	case "KeyboardEnabled":
		vm.PushBoolean(L, service.keyboard_enabled)
	case "MouseEnabled":
		vm.PushBoolean(L, service.mouse_enabled)
	case "TouchEnabled", "TouchScreenEnabled":
		vm.PushBoolean(L, service.touch_enabled)
	case "GamepadEnabled":
		vm.PushBoolean(L, service.gamepad_enabled)
	case "VREnabled":
		vm.PushBoolean(L, VR_Service_Enabled(&service.service))
	case "GyroscopeEnabled", "OnScreenKeyboardVisible":
		vm.PushBoolean(L, false)
	case "MouseIconEnabled":
		vm.PushBoolean(L, service.mouse_icon_enabled)
	case "MouseDeltaSensitivity":
		vm.PushNumber(L, f64(service.mouse_delta_sensitivity))
	case "MouseBehavior":
		if enum_registry == nil {return false}
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"MouseBehavior",
			i64(service.mouse_behavior),
		)
	case "InputBegan":
		signals.Push(L, service.input_began)
	case "InputChanged":
		signals.Push(L, service.input_changed)
	case "TouchMoved":
		signals.Push(L, service.touch_moved)
	case "InputEnded":
		signals.Push(L, service.input_ended)
	case "GamepadConnected":
		signals.Push(L, service.gamepad_connected)
	case "GamepadDisconnected":
		signals.Push(L, service.gamepad_disconnected)
	case "GetStringForKeyCode",
	     "GetNavigationGamepads",
	     "IsNavigationGamepad",
	     "SetNavigationGamepad",
	     "GetMouseLocation",
	     "SetMouseLocation",
	     "SetMouseCursor",
	     "GetImageForKeyCode",
	     "GetMouseDelta",
	     "GetLastInputType",
	     "IsKeyDown",
	     "IsMouseButtonPressed",
	     "GetKeysPressed",
	     "GetMouseButtonsPressed",
	     "GetFocusedTextBox",
	     "GetTouches",
	     "GetConnectedGamepads",
	     "GetGamepadConnected",
	     "GetGamepadState",
	     "IsGamepadButtonDown",
	     "GetSupportedGamepadKeyCodes",
	     "GamepadSupports",
	     "GetMouse":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

user_input_service_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	service := cast(^UserInputService)object
	switch key {
	case "MouseIconEnabled":
		service.mouse_icon_enabled = vm.ArgBoolean(L, value_index)
		if service.mouse_icon_enabled {
			_ = sdl3.ShowCursor()
		} else {
			_ = sdl3.HideCursor()
		}
	case "MouseDeltaSensitivity":
		service.mouse_delta_sensitivity = clamp(f32(vm.ArgNumber(L, value_index)), 0, 10)
	case "MouseBehavior":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, value_index, enum_registry, "MouseBehavior")
		service.mouse_behavior = enums.MouseBehavior(item.value)
		window := sdl3.GetKeyboardFocus()
		if window != nil {
			_ = sdl3.SetWindowRelativeMouseMode(window, service.mouse_behavior != .Default)
		}
	case:
		return false
	}
	return true
}

user_input_push_key :: proc(L: ^vm.State, service: ^UserInputService, key_code: enums.KeyCode) {
	_ = classes.Push_InputObject(
		L,
		service.signal_registry,
		classes.InputObject_Value {
			UserInputType = .Keyboard,
			UserInputState = .Begin,
			KeyCode = key_code,
		},
	)
}

user_input_push_mouse_button :: proc(
	L: ^vm.State,
	service: ^UserInputService,
	input_type: enums.UserInputType,
) {
	_ = classes.Push_InputObject(
		L,
		service.signal_registry,
		classes.InputObject_Value {
			UserInputType = input_type,
			UserInputState = .Begin,
			Position = {f64(service.mouse_location.X), f64(service.mouse_location.Y), 0},
		},
	)
}

GAMEPAD_INPUT_KEYS := [15]enums.KeyCode {
	.ButtonA,
	.ButtonB,
	.ButtonX,
	.ButtonY,
	.ButtonSelect,
	.None,
	.ButtonStart,
	.ButtonL3,
	.ButtonR3,
	.ButtonL1,
	.ButtonR1,
	.DPadUp,
	.DPadDown,
	.DPadLeft,
	.DPadRight,
}

gamepad_input_index :: proc(L: ^vm.State, enum_registry: ^enums.Registry, arg: int) -> int {
	item := enums.Arg_Item(L, arg, enum_registry, "UserInputType")
	return int(item.value) - int(enums.UserInputType.Gamepad1)
}

gamepad_supported_key :: proc(key: enums.KeyCode) -> bool {
	if key == .None {return false}
	for candidate in GAMEPAD_INPUT_KEYS {if key == candidate {return true}}
	return key == .Thumbstick1 || key == .Thumbstick2 || key == .ButtonL2 || key == .ButtonR2
}

user_input_push_gamepad_state :: proc(L: ^vm.State, service: ^UserInputService, slot: int) {
	vm.NewTable(L, 18)
	if slot < 0 || slot >= len(service.gamepad_ids) || service.gamepad_ids[slot] == 0 {return}
	input_type := enums.UserInputType(i64(enums.UserInputType.Gamepad1) + i64(slot))
	index := 1
	for key, i in GAMEPAD_INPUT_KEYS {
		if key == .None {continue}
		down := service.gamepad_buttons[slot][i]
		value := classes.InputObject_Value {
			UserInputType  = input_type,
			KeyCode        = key,
			UserInputState = .Begin if down else .End,
			Position       = {0, 0, 1 if down else 0},
		}
		if classes.Push_InputObject(L, service.signal_registry, value) != nil {
			vm.SetArrayValue(L, -2, index)
			index += 1
		}
	}
	axes := service.gamepad_axes[slot]

	axis_keys := [?]enums.KeyCode{.Thumbstick1, .Thumbstick2, .ButtonL2, .ButtonR2}
	for key, i in axis_keys {
		position: datatypes.Vector3
		switch i {
		case 0:
			position = {f64(axes[0]), f64(-axes[1]), 0}
		case 1:
			position = {f64(axes[2]), f64(-axes[3]), 0}
		case 2:
			position.z = f64(max(0, axes[4]))
		case 3:
			position.z = f64(max(0, axes[5]))
		}
		value := classes.InputObject_Value {
			UserInputType  = input_type,
			KeyCode        = key,
			UserInputState = .Change if i < 2 else (.Begin if position.z > 0.5 else .End),
			Position       = position,
		}
		if classes.Push_InputObject(L, service.signal_registry, value) != nil {
			vm.SetArrayValue(L, -2, index)
			index += 1
		}
	}
}

user_input_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^UserInputService)object
	switch method {
	case "GetStringForKeyCode":
		item := enums.Arg_Item(L, 2, enum_registry, "KeyCode")
		key := enums.KeyCode(item.value)

		when ODIN_OS != .JS {
			for i in 4 ..< 512 {
				scan := sdl3.Scancode(i)
				if enums.Key_Code_From_Scancode(scan) != key {continue}
				if key != .None {
					name := sdl3.Keyboard_Name(scan)
					if name != "" {vm.PushString(L, name); return 1, true}
				}
				break
			}
		}
		if item.value >= 32 && item.value <= 126 {
			byte_value := [1]u8{u8(item.value)}
			vm.PushString(L, string(byte_value[:]))
		} else {vm.PushString(L, item.name)}
		return 1, true
	case "GetNavigationGamepads":
		vm.NewTable(L, 8)
		index := 1
		for id, i in service.gamepad_ids {
			if id == 0 || service.navigation_disabled[i] {continue}
			_ = enums.Push_Item_By_Value(
				L,
				enum_registry,
				"UserInputType",
				i64(enums.UserInputType.Gamepad1) + i64(i),
			)
			vm.SetArrayValue(L, -2, index)
			index += 1
		}
		return 1, true
	case "IsNavigationGamepad", "SetNavigationGamepad":
		slot := gamepad_input_index(L, enum_registry, 2)
		if slot < 0 ||
		   slot >=
			   len(
				   service.gamepad_ids,
			   ) {return vm.RaiseError(L, "expected gamepad input type"), true}
		if method ==
		   "IsNavigationGamepad" {vm.PushBoolean(L, service.gamepad_ids[slot] != 0 && !service.navigation_disabled[slot]); return 1, true}
		service.navigation_disabled[slot] = !vm.ArgBoolean(L, 3)
		if service.navigation_disabled[slot] {
			service.gamepad_direction[slot] = {}
			classes.Gui_Gamepad_Disconnect(service.signal_registry, service.gamepad_ids[slot])
		}
		return 0, true
	case "GetConnectedGamepads":
		vm.NewTable(L, 8)
		index := 1
		for id, slot in service.gamepad_ids {
			if id == 0 {continue}
			_ = enums.Push_Item_By_Value(
				L,
				enum_registry,
				"UserInputType",
				i64(enums.UserInputType.Gamepad1) + i64(slot),
			)
			vm.SetArrayValue(L, -2, index)
			index += 1
		}
		return 1, true
	case "GetGamepadConnected":
		slot := gamepad_input_index(L, enum_registry, 2)
		vm.PushBoolean(
			L,
			slot >= 0 && slot < len(service.gamepad_ids) && service.gamepad_ids[slot] != 0,
		)
		return 1, true
	case "GetGamepadState":
		slot := gamepad_input_index(L, enum_registry, 2)
		user_input_push_gamepad_state(L, service, slot)
		return 1, true
	case "IsGamepadButtonDown":
		slot := gamepad_input_index(L, enum_registry, 2)
		item := enums.Arg_Item(L, 3, enum_registry, "KeyCode")
		key := enums.KeyCode(item.value)
		down := false
		if slot >= 0 &&
		   slot < len(service.gamepad_ids) &&
		   service.gamepad_ids[slot] != 0 &&
		   key != .None {
			for candidate, i in GAMEPAD_INPUT_KEYS {
				if key == candidate {down = service.gamepad_buttons[slot][i]; break}
			}
			if key == .ButtonL2 {down = service.gamepad_axes[slot][4] > 0.5}
			if key == .ButtonR2 {down = service.gamepad_axes[slot][5] > 0.5}
		}
		vm.PushBoolean(L, down)
		return 1, true
	case "GamepadSupports", "GetSupportedGamepadKeyCodes":
		slot := gamepad_input_index(L, enum_registry, 2)
		connected := slot >= 0 && slot < len(service.gamepad_ids) && service.gamepad_ids[slot] != 0
		if method == "GamepadSupports" {
			item := enums.Arg_Item(L, 3, enum_registry, "KeyCode")
			vm.PushBoolean(L, connected && gamepad_supported_key(enums.KeyCode(item.value)))
			return 1, true
		}
		vm.NewTable(L, 18)
		if connected {
			index := 1
			for key in GAMEPAD_INPUT_KEYS {
				if key == .None {continue}
				_ = enums.Push_Item_By_Value(L, enum_registry, "KeyCode", i64(key))
				vm.SetArrayValue(L, -2, index)
				index += 1
			}
			axis_keys := [?]enums.KeyCode{.Thumbstick1, .Thumbstick2, .ButtonL2, .ButtonR2}
			for key in axis_keys {
				_ = enums.Push_Item_By_Value(L, enum_registry, "KeyCode", i64(key))
				vm.SetArrayValue(L, -2, index)
				index += 1
			}
		}
		return 1, true
	case "GetImageForKeyCode":
		_ = enums.Arg_Item(L, 2, enum_registry, "KeyCode")

		vm.PushString(L, "")
		return 1, true
	case "GetFocusedTextBox":
		focused := classes.TextBox_Focused()

		if focused == nil {
			vm.PushNil(L)
		} else {
			classes.Push_Object(L, &focused.object)
		}

		return 1, true

	case "GetMouse":
		Mouse_Push(L, User_Input_Service_Mouse(service))
		return 1, true
	case "GetMouseLocation":
		datatypes.Push_Vector2(L, datatype_registry, service.mouse_location)
		return 1, true
	case "SetMouseLocation":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return vm.RaiseError(L, "SetMouseLocation requires Internals capability"), true
		}
		if datatype_registry == nil {return 0, true}
		position := datatypes.Arg_Vector2(L, 2, datatype_registry)
		window := sdl3.GetMouseFocus()
		if window == nil {window = sdl3.GetKeyboardFocus()}
		if window == nil {
			vm.PushBoolean(L, false)
			return 1, true
		}
		width, height: i32
		if !sdl3.GetWindowSizeInPixels(window, &width, &height) || width < 1 || height < 1 {
			vm.PushBoolean(L, false)
			return 1, true
		}
		if position.X != position.X ||
		   position.Y != position.Y ||
		   abs(position.X) > 1000000 ||
		   abs(position.Y) > 1000000 {
			vm.PushBoolean(L, false)
			return 1, true
		}
		x := clamp(
			f32(position.X) * sdl3.UI_Scale + sdl3.UI_Safe_Left,
			f32(0),
			f32(width) - sdl3.Pixel_Density,
		)
		y := clamp(
			f32(position.Y) * sdl3.UI_Scale + sdl3.UI_Safe_Top,
			f32(0),
			f32(height) - sdl3.Pixel_Density,
		)
		sdl3.WarpMouseInWindow(window, x, y)
		vm.PushBoolean(L, true)
		return 1, true
	case "SetMouseCursor":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return vm.RaiseError(L, "SetMouseCursor requires Internals capability"), true
		}
		name := vm.ArgString(L, 2)
		if name == "" || name == "Default" {
			sdl3.Set_GUI_Cursor_Override(false)
		} else if name == "ResizeEW" {
			sdl3.Set_GUI_Cursor_Override(true, .EW_RESIZE)
		} else {
			return vm.RaiseError(L, "Unsupported mouse cursor"), true
		}
		vm.PushBoolean(L, true)
		return 1, true
	case "GetTouches":
		vm.NewTable(L, len(service.touches), 0)
		for entry, i in service.touches {
			input := classes.Push_InputObject(L, service.signal_registry, entry.value)
			if input == nil {
				vm.PushNil(L)
			} else {
				vm.SetArrayValue(L, -2, i + 1)
			}
		}
		return 1, true
	case "GetMouseDelta":
		datatypes.Push_Vector2(L, datatype_registry, service.frame_mouse_delta)
		return 1, true
	case "GetLastInputType":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"UserInputType",
			i64(service.last_input_type),
		)
		return 1, true
	case "IsKeyDown":
		item: ^enums.Enum_Item
		if vm.IsString(L, 2) {
			item = enums.Enum_Item_By_Name(enum_registry, "KeyCode", vm.ArgString(L, 2))
		} else {
			item = enums.Arg_Item(L, 2, enum_registry, "KeyCode")
		}
		if item == nil {
			vm.PushBoolean(L, false)
			return 1, true
		}
		down := false
		for key_code in service.keys_down {if key_code == enums.KeyCode(item.value) {down = true; break}}
		vm.PushBoolean(L, down)
		return 1, true
	case "IsMouseButtonPressed":
		item := enums.Arg_Item(L, 2, enum_registry, "UserInputType")
		index := user_input_mouse_index(enums.UserInputType(item.value))
		vm.PushBoolean(L, index >= 0 && service.mouse_down[index])
		return 1, true
	case "GetKeysPressed":
		vm.NewTable(L, len(service.keys_down), 0)
		for key_code, i in service.keys_down {
			user_input_push_key(L, service, key_code)
			vm.SetArrayValue(L, -2, i + 1)
		}
		return 1, true
	case "GetMouseButtonsPressed":
		vm.NewTable(L, 3, 0)
		count := 0
		button_types := [3]enums.UserInputType{.MouseButton1, .MouseButton2, .MouseButton3}
		for input_type, i in button_types {
			if !service.mouse_down[i] {continue}
			user_input_push_mouse_button(L, service, input_type)
			count += 1
			vm.SetArrayValue(L, -2, count)
		}
		return 1, true
	case "GetPlatform":
		#partial switch ODIN_OS {
		case .Windows:
			{
				_ = enums.Push_Item_By_Value(
					L,
					enum_registry,
					"Windows",
					i64(enums.Platform.Windows),
				)
			}
		case .Linux:
			{
				_ = enums.Push_Item_By_Value(L, enum_registry, "Linux", i64(enums.Platform.Linux))
			}
		case .Darwin:
			{
				_ = enums.Push_Item_By_Value(L, enum_registry, "OSX", i64(enums.Platform.OSX))
			}
		case .FreeBSD:
			{
				_ = enums.Push_Item_By_Value(
					L,
					enum_registry,
					"FreeBSD",
					i64(enums.Platform.FreeBSD),
				)
			}
		case .JS:
			{
				_ = enums.Push_Item_By_Value(L, enum_registry, "JS", i64(enums.Platform.WebOS))
			}
		}
	}
	return 0, false
}

user_input_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^UserInputService)object

	if service.touch_moved != nil {
		signals.Destroy(service.touch_moved)
		service.touch_moved = nil
	}
	if !vm.Is_Closing() && service.mouse != nil {
		classes.Destroy_Hierarchy(&service.mouse.object)
	}
	service.mouse = nil
	classes.Object_Destroy(object)
	delete(service.keys_down)
	delete(service.touches)
	free(service)
}

User_Input_Service_Mouse :: proc(service: ^UserInputService) -> ^Mouse {
	if service == nil {return nil}
	if service.mouse != nil && !service.mouse.destroyed {return service.mouse}
	if service.data_model == nil || service.data_model.registry == nil {return nil}
	registry := service.data_model.registry
	if registry.classes == nil || registry.vm_state == nil {return nil}
	object, ok := classes.Push_New(registry.classes, registry.vm_state, "Mouse", false)
	if !ok || object == nil {return nil}
	service.mouse = cast(^Mouse)object
	vm.Pop(registry.vm_state.L)
	return service.mouse
}

Register_UserInputService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&UserInputService_Class,
		user_input_service_construct,
		user_input_service_destroy,
		creatable = false,
		get = user_input_service_get,
		set = user_input_service_set,
		namecall = user_input_service_namecall,
		methods = []string {
			"GetFocusedTextBox",
			"GetStringForKeyCode",
			"GetNavigationGamepads",
			"IsNavigationGamepad",
			"SetNavigationGamepad",
			"GetImageForKeyCode",
			"GetKeysPressed",
			"GetLastInputType",
			"GetMouse",
			"GetMouseButtonsPressed",
			"GetMouseDelta",
			"GetMouseLocation",
			"SetMouseLocation",
			"SetMouseCursor",
			"IsKeyDown",
			"IsMouseButtonPressed",
			"GetTouches",
			"GetConnectedGamepads",
			"GetGamepadConnected",
			"GetGamepadState",
			"IsGamepadButtonDown",
			"GetSupportedGamepadKeyCodes",
			"GamepadSupports",
		},
		member_security = []classes.Member_Security {
			classes.Method_Security(
				"SetMouseLocation",
				vm.SecurityRequirementFromValue(
					datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
				),
			),
			classes.Method_Security(
				"SetMouseCursor",
				vm.SecurityRequirementFromValue(
					datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
				),
			),
			classes.Method_Security(
				"GetMouse",
				vm.SecurityRequirementFromValue(
					datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
				),
			),
		},
	)
}
