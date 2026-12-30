package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import guilib "../gui"
import sdl3 "../platform"
import profiling "../profiling"
import signals "../signals"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:math"
import "core:slice"
import "core:strings"

GuiObject_Class := Class_Info {
	name   = "GuiObject",
	parent = &GuiBase2d_Class,
}

GuiObject :: struct {
	using object:                Object,
	bg_transparency:             f64,
	bg_color:                    datatypes.Color3,
	active:                      bool,
	auto_localize:               bool,
	localize:                    bool,
	accessibility_label:         string,
	accessibility_hint:          string,
	interactable:                bool,
	mouse_cursor:                sdl3.SystemCursor,
	border_mode:                 enums.BorderMode,
	clips_descendants:           bool,
	gui_state:                   enums.GuiState,
	input_sink:                  bool,
	position:                    datatypes.UDim2,
	selectable:                  bool,
	selection_order:             i32,
	size:                        datatypes.UDim2,
	automatic_size:              enums.AutomaticSize,
	visible:                     bool,
	zindex:                      i32,
	anchorpoint:                 datatypes.Vector2,
	rotation:                    f64,
	border_size_pixels:          i32,
	border_color3:               datatypes.Color3,
	absolute_position:           datatypes.Vector2,
	absolute_size:               datatypes.Vector2,
	selection_gained:            ^signals.Signal,
	selection_lost:              ^signals.Signal,
	input_began:                 ^signals.Signal,
	input_changed:               ^signals.Signal,
	input_ended:                 ^signals.Signal,
	mouse_enter:                 ^signals.Signal,
	mouse_leave:                 ^signals.Signal,
	mouse_moved:                 ^signals.Signal,
	mouse_wheel_forward:         ^signals.Signal,
	mouse_wheel_backward:        ^signals.Signal,
	mouse_inside:                bool,
	mouse_input_down:            [3]bool,
	layout_order:                i32,
	layout_override_active:      bool,
	layout_override_position:    datatypes.Vector2,
	layout_override_size_active: bool,
	layout_override_size:        datatypes.Vector2,
	content_size:                datatypes.Vector2,
	base_size:                   datatypes.Vector2,
	resolved_size:               datatypes.Vector2,
	previous_size:               datatypes.Vector2,
	content_offset:              datatypes.Vector2,
	resolved_size_valid:         bool,
	previous_size_valid:         bool,
	base_solved:                 bool,
	auto_solved:                 bool,
	hovered_gui:                 ^GuiObject,
	hovered_button:              ^GuiButton,
	hover_listener_registered:   bool,
	hover_visit_epoch:           u64,
	hover_chain_epoch:           u64,
	hover_event_x:               f32,
	hover_event_y:               f32,
	rotation_cache_angle:        f64,
	rotation_cache_sin:          f32,
	rotation_cache_cos:          f32,
	rotation_cache_valid:        bool,
	draw_revision:               u64,
	draw_picture:                ^kineffi.KineSkiaPicture,
	draw_picture_revision:       u64,
	draw_picture_icon_revision:  u64,
	draw_picture_scale:          f32,
	draw_picture_rect:           [4]f32,
	draw_observed_revision:      u64,
	draw_observed:               bool,
	draw_dynamic:                bool,
	layout_dirty:                bool,
	modifiers_valid:             bool,
	modifiers:                   Gui_Modifiers,
	draw_order:                  Gui_Draw_Order_Cache,
}

Gui_Modifiers :: struct {
	decorators:          GuiObject_Decorators,
	padding:             ^UIPadding,
	has_size_constraint: bool,
	has_shader:          bool,
	has_detector:        bool,
}

Gui_Draw_Order_Cache :: struct {
	objects: [dynamic]^Object,
	indices: [dynamic]i32,
}

gui_scan_modifiers :: proc(object: ^Object) -> Gui_Modifiers {
	result: Gui_Modifiers
	if object == nil {return result}
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &UIPadding_Class) {
			if result.padding == nil {result.padding = cast(^UIPadding)child}
			continue
		}
		if Is_A_Class(child, &UISizeConstraint_Class) ||
		   Is_A_Class(child, &UIAspectRatioConstraint_Class) {
			result.has_size_constraint = true
			continue
		}
		if Is_A_Class(child, &UIShader_Class) {result.has_shader = true}
		if Is_A_Class(child, &UIDragDetector_Class) || Is_A_Class(child, &UIScaleDetector_Class) {
			result.has_detector = true
		}
		decorators := &result.decorators
		if decorators.shadow == nil &&
		   Is_A_Class(child, &UIShadow_Class) {decorators.shadow = child}
		if decorators.backdrop == nil &&
		   Is_A_Class(child, &UIBackdrop_Class) {decorators.backdrop = child}
		if decorators.stroke == nil &&
		   Is_A_Class(child, &UIStroke_Class) {decorators.stroke = child}
		if decorators.magnifier == nil &&
		   Is_A_Class(child, &UIMagnifier_Class) {decorators.magnifier = child}
		if decorators.motion_blur == nil && Is_A_Class(child, &UIMotionBlur_Class) {
			decorators.motion_blur = child
		}
		if decorators.squircle == nil &&
		   Is_A_Class(child, &UISquircle_Class) {decorators.squircle = child}
		if decorators.corner == nil &&
		   Is_A_Class(child, &UICorner_Class) {decorators.corner = child}
	}
	return result
}

gui_object_modifiers :: #force_inline proc(gui: ^GuiObject) -> ^Gui_Modifiers {
	if !gui.modifiers_valid {
		gui.modifiers = gui_scan_modifiers(&gui.object)
		gui.modifiers_valid = true
	}
	return &gui.modifiers
}

Gui_Object_Children_Changed :: proc(object: ^Object) {
	if object == nil || !Is_A_Class(object, &GuiObject_Class) {return}
	(cast(^GuiObject)object).modifiers_valid = false
}

gui_draw_order_cache_release :: proc(cache: ^Gui_Draw_Order_Cache) {
	delete(cache.objects)
	delete(cache.indices)
	cache^ = {}
}

gui_native_input_focus: ^GuiObject

gui_object_dispatch_native_input :: proc(gui: ^GuiObject, event: Gui_Input_Event) {
	if gui == nil ||
	   gui.destroyed ||
	   gui.object.class == nil ||
	   gui.object.class.gui_input == nil {return}


	native_event := event
	#partial switch event.type {
	case .Mouse_Move, .Mouse_Button_Down, .Mouse_Button_Up, .Mouse_Wheel:
		local_x, local_y := GuiObject_screen_to_local(gui, event.x, event.y)
		native_event.x = local_x - gui.absolute_position.X
		native_event.y = local_y - gui.absolute_position.Y
	}
	gui.object.class.gui_input(rawptr(&gui.object), native_event)
}

gui_object_set_native_input_focus :: proc(gui: ^GuiObject) {
	if gui_native_input_focus == gui {return}
	previous := gui_native_input_focus
	gui_native_input_focus = nil
	if previous != nil && !previous.destroyed {
		gui_object_dispatch_native_input(previous, Gui_Input_Event{type = .Focus_Lost})
	}
	if previous != nil {
		if window := sdl3.GetKeyboardFocus(); window != nil {
			_ = sdl3.StopTextInput(window)
		}
	}
	if gui != nil &&
	   !gui.destroyed &&
	   gui.object.class != nil &&
	   gui.object.class.gui_input != nil {
		gui_native_input_focus = gui
		if window := sdl3.GetKeyboardFocus(); window != nil {
			_ = sdl3.StartTextInput(window)
		}
		gui_object_dispatch_native_input(gui, Gui_Input_Event{type = .Focus_Gained})
	}
}

gui_object_native_modifiers :: proc(raw: u16) -> u32 {
	result: u32
	if (raw & 0x0003) != 0 {result |= 1 << 1}
	if (raw & 0x00c0) != 0 {result |= 1 << 0}
	if (raw & 0x0300) != 0 {result |= 1 << 2}
	if (raw & 0x0c00) != 0 {result |= 1 << 3}
	if (raw & 0x2000) != 0 {result |= 1 << 4}
	if (raw & 0x1000) != 0 {result |= 1 << 5}
	return result
}

GuiObject_Init :: proc() -> GuiObject {
	Gui_Layout_Mark_Dirty()
	return GuiObject {
		object = Object_Init(&GuiObject_Class),
		position = datatypes.UDim2{0, 0, 0, 0},
		bg_color = datatypes.Color3{R = 1, G = 1, B = 1},
		size = datatypes.UDim2{0, 100, 0, 100},
		anchorpoint = datatypes.Vector2{0, 0},
		rotation = 0,
		automatic_size = .None,
		active = false,
		auto_localize = true,
		localize = true,
		interactable = true,
		selectable = false,
		visible = true,
		zindex = 0,
		border_size_pixels = 0,
		input_sink = false,
		gui_state = enums.GuiState.Idle,
		bg_transparency = 0,
		absolute_position = datatypes.Vector2{0, 0},
		absolute_size = datatypes.Vector2{0, 0},
	}
}

gui_hover_listeners: [dynamic]^GuiObject
gui_hover_previous: [dynamic]^GuiObject
gui_hover_next: [dynamic]^GuiObject
gui_hover_epoch: u64

gui_mouse_captured: [3][dynamic]^GuiObject
gui_event_depth: int
gui_event_invalidated: [dynamic]^GuiObject

gui_object_event_invalid :: proc(gui: ^GuiObject) -> bool {
	if gui == nil {return true}
	if gui_event_depth == 0 || len(gui_event_invalidated) == 0 {return false}
	for dead in gui_event_invalidated {
		if dead == gui {return true}
	}
	return false
}

gui_object_remove_from_tracking :: proc(items: ^[dynamic]^GuiObject, gui: ^GuiObject) {
	index := 0
	for index < len(items^) {
		if items^[index] != gui {
			index += 1
			continue
		}
		items^[index] = items^[len(items^) - 1]
		_ = pop(items)
	}
}

gui_object_untrack :: proc(gui: ^GuiObject) {
	if gui == nil {return}
	if gui_event_depth > 0 {append(&gui_event_invalidated, gui)}
	if registry := gui.signal_registry; registry != nil {
		if registry.gui_selected == gui {registry.gui_selected = nil}
		if registry.gui_gamepad_pressed == gui {registry.gui_gamepad_pressed = nil}
	}
	if gui.hover_listener_registered {
		gui_object_remove_from_tracking(&gui_hover_listeners, gui)
		gui.hover_listener_registered = false
	}
	gui_object_remove_from_tracking(&gui_hover_previous, gui)
	gui_object_remove_from_tracking(&gui_hover_next, gui)
	for i in 0 ..< 3 {
		gui_object_remove_from_tracking(&gui_mouse_captured[i], gui)
		gui.mouse_input_down[i] = false
	}
}

gui_object_ensure_signal :: proc(gui: ^GuiObject, signal: ^^signals.Signal, hover: bool = false) {
	if gui == nil ||
	   gui.object.signal_registry == nil ||
	   gui.object.signal_registry.signal_registry == nil {
		return
	}

	if signal^ == nil {
		signal^ = signals.Create(gui.object.signal_registry.signal_registry)
	}
	if hover && !gui.hover_listener_registered && signal^ != nil {
		append(&gui_hover_listeners, gui)
		gui.hover_listener_registered = true
	}
}

GuiObject_ensure_signals :: proc(gui: ^GuiObject) {
	if gui == nil {return}
	gui_object_ensure_signal(gui, &gui.input_began)
	gui_object_ensure_signal(gui, &gui.input_changed)
	gui_object_ensure_signal(gui, &gui.input_ended)
	gui_object_ensure_signal(gui, &gui.mouse_enter, true)
	gui_object_ensure_signal(gui, &gui.mouse_leave, true)
	gui_object_ensure_signal(gui, &gui.mouse_moved, true)
	gui_object_ensure_signal(gui, &gui.mouse_wheel_forward)
	gui_object_ensure_signal(gui, &gui.mouse_wheel_backward)
}

GuiObject_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	gui_object := new(GuiObject)
	gui_object^ = GuiObject_Init()
	gui_object.name = "GuiObject"
	return &gui_object.object
}

GuiObject_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Gui_Layout_Mark_Dirty()
	if gui_native_input_focus == cast(^GuiObject)object {
		gui_object_set_native_input_focus(nil)
	}
	gui := cast(^GuiObject)object
	GuiObject_Free_Signals(gui)
	delete(gui.accessibility_label)
	delete(gui.accessibility_hint)
	Object_Destroy(object)
	free(gui)
}

GuiObject_Free_Signals :: proc(gui: ^GuiObject) {
	if gui == nil {return}

	Gui_Layout_Mark_Dirty()
	gui_object_untrack(gui)
	gui_discard_picture(gui)
	gui_draw_order_cache_release(&gui.draw_order)
	gui.modifiers_valid = false
	if gui.selection_gained !=
	   nil {signals.Destroy(gui.selection_gained); gui.selection_gained = nil}
	if gui.selection_lost != nil {signals.Destroy(gui.selection_lost); gui.selection_lost = nil}

	if gui.input_began != nil {
		signals.Destroy(gui.input_began)
		gui.input_began = nil
	}
	if gui.input_changed != nil {
		signals.Destroy(gui.input_changed)
		gui.input_changed = nil
	}
	if gui.input_ended != nil {
		signals.Destroy(gui.input_ended)
		gui.input_ended = nil
	}
	if gui.mouse_enter != nil {
		signals.Destroy(gui.mouse_enter)
		gui.mouse_enter = nil
	}
	if gui.mouse_leave != nil {
		signals.Destroy(gui.mouse_leave)
		gui.mouse_leave = nil
	}
	if gui.mouse_moved != nil {
		signals.Destroy(gui.mouse_moved)
		gui.mouse_moved = nil
	}
	if gui.mouse_wheel_forward != nil {
		signals.Destroy(gui.mouse_wheel_forward)
		gui.mouse_wheel_forward = nil
	}
	if gui.mouse_wheel_backward != nil {
		signals.Destroy(gui.mouse_wheel_backward)
		gui.mouse_wheel_backward = nil
	}
}

gui_discard_picture :: proc(gui: ^GuiObject) {
	if gui.draw_picture != nil {
		kineffi.Kine_Skia_Picture_Destroy(gui.draw_picture)
		gui.draw_picture = nil
	}
}

gui_invalidate_draw :: proc(object: ^Object) {
	object := object
	if object != nil && !Is_A_Class(object, &GuiObject_Class) {object = object.parent}
	for Is_A_Class(object, &GuiObject_Class) {
		gui := cast(^GuiObject)object
		gui.draw_revision += 1
		object = object.parent
	}
}

gui_mark_layout_for :: proc(object: ^Object, full := true) {
	gui_layout_dirty = true
	gui_render_revision += 1
	surfacegui_mark_dirty_for(object)
	root: ^GuiObject
	for current := object; current != nil; current = current.parent {
		if Is_A_Class(current, &GuiObject_Class) {
			root = cast(^GuiObject)current
		} else if root != nil {
			break
		}
	}
	gui_layout_full_dirty = gui_layout_full_dirty || full
	if root == nil {
		gui_layout_all_dirty = true
		return
	}
	root.layout_dirty = true
	gui_invalidate_draw(object)
}

GuiObject_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	gui := cast(^GuiObject)object

	switch key {
	case "ContainsPoint":
		vm.PushUserdataMethod(L, key)
	case "Active":
		vm.PushBoolean(L, gui.active)
	case "AutoLocalize":
		vm.PushBoolean(L, gui.auto_localize)
	case "Localize":
		vm.PushBoolean(L, gui.localize)
	case "AccessibilityLabel":
		vm.PushString(L, gui.accessibility_label)
	case "AccessibilityHint":
		vm.PushString(L, gui.accessibility_hint)
	case "Interactable":
		vm.PushBoolean(L, gui.interactable)
	case "MouseCursor":
		vm.PushString(L, GuiObject_cursor_name(gui.mouse_cursor))

	case "LayoutOrder":
		vm.PushNumber(L, f64(gui.layout_order))

	case "BackgroundTransparency", "Transparency":
		vm.PushNumber(L, gui.bg_transparency)

	case "ClipsDescendants":
		vm.PushBoolean(L, gui.clips_descendants)

	case "InputSink":
		vm.PushBoolean(L, gui.input_sink)
	case "HasNativeInput":
		vm.PushBoolean(L, gui.object.class != nil && gui.object.class.gui_input != nil)

	case "SelectionOrder":
		vm.PushNumber(L, f64(gui.selection_order))
	case "Selectable":
		vm.PushBoolean(L, gui.selectable)

	case "Visible":
		vm.PushBoolean(L, gui.visible)

	case "ZIndex":
		vm.PushNumber(L, f64(gui.zindex))

	case "BorderSizePixel":
		vm.PushNumber(L, f64(gui.border_size_pixels))

	case "BorderColor3":
		if datatype_registry == nil {
			return false
		}
		datatypes.Push_Color3(L, datatype_registry, gui.border_color3)

	case "BorderMode":
		if enum_registry == nil {
			return false
		}

		_ = enums.Push_Item_By_Value(L, enum_registry, "BorderMode", i64(gui.border_mode))

	case "GuiState":
		if enum_registry == nil {
			return false
		}

		_ = enums.Push_Item_By_Value(L, enum_registry, "GuiState", i64(gui.gui_state))

	case "BackgroundColor3":
		if datatype_registry == nil {
			return false
		}

		datatypes.Push_Color3(L, datatype_registry, gui.bg_color)

	case "Position":
		if datatype_registry == nil {
			return false
		}

		datatypes.Push_UDim2(L, datatype_registry, gui.position)

	case "Size":
		if datatype_registry == nil {
			return false
		}

		datatypes.Push_UDim2(L, datatype_registry, gui.size)

	case "AutomaticSize":
		if enum_registry == nil {
			return false
		}

		_ = enums.Push_Item_By_Value(L, enum_registry, "AutomaticSize", i64(gui.automatic_size))

	case "AnchorPoint":
		if datatype_registry == nil {
			return false
		}

		datatypes.Push_Vector2(L, datatype_registry, gui.anchorpoint)

	case "Rotation":
		vm.PushNumber(L, gui.rotation)

	case "AbsolutePosition":
		if datatype_registry == nil {
			return false
		}

		datatypes.Push_Vector2(L, datatype_registry, gui.absolute_position)

	case "AbsoluteSize":
		if datatype_registry == nil {
			return false
		}

		size := gui.absolute_size
		if !gui.base_solved {
			ctx := Class_Step_Context {
				viewport_width  = gui_layout_last_width,
				viewport_height = gui_layout_last_height,
			}
			_, _, width, height := GuiObject_get_absolute_transform(object, &ctx)
			size = {max(0, width), max(0, height)}
		}
		datatypes.Push_Vector2(L, datatype_registry, size)

	case "InputBegan":
		gui_object_ensure_signal(gui, &gui.input_began)
		signals.Push(L, gui.input_began)

	case "InputChanged":
		gui_object_ensure_signal(gui, &gui.input_changed)
		signals.Push(L, gui.input_changed)

	case "InputEnded":
		gui_object_ensure_signal(gui, &gui.input_ended)
		signals.Push(L, gui.input_ended)

	case "SelectionGained":
		gui_object_ensure_signal(gui, &gui.selection_gained)
		signals.Push(L, gui.selection_gained)
	case "SelectionLost":
		gui_object_ensure_signal(gui, &gui.selection_lost)
		signals.Push(L, gui.selection_lost)
	case "MouseEnter":
		gui_object_ensure_signal(gui, &gui.mouse_enter, true)
		signals.Push(L, gui.mouse_enter)

	case "MouseLeave":
		gui_object_ensure_signal(gui, &gui.mouse_leave, true)
		signals.Push(L, gui.mouse_leave)

	case "MouseMoved":
		gui_object_ensure_signal(gui, &gui.mouse_moved, true)
		signals.Push(L, gui.mouse_moved)

	case "MouseWheelForward":
		gui_object_ensure_signal(gui, &gui.mouse_wheel_forward)
		signals.Push(L, gui.mouse_wheel_forward)

	case "MouseWheelBackward":
		gui_object_ensure_signal(gui, &gui.mouse_wheel_backward)
		signals.Push(L, gui.mouse_wheel_backward)

	case:
		return false
	}

	return true
}

Gui_Object_Can_Display :: proc(object: ^Object) -> bool {
	if object == nil || object.destroyed {return false}
	registry := object.signal_registry
	if registry == nil || registry.screen_gui_can_display == nil {return true}
	return registry.screen_gui_can_display(object, registry.data_model)
}

GuiObject_effectively_visible :: proc(gui: ^GuiObject) -> bool {
	if gui == nil || gui.destroyed || !gui.visible {
		return false
	}

	current := gui.object.parent

	for current != nil {
		if Is_A_Class(current, &GuiObject_Class) {
			if !(cast(^GuiObject)current).visible {return false}
		} else if Is_A_Class(current, &ScreenGui_Class) {
			if !ScreenGui_Is_Visible(cast(^ScreenGui)current) {return false}
		} else if Is_A_Class(current, &SurfaceGui_Class) {
			if !(cast(^SurfaceGui)current).enabled ||
			   !Gui_Object_Can_Display(current) {return false}
		} else if Is_A_Class(current, &BillboardGui_Class) {
			if !(cast(^BillboardGui)current).enabled || !Gui_Object_Can_Display(current) {
				return false
			}
		}

		current = current.parent
	}

	return true
}

GuiObject_get_absolute_transform :: proc(
	object: ^Object,
	ctx: ^Class_Step_Context,
) -> (
	x, y, width, height: f32,
) {
	if object == nil {
		return 0, 0, f32(ctx.viewport_width), f32(ctx.viewport_height)
	}
	if transform := ctx.gui_transform; transform.object == object {
		return transform.x, transform.y, transform.width, transform.height
	}
	if Is_A_Class(object, &ScreenGui_Class) {
		screen_gui := cast(^ScreenGui)object

		width = screen_gui.size.X
		height = screen_gui.size.Y

		if width <= 0 {
			width = f32(ctx.viewport_width)
		}

		if height <= 0 {
			height = f32(ctx.viewport_height)
		}

		return screen_gui.render_offset.X, screen_gui.render_offset.Y, width, height
	}

	if Is_A_Class(object, &BillboardGui_Class) {
		x, y, w, h, _ := BillboardGui_Project(cast(^BillboardGui)object, ctx)
		return x, y, w, h
	}
	if Is_A_Class(object, &SurfaceGui_Class) {
		surface_gui := cast(^SurfaceGui)object
		part := surfacegui_target_part(surface_gui)

		width, height = surfacegui_canvas_size(surface_gui, part)

		if width <= 0 {
			width = f32(ctx.viewport_width)
		}

		if height <= 0 {
			height = f32(ctx.viewport_height)
		}

		return 0, 0, width, height
	}

	if !Is_A_Class(object, &GuiObject_Class) {
		return GuiObject_get_absolute_transform(object.parent, ctx)
	}

	gui_cached := cast(^GuiObject)object
	if ctx.gui_transform.object == nil &&
	   !gui_layout_all_dirty &&
	   !gui_layout_solving &&
	   (!gui_layout_dirty || !gui_layout_tree_dirty(object)) &&
	   gui_cached.base_solved &&
	   gui_cached.resolved_size_valid &&
	   ctx.viewport_width == gui_layout_last_width &&
	   ctx.viewport_height == gui_layout_last_height {
		return gui_cached.absolute_position.X,
			gui_cached.absolute_position.Y,
			gui_cached.absolute_size.X,
			gui_cached.absolute_size.Y
	}

	parent_x, parent_y, parent_width, parent_height := GuiObject_get_absolute_transform(
		object.parent,
		ctx,
	)
	parent_width, parent_height = scrolling_frame_content_size(
		object.parent,
		parent_width,
		parent_height,
	)

	gui := cast(^GuiObject)object
	padding_x, padding_y: f32
	if Is_A_Class(object.parent, &GuiObject_Class) {
		parent_gui := cast(^GuiObject)object.parent
		left, right, top, bottom, _ := gui_resolve_uipadding(
			parent_gui,
			nil,
			parent_width,
			parent_height,
		)
		padding_x, padding_y = left, top
		parent_width = max(0, parent_width - left - right)
		parent_height = max(0, parent_height - top - bottom)
	}

	if gui.layout_override_size_active {
		width = gui.layout_override_size.X
		height = gui.layout_override_size.Y
	} else if gui.resolved_size_valid {
		width = gui.resolved_size.X
		height = gui.resolved_size.Y
	} else {
		width = gui.size.X_Scale * parent_width + gui.size.X_Offset
		height = gui.size.Y_Scale * parent_height + gui.size.Y_Offset
	}

	width, height = GuiObject_Constrain_Size(gui, width, height)

	if gui.layout_override_active {
		x = parent_x + gui.layout_override_position.X

		y = parent_y + gui.layout_override_position.Y
	} else {
		x =
			parent_x +
			padding_x +
			gui.position.X_Scale * parent_width +
			gui.position.X_Offset -
			gui.anchorpoint.X * width

		y =
			parent_y +
			padding_y +
			gui.position.Y_Scale * parent_height +
			gui.position.Y_Offset -
			gui.anchorpoint.Y * height
	}

	if object.parent != nil && Is_A_Class(object.parent, &ScrollingFrame_Class) {
		scrolling := cast(^ScrollingFrame)object.parent
		x -= scrolling.canvas_position.X
		y -= scrolling.canvas_position.Y
	}

	return x, y, width, height
}

GuiObject_point_in_rect :: proc(
	x, y: f32,
	position: datatypes.Vector2,
	size: datatypes.Vector2,
) -> bool {
	return(
		x >= position.X &&
		y >= position.Y &&
		x <= position.X + size.X &&
		y <= position.Y + size.Y \
	)
}

GuiObject_accepts_pointer :: proc(gui: ^GuiObject) -> bool {
	if gui == nil {
		return false
	}

	if !gui.interactable {return false}
	if gui.input_sink ||
	   gui.active ||
	   (gui.object.class != nil && gui.object.class.gui_input != nil) ||
	   Is_A_Class(&gui.object, &TextBox_Class) ||
	   Is_A_Class(&gui.object, &GuiButton_Class) {return true}
	if !gui_object_modifiers(gui).has_detector {return false}
	for child in gui.object.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &UIDragDetector_Class) &&
		   (cast(^UIDragDetector)child).enabled {return true}
		if Is_A_Class(child, &UIScaleDetector_Class) &&
		   (cast(^UIScaleDetector)child).enabled {return true}
	}
	return false
}


GuiObject_paints :: proc(gui: ^GuiObject) -> bool {
	if gui == nil {
		return false
	}

	if gui.bg_transparency < 1 {
		return true
	}

	if shader := UIShader_Find(&gui.object); shader != nil && shader.compiled != nil {
		return true
	}


	switch {
	case Is_A_Class(&gui.object, &ViewportFrame_Class):
		frame := cast(^ViewportFrame)gui
		return frame.current_camera != nil && frame.image_transparency < 1
	case Is_A_Class(&gui.object, &ImageLabel_Class):
		label := cast(^ImageLabel)gui
		if label.stored_image != nil && label.image_transparency < 1 {return true}
	case Is_A_Class(&gui.object, &ImageButton_Class):
		button := cast(^ImageButton)gui
		if button.stored_image != nil && button.image_transparency < 1 {return true}
	case Is_A_Class(&gui.object, &TextLabel_Class):
		label := cast(^TextLabel)gui
		if label.text != "" && label.text_transparency < 1 {return true}
	case Is_A_Class(&gui.object, &TextButton_Class):
		button := cast(^TextButton)gui
		if button.text != "" && button.text_transparency < 1 {return true}
	}

	return false
}

GuiObject_contains_point :: proc(gui: ^GuiObject, x, y: f32) -> bool {
	if !GuiObject_effectively_visible(gui) {
		return false
	}

	local_x, local_y := GuiObject_screen_to_local(gui, x, y)
	if !GuiObject_point_in_rect(local_x, local_y, gui.absolute_position, gui.absolute_size) {
		return false
	}

	current := gui.object.parent

	for current != nil {
		if Is_A_Class(current, &GuiObject_Class) {
			parent_gui := cast(^GuiObject)current

			if parent_gui.clips_descendants && !gui_object_point_in_child_area(parent_gui, x, y) {
				return false
			}
		}

		current = current.parent
	}

	return true
}

GuiObject_screen_to_local :: proc(gui: ^GuiObject, x, y: f32) -> (f32, f32) {
	px, py := x, y
	if gui == nil {return px, py}

	if gui.object.parent != nil && Is_A_Class(gui.object.parent, &GuiObject_Class) {
		px, py = GuiObject_screen_to_local(cast(^GuiObject)gui.object.parent, x, y)
	}

	return gui_object_unrotate(gui, px, py)
}

gui_object_unrotate :: #force_inline proc(gui: ^GuiObject, x, y: f32) -> (f32, f32) {
	if gui.rotation == 0 {return x, y}
	if !gui.rotation_cache_valid || gui.rotation_cache_angle != gui.rotation {
		angle := math.to_radians(f32(-gui.rotation))
		gui.rotation_cache_sin = math.sin(angle)
		gui.rotation_cache_cos = math.cos(angle)
		gui.rotation_cache_angle = gui.rotation
		gui.rotation_cache_valid = true
	}
	center_x := gui.absolute_position.X + gui.absolute_size.X * 0.5
	center_y := gui.absolute_position.Y + gui.absolute_size.Y * 0.5
	dx := x - center_x
	dy := y - center_y
	return center_x + dx * gui.rotation_cache_cos - dy * gui.rotation_cache_sin,
		center_y + dx * gui.rotation_cache_sin + dy * gui.rotation_cache_cos
}

gui_object_containing_screen :: proc(gui: ^GuiObject) -> ^ScreenGui {
	if gui == nil {
		return nil
	}

	current := gui.object.parent

	for current != nil {
		if Is_A_Class(current, &ScreenGui_Class) {
			return cast(^ScreenGui)current
		}

		current = current.parent
	}

	return nil
}

gui_object_containing_surface :: proc(gui: ^GuiObject) -> ^SurfaceGui {
	if gui == nil {
		return nil
	}

	current := gui.object.parent

	for current != nil {
		if Is_A_Class(current, &SurfaceGui_Class) {
			return cast(^SurfaceGui)current
		}

		current = current.parent
	}

	return nil
}

gui_object_is_overlay_pass :: proc(screen: ^ScreenGui) -> bool {
	if screen == nil {return false}
	if screen.render_on_top {return true}
	for parent := screen.object.parent; parent != nil; parent = parent.parent {
		if Is_A(parent, "PlayerGui") {return true}
		if Is_A(parent, "StarterGui") && parent.name == "StarterGui" {return true}
		if Is_A(parent, "Workspace") {return false}
	}
	return false
}

Gui_Overlay_Needs_Backdrop :: proc(registry: ^Registry) -> bool {
	backdrop_classes := [?]string{"UIBackdrop", "UIMagnifier", "UIShader"}
	for class_name in backdrop_classes {
		descriptor := Find_Class(registry, class_name)
		if descriptor == nil {continue}
		for object in descriptor.instances {
			if object == nil || object.destroyed || !Is_A_Class(object.parent, &GuiObject_Class) {
				continue
			}
			switch object.class {
			case &UIBackdrop_Class:
				if !UIBackdrop_Samples_Background(cast(^UIBackdrop)object) {continue}
			case &UIMagnifier_Class:
				effect := cast(^UIMagnifier)object
				if !effect.enabled || effect.zoom <= 1 || effect.transparency >= 1 {continue}
			case &UIShader_Class:
				effect := cast(^UIShader)object
				if !effect.enabled || !strings.contains(effect.source, "backdrop") {continue}
			}
			gui := cast(^GuiObject)object.parent
			if !GuiObject_effectively_visible(gui) {continue}
			for parent := gui.object.parent; parent != nil; parent = parent.parent {
				if Is_A_Class(parent, &ScreenGui_Class) {
					viewport_sample := false
					if Is_A_Class(object, &UIBackdrop_Class) {
						viewport_sample = (cast(^UIBackdrop)object).sample_3d_viewport
					}
					if gui_object_is_overlay_pass(cast(^ScreenGui)parent) || viewport_sample {
						return true
					}
					break
				}
			}
		}
	}
	return false
}

Gui_Viewport_Needs_Backdrop :: proc(registry: ^Registry) -> bool {
	if registry == nil {return false}
	descriptor := Find_Class(registry, "UIBackdrop")
	if descriptor == nil {return false}
	for object in descriptor.instances {
		if object == nil ||
		   object.destroyed ||
		   !Is_A_Class(object, &UIBackdrop_Class) ||
		   !(cast(^UIBackdrop)object).sample_3d_viewport ||
		   !UIBackdrop_Samples_Background(cast(^UIBackdrop)object) {
			continue
		}
		if !Is_A_Class(object.parent, &GuiObject_Class) {continue}
		gui := cast(^GuiObject)object.parent
		if !GuiObject_effectively_visible(gui) {continue}
		for parent := gui.object.parent; parent != nil; parent = parent.parent {
			if Is_A_Class(parent, &ScreenGui_Class) {
				if !gui_object_is_overlay_pass(cast(^ScreenGui)parent) {return true}
				break
			}
		}
	}
	return false
}

gui_object_visit_painted_subtree :: proc(
	object: ^Object,
	screen: ^ScreenGui,
	x, y: f32,
	seq: ^int,
	best: ^^GuiObject,
	best_seq: ^int,
	require_paint: bool,
) {
	if object == nil {
		return
	}

	for child in object.children {
		if child == nil || child.destroyed {
			continue
		}

		if Is_A_Class(child, &GuiObject_Class) &&
		   gui_object_containing_screen(cast(^GuiObject)child) == screen {
			gui := cast(^GuiObject)child

			if gui.visible &&
			   GuiObject_effectively_visible(gui) &&
			   GuiObject_accepts_pointer(gui) &&
			   (!require_paint || GuiObject_paints(gui)) &&
			   GuiObject_contains_point(gui, x, y) {
				seq^ += 1

				if seq^ > best_seq^ {
					best^ = gui
					best_seq^ = seq^
				}
			}
		}

		gui_object_visit_painted_subtree(child, screen, x, y, seq, best, best_seq, require_paint)
	}
}

gui_object_visit_surface_subtree :: proc(
	object: ^Object,
	surface: ^SurfaceGui,
	x, y: f32,
	seq: ^int,
	best: ^^GuiObject,
	best_seq: ^int,
	require_paint: bool,
) {
	if object == nil {
		return
	}

	for child in object.children {
		if child == nil || child.destroyed {
			continue
		}

		if Is_A_Class(child, &GuiObject_Class) &&
		   gui_object_containing_surface(cast(^GuiObject)child) == surface {
			gui := cast(^GuiObject)child

			if gui.visible &&
			   GuiObject_effectively_visible(gui) &&
			   GuiObject_accepts_pointer(gui) &&
			   (!require_paint || GuiObject_paints(gui)) &&
			   GuiObject_contains_point(gui, x, y) {
				seq^ += 1

				if seq^ > best_seq^ {
					best^ = gui
					best_seq^ = seq^
				}
			}
		}

		gui_object_visit_surface_subtree(child, surface, x, y, seq, best, best_seq, require_paint)
	}
}


gui_object_point_in_own_rect :: proc(gui: ^GuiObject, x, y: f32) -> bool {
	if gui == nil || gui.absolute_size.X <= 0 || gui.absolute_size.Y <= 0 {return false}
	px, py := GuiObject_screen_to_local(gui, x, y)
	return GuiObject_point_in_rect(px, py, gui.absolute_position, gui.absolute_size)
}

gui_object_point_in_child_area :: proc(gui: ^GuiObject, x, y: f32) -> bool {
	px, py := GuiObject_screen_to_local(gui, x, y)
	width, height := scrolling_frame_content_size(
		&gui.object,
		gui.absolute_size.X,
		gui.absolute_size.Y,
	)
	return GuiObject_point_in_rect(px, py, gui.absolute_position, {width, height})
}

gui_child_zindex :: #force_inline proc(object: ^Object) -> i32 {
	if object == nil || object.destroyed {return 0}
	if object.class == &Path2D_Class {return (cast(^Path2D)object).zindex}
	if !Is_A_Class(object, &GuiObject_Class) {return 0}
	return (cast(^GuiObject)object).zindex
}

gui_children_in_draw_order :: proc(object: ^Object) -> (children: []^Object, allocated: bool) {
	children = object.children[:]
	for i in 1 ..< len(children) {
		if gui_child_zindex(children[i - 1]) <= gui_child_zindex(children[i]) {continue}
		if cache := gui_draw_order_cache_for(object); cache != nil {
			if !gui_draw_order_cache_matches(cache, children) {
				gui_draw_order_cache_build(cache, children)
			}
			return cache.objects[:], false
		}
		ordered := make([]^Object, len(children))
		gui_draw_order_sort(ordered, nil, children)
		return ordered, true
	}
	return
}

gui_draw_order_cache_for :: proc(object: ^Object) -> ^Gui_Draw_Order_Cache {
	if len(object.children) == 0 ||
	   object.children[0] == nil ||
	   object.children[0].parent != object {
		return nil
	}
	if Is_A_Class(object, &GuiObject_Class) {return &(cast(^GuiObject)object).draw_order}
	if Is_A_Class(object, &ScreenGui_Class) {return &(cast(^ScreenGui)object).draw_order}
	return nil
}

gui_draw_order_cache_matches :: proc(cache: ^Gui_Draw_Order_Cache, children: []^Object) -> bool {
	if len(cache.objects) != len(children) || len(cache.indices) != len(children) {return false}
	previous_z: i32
	previous_index: i32 = -1
	for object, i in cache.objects {
		index := cache.indices[i]
		if index < 0 || int(index) >= len(children) || children[index] != object {return false}
		z := gui_child_zindex(object)
		if i > 0 && (z < previous_z || (z == previous_z && index < previous_index)) {return false}
		previous_z = z
		previous_index = index
	}
	return true
}

Gui_Draw_Order_Key :: struct {
	z:     i32,
	index: i32,
}

gui_draw_order_sort :: proc(objects: []^Object, indices: []i32, children: []^Object) {
	keys := make([]Gui_Draw_Order_Key, len(children))
	defer delete(keys)
	for child, i in children {
		keys[i] = {gui_child_zindex(child), i32(i)}
	}
	slice.sort_by(keys, proc(a, b: Gui_Draw_Order_Key) -> bool {
		return a.z < b.z || (a.z == b.z && a.index < b.index)
	})
	for key, i in keys {
		objects[i] = children[key.index]
		if indices != nil {indices[i] = key.index}
	}
}

gui_draw_order_cache_build :: proc(cache: ^Gui_Draw_Order_Cache, children: []^Object) {
	resize(&cache.objects, len(children))
	resize(&cache.indices, len(children))
	gui_draw_order_sort(cache.objects[:], cache.indices[:], children)
}

gui_object_hit_subtree_reverse :: proc(
	object: ^Object,
	x, y: f32,
	require_paint: bool,
) -> ^GuiObject {
	if object == nil {return nil}
	base_x, base_y := x, y
	if Is_A_Class(object, &GuiObject_Class) {
		base_x, base_y = GuiObject_screen_to_local(cast(^GuiObject)object, x, y)
	}
	return gui_object_hit_subtree_local(object, x, y, base_x, base_y, require_paint)
}

gui_object_hit_subtree_local :: proc(
	object: ^Object,
	x, y: f32,
	base_x, base_y: f32,
	require_paint: bool,
) -> ^GuiObject {
	children, allocated := gui_children_in_draw_order(object)
	defer if allocated {delete(children)}
	index := len(children)
	for index > 0 {
		index -= 1
		child := children[index]
		if child == nil || child.destroyed {continue}

		if Is_A_Class(child, &GuiObject_Class) {
			gui := cast(^GuiObject)child
			if !gui.visible || !gui.interactable {continue}
			if require_paint &&
			   Is_A_Class(child, &CanvasGroup_Class) &&
			   (cast(^CanvasGroup)child).group_transparency >= 1 {continue}

			local_x, local_y := gui_object_unrotate(gui, base_x, base_y)
			has_area := gui.absolute_size.X > 0 && gui.absolute_size.Y > 0
			inside :=
				has_area &&
				GuiObject_point_in_rect(local_x, local_y, gui.absolute_position, gui.absolute_size)
			if gui.clips_descendants && !inside {continue}
			descend := true
			if gui.clips_descendants && Is_A_Class(child, &ScrollingFrame_Class) {
				width, height := scrolling_frame_content_size(
					child,
					gui.absolute_size.X,
					gui.absolute_size.Y,
				)
				descend = GuiObject_point_in_rect(
					local_x,
					local_y,
					gui.absolute_position,
					{width, height},
				)
			}
			if descend && len(child.children) > 0 {
				if descendant := gui_object_hit_subtree_local(
					child,
					x,
					y,
					local_x,
					local_y,
					require_paint,
				); descendant != nil {
					return descendant
				}
			}
			if inside &&
			   GuiObject_accepts_pointer(gui) &&
			   (!require_paint || GuiObject_paints(gui)) {
				return gui
			}
		} else if Is_A_Class(child, &ScreenGui_Class) || Is_A_Class(child, &SurfaceGui_Class) {
			continue
		} else if len(child.children) > 0 {
			if descendant := gui_object_hit_subtree_local(child, x, y, x, y, require_paint);
			   descendant != nil {
				return descendant
			}
		}
	}
	return nil
}

GuiObject_find_topmost_in_surface :: proc(
	surface: ^SurfaceGui,
	x, y: f32,
	require_paint: bool = false,
) -> ^GuiObject {
	if surface == nil || !surface.enabled {return nil}
	return gui_object_hit_subtree_reverse(&surface.object, x, y, require_paint)
}

GuiObject_find_topmost :: proc(
	registry: ^Registry,
	x, y: f32,
	require_paint: bool = false,
	overlay_only: bool = false,
) -> ^GuiObject {
	if registry == nil {return nil}
	screen_descriptor := Find_Class(registry, "ScreenGui")
	if screen_descriptor == nil {return nil}
	Sort_ScreenGui_Instances(screen_descriptor)

	index := len(screen_descriptor.instances)
	for index > 0 {
		index -= 1
		object := screen_descriptor.instances[index]
		if object == nil || object.destroyed {continue}
		screen := cast(^ScreenGui)object
		if !ScreenGui_Is_Visible(screen) || !gui_object_is_overlay_pass(screen) {continue}
		if hit := gui_object_hit_subtree_reverse(&screen.object, x, y, require_paint); hit != nil {
			return hit
		}
	}

	if overlay_only {return nil}

	index = len(screen_descriptor.instances)
	for index > 0 {
		index -= 1
		object := screen_descriptor.instances[index]
		if object == nil || object.destroyed {continue}
		screen := cast(^ScreenGui)object
		if !ScreenGui_Is_Visible(screen) || gui_object_is_overlay_pass(screen) {continue}
		if hit := gui_object_hit_subtree_reverse(&screen.object, x, y, require_paint); hit != nil {
			return hit
		}
	}

	class_index := len(registry.classes)
	for class_index > 0 {
		class_index -= 1
		descriptor := registry.classes[class_index]
		if descriptor == nil || !Is_Class_A(descriptor.info, &GuiObject_Class) {continue}
		object_index := len(descriptor.instances)
		for object_index > 0 {
			object_index -= 1
			object := descriptor.instances[object_index]
			if object == nil || object.destroyed {continue}
			gui := cast(^GuiObject)object
			if !gui.visible ||
			   gui_object_in_layer_collector(gui) ||
			   !Gui_Object_Can_Display(object) ||
			   !GuiObject_accepts_pointer(gui) {
				continue
			}
			if (!require_paint || GuiObject_paints(gui)) && GuiObject_contains_point(gui, x, y) {
				return gui
			}
		}
	}

	return nil
}

gui_object_in_layer_collector :: proc(gui: ^GuiObject) -> bool {
	for current := gui.object.parent; current != nil; current = current.parent {
		if Is_A_Class(current, &GuiObject_Class) {continue}
		if Is_A_Class(current, &ScreenGui_Class) || Is_A_Class(current, &SurfaceGui_Class) {
			return true
		}
	}
	return false
}

GuiObject_Hit :: struct {
	target:  ^GuiObject,
	x:       f32,
	y:       f32,
	surface: ^SurfaceGui,
}

GuiObject_Hit_Chain :: struct {
	chain:   [dynamic]^GuiObject,
	x:       f32,
	y:       f32,
	surface: ^SurfaceGui,
}

GuiObject_hit_test :: proc(
	registry: ^Registry,
	x, y: f32,
	require_paint: bool = false,
	overlay_only: bool = false,
) -> GuiObject_Hit {
	target := GuiObject_find_topmost(registry, x, y, require_paint, overlay_only)
	if target != nil {
		return GuiObject_Hit{target = target, x = x, y = y}
	}

	surface, canvas_x, canvas_y, hit := surfacegui_hit_test(registry, x, y)
	if !hit {
		return {}
	}

	return GuiObject_Hit {
		target = GuiObject_find_topmost_in_surface(surface, canvas_x, canvas_y, require_paint),
		x = canvas_x,
		y = canvas_y,
		surface = surface,
	}
}

gui_object_hit_chain_from_hit :: proc(hit: GuiObject_Hit) -> GuiObject_Hit_Chain {
	result := GuiObject_Hit_Chain {
		x       = hit.x,
		y       = hit.y,
		surface = hit.surface,
	}

	if hit.target == nil {
		return result
	}

	append(&result.chain, hit.target)

	current := hit.target.object.parent

	for current != nil {
		if Is_A_Class(current, &GuiObject_Class) {
			append(&result.chain, cast(^GuiObject)current)
		}

		current = current.parent
	}

	return result
}

GuiObject_cursor_name :: proc(kind: sdl3.SystemCursor) -> string {
	#partial switch kind {
	case .EW_RESIZE:
		return "ResizeEW"
	case .NS_RESIZE:
		return "ResizeNS"
	case .NWSE_RESIZE:
		return "ResizeNWSE"
	case .NESW_RESIZE:
		return "ResizeNESW"
	case .POINTER:
		return "Pointer"
	case .TEXT:
		return "Text"
	case .MOVE:
		return "Move"
	case .CROSSHAIR:
		return "Crosshair"
	}
	return "Default"
}

GuiObject_cursor_from_name :: proc(name: string) -> sdl3.SystemCursor {
	switch name {
	case "ResizeEW":
		return .EW_RESIZE
	case "ResizeNS":
		return .NS_RESIZE
	case "ResizeNWSE":
		return .NWSE_RESIZE
	case "ResizeNESW":
		return .NESW_RESIZE
	case "Pointer":
		return .POINTER
	case "Text":
		return .TEXT
	case "Move":
		return .MOVE
	case "Crosshair":
		return .CROSSHAIR
	}
	return .DEFAULT
}

GuiObject_cursor_for_hit :: proc(target: ^GuiObject) -> sdl3.SystemCursor {
	kind: sdl3.SystemCursor = .DEFAULT
	if target == nil {return kind}
	for node := &target.object; node != nil; node = node.parent {
		if !Is_A_Class(node, &GuiObject_Class) {continue}
		gui := cast(^GuiObject)node
		if gui.destroyed || !gui.visible || !gui.interactable {return .DEFAULT}
		if kind != .DEFAULT {continue}
		if gui.mouse_cursor != .DEFAULT {
			kind = gui.mouse_cursor
			continue
		}
		if Is_A_Class(node, &TextBox_Class) {
			if gui.bg_transparency >= 1 {return .DEFAULT}
			kind = .TEXT
		} else if Is_A_Class(node, &GuiButton_Class) && gui.active {
			if gui.bg_transparency >= 1 {return .DEFAULT}
			kind = .POINTER
		}
	}
	return kind
}

GuiObject_cursor_for_pointer :: proc(
	registry: ^Registry,
	hit: GuiObject_Hit,
) -> sdl3.SystemCursor {
	if descriptor := Find_Class(registry, "UIScaleDetector"); descriptor != nil {
		for object in descriptor.instances {
			if object == nil || object.destroyed {continue}
			d := cast(^UIScaleDetector)object
			if d.scaling &&
			   d.enabled &&
			   d.scale_parent != nil &&
			   d.scale_parent == d.object.parent &&
			   ui_detector_can_interact(cast(^GuiObject)d.scale_parent) {
				return ui_scale_detector_cursor(
					d.edge_left,
					d.edge_right,
					d.edge_top,
					d.edge_bottom,
				)
			}
		}
	}

	if hit.target != nil {
		for node := &hit.target.object; node != nil; node = node.parent {
			if !Is_A_Class(node, &GuiObject_Class) {continue}
			gui := cast(^GuiObject)node
			if !ui_detector_can_interact(gui) {break}
			object := Find_First_Child_Of_Class(node, "UIScaleDetector")
			if object == nil || object.destroyed {continue}
			d := cast(^UIScaleDetector)object
			if !d.enabled {continue}
			left, right, top, bottom, ok := ui_scale_detector_zone(d, gui, hit.x, hit.y)
			if ok {return ui_scale_detector_cursor(left, right, top, bottom)}
		}
	}

	if hit.target != nil {
		for node := &hit.target.object; node != nil; node = node.parent {
			if !Is_A_Class(node, &TextBox_Class) {continue}
			box := cast(^TextBox)node
			if box.code_editor &&
			   box.interactable &&
			   box.mouse_cursor == .DEFAULT &&
			   hit.target == &box.gui_object {
				return code_cursor_kind(box, hit.x, hit.y)
			}
			break
		}
	}
	return GuiObject_cursor_for_hit(hit.target)
}

GuiObject_hit_chain_ex :: proc(
	registry: ^Registry,
	x, y: f32,
	require_paint: bool = false,
	overlay_only: bool = false,
) -> GuiObject_Hit_Chain {
	return gui_object_hit_chain_from_hit(
		GuiObject_hit_test(registry, x, y, require_paint, overlay_only),
	)
}

GuiObject_hit_chain :: proc(registry: ^Registry, x, y: f32) -> [dynamic]^GuiObject {
	result := GuiObject_hit_chain_ex(registry, x, y)
	return result.chain
}

GuiObject_pointer_point :: proc(
	registry: ^Registry,
	gui: ^GuiObject,
	screen_x, screen_y: f32,
) -> (
	x, y: f32,
	ok: bool,
) {
	surface := gui_object_containing_surface(gui)
	if surface == nil {
		return screen_x, screen_y, true
	}

	x, y, ok = surfacegui_hit_test_for(surface, screen_x, screen_y)
	if ok {
		surface.pointer_x = x
		surface.pointer_y = y
		surface.pointer_valid = true
		return
	}

	if surface.pointer_valid {
		return surface.pointer_x, surface.pointer_y, false
	}

	return screen_x, screen_y, false
}

GuiObject_surface_pointer_over :: proc(
	registry: ^Registry,
	x, y: f32,
	require_paint: bool = true,
) -> bool {
	surface, canvas_x, canvas_y, hit := surfacegui_hit_test(registry, x, y)
	if !hit {
		return false
	}

	return GuiObject_find_topmost_in_surface(surface, canvas_x, canvas_y, require_paint) != nil
}

GuiObject_in_hit_chain :: proc(registry: ^Registry, gui: ^GuiObject, x, y: f32) -> bool {
	if registry == nil || gui == nil {return false}
	hit := GuiObject_hit_test(registry, x, y)
	if hit.target == nil {return false}
	for node: ^Object = &hit.target.object; node != nil; node = node.parent {
		if node == &gui.object {return true}
	}
	return false
}

gui_object_mouse_type :: proc(button: u8) -> enums.UserInputType {
	switch button {
	case sdl3.BUTTON_LEFT:
		return .MouseButton1

	case sdl3.BUTTON_RIGHT:
		return .MouseButton2

	case sdl3.BUTTON_MIDDLE:
		return .MouseButton3
	}

	return .None
}

gui_object_mouse_index :: proc(button: u8) -> int {
	switch button {
	case sdl3.BUTTON_LEFT:
		return 0

	case sdl3.BUTTON_RIGHT:
		return 1

	case sdl3.BUTTON_MIDDLE:
		return 2
	}

	return -1
}

gui_object_fire_xy :: proc(L: ^vm.State, signal: ^signals.Signal, x, y: f32) {
	if L == nil || signal == nil {
		return
	}

	vm.PushNumber(L, f64(x))
	vm.PushNumber(L, f64(y))

	signals.Fire(L, signal, 2)

	vm.Pop(L, 2)
}

gui_object_fire_input :: proc(
	L: ^vm.State,
	registry: ^Registry,
	signal: ^signals.Signal,
	value: InputObject_Value,
) {
	if L == nil || registry == nil || signal == nil {
		return
	}

	input := Push_InputObject(L, registry, value)
	if input == nil {
		return
	}

	signals.Fire(L, signal, 1)

	vm.Pop(L)

	Destroy_Hierarchy(&input.object)
}

gui_object_hover_add :: proc(gui: ^GuiObject, epoch: u64, x, y: f32, in_chain: bool) {
	if gui == nil || gui.destroyed {return}
	if gui.hover_visit_epoch != epoch {
		gui.hover_visit_epoch = epoch
		append(&gui_hover_next, gui)
	}
	if in_chain {gui.hover_chain_epoch = epoch}
	gui.hover_event_x = x
	gui.hover_event_y = y
}

gui_object_dispatch_motion :: proc(registry: ^Registry, L: ^vm.State, event: sdl3.Event) {
	screen_x, screen_y := f32(event.motion.x), f32(event.motion.y)
	hit := GuiObject_hit_test(registry, screen_x, screen_y)
	result := gui_object_hit_chain_from_hit(hit)
	defer delete(result.chain)
	sdl3.Set_GUI_Cursor(GuiObject_cursor_for_pointer(registry, hit))

	gui_hover_epoch += 1
	if gui_hover_epoch == 0 {gui_hover_epoch = 1}
	epoch := gui_hover_epoch
	clear(&gui_hover_next)

	for gui in result.chain {
		gui_object_hover_add(gui, epoch, result.x, result.y, true)
	}

	index := 0
	for index < len(gui_hover_listeners) {
		gui := gui_hover_listeners[index]
		index += 1
		if gui == nil ||
		   gui.destroyed ||
		   gui.hover_visit_epoch == epoch ||
		   GuiObject_accepts_pointer(gui) {continue}
		px, py, point_ok := GuiObject_pointer_point(registry, gui, screen_x, screen_y)
		if point_ok &&
		   gui.absolute_size.X > 0 &&
		   gui.absolute_size.Y > 0 &&
		   GuiObject_contains_point(gui, px, py) {
			gui_object_hover_add(gui, epoch, px, py, false)
		}
	}

	index = 0
	for index < len(gui_hover_previous) {
		gui := gui_hover_previous[index]
		if gui == nil || gui.destroyed || gui.hover_visit_epoch == epoch {
			index += 1
			continue
		}
		gui.mouse_inside = false
		if Is_A_Class(&gui.object, &GuiButton_Class) {gui_invalidate_draw(&gui.object)}
		px, py := result.x, result.y
		if !GuiObject_accepts_pointer(gui) && gui.hover_listener_registered {
			px, py, _ = GuiObject_pointer_point(registry, gui, screen_x, screen_y)
		}
		gui_object_fire_xy(L, gui.mouse_leave, px, py)
		if index < len(gui_hover_previous) && gui_hover_previous[index] == gui {index += 1}
	}

	index = 0
	for index < len(gui_hover_next) {
		gui := gui_hover_next[index]
		if gui == nil || gui.destroyed {index += 1; continue}
		if !gui.mouse_inside {
			gui.mouse_inside = true
			if Is_A_Class(&gui.object, &GuiButton_Class) {gui_invalidate_draw(&gui.object)}
			gui_object_fire_xy(L, gui.mouse_enter, gui.hover_event_x, gui.hover_event_y)
			if index >= len(gui_hover_next) || gui_hover_next[index] != gui {continue}
		}
		if gui.hover_chain_epoch != epoch {
			gui_object_fire_xy(L, gui.mouse_moved, gui.hover_event_x, gui.hover_event_y)
			if index >= len(gui_hover_next) || gui_hover_next[index] != gui {continue}
		}
		index += 1
	}

	clear(&gui_hover_previous)
	for gui in gui_hover_next {append(&gui_hover_previous, gui)}

	for target in result.chain {
		if gui_object_event_invalid(target) {continue}
		if target.destroyed {continue}
		gui_object_fire_xy(L, target.mouse_moved, result.x, result.y)
		if gui_object_event_invalid(target) {continue}
		gui_object_dispatch_native_input(
			target,
			Gui_Input_Event {
				type = .Mouse_Move,
				x = result.x,
				y = result.y,
				delta_x = f32(event.motion.xrel),
				delta_y = f32(event.motion.yrel),
			},
		)
		if target.active && target.input_changed != nil {
			gui_object_fire_input(
				L,
				registry,
				target.input_changed,
				InputObject_Value {
					UserInputType = .MouseMovement,
					UserInputState = .Change,
					Position = {f64(result.x), f64(result.y), 0},
					Delta = {f64(event.motion.xrel), f64(event.motion.yrel), 0},
				},
			)
		}
	}
}

GuiObject_Handle_Event :: proc(
	registry: ^Registry,
	L: ^vm.State,
	event: sdl3.Event,
) -> (
	scale_claimed: bool,
) {
	if registry == nil || L == nil {return}

	if gui_event_depth == 0 {clear(&gui_event_invalidated)}
	gui_event_depth += 1
	defer {
		gui_event_depth -= 1
		if gui_event_depth == 0 {clear(&gui_event_invalidated)}
	}

	scale_claimed = UIScaleDetector_Handle_Event(registry, L, event)
	if !scale_claimed {
		UIDragDetector_Handle_Event(registry, L, event)
	} else if event.type == .MOUSE_BUTTON_DOWN || event.type == .MOUSE_BUTTON_UP {
		hit := GuiObject_hit_test(registry, f32(event.button.x), f32(event.button.y))
		sdl3.Set_GUI_Cursor(GuiObject_cursor_for_pointer(registry, hit))
		return
	}

	#partial switch event.type {
	case .MOUSE_MOTION:
		gui_object_dispatch_motion(registry, L, event)

	case .WINDOW_MOUSE_LEAVE, .WINDOW_MINIMIZED:
		sdl3.Set_GUI_Cursor(.DEFAULT)

	case .KEY_DOWN:
		gui := gui_native_input_focus
		if gui != nil && !gui.destroyed {
			gui_object_dispatch_native_input(
				gui,
				Gui_Input_Event {
					type = .Key_Down,
					scancode = u32(event.key.scancode),
					modifiers = gui_object_native_modifiers(transmute(u16)event.key.mod),
				},
			)
		}

	case .KEY_UP:
		gui := gui_native_input_focus
		if gui != nil && !gui.destroyed {
			gui_object_dispatch_native_input(
				gui,
				Gui_Input_Event {
					type = .Key_Up,
					scancode = u32(event.key.scancode),
					modifiers = gui_object_native_modifiers(transmute(u16)event.key.mod),
				},
			)
		}

	case .TEXT_INPUT:
		gui := gui_native_input_focus
		if gui != nil && !gui.destroyed {
			gui_object_dispatch_native_input(
				gui,
				Gui_Input_Event{text = event.text.text, type = .Text},
			)
		}

	case .MOUSE_BUTTON_DOWN:
		index := gui_object_mouse_index(event.button.button)
		if index < 0 {return}

		hit := GuiObject_hit_test(registry, f32(event.button.x), f32(event.button.y))
		if hit.target == nil {
			gui_object_set_native_input_focus(nil)
			return
		}

		gui := hit.target
		gui_object_set_native_input_focus(gui)
		gui_object_dispatch_native_input(
			gui,
			Gui_Input_Event {
				type = .Mouse_Button_Down,
				x = hit.x,
				y = hit.y,
				button = u32(index),
				modifiers = gui_object_native_modifiers(transmute(u16)sdl3.GetModState()),
			},
		)
		if !gui.mouse_input_down[index] {
			gui.mouse_input_down[index] = true
			append(&gui_mouse_captured[index], gui)
		}

		gui_object_fire_input(
			L,
			registry,
			gui.input_began,
			InputObject_Value {
				UserInputType = gui_object_mouse_type(event.button.button),
				UserInputState = .Begin,
				Position = {f64(hit.x), f64(hit.y), 0},
			},
		)

	case .MOUSE_BUTTON_UP:
		index := gui_object_mouse_index(event.button.button)
		if index < 0 {return}
		input_type := gui_object_mouse_type(event.button.button)

		for len(gui_mouse_captured[index]) > 0 {
			gui := pop(&gui_mouse_captured[index])
			if gui == nil || gui.destroyed || !gui.mouse_input_down[index] {continue}
			gui.mouse_input_down[index] = false
			px, py, _ := GuiObject_pointer_point(
				registry,
				gui,
				f32(event.button.x),
				f32(event.button.y),
			)
			gui_object_dispatch_native_input(
				gui,
				Gui_Input_Event {
					type = .Mouse_Button_Up,
					x = px,
					y = py,
					button = u32(index),
					modifiers = gui_object_native_modifiers(transmute(u16)sdl3.GetModState()),
				},
			)
			gui_object_fire_input(
				L,
				registry,
				gui.input_ended,
				InputObject_Value {
					UserInputType = input_type,
					UserInputState = .End,
					Position = {f64(px), f64(py), 0},
				},
			)
		}

	case .MOUSE_WHEEL:
		mouse_x, mouse_y := sdl3.Get_UI_Mouse_Position()
		hit := GuiObject_hit_test(registry, mouse_x, mouse_y)
		if hit.target == nil {return}
		gui := hit.target
		wheel_x := f32(event.wheel.x)
		wheel_y := f32(event.wheel.y)
		when ODIN_OS != .JS {
			if event.wheel.direction == .FLIPPED {
				wheel_x = -wheel_x
				wheel_y = -wheel_y
			}
		}
		gui_object_dispatch_native_input(
			gui,
			Gui_Input_Event {
				type = .Mouse_Wheel,
				x = hit.x,
				y = hit.y,
				wheel_x = wheel_x,
				wheel_y = wheel_y,
				modifiers = gui_object_native_modifiers(transmute(u16)sdl3.GetModState()),
			},
		)
		gui_object_fire_input(
			L,
			registry,
			gui.input_changed,
			InputObject_Value {
				UserInputType = .MouseWheel,
				UserInputState = .Change,
				Position = {f64(hit.x), f64(hit.y), f64(event.wheel.y)},
				Delta = {f64(event.wheel.x), 0, f64(event.wheel.y)},
			},
		)
		if gui_object_event_invalid(gui) {return}
		if wheel_y > 0 {
			gui_object_fire_xy(L, gui.mouse_wheel_forward, hit.x, hit.y)
		} else if wheel_y < 0 {
			gui_object_fire_xy(L, gui.mouse_wheel_backward, hit.x, hit.y)
		}
	}
	return
}

gui_parent_basis_size :: proc(gui: ^GuiObject, ctx: ^Class_Step_Context) -> (width, height: f32) {
	parent := gui.object.parent

	if parent == nil {
		return f32(ctx.viewport_width), f32(ctx.viewport_height)
	}

	if Is_A_Class(parent, &GuiObject_Class) {
		parent_gui := cast(^GuiObject)parent

		size :=
			parent_gui.previous_size if parent_gui.previous_size_valid else parent_gui.base_size
		width, height = scrolling_frame_content_size(parent, size.X, size.Y)
		left, right, top, bottom, _ := gui_resolve_uipadding(parent_gui, nil, width, height)
		return max(0, width - left - right), max(0, height - top - bottom)
	}

	_, _, width, height = GuiObject_get_absolute_transform(parent, ctx)

	if width <= 0 {
		width = f32(ctx.viewport_width)
	}

	if height <= 0 {
		height = f32(ctx.viewport_height)
	}

	return
}

gui_effective_size :: proc(
	gui: ^GuiObject,
	parent_width, parent_height: f32,
) -> (
	width, height: f32,
) {
	if gui == nil {
		return
	}

	if gui.layout_override_size_active {
		width = gui.layout_override_size.X
		height = gui.layout_override_size.Y
	} else if gui.resolved_size_valid {
		width = gui.resolved_size.X
		height = gui.resolved_size.Y
	} else if gui.base_solved {
		width = gui.base_size.X
		height = gui.base_size.Y
	} else {
		width = gui.size.X_Scale * parent_width + gui.size.X_Offset
		height = gui.size.Y_Scale * parent_height + gui.size.Y_Offset
	}

	return GuiObject_Constrain_Size(gui, width, height)
}

gui_automatic_size_limits :: proc(
	gui: ^GuiObject,
	registry: ^Registry,
	ctx: ^Class_Step_Context,
) -> (
	max_x, max_y: f32,
	clamp_x, clamp_y: bool,
) {
	parent := gui.object.parent

	if parent == nil {
		return f32(ctx.viewport_width), f32(ctx.viewport_height), true, true
	}

	if Is_A_Class(parent, &GuiObject_Class) {
		parent_gui := cast(^GuiObject)parent

		parent_width := parent_gui.resolved_size.X
		parent_height := parent_gui.resolved_size.Y

		if !parent_gui.resolved_size_valid {
			parent_width = parent_gui.base_size.X
			parent_height = parent_gui.base_size.Y
		}

		clamp_x = parent_gui.automatic_size != .X && parent_gui.automatic_size != .XY
		clamp_y = parent_gui.automatic_size != .Y && parent_gui.automatic_size != .XY

		left, right, top, bottom, _ := gui_resolve_uipadding(
			parent_gui,
			registry,
			parent_width,
			parent_height,
		)

		// A scrolling frame shows part of its canvas, so its own size is no limit.
		if Is_A_Class(parent, &ScrollingFrame_Class) {
			frame := cast(^ScrollingFrame)parent
			window_width, window_height := scrolling_frame_window_size(
				frame,
				parent_width,
				parent_height,
			)
			canvas_width, canvas_height := scrolling_frame_resolve_canvas(
				frame,
				window_width,
				window_height,
			)
			parent_width = max(window_width, canvas_width)
			parent_height = max(window_height, canvas_height)
			clamp_x &&= frame.automatic_canvas_size != .X && frame.automatic_canvas_size != .XY
			clamp_y &&= frame.automatic_canvas_size != .Y && frame.automatic_canvas_size != .XY
		}

		max_x = max(f32(0), parent_width - left - right)
		max_y = max(f32(0), parent_height - top - bottom)
		return
	}

	_, _, parent_width, parent_height := GuiObject_get_absolute_transform(parent, ctx)

	return max(f32(0), parent_width), max(f32(0), parent_height), true, true
}

gui_resolve_uipadding :: proc(
	gui: ^GuiObject,
	registry: ^Registry,
	basis_width, basis_height: f32,
) -> (
	left, right, top, bottom: f32,
	found: bool,
) {
	if gui == nil {
		return
	}

	if padding := gui_object_modifiers(gui).padding; padding != nil {
		left = gui_resolve_udim(padding.padding_left, basis_width)
		right = gui_resolve_udim(padding.padding_right, basis_width)
		top = gui_resolve_udim(padding.padding_top, basis_height)
		bottom = gui_resolve_udim(padding.padding_bottom, basis_height)

		found = true
	}

	return
}


GuiObject_Measure_Content :: proc(gui: ^GuiObject, registry: ^Registry) -> datatypes.Vector2 {
	if gui == nil {
		return datatypes.Vector2_Zero
	}

	basis_width := gui.resolved_size.X
	basis_height := gui.resolved_size.Y

	if !gui.resolved_size_valid {
		basis_width = gui.base_size.X
		basis_height = gui.base_size.Y
	}

	left, right, top, bottom, found := gui_resolve_uipadding(
		gui,
		registry,
		basis_width,
		basis_height,
	)
	content_basis_width := max(0, basis_width - left - right)
	content_basis_height := max(0, basis_height - top - bottom)
	auto_x := gui.automatic_size == .X || gui.automatic_size == .XY
	auto_y := gui.automatic_size == .Y || gui.automatic_size == .XY

	text_content := datatypes.Vector2_Zero
	text_basis_width := basis_width
	if text_basis_width <= 0 &&
	   auto_x &&
	   gui.object.parent != nil &&
	   Is_A_Class(gui.object.parent, &GuiObject_Class) {
		parent_gui := cast(^GuiObject)gui.object.parent
		parent_width :=
			parent_gui.resolved_size.X if parent_gui.resolved_size_valid else parent_gui.base_size.X
		if Is_A_Class(gui.object.parent, &ScrollingFrame_Class) {
			_, parent_height := gui_effective_size(
				parent_gui,
				parent_width,
				parent_gui.base_size.Y,
			)
			parent_width, _ = scrolling_frame_content_size(
				gui.object.parent,
				parent_width,
				parent_height,
			)
		}
		left_padding, right_padding, _, _, _ := gui_resolve_uipadding(
			parent_gui,
			registry,
			parent_width,
			parent_gui.base_size.Y,
		)
		text_basis_width = max(f32(0), parent_width - left_padding - right_padding)
	}

	switch {
	case Is_A_Class(&gui.object, &TextLabel_Class):
		text_content = TextLabel_Measure_Content(cast(^TextLabel)gui, text_basis_width)
	case Is_A_Class(&gui.object, &TextButton_Class):
		button := cast(^TextButton)gui
		label := TextButton_to_text_label(button)
		text_content = TextLabel_Measure_Content(
			&label,
			text_basis_width,
			&button.render_layout.measure,
		)
	case Is_A_Class(&gui.object, &TextBox_Class):
		text_content = TextBox_Measure_Content(cast(^TextBox)gui, text_basis_width)
	}

	width, height := text_content.X, text_content.Y

	layout_width: f32 = 0
	layout_height: f32 = 0
	has_layout := false

	min_x: f32 = 0
	min_y: f32 = 0
	max_x: f32 = 0
	max_y: f32 = 0

	for object in gui.object.children {
		if object == nil || object.destroyed {
			continue
		}

		if Is_A_Class(object, &UIListLayout_Class) {
			layout := cast(^UIListLayout)object
			if layout.enabled {
				layout_width = layout.absolute_content_size.X
				layout_height = layout.absolute_content_size.Y
				has_layout = true
			}
		} else if Is_A_Class(object, &UIGridLayout_Class) {
			layout := cast(^UIGridLayout)object
			if layout.enabled {
				layout_width = layout.absolute_content_size.X
				layout_height = layout.absolute_content_size.Y
				has_layout = true
			}
		} else if Is_A_Class(object, &GuiObject_Class) {
			child := cast(^GuiObject)object

			if !child.visible {
				continue
			}

			child_width, child_height := gui_effective_size(
				child,
				content_basis_width,
				content_basis_height,
			)
			if auto_x && child.size.X_Scale != 0 && !child.layout_override_size_active {
				child_width = max(
					0,
					child.size.X_Scale * content_basis_width + child.size.X_Offset,
				)
				if child.automatic_size == .X || child.automatic_size == .XY {
					child_width = max(child_width, child.content_size.X)
				}
			}
			if auto_y && child.size.Y_Scale != 0 && !child.layout_override_size_active {
				child_height = max(
					0,
					child.size.Y_Scale * content_basis_height + child.size.Y_Offset,
				)
				if child.automatic_size == .Y || child.automatic_size == .XY {
					child_height = max(child_height, child.content_size.Y)
				}
			}
			child_width, child_height = GuiObject_Constrain_Size(child, child_width, child_height)

			child_left: f32
			child_top: f32

			if child.layout_override_active {
				child_left = child.layout_override_position.X
				child_top = child.layout_override_position.Y
			} else {
				x_udim := datatypes.UDim{child.position.X_Scale, child.position.X_Offset}
				y_udim := datatypes.UDim{child.position.Y_Scale, child.position.Y_Offset}

				child_left =
					gui_resolve_udim(x_udim, content_basis_width) -
					child.anchorpoint.X * child_width
				child_top =
					gui_resolve_udim(y_udim, content_basis_height) -
					child.anchorpoint.Y * child_height
			}

			child_right := child_left + child_width
			child_bottom := child_top + child_height

			max_x = max(max_x, child_right)
			max_y = max(max_y, child_bottom)

			min_x = min(min_x, child_left)
			min_y = min(min_y, child_top)
		}
	}

	if has_layout {
		width = max(width, layout_width)
		height = max(height, layout_height)
	} else {
		width = max(width, max_x - min_x)
		height = max(height, max_y - min_y)
	}

	if found {
		width = max(width, 0) + left + right
		height = max(height, 0) + top + bottom
	}

	return datatypes.Vector2{width, height}
}

gui_layout_changed: bool
gui_layout_animated: bool
gui_layout_notifying: bool


surfacegui_mark_dirty_for :: proc(object: ^Object) {
	current := object

	for current != nil {
		if Is_A_Class(current, &SurfaceGui_Class) {
			surface := cast(^SurfaceGui)current
			surface.render_dirty = true
			return
		}

		current = current.parent
	}
}


gui_layout_dirty: bool = true
gui_layout_full_dirty: bool = true
gui_layout_all_dirty: bool = true
gui_layout_registry: ^Registry
gui_layout_last_width: i32
gui_layout_last_height: i32
gui_layout_solving: bool

gui_render_revision: u64

Gui_Render_Revision :: #force_inline proc "contextless" () -> u64 {return gui_render_revision}

Gui_Render_Mark_Dirty :: #force_inline proc "contextless" () {gui_render_revision += 1}

Gui_Render_Invalidate :: proc(object: ^Object) {
	if object == nil || object.destroyed || !Is_A_Class(object, &GuiObject_Class) {return}
	gui_invalidate_draw(object)
	Gui_Render_Mark_Dirty()
}

Gui_Layout_Mark_Dirty :: #force_inline proc "contextless" () {
	gui_layout_dirty = true
	gui_layout_full_dirty = true
	gui_layout_all_dirty = true
	gui_render_revision += 1
}

Gui_Layout_Mark_Transform_Dirty :: #force_inline proc "contextless" () {
	gui_layout_dirty = true
	gui_layout_all_dirty = true
	gui_render_revision += 1
}

gui_object_position_affects_content :: proc(gui: ^GuiObject) -> bool {
	if gui == nil {return true}
	for parent := gui.object.parent; parent != nil; parent = parent.parent {
		if !Is_A_Class(parent, &GuiObject_Class) {continue}
		parent_gui := cast(^GuiObject)parent
		if parent_gui.automatic_size != .None {return true}
		if Is_A_Class(parent, &ScrollingFrame_Class) &&
		   (cast(^ScrollingFrame)parent).automatic_canvas_size != .None {
			return true
		}
	}
	return false
}

gui_layout_guis: [dynamic]^GuiObject
gui_layout_roots: [dynamic]^GuiObject
gui_layout_active_roots: [dynamic]^GuiObject
gui_layout_layouts: [dynamic]^Object


gui_measure_base :: proc(gui: ^GuiObject, registry: ^Registry, ctx: ^Class_Step_Context) {
	if gui == nil || gui.base_solved {
		return
	}

	gui.base_solved = true

	parent_width, parent_height := gui_parent_basis_size(gui, ctx)

	base_width := gui.size.X_Scale * parent_width + gui.size.X_Offset
	base_height := gui.size.Y_Scale * parent_height + gui.size.Y_Offset
	base_width, base_height = GuiObject_Constrain_Size(gui, base_width, base_height)
	gui.base_size = {base_width, base_height}

	for child in gui.object.children {
		if child == nil || child.destroyed || !Is_A_Class(child, &GuiObject_Class) {
			continue
		}

		gui_measure_base(cast(^GuiObject)child, registry, ctx)
	}
}


gui_measure_auto :: proc(gui: ^GuiObject, registry: ^Registry, ctx: ^Class_Step_Context) {
	if gui == nil || gui.auto_solved {
		return
	}

	gui.auto_solved = true

	for child in gui.object.children {
		if child == nil || child.destroyed || !Is_A_Class(child, &GuiObject_Class) {
			continue
		}

		gui_measure_auto(cast(^GuiObject)child, registry, ctx)
	}

	width := gui.base_size.X
	height := gui.base_size.Y

	automatic := gui.automatic_size


	needs_content := automatic != .None
	if !needs_content && Is_A_Class(&gui.object, &ScrollingFrame_Class) {
		needs_content = (cast(^ScrollingFrame)gui).automatic_canvas_size != .None
	}

	content: datatypes.Vector2
	if needs_content {
		content = GuiObject_Measure_Content(gui, registry)
	}

	if automatic != .None {
		max_x, max_y, clamp_x, clamp_y := gui_automatic_size_limits(gui, registry, ctx)

		if automatic == enums.AutomaticSize.X || automatic == enums.AutomaticSize.XY {
			width = max(width, content.X)

			if clamp_x {
				width = min(width, max_x)
			}
		}

		if automatic == enums.AutomaticSize.Y || automatic == enums.AutomaticSize.XY {
			height = max(height, content.Y)
			if clamp_y {
				height = min(height, max_y)
			}
		}
	}

	width, height = GuiObject_Constrain_Size(gui, width, height)

	old := gui.resolved_size

	changed := abs(width - old.X) > 0.01 || abs(height - old.Y) > 0.01
	if needs_content &&
	   (abs(content.X - gui.content_size.X) > 0.01 || abs(content.Y - gui.content_size.Y) > 0.01) {
		changed = true
	}

	if changed {
		gui_layout_changed = true
	}

	if needs_content {
		gui.content_size = content
	}
	gui.resolved_size = {width, height}
	gui.resolved_size_valid = true

	left, _, top, _, _ := gui_resolve_uipadding(gui, registry, width, height)

	gui.content_offset = {left, top}
}

gui_layout_root :: proc(gui: ^GuiObject) -> bool {
	parent := gui.object.parent

	return parent == nil || !Is_A_Class(parent, &GuiObject_Class)
}


gui_compute_transform :: proc(
	gui: ^GuiObject,
	parent_x, parent_y, parent_w, parent_h: f32,
	padding_x, padding_y: f32,
	scroll_x, scroll_y: f32,
) -> (
	x, y, w, h: f32,
) {
	if gui.layout_override_size_active {
		w = gui.layout_override_size.X
		h = gui.layout_override_size.Y
	} else if gui.resolved_size_valid {
		w = gui.resolved_size.X
		h = gui.resolved_size.Y
	} else {
		w = gui.size.X_Scale * parent_w + gui.size.X_Offset
		h = gui.size.Y_Scale * parent_h + gui.size.Y_Offset
	}

	w, h = GuiObject_Constrain_Size(gui, w, h)

	if gui.layout_override_active {
		x = parent_x + gui.layout_override_position.X
		y = parent_y + gui.layout_override_position.Y
	} else {
		x =
			parent_x +
			padding_x +
			gui.position.X_Scale * parent_w +
			gui.position.X_Offset -
			gui.anchorpoint.X * w

		y =
			parent_y +
			padding_y +
			gui.position.Y_Scale * parent_h +
			gui.position.Y_Offset -
			gui.anchorpoint.Y * h
	}

	x -= scroll_x
	y -= scroll_y

	return
}


Gui_Layout_Change_Key :: struct {
	object:   ^Object,
	property: string,
}

Gui_Layout_Size_Changes :: map[Gui_Layout_Change_Key]datatypes.Vector2

gui_track_size_change :: proc(
	changes: ^Gui_Layout_Size_Changes,
	object: ^Object,
	property: string,
	previous: datatypes.Vector2,
) {
	if changes == nil {return}
	if !Object_Has_Changed_Signal(object) &&
	   Object_Find_Property_Signal(object, property) == nil {return}
	key := Gui_Layout_Change_Key{object, property}
	if key in changes^ {return}
	if changes^ == nil {changes^ = make(Gui_Layout_Size_Changes)}
	changes^[key] = previous
}

gui_apply_transforms :: proc(
	parent: ^GuiObject,
	px, py, pw, ph: f32,
	size_changes: ^Gui_Layout_Size_Changes = nil,
) {
	content_width, content_height := scrolling_frame_content_size(&parent.object, pw, ph)
	padding_x, padding_right, padding_y, padding_bottom, _ := gui_resolve_uipadding(
		parent,
		nil,
		content_width,
		content_height,
	)
	content_width = max(0, content_width - padding_x - padding_right)
	content_height = max(0, content_height - padding_y - padding_bottom)

	scroll_x: f32 = 0
	scroll_y: f32 = 0

	if Is_A_Class(&parent.object, &ScrollingFrame_Class) {
		scrolling := cast(^ScrollingFrame)parent

		scroll_x = scrolling.canvas_position.X
		scroll_y = scrolling.canvas_position.Y
	}

	for child in parent.object.children {
		if child == nil || child.destroyed || !Is_A_Class(child, &GuiObject_Class) {
			continue
		}

		gui := cast(^GuiObject)child

		x, y, w, h := gui_compute_transform(
			gui,
			px,
			py,
			content_width,
			content_height,
			padding_x,
			padding_y,
			scroll_x,
			scroll_y,
		)

		gui_set_layout_rect(gui, x, y, w, h, size_changes)

		gui_apply_transforms(gui, x, y, w, h, size_changes)
	}
}

gui_set_layout_rect :: proc(
	gui: ^GuiObject,
	x, y, w, h: f32,
	size_changes: ^Gui_Layout_Size_Changes,
) {
	position := datatypes.Vector2{x, y}
	size := datatypes.Vector2{w, h}
	if gui.absolute_position != position || gui.absolute_size != size {
		if gui.absolute_size != size {
			gui_track_size_change(size_changes, &gui.object, "AbsoluteSize", gui.absolute_size)
			if gui_layout_solving {gui_layout_changed = true}
		}
		if gui.absolute_position != position {
			gui_track_size_change(
				size_changes,
				&gui.object,
				"AbsolutePosition",
				gui.absolute_position,
			)
		}
		gui.absolute_position = position
		gui.absolute_size = size
		gui_invalidate_draw(&gui.object)
	}
}

gui_layout_gather_tree :: proc(gui: ^GuiObject) {
	append(&gui_layout_guis, gui)
	for child in gui.object.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &GuiObject_Class) {
			gui_layout_gather_tree(cast(^GuiObject)child)
		} else if Is_A_Class(child, &UIListLayout_Class) ||
		   Is_A_Class(child, &UIGridLayout_Class) {
			append(&gui_layout_layouts, child)
		}
	}
}

gui_layout_apply_root :: proc(
	root: ^GuiObject,
	ctx: ^Class_Step_Context,
	changes: ^Gui_Layout_Size_Changes,
) {
	px, py, pw, ph := GuiObject_get_absolute_transform(root.object.parent, ctx)
	x, y, w, h := gui_compute_transform(root, px, py, pw, ph, 0, 0, 0, 0)
	gui_set_layout_rect(root, x, y, w, h, changes)
	gui_apply_transforms(root, x, y, w, h, changes)
}

Update_GUI_Layout :: proc(registry: ^Registry, width, height: i32, delta_time: f32 = 0) {
	if registry == nil {
		return
	}


	resized :=
		registry != gui_layout_registry ||
		width != gui_layout_last_width ||
		height != gui_layout_last_height
	if !resized && !gui_layout_dirty {return}

	tracy.ZoneNC("Update_GUI_Layout", 0xE5C07B)
	L: ^vm.State

	if registry.vm_state != nil {
		L = registry.vm_state.L
	}

	size_changes: Gui_Layout_Size_Changes
	gui_layout_solving = true
	defer {
		gui_layout_solving = false
		gui_layout_notifying = true
		for key, previous in size_changes {
			object := key.object
			if object.destroyed {continue}
			current: datatypes.Vector2
			switch key.property {
			case "AbsolutePosition":
				current = (cast(^GuiObject)object).absolute_position
			case "AbsoluteSize":
				current = (cast(^GuiObject)object).absolute_size
			case "AbsoluteContentSize":
				if Is_A_Class(object, &UIListLayout_Class) {
					current = (cast(^UIListLayout)object).absolute_content_size
				} else {
					current = (cast(^UIGridLayout)object).absolute_content_size
				}
			}
			if current != previous {Object_Fire_Property_Changed(object, key.property, L)}
		}
		gui_layout_notifying = false
		delete(size_changes)
	}

	ctx := Class_Step_Context {
		L               = L,
		delta_time      = delta_time,
		viewport_width  = width,
		viewport_height = height,
	}


	all_dirty := resized || gui_layout_all_dirty
	full := resized || gui_layout_full_dirty
	gui_layout_dirty = false
	gui_layout_full_dirty = false
	gui_layout_all_dirty = false

	if all_dirty {
		zone := profiling.Begin("GUI Root Rebuild", 0x98C379)
		clear(&gui_layout_roots)
		for descriptor in registry.classes {
			if descriptor == nil || !Is_Class_A(descriptor.info, &GuiObject_Class) {continue}
			for object in descriptor.instances {
				if object == nil || object.destroyed {continue}
				gui := cast(^GuiObject)object
				if gui_layout_root(gui) {append(&gui_layout_roots, gui)}
			}
		}
	}


	clear(&gui_layout_active_roots)
	for root in gui_layout_roots {
		if root == nil || root.object.destroyed || (!all_dirty && !root.layout_dirty) {continue}
		root.layout_dirty = false
		append(&gui_layout_active_roots, root)
	}

	for root in gui_layout_active_roots {
		if root.object.destroyed {continue}
		if !full {
			zone := profiling.Begin("GUI Transform-Only Layout", 0x56B6C2)
			gui_layout_apply_root(root, &ctx, &size_changes)
			continue
		}


		clear(&gui_layout_guis)
		clear(&gui_layout_layouts)
		gui_layout_gather_tree(root)
		gui_layout_animated = false
		for _ in 0 ..< 8 {
			for gui in gui_layout_guis {
				gui.previous_size =
					gui.layout_override_size if gui.layout_override_size_active else gui.resolved_size
				gui.previous_size_valid =
					gui.layout_override_size_active || gui.resolved_size_valid
				gui.layout_override_active = false
				gui.layout_override_position = {}
				gui.layout_override_size_active = false
				gui.layout_override_size = {}
				gui.base_solved = false
				gui.auto_solved = false
				gui.resolved_size_valid = false
			}
			gui_layout_changed = false
			{
				zone := profiling.Begin("GUI Measure", 0x61AFEF)
				gui_measure_base(root, registry, &ctx)
				gui_measure_auto(root, registry, &ctx)
			}
			{
				zone := profiling.Begin("GUI Lists and Grids", 0xE06C75)
				for object in gui_layout_layouts {
					if object == nil || object.destroyed {continue}
					if Is_A_Class(object, &UIListLayout_Class) {
						layout := cast(^UIListLayout)object
						previous := layout.absolute_content_size
						UIListLayout_Apply(layout, registry, &ctx)
						if layout.absolute_content_size != previous {
							gui_track_size_change(
								&size_changes,
								object,
								"AbsoluteContentSize",
								previous,
							)
						}
					} else if Is_A_Class(object, &UIGridLayout_Class) {
						layout := cast(^UIGridLayout)object
						previous := layout.absolute_content_size
						UIGridLayout_Apply(layout, registry, &ctx)
						if layout.absolute_content_size != previous {
							gui_track_size_change(
								&size_changes,
								object,
								"AbsoluteContentSize",
								previous,
							)
						}
					}
				}
			}
			{
				zone := profiling.Begin("GUI Transforms", 0xD19A66)
				gui_layout_apply_root(root, &ctx, &size_changes)
			}
			if !gui_layout_changed {break}
		}
		if gui_layout_changed || gui_layout_animated {
			root.layout_dirty = true
			gui_layout_dirty = true
			gui_layout_full_dirty = true
		}
		if gui_layout_changed {gui_render_revision += 1}
	}

	gui_layout_last_width = width
	gui_layout_last_height = height
	gui_layout_registry = registry
}


Gui_Layout_Ensure_Updated :: proc(registry: ^Registry) {
	if registry == nil ||
	   gui_layout_solving ||
	   gui_layout_notifying ||
	   !gui_layout_dirty ||
	   registry != gui_layout_registry ||
	   gui_layout_last_width <= 0 ||
	   gui_layout_last_height <= 0 {
		return
	}
	Update_GUI_Layout(registry, gui_layout_last_width, gui_layout_last_height)
}

gui_layout_tree_dirty :: proc(object: ^Object) -> bool {
	root: ^GuiObject
	for current := object; Is_A_Class(current, &GuiObject_Class); current = current.parent {
		root = cast(^GuiObject)current
	}
	return root != nil && root.layout_dirty
}

GuiObject_get_rect :: proc(object: ^Object, ctx: ^Class_Step_Context) -> (guilib.Rect, bool) {
	gui := cast(^GuiObject)object

	if !gui.visible {
		return guilib.Rect{}, false
	}

	if ctx == nil || ctx.renderer == nil || ctx.renderer.SkiaSurface == nil {
		return guilib.Rect{}, false
	}

	x, y, width, height := GuiObject_get_absolute_transform(object, ctx)

	return guilib.Rect {
			x = x,
			y = y,
			width = width,
			height = height,
			color = gui.bg_color,
			bgTransparency = f32(gui.bg_transparency),
		},
		true
}

gui_resolve_udim :: proc(value: datatypes.UDim, basis: f32) -> f32 {
	return value.Scale * basis + value.Offset
}

gui_corner_radius :: proc(corner_object: ^Object, rect: guilib.Rect) -> f32 {
	if corner_object == nil {
		return 0
	}

	corner := cast(^UICorner)corner_object
	short_edge := min(rect.width, rect.height)
	radius := gui_resolve_udim(corner.corner_radius, short_edge)
	return clamp(radius, f32(0), short_edge * 0.5)
}

Gui_Corner_Shape :: enum u8 {
	None,
	Round,
	Squircle,
}

Gui_Shape :: struct {
	kind:     Gui_Corner_Shape,
	radius:   f32,
	tl:       f32,
	tr:       f32,
	br:       f32,
	bl:       f32,
	exponent: f32,
}


GuiObject_Decorators :: struct {
	shadow:      ^Object,
	backdrop:    ^Object,
	stroke:      ^Object,
	magnifier:   ^Object,
	motion_blur: ^Object,
	squircle:    ^Object,
	corner:      ^Object,
}

gui_object_decorators :: proc(object: ^Object) -> GuiObject_Decorators {
	if object == nil {return {}}
	if Is_A_Class(object, &GuiObject_Class) {
		return gui_object_modifiers(cast(^GuiObject)object).decorators
	}
	return gui_scan_modifiers(object).decorators
}

gui_corner_shape_with_decorators :: proc(
	decorators: GuiObject_Decorators,
	rect: guilib.Rect,
) -> Gui_Shape {
	short_edge := min(rect.width, rect.height)
	max_radius := short_edge * 0.5

	if decorators.squircle != nil {
		squircle := cast(^UISquircle)decorators.squircle
		base := clamp(gui_resolve_udim(squircle.radius, short_edge), f32(0), max_radius)
		tl := gui_resolve_udim(squircle.top_left_radius, short_edge)
		tr := gui_resolve_udim(squircle.top_right_radius, short_edge)
		br := gui_resolve_udim(squircle.bottom_right_radius, short_edge)
		bl := gui_resolve_udim(squircle.bottom_left_radius, short_edge)
		if tl <= 0 {tl = base}
		if tr <= 0 {tr = base}
		if br <= 0 {br = base}
		if bl <= 0 {bl = base}
		return Gui_Shape {
			kind = .Squircle,
			radius = base,
			tl = clamp(tl, f32(0), max_radius),
			tr = clamp(tr, f32(0), max_radius),
			br = clamp(br, f32(0), max_radius),
			bl = clamp(bl, f32(0), max_radius),
			exponent = max(f32(2), f32(squircle.exponent)),
		}
	}

	radius := gui_corner_radius(decorators.corner, rect)
	if radius > 0 {
		return Gui_Shape {
			kind = .Round,
			radius = radius,
			tl = radius,
			tr = radius,
			br = radius,
			bl = radius,
			exponent = 2,
		}
	}
	return Gui_Shape{kind = .None, exponent = 2}
}

gui_corner_shape :: proc(object: ^Object, rect: guilib.Rect) -> Gui_Shape {
	return gui_corner_shape_with_decorators(gui_object_decorators(object), rect)
}

gui_render_children :: proc(
	gui: ^GuiObject,
	object: ^Object,
	ctx: ^Class_Step_Context,
	rect: guilib.Rect,
	shape: Gui_Shape,
) {
	if len(object.children) == 0 {return}
	viewport := rect
	scrolling_frame_virtualized := false
	if Is_A_Class(object, &ScrollingFrame_Class) {
		frame := cast(^ScrollingFrame)object
		scrolling_frame_virtualized = frame.virtualized_scrolling
		viewport.width, viewport.height = scrolling_frame_window_size(
			frame,
			rect.width,
			rect.height,
		)
	}

	if !gui.clips_descendants {
		if scrolling_frame_virtualized {
			ScreenGui_RenderChildren_Visible(object, ctx, viewport)
		} else {
			ScreenGui_RenderChildren(object, ctx)
		}
		return
	}

	guilib.save(ctx.renderer.SkiaSurface)
	switch shape.kind {
	case .Squircle:
		guilib.clipSquircleCorners(
			ctx.renderer.SkiaSurface,
			rect,
			shape.tl,
			shape.tr,
			shape.br,
			shape.bl,
			shape.exponent,
		)
	case .Round:
		guilib.clipRoundedRect(ctx.renderer.SkiaSurface, rect, shape.radius)
	case .None:
		guilib.clipRect(ctx.renderer.SkiaSurface, viewport)
	}
	if shape.kind != .None && (viewport.width != rect.width || viewport.height != rect.height) {
		guilib.clipRect(ctx.renderer.SkiaSurface, viewport)
	}
	if scrolling_frame_virtualized {
		ScreenGui_RenderChildren_Visible(object, ctx, viewport)
	} else {
		ScreenGui_RenderChildren(object, ctx)
	}
	guilib.restore(ctx.renderer.SkiaSurface)
}

GuiObject_push_rotation :: proc(gui: ^GuiObject, ctx: ^Class_Step_Context) -> bool {
	if gui == nil || gui.rotation == 0 {
		return false
	}
	if ctx == nil || ctx.renderer == nil || ctx.renderer.SkiaSurface == nil {
		return false
	}

	x, y, width, height := GuiObject_get_absolute_transform(&gui.object, ctx)
	center_x := x + width * 0.5
	center_y := y + height * 0.5

	guilib.save(ctx.renderer.SkiaSurface)
	guilib.translate(ctx.renderer.SkiaSurface, center_x, center_y)
	guilib.rotate(ctx.renderer.SkiaSurface, f32(gui.rotation))
	guilib.translate(ctx.renderer.SkiaSurface, -center_x, -center_y)
	return true
}

GuiObject_pop_rotation :: proc(ctx: ^Class_Step_Context) {
	if ctx == nil || ctx.renderer == nil || ctx.renderer.SkiaSurface == nil {
		return
	}

	guilib.restore(ctx.renderer.SkiaSurface)
}

GuiObject_render :: proc(object: ^Object, ctx: ^Class_Step_Context, skip_shadow: bool = false) {
	gui := cast(^GuiObject)object

	rect, visible := GuiObject_get_rect(object, ctx)
	if !visible {
		return
	}

	gui.absolute_position = datatypes.Vector2{rect.x, rect.y}
	gui.absolute_size = datatypes.Vector2{rect.width, rect.height}

	decorators := gui_object_decorators(object)
	shadow_object := decorators.shadow
	backdrop_object := decorators.backdrop
	stroke_object := decorators.stroke
	magnifier_object := decorators.magnifier
	motion_blur_object := decorators.motion_blur

	shape := gui_corner_shape_with_decorators(decorators, rect)
	corner_radius := shape.radius

	if shadow_object != nil {
		shadow := cast(^UIShadow)shadow_object
		if shadow.enabled {
			short_edge := min(rect.width, rect.height)
			offset_x := shadow.offset.X_Scale * rect.width + shadow.offset.X_Offset
			offset_y := shadow.offset.Y_Scale * rect.height + shadow.offset.Y_Offset
			spread_x := shadow.spread.X_Scale * rect.width + shadow.spread.X_Offset
			spread_y := shadow.spread.Y_Scale * rect.height + shadow.spread.Y_Offset

			params := guilib.ShadowParams {
				offsetX   = offset_x,
				offsetY   = offset_y,
				blurSigma = max(f32(0), gui_resolve_udim(shadow.blur_radius, short_edge)),
				spread    = max(f32(0), (spread_x + spread_y) * 0.5),
				color     = shadow.color,
				alpha     = 1 - f32(shadow.transparency),
			}

			if shadow.showfortext != true && !skip_shadow {
				guilib.drawShadow(
					ctx.renderer.SkiaSurface,
					rect,
					corner_radius,
					f32(shadow.exponent),
					params,
				)
			}
		}
	}

	if backdrop_object != nil {
		backdrop := cast(^UIBackdrop)backdrop_object

		samples_background := UIBackdrop_Samples_Background(backdrop)
		if backdrop.enabled && (samples_background || backdrop.tint_transparency < 0.999) {
			ctx.gui_dynamic = ctx.gui_dynamic || samples_background
			backdrop_rect := rect
			backdrop_rect.color = backdrop.tint_color
			backdrop_rect.bgTransparency = f32(backdrop.tint_transparency)

			if backdrop.glass {
				offset_x := gui_resolve_udim(
					datatypes.UDim {
						Scale = backdrop.offset.X_Scale,
						Offset = backdrop.offset.X_Offset,
					},
					rect.width,
				)

				offset_y := gui_resolve_udim(
					datatypes.UDim {
						Scale = backdrop.offset.Y_Scale,
						Offset = backdrop.offset.Y_Offset,
					},
					rect.height,
				)

				if backdrop.parallax.X != 0 || backdrop.parallax.Y != 0 {
					viewport_center_x := f32(ctx.viewport_width) * 0.5
					viewport_center_y := f32(ctx.viewport_height) * 0.5
					element_center_x := rect.x + rect.width * 0.5
					element_center_y := rect.y + rect.height * 0.5

					offset_x += (viewport_center_x - element_center_x) * f32(backdrop.parallax.X)
					offset_y += (viewport_center_y - element_center_y) * f32(backdrop.parallax.Y)
				}

				params := guilib.BackdropParams {
					transparency   = f32(backdrop.transparency) if samples_background else 1,
					cornerRadiusX  = corner_radius,
					cornerRadiusY  = corner_radius,
					exponent       = f32(backdrop.exponent),
					offsetX        = offset_x,
					offsetY        = offset_y,
					blurSigma      = f32(backdrop.blur_radius) if samples_background else 0,
					brightness     = f32(backdrop.brightness),
					contrast       = f32(backdrop.contrast),
					saturation     = f32(backdrop.saturation),
					hueShift       = f32(backdrop.hue_shift),
					morphology     = f32(backdrop.morphology),
					displacement   = f32(backdrop.displacement),
					pixelate       = f32(backdrop.pixelate),
					zoom           = f32(backdrop.zoom),
					viewportX      = f32(ctx.renderer.ViewportRect[0]) if backdrop.sample_3d_viewport && ctx.renderer.HasViewportRect else 0,
					viewportY      = f32(ctx.renderer.ViewportRect[1]) if backdrop.sample_3d_viewport && ctx.renderer.HasViewportRect else 0,
					viewportWidth  = f32(ctx.renderer.ViewportRect[2]) if backdrop.sample_3d_viewport && ctx.renderer.HasViewportRect else 0,
					viewportHeight = f32(ctx.renderer.ViewportRect[3]) if backdrop.sample_3d_viewport && ctx.renderer.HasViewportRect else 0,
				}

				zone := profiling.Begin("GUI Backdrop Draw", 0x56B6C2)
				guilib.drawBackdrop(ctx.renderer.SkiaSurface, backdrop_rect, params)
			} else if samples_background {
				zone := profiling.Begin("GUI Backdrop Draw", 0x56B6C2)
				guilib.drawBackdropBlur(
					ctx.renderer.SkiaSurface,
					backdrop_rect,
					corner_radius,
					f32(backdrop.blur_radius),
					f32(backdrop.transparency),
				)
			} else {
				switch shape.kind {
				case .Squircle:
					guilib.drawSquircleCorners(
						ctx.renderer.SkiaSurface,
						backdrop_rect,
						shape.tl,
						shape.tr,
						shape.br,
						shape.bl,
						shape.exponent,
						0,
					)
				case .Round:
					guilib.drawRoundedRect(ctx.renderer.SkiaSurface, backdrop_rect, shape.radius)
				case .None:
					guilib.drawRect(ctx.renderer.SkiaSurface, backdrop_rect)
				}
			}
		}
	}

	shader := UIShader_Find(object)
	shaded_background :=
		shader != nil &&
		UIShader_Prepare(shader) &&
		!shader.samples_content &&
		UIShader_Apply(shader, ctx, rect, false)
	if !shaded_background &&
	   gui.bg_transparency < 1 &&
	   !UIGradient_Draw_Background(gui, ctx, rect, shape) {
		switch shape.kind {
		case .Squircle:
			guilib.drawSquircleCorners(
				ctx.renderer.SkiaSurface,
				rect,
				shape.tl,
				shape.tr,
				shape.br,
				shape.bl,
				shape.exponent,
				0,
			)
		case .Round:
			guilib.drawRoundedRect(ctx.renderer.SkiaSurface, rect, shape.radius)
		case .None:
			if Is_A_Class(object, &Part2D_Class) && (cast(^Part2D)object).is_ball {
				circle := rect
				diameter := min(rect.width, rect.height)
				circle.x += (rect.width - diameter) * 0.5
				circle.y += (rect.height - diameter) * 0.5
				circle.width, circle.height = diameter, diameter
				guilib.drawOval(ctx.renderer.SkiaSurface, circle)
			} else {
				guilib.drawRect(ctx.renderer.SkiaSurface, rect)
			}
		}
	}

	if magnifier_object != nil {
		magnifier := cast(^UIMagnifier)magnifier_object

		if magnifier.enabled && magnifier.zoom > 1 && magnifier.transparency < 1 {
			ctx.gui_dynamic = true
			magnifier_rect := rect
			magnifier_rect.color = datatypes.Color3 {
				R = 1,
				G = 1,
				B = 1,
			}
			magnifier_rect.bgTransparency = f32(magnifier.transparency)

			guilib.drawMagnifier(
				ctx.renderer.SkiaSurface,
				magnifier_rect,
				f32(magnifier.zoom),
				f32(magnifier.inset),
			)
		}
	}

	if object.class != nil && object.class.gui_render != nil {
		object.class.gui_render(object, ctx)
	}

	tracy.ZoneNC("GuiObject Render Children", 0x61AFEF)

	motion_blur_active := false

	if motion_blur_object != nil {
		motion_blur := cast(^UIMotionBlur)motion_blur_object

		if motion_blur.enabled {
			length := gui_resolve_udim(motion_blur.length, min(rect.width, rect.height))

			if length > 0 {
				guilib.beginMotionBlur(
					ctx.renderer.SkiaSurface,
					rect,
					f32(motion_blur.angle),
					length,
				)

				motion_blur_active = true
			}
		}
	}

	if Is_A_Class(object, &ViewportFrame_Class) {
		ctx.gui_dynamic = true
		ViewportFrame_Draw_Image(cast(^ViewportFrame)object, ctx, rect)
	}
	gui_render_children(gui, object, ctx, rect, shape)

	if motion_blur_active {
		guilib.endMotionBlur(ctx.renderer.SkiaSurface)
	}

	if stroke_object != nil {
		stroke := cast(^UIStroke)stroke_object
		if stroke.enabled && stroke.thickness > 0 && stroke.transparency < 1 {
			stroke_rect := rect
			stroke_rect.color = stroke.color
			stroke_rect.bgTransparency = f32(stroke.transparency)

			switch shape.kind {
			case .Squircle:
				guilib.drawSquircleCorners(
					ctx.renderer.SkiaSurface,
					stroke_rect,
					shape.tl,
					shape.tr,
					shape.br,
					shape.bl,
					shape.exponent,
					f32(stroke.thickness),
				)
			case .Round:
				guilib.drawRoundedRectStroke(
					ctx.renderer.SkiaSurface,
					stroke_rect,
					corner_radius,
					f32(stroke.thickness),
				)
			case .None:
				guilib.drawRectStroke(ctx.renderer.SkiaSurface, stroke_rect, f32(stroke.thickness))
			}
		}
	}

	ParticleEmitter2D_Render_Children(object, ctx)
}

GuiObject_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	gui := cast(^GuiObject)object
	layout_dirty := false
	transform_dirty := false
	render_dirty := false

	switch key {
	case "Active":
		value := vm.ArgBoolean(L, value_index)
		if gui.active == value {return true}
		gui.active = value
		render_dirty = true
	case "AutoLocalize":
		gui.auto_localize = vm.ArgBoolean(L, value_index)
	case "Localize":
		gui.localize = vm.ArgBoolean(L, value_index)
	case "AccessibilityLabel":
		if !vm.IsString(L, value_index) {return false}
		value := vm.ArgString(L, value_index)
		if gui.accessibility_label == value {return true}
		delete(gui.accessibility_label)
		gui.accessibility_label = strings.clone(value)
	case "AccessibilityHint":
		if !vm.IsString(L, value_index) {return false}
		value := vm.ArgString(L, value_index)
		if gui.accessibility_hint == value {return true}
		delete(gui.accessibility_hint)
		gui.accessibility_hint = strings.clone(value)
	case "Interactable":
		value := vm.ArgBoolean(L, value_index)
		if gui.interactable == value {return true}
		gui.interactable = value
		Gui_Render_Mark_Dirty()
	case "MouseCursor":
		value := vm.ArgString(L, value_index)
		if value != "" &&
		   value != "Default" &&
		   value != "ResizeEW" &&
		   value != "ResizeNS" &&
		   value != "ResizeNWSE" &&
		   value != "ResizeNESW" &&
		   value != "Pointer" &&
		   value != "Text" &&
		   value != "Move" &&
		   value != "Crosshair" {
			return false
		}
		gui.mouse_cursor = GuiObject_cursor_from_name(value)
	case "LayoutOrder":
		value := i32(vm.ArgNumber(L, value_index))
		if gui.layout_order == value {return true}
		gui.layout_order = value
		layout_dirty = true
	case "BackgroundTransparency", "Transparency":
		value := clamp(vm.ArgNumber(L, value_index), 0.0, 1.0)
		if gui.bg_transparency == value {return true}
		gui.bg_transparency = value
		render_dirty = true
	case "ClipsDescendants":
		value := vm.ArgBoolean(L, value_index)
		if gui.clips_descendants == value {return true}
		gui.clips_descendants = value
		render_dirty = true
	case "InputSink":
		value := vm.ArgBoolean(L, value_index)
		if gui.input_sink == value {return true}
		gui.input_sink = value
		render_dirty = true
	case "SelectionOrder":
		gui.selection_order = i32(vm.ArgNumber(L, value_index))
	case "Selectable":
		value := vm.ArgBoolean(L, value_index)
		if gui.selectable == value {return true}
		gui.selectable = value
		render_dirty = true
	case "Visible":
		value := !vm.IsNil(L, value_index) && vm.ArgBoolean(L, value_index)
		if gui.visible == value {return true}
		gui.visible = value
		layout_dirty = true
	case "ZIndex":
		value := i32(vm.ArgNumber(L, value_index))
		if gui.zindex == value {return true}
		gui.zindex = value
		render_dirty = true
	case "BorderSizePixel":
		value := i32(vm.ArgNumber(L, value_index))
		if gui.border_size_pixels == value {return true}
		gui.border_size_pixels = value
		render_dirty = true
	case "BorderColor3":
		if datatype_registry == nil {return false}
		value := datatypes.Arg_Color3(L, value_index, datatype_registry)
		if gui.border_color3 == value {return true}
		gui.border_color3 = value
		render_dirty = true
	case "BorderMode":
		if enum_registry == nil {return false}
		value := enums.BorderMode(
			enums.Arg_Item(L, value_index, enum_registry, "BorderMode").value,
		)
		if gui.border_mode == value {return true}
		gui.border_mode = value
		render_dirty = true
	case "GuiState":
		if enum_registry == nil {return false}
		value := enums.GuiState(enums.Arg_Item(L, value_index, enum_registry, "GuiState").value)
		if gui.gui_state == value {return true}
		gui.gui_state = value
		render_dirty = true
	case "BackgroundColor3":
		if datatype_registry == nil {return false}
		value := datatypes.Arg_Color3(L, value_index, datatype_registry)
		if gui.bg_color == value {return true}
		gui.bg_color = value
		render_dirty = true
	case "Position":
		if datatype_registry == nil {return false}
		value := datatypes.Arg_UDim2(L, value_index, datatype_registry)
		if gui.position == value {return true}
		gui.position = value
		transform_dirty = true
	case "Size":
		if datatype_registry == nil {return false}
		value := datatypes.Arg_UDim2(L, value_index, datatype_registry)
		if gui.size == value {return true}
		gui.size = value
		layout_dirty = true
	case "AutomaticSize":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, value_index, enum_registry, "AutomaticSize")
		if item == nil {return false}
		value := enums.AutomaticSize(item.value)
		if gui.automatic_size == value {return true}
		gui.automatic_size = value
		layout_dirty = true
	case "AnchorPoint":
		if datatype_registry == nil {return false}
		value := datatypes.Arg_Vector2(L, value_index, datatype_registry)
		if gui.anchorpoint == value {return true}
		gui.anchorpoint = value
		transform_dirty = true
	case "Rotation":
		value := vm.ArgNumber(L, value_index)
		if gui.rotation == value {return true}
		gui.rotation = value
		gui.rotation_cache_valid = false
		render_dirty = true
	case "AbsolutePosition":
		_ = vm.RaiseError(L, "AbsolutePosition cannot be changed")
		return true
	case "AbsoluteSize":
		_ = vm.RaiseError(L, "AbsoluteSize cannot be changed")
		return true
	case:
		if key == "Name" {gui_mark_layout_for(object)}
		return false
	}

	if transform_dirty && gui_object_position_affects_content(gui) {
		layout_dirty = true
	}
	if layout_dirty {
		gui_mark_layout_for(object)
	} else if transform_dirty {
		gui_mark_layout_for(object, false)
	} else if render_dirty {
		Gui_Render_Mark_Dirty()
	}
	return true
}

GuiObject_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^GuiObject)source
	dst := cast(^GuiObject)destination

	gui_object_untrack(dst)
	gui_discard_picture(dst)
	dst.modifiers_valid = false
	gui_invalidate_draw(destination)
	Gui_Layout_Mark_Dirty()

	dst.bg_transparency = src.bg_transparency
	dst.bg_color = src.bg_color
	dst.active = src.active
	dst.auto_localize = src.auto_localize
	dst.localize = src.localize
	delete(dst.accessibility_label)
	delete(dst.accessibility_hint)
	dst.accessibility_label = strings.clone(src.accessibility_label)
	dst.accessibility_hint = strings.clone(src.accessibility_hint)
	dst.interactable = src.interactable
	dst.mouse_cursor = src.mouse_cursor
	dst.border_mode = src.border_mode
	dst.clips_descendants = src.clips_descendants
	dst.input_sink = src.input_sink
	dst.position = src.position
	dst.selectable = src.selectable
	dst.selection_order = src.selection_order
	dst.size = src.size
	dst.automatic_size = src.automatic_size
	dst.visible = src.visible
	dst.zindex = src.zindex
	dst.anchorpoint = src.anchorpoint
	dst.rotation = src.rotation
	dst.border_size_pixels = src.border_size_pixels
	dst.border_color3 = src.border_color3
	dst.layout_order = src.layout_order

	dst.layout_override_active = false
	dst.layout_override_position = {}
	dst.layout_override_size_active = false
	dst.layout_override_size = {}
	dst.content_size = {}
	dst.base_size = {}
	dst.resolved_size = {}
	dst.previous_size = {}
	dst.content_offset = {}
	dst.resolved_size_valid = false
	dst.previous_size_valid = false
	dst.base_solved = false
	dst.auto_solved = false
	dst.mouse_inside = false
	dst.mouse_input_down = [3]bool{}
	dst.hover_listener_registered = false
	dst.hover_visit_epoch = 0
	dst.hover_chain_epoch = 0
	dst.hover_event_x = 0
	dst.hover_event_y = 0
	dst.rotation_cache_valid = false
	if dst.mouse_enter != nil || dst.mouse_leave != nil || dst.mouse_moved != nil {
		append(&gui_hover_listeners, dst)
		dst.hover_listener_registered = true
	}
}

Register_GuiObject :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&GuiObject_Class,
		GuiObject_construct,
		GuiObject_destroy,
		get = GuiObject_get,
		set = GuiObject_set,
		clone = GuiObject_clone,
		methods = []string{"ContainsPoint"},
		properties = []string {
			"BorderColor3",
			"BorderSizePixel",
			"Selectable",
			"SelectionOrder",
			"Active",
			"AutoLocalize",
			"Localize",
			"AccessibilityLabel",
			"AccessibilityHint",
			"Interactable",
			"MouseCursor",
			"GuiState",
			"ClipsDescendants",
			"Position",
			"AbsolutePosition",
			"Size",
			"AutomaticSize",
			"BackgroundColor3",
			"BorderMode",
			"AnchorPoint",
			"Rotation",
			"ZIndex",
			"LayoutOrder",
			"InputSink",
			"HasNativeInput",
			"AbsoluteSize",
			"Visible",
			"BackgroundTransparency",
		},
		events = []string {
			"InputBegan",
			"InputChanged",
			"InputEnded",
			"SelectionGained",
			"SelectionLost",
			"MouseEnter",
			"MouseLeave",
			"MouseMoved",
			"MouseWheelForward",
			"MouseWheelBackward",
		},
	)
}
