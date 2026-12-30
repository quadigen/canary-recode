package classes

import sdl3 "../platform"

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import guilib "../gui"
import vm "../vm"


ScrollingFrame_Class := Class_Info {
	name   = "ScrollingFrame",
	parent = &GuiObject_Class,
}

Scroll_Bar_Image :: struct {
	path:   string,
	handle: ^kineffi.KineSkiaImage,
}

ScrollingFrame :: struct {
	using gui_object:       GuiObject,
	canvas_position:        datatypes.Vector2,
	scroll_velocity:        datatypes.Vector2,
	target_position:        datatypes.Vector2,
	canvas_size:            datatypes.UDim2,
	virtualized_scrolling:  bool,
	automatic_canvas_size:  enums.AutomaticSize,
	scrolling_enabled:      bool,
	scroll_speed:           f32,
	scrolling_direction:    enums.ScrollingDirection,
	smooth_scrolling:       bool,
	smoothness:             f32,
	scrollbar_thickness:    f32,
	scrollbar_color:        datatypes.Color3,
	scrollbar_transparency: f32,
	vertical_bar_inset:     enums.ScrollBarInset,
	horizontal_bar_inset:   enums.ScrollBarInset,
	scrollbar_images:       [3]Scroll_Bar_Image,
	scrollbar_auto_hide:    bool,
	scrollbar_fade_delay:   f32,
	scrollbar_fade_speed:   f32,
	scrollbar_min_handle:   f32,
	scrollbar_alpha:        f32,
	idle_time:              f32,
	max_scroll_x:           f32,
	max_scroll_y:           f32,
	dragging_vertical:      bool,
	dragging_horizontal:    bool,
	dragging_content:       bool,
	drag_pending:           bool,
	drag_mouse_start:       f32,
	edge_fade_size:         f32,
	drag_canvas_start:      f32,
	content_start_x:        f32,
	content_start_y:        f32,
	content_canvas_x:       f32,
	content_canvas_y:       f32,
}


scrolling_frame_dragged: ^ScrollingFrame


ScrollingFrame_Init :: proc() -> ScrollingFrame {
	gui := GuiObject_Init()
	gui.object.class = &ScrollingFrame_Class

	gui.clips_descendants = true
	gui.active = true
	gui.input_sink = true

	return ScrollingFrame {
		gui_object = gui,
		canvas_position = datatypes.Vector2{0, 0},
		target_position = datatypes.Vector2{0, 0},
		canvas_size = datatypes.UDim2{X_Scale = 0, X_Offset = 0, Y_Scale = 0, Y_Offset = 0},
		virtualized_scrolling = false,
		scrolling_enabled = true,
		scroll_speed = 42,
		scrolling_direction = .XY,
		smooth_scrolling = true,
		smoothness = 18,
		edge_fade_size = 16,
		scrollbar_thickness = 6,
		scrollbar_color = datatypes.Color3{R = 0.5, G = 0.5, B = 0.5},
		scrollbar_transparency = 0.2,
		scrollbar_auto_hide = true,
		scrollbar_fade_delay = 0.7,
		scrollbar_fade_speed = 12,
		scrollbar_min_handle = 24,
		scrollbar_alpha = 0,
		idle_time = 999,
		max_scroll_x = 0,
		max_scroll_y = 0,
		dragging_vertical = false,
		dragging_horizontal = false,
		dragging_content = false,
	}
}


scrolling_frame_interact :: proc(frame: ^ScrollingFrame) {
	if frame == nil {
		return
	}

	frame.idle_time = 0
	gui_invalidate_draw(&frame.object)
}


scrolling_frame_effectively_visible :: proc(frame: ^ScrollingFrame) -> bool {
	if frame == nil {
		return false
	}

	current := &frame.object

	for current != nil {
		if Is_A(current, "GuiObject") {
			gui := cast(^GuiObject)current

			if !gui.visible {
				return false
			}
		}

		if Is_A(current, "ScreenGui") {
			screen := cast(^ScreenGui)current

			if !screen.enabled {
				return false
			}
		}

		current = current.parent
	}

	return true
}


scrolling_frame_contains_point :: proc(frame: ^ScrollingFrame, x, y: f32) -> bool {
	if frame == nil || !scrolling_frame_effectively_visible(frame) {
		return false
	}

	position := frame.absolute_position
	size := frame.absolute_size

	return(
		x >= position.X &&
		y >= position.Y &&
		x <= position.X + size.X &&
		y <= position.Y + size.Y \
	)
}


scrolling_frame_resolve_canvas :: proc(
	frame: ^ScrollingFrame,
	viewport_width, viewport_height: f32,
) -> (
	width, height: f32,
) {
	if frame == nil {
		return viewport_width, viewport_height
	}

	width = frame.canvas_size.X_Scale * viewport_width + frame.canvas_size.X_Offset

	height = frame.canvas_size.Y_Scale * viewport_height + frame.canvas_size.Y_Offset

	automatic := frame.automatic_canvas_size

	if automatic == enums.AutomaticSize.X || automatic == enums.AutomaticSize.XY {
		width = max(width, frame.content_size.X)
	}

	if automatic == enums.AutomaticSize.Y || automatic == enums.AutomaticSize.XY {
		height = max(height, frame.content_size.Y)
	}

	return max(width, f32(0)), max(height, f32(0))
}

scrolling_frame_window_size :: proc(
	frame: ^ScrollingFrame,
	width, height: f32,
) -> (
	window_width, window_height: f32,
) {
	window_width, window_height = width, height
	if frame.vertical_bar_inset == .None && frame.horizontal_bar_inset == .None {return}
	allow_x := frame.scrolling_direction != .Y
	allow_y := frame.scrolling_direction != .X
	for _ in 0 ..< 2 {
		canvas_width, canvas_height := scrolling_frame_resolve_canvas(
			frame,
			window_width,
			window_height,
		)
		if frame.vertical_bar_inset == .Always ||
		   (frame.vertical_bar_inset == .ScrollBar && allow_y && canvas_height > window_height) {
			window_width = max(0, width - frame.scrollbar_thickness)
		}
		if frame.horizontal_bar_inset == .Always ||
		   (frame.horizontal_bar_inset == .ScrollBar && allow_x && canvas_width > window_width) {
			window_height = max(0, height - frame.scrollbar_thickness)
		}
	}
	return
}

scrolling_frame_content_size :: proc(object: ^Object, width, height: f32) -> (f32, f32) {
	if !Is_A_Class(object, &ScrollingFrame_Class) {return width, height}
	return scrolling_frame_window_size(cast(^ScrollingFrame)object, width, height)
}


scrolling_frame_update_bounds :: proc(frame: ^ScrollingFrame, rect: guilib.Rect) {
	if frame == nil {
		return
	}

	width, height := scrolling_frame_window_size(frame, rect.width, rect.height)
	canvas_width, canvas_height := scrolling_frame_resolve_canvas(frame, width, height)

	frame.max_scroll_x = max(canvas_width - width, f32(0))

	frame.max_scroll_y = max(canvas_height - height, f32(0))


	allows_x := frame.scrolling_direction == .X || frame.scrolling_direction == .XY
	allows_y := frame.scrolling_direction == .Y || frame.scrolling_direction == .XY

	if !allows_x {
		frame.max_scroll_x = 0
	}

	if !allows_y {
		frame.max_scroll_y = 0
	}

	frame.target_position.X = clamp(frame.target_position.X, f32(0), frame.max_scroll_x)

	frame.target_position.Y = clamp(frame.target_position.Y, f32(0), frame.max_scroll_y)

	frame.canvas_position.X = clamp(frame.canvas_position.X, f32(0), frame.max_scroll_x)

	frame.canvas_position.Y = clamp(frame.canvas_position.Y, f32(0), frame.max_scroll_y)
}


scrolling_frame_set_target :: proc(frame: ^ScrollingFrame, x, y: f32) {
	if frame == nil {
		return
	}

	frame.target_position.X = clamp(x, f32(0), frame.max_scroll_x)

	frame.target_position.Y = clamp(y, f32(0), frame.max_scroll_y)

	scrolling_frame_interact(frame)
}


ScrollingFrame_update_animation :: proc(
	frame: ^ScrollingFrame,
	rect: guilib.Rect,
	delta_time: f32,
) {
	if frame == nil {
		return
	}

	scrolling_frame_update_bounds(frame, rect)

	dt := clamp(delta_time, f32(0), f32(0.1))
	old_position := frame.canvas_position

	if frame.drag_pending {
		frame.drag_pending = false
		frame.canvas_position = frame.target_position
	} else if frame.smooth_scrolling {
		t := min(dt * max(frame.smoothness, f32(0)), f32(1))

		frame.canvas_position.X += (frame.target_position.X - frame.canvas_position.X) * t

		frame.canvas_position.Y += (frame.target_position.Y - frame.canvas_position.Y) * t

		if abs(frame.target_position.X - frame.canvas_position.X) < 0.01 {
			frame.canvas_position.X = frame.target_position.X
		}

		if abs(frame.target_position.Y - frame.canvas_position.Y) < 0.01 {
			frame.canvas_position.Y = frame.target_position.Y
		}
	} else {
		frame.canvas_position = frame.target_position
	}

	frame.scroll_velocity = {}
	if dt > 0 && frame.smooth_scrolling {
		frame.scroll_velocity = datatypes.Vec2_Divide_Scalar(
			datatypes.Vec2_Subtract(frame.canvas_position, old_position),
			dt,
		)
	}
	frame.idle_time += dt

	alpha_target: f32 = 1

	if frame.scrollbar_auto_hide {
		alpha_target = 0

		if frame.dragging_vertical ||
		   frame.dragging_horizontal ||
		   frame.idle_time < frame.scrollbar_fade_delay {
			alpha_target = 1
		}
	}

	alpha_t := min(dt * max(frame.scrollbar_fade_speed, f32(0)), f32(1))

	frame.scrollbar_alpha += (alpha_target - frame.scrollbar_alpha) * alpha_t

	frame.scrollbar_alpha = clamp(frame.scrollbar_alpha, f32(0), f32(1))
}


scrolling_frame_vertical_bar :: proc(
	frame: ^ScrollingFrame,
) -> (
	track: guilib.Rect,
	handle: guilib.Rect,
	visible: bool,
) {
	if frame == nil || frame.max_scroll_y <= 0 || frame.scrollbar_thickness <= 0 {
		return guilib.Rect{}, guilib.Rect{}, false
	}

	size := frame.absolute_size
	position := frame.absolute_position

	width, height := scrolling_frame_window_size(frame, size.X, size.Y)
	_, canvas_height := scrolling_frame_resolve_canvas(frame, width, height)


	padding: f32 = 2

	track_height := max(height - padding * 2, f32(0))

	if track_height <= 0 || canvas_height <= 0 {
		return guilib.Rect{}, guilib.Rect{}, false
	}

	track = guilib.Rect {
		x      = position.X + size.X - frame.scrollbar_thickness - (padding if width == size.X else 0),
		y      = position.Y + padding,
		width  = frame.scrollbar_thickness,
		height = track_height,
	}

	handle_height := max(track_height * (height / canvas_height), frame.scrollbar_min_handle)

	handle_height = min(handle_height, track_height)

	travel := max(track_height - handle_height, f32(0))

	ratio: f32 = 0

	if frame.max_scroll_y > 0 {
		ratio = frame.canvas_position.Y / frame.max_scroll_y
	}

	handle = guilib.Rect {
		x      = track.x,
		y      = track.y + travel * ratio,
		width  = track.width,
		height = handle_height,
	}

	return track, handle, true
}


scrolling_frame_horizontal_bar :: proc(
	frame: ^ScrollingFrame,
) -> (
	track: guilib.Rect,
	handle: guilib.Rect,
	visible: bool,
) {
	if frame == nil || frame.max_scroll_x <= 0 || frame.scrollbar_thickness <= 0 {
		return guilib.Rect{}, guilib.Rect{}, false
	}

	size := frame.absolute_size
	position := frame.absolute_position

	width, height := scrolling_frame_window_size(frame, size.X, size.Y)
	canvas_width, _ := scrolling_frame_resolve_canvas(frame, width, height)


	padding: f32 = 2

	track_width := max(width - padding * 2, f32(0))

	if track_width <= 0 || canvas_width <= 0 {
		return guilib.Rect{}, guilib.Rect{}, false
	}

	track = guilib.Rect {
		x      = position.X + padding,
		y      = position.Y + size.Y - frame.scrollbar_thickness - (padding if height == size.Y else 0),
		width  = track_width,
		height = frame.scrollbar_thickness,
	}

	handle_width := max(track_width * (width / canvas_width), frame.scrollbar_min_handle)

	handle_width = min(handle_width, track_width)

	travel := max(track_width - handle_width, f32(0))

	ratio: f32 = 0

	if frame.max_scroll_x > 0 {
		ratio = frame.canvas_position.X / frame.max_scroll_x
	}

	handle = guilib.Rect {
		x      = track.x + travel * ratio,
		y      = track.y,
		width  = handle_width,
		height = track.height,
	}

	return track, handle, true
}


scrolling_frame_point_in_rect :: proc(rect: guilib.Rect, x, y: f32) -> bool {
	return x >= rect.x && y >= rect.y && x <= rect.x + rect.width && y <= rect.y + rect.height
}

scrolling_frame_set_bar_image :: proc(image: ^Scroll_Bar_Image, path: string) {
	label := ImageLabel {
		image        = image.path,
		owned_image  = image.path,
		stored_image = image.handle,
	}
	ImageLabel_Set_Image(&label, path)
	image^ = {label.owned_image, label.stored_image}
}

scrolling_frame_draw_bar :: proc(
	frame: ^ScrollingFrame,
	ctx: ^Class_Step_Context,
	rect: guilib.Rect,
	transparency: f32,
	horizontal: bool,
) {
	surface := ctx.renderer.SkiaSurface
	handle := rect
	handle.color = frame.scrollbar_color
	handle.bgTransparency = transparency
	if frame.scrollbar_images[0].handle == nil &&
	   frame.scrollbar_images[1].handle == nil &&
	   frame.scrollbar_images[2].handle == nil {
		guilib.drawRoundedRect(surface, handle, min(handle.width, handle.height) * 0.5)
		return
	}
	if horizontal {
		guilib.save(surface)
		guilib.translate(surface, handle.x, handle.y + handle.height)
		guilib.rotate(surface, -90)
		handle.x, handle.y, handle.width, handle.height = 0, 0, handle.height, handle.width
	}
	defer if horizontal {guilib.restore(surface)}
	cap := min(handle.width, handle.height * 0.5)
	heights := [3]f32{cap, handle.height - 2 * cap, cap}
	for image, i in frame.scrollbar_images {
		if heights[i] <= 0 {continue}
		handle.height = heights[i]
		if image.handle != nil {
			label := ImageLabel {
				stored_image       = image.handle,
				image_transparency = transparency,
				image_color3       = frame.scrollbar_color,
			}
			ImageLabel_Draw_Image_Patch(
				&label,
				ctx,
				0,
				0,
				f32(kineffi.Kine_Skia_Image_GetWidth(image.handle)),
				f32(kineffi.Kine_Skia_Image_GetHeight(image.handle)),
				handle.x,
				handle.y,
				handle.width,
				handle.height,
			)
		} else {
			guilib.drawRoundedRect(surface, handle, 0)
		}
		handle.y += handle.height
	}
}


scrolling_frame_draw_scrollbars :: proc(frame: ^ScrollingFrame, ctx: ^Class_Step_Context) {
	if frame == nil ||
	   ctx == nil ||
	   ctx.renderer == nil ||
	   ctx.renderer.SkiaSurface == nil ||
	   frame.scrollbar_alpha <= 0.001 {
		return
	}

	transparency := 1 - (1 - frame.scrollbar_transparency) * frame.scrollbar_alpha

	_, vertical, vertical_visible := scrolling_frame_vertical_bar(frame)

	if vertical_visible {scrolling_frame_draw_bar(frame, ctx, vertical, transparency, false)}

	_, horizontal, horizontal_visible := scrolling_frame_horizontal_bar(frame)

	if horizontal_visible {scrolling_frame_draw_bar(frame, ctx, horizontal, transparency, true)}
}


ScrollingFrame_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	frame := new(ScrollingFrame)
	frame^ = ScrollingFrame_Init()
	frame.name = "ScrollingFrame"

	return &frame.object
}


ScrollingFrame_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	frame := cast(^ScrollingFrame)object

	if scrolling_frame_dragged == frame {
		scrolling_frame_dragged = nil
	}
	for image in frame.scrollbar_images {
		delete(image.path)
		if image.handle != nil {kineffi.Kine_Skia_Image_Destroy(image.handle)}
	}

	GuiObject_Free_Signals(cast(^GuiObject)object)

	Object_Destroy(object)
	free(frame)
}


ScrollingFrame_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	frame := cast(^ScrollingFrame)object

	switch key {
	case "GetScrollVelocity", "ResetScrollVelocity":
		vm.PushUserdataMethod(L, key)
		return true
	case "CanvasPosition":
		if datatype_registry == nil {
			return false
		}

		datatypes.Push_Vector2(L, datatype_registry, frame.canvas_position)

		return true

	case "CanvasSize":
		if datatype_registry == nil {
			return false
		}

		datatypes.Push_UDim2(L, datatype_registry, frame.canvas_size)

		return true

	case "AutomaticCanvasSize":
		if enum_registry == nil {
			return false
		}
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"AutomaticSize",
			i64(frame.automatic_canvas_size),
		)
		return true

	case "AbsoluteWindowSize", "AbsoluteCanvasSize":
		if datatype_registry == nil {
			return false
		}

		width, height := scrolling_frame_window_size(
			frame,
			frame.absolute_size.X,
			frame.absolute_size.Y,
		)
		if key ==
		   "AbsoluteCanvasSize" {width, height = scrolling_frame_resolve_canvas(frame, width, height)}

		datatypes.Push_Vector2(L, datatype_registry, datatypes.Vector2{width, height})
		return true
	case "VerticalScrollBarInset", "HorizontalScrollBarInset":
		value :=
			frame.vertical_bar_inset if key == "VerticalScrollBarInset" else frame.horizontal_bar_inset
		return enums.Push_Item_By_Value(L, enum_registry, "ScrollBarInset", i64(value))
	case "TopImage", "MidImage", "BottomImage":
		index := 0 if key == "TopImage" else (1 if key == "MidImage" else 2)
		vm.PushString(L, frame.scrollbar_images[index].path)
		return true

	case "VirtualizedScrolling":
		vm.PushBoolean(L, frame.virtualized_scrolling)
		return true

	case "ScrollingEnabled":
		vm.PushBoolean(L, frame.scrolling_enabled)
		return true

	case "ScrollingDirection":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ScrollingDirection",
			i64(frame.scrolling_direction),
		)
		return true

	case "ScrollSpeed":
		vm.PushNumber(L, f64(frame.scroll_speed))
		return true

	case "SmoothScrollingEnabled":
		vm.PushBoolean(L, frame.smooth_scrolling)
		return true

	case "ScrollSmoothness":
		vm.PushNumber(L, f64(frame.smoothness))
		return true

	case "ScrollBarThickness":
		vm.PushNumber(L, f64(frame.scrollbar_thickness))
		return true

	case "ScrollBarImageColor3":
		if datatype_registry == nil {
			return false
		}

		datatypes.Push_Color3(L, datatype_registry, frame.scrollbar_color)
		return true

	case "ScrollBarImageTransparency":
		vm.PushNumber(L, f64(frame.scrollbar_transparency))
		return true

	case "ScrollBarAutoHide":
		vm.PushBoolean(L, frame.scrollbar_auto_hide)
		return true

	case "ScrollBarFadeDelay":
		vm.PushNumber(L, f64(frame.scrollbar_fade_delay))
		return true

	case "ScrollBarFadeSpeed":
		vm.PushNumber(L, f64(frame.scrollbar_fade_speed))
		return true

	case "ScrollBarMinimumHandleSize":
		vm.PushNumber(L, f64(frame.scrollbar_min_handle))
		return true
	}

	return GuiObject_get(L, object, datatype_registry, enum_registry, key)
}


ScrollingFrame_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	frame := cast(^ScrollingFrame)object

	switch key {
	case "CanvasPosition":
		if datatype_registry == nil {
			return false
		}

		position := datatypes.Arg_Vector2(L, value_index, datatype_registry)
		old_position := frame.canvas_position
		scrolling_frame_update_bounds(
			frame,
			guilib.Rect{width = frame.absolute_size.X, height = frame.absolute_size.Y},
		)
		position.X = clamp(position.X, f32(0), frame.max_scroll_x)
		position.Y = clamp(position.Y, f32(0), frame.max_scroll_y)
		changed := old_position != position
		if !changed && frame.target_position == position {return true}
		if changed {
			gui_mark_layout_for(object, false)
		}

		frame.canvas_position = position
		frame.target_position = position

		scrolling_frame_interact(frame)
		surfacegui_mark_dirty_for(object)
		if changed {
			Object_Fire_Property_Changed(object, key, L)
		}
		return true

	case "CanvasSize":
		if datatype_registry == nil {
			return false
		}

		size := datatypes.Arg_UDim2(L, value_index, datatype_registry)
		if frame.canvas_size != size {
			frame.canvas_size = size
			gui_mark_layout_for(object)
		}

		return true

	case "AutomaticCanvasSize":
		if enum_registry == nil {
			return false
		}
		item := enums.Arg_Item(L, value_index, enum_registry, "AutomaticSize")
		if item == nil {
			return false
		}
		size := enums.AutomaticSize(item.value)
		if frame.automatic_canvas_size != size {
			frame.automatic_canvas_size = size
			gui_mark_layout_for(object)
		}
		return true

	case "AbsoluteCanvasSize", "AbsoluteWindowSize":
		_ = vm.RaiseError(L, "absolute scrolling dimensions cannot be changed")
		return true

	case "VirtualizedScrolling":
		frame.virtualized_scrolling = vm.ArgBoolean(L, value_index)
		return true

	case "ScrollingEnabled":
		frame.scrolling_enabled = vm.ArgBoolean(L, value_index)

		if !frame.scrolling_enabled {
			frame.dragging_vertical = false
			frame.dragging_horizontal = false

			if scrolling_frame_dragged == frame {
				scrolling_frame_dragged = nil
			}
		}

		return true

	case "ScrollingDirection":
		item := enums.Arg_Item(L, value_index, enum_registry, "ScrollingDirection")

		frame.scrolling_direction = enums.ScrollingDirection(item.value)
		gui_mark_layout_for(object)


		if frame.scrolling_direction == .X {
			frame.canvas_position.Y = 0
			frame.target_position.Y = 0
		} else if frame.scrolling_direction == .Y {
			frame.canvas_position.X = 0
			frame.target_position.X = 0
		}

		return true

	case "ScrollSpeed":
		frame.scroll_speed = max(f32(vm.ArgNumber(L, value_index)), f32(0))

		return true

	case "SmoothScrollingEnabled":
		frame.smooth_scrolling = vm.ArgBoolean(L, value_index)

		return true

	case "ScrollSmoothness":
		frame.smoothness = max(f32(vm.ArgNumber(L, value_index)), f32(0))

		return true

	case "ScrollBarThickness":
		frame.scrollbar_thickness = max(f32(vm.ArgNumber(L, value_index)), f32(0))
		gui_mark_layout_for(object)

		return true
	case "VerticalScrollBarInset", "HorizontalScrollBarInset":
		value := enums.ScrollBarInset(
			enums.Arg_Item(L, value_index, enum_registry, "ScrollBarInset").value,
		)
		if key ==
		   "VerticalScrollBarInset" {frame.vertical_bar_inset = value} else {frame.horizontal_bar_inset = value}
		gui_mark_layout_for(object)
		return true
	case "TopImage", "MidImage", "BottomImage":
		index := 0 if key == "TopImage" else (1 if key == "MidImage" else 2)
		scrolling_frame_set_bar_image(&frame.scrollbar_images[index], vm.ArgString(L, value_index))
		return true

	case "ScrollBarImageColor3":
		if datatype_registry == nil {
			return false
		}

		frame.scrollbar_color = datatypes.Arg_Color3(L, value_index, datatype_registry)

		return true

	case "ScrollBarImageTransparency":
		frame.scrollbar_transparency = clamp(f32(vm.ArgNumber(L, value_index)), f32(0), f32(1))

		return true

	case "ScrollBarAutoHide":
		frame.scrollbar_auto_hide = vm.ArgBoolean(L, value_index)

		return true

	case "ScrollBarFadeDelay":
		frame.scrollbar_fade_delay = max(f32(vm.ArgNumber(L, value_index)), f32(0))

		return true

	case "ScrollBarFadeSpeed":
		frame.scrollbar_fade_speed = max(f32(vm.ArgNumber(L, value_index)), f32(0))

		return true

	case "ScrollBarMinimumHandleSize":
		frame.scrollbar_min_handle = max(f32(vm.ArgNumber(L, value_index)), f32(1))

		return true
	}

	return GuiObject_set(L, object, datatype_registry, enum_registry, key, value_index)
}


ScrollingFrame_render :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	frame := cast(^ScrollingFrame)object

	rect, visible := GuiObject_get_rect(object, ctx)

	if !visible {
		return
	}

	old_position := frame.canvas_position
	ScrollingFrame_update_animation(frame, rect, ctx.delta_time)
	if frame.canvas_position != old_position {
		gui_apply_transforms(&frame.gui_object, rect.x, rect.y, rect.width, rect.height)
	}
	ctx.gui_dynamic =
		ctx.gui_dynamic ||
		frame.target_position != frame.canvas_position ||
		(frame.scrollbar_auto_hide &&
				(frame.idle_time < frame.scrollbar_fade_delay || frame.scrollbar_alpha > 0.001))

	fade_top, fade_bottom, fade_left, fade_right: f32

	if frame.edge_fade_size > 0 {
		size := frame.edge_fade_size

		fade_top = clamp(frame.canvas_position.Y, f32(0), size)
		fade_bottom = clamp(frame.max_scroll_y - frame.canvas_position.Y, f32(0), size)
		fade_left = clamp(frame.canvas_position.X, f32(0), size)
		fade_right = clamp(frame.max_scroll_x - frame.canvas_position.X, f32(0), size)
	}

	surface := ctx.renderer != nil ? ctx.renderer.SkiaSurface : nil

	use_fade :=
		surface != nil && (fade_top > 0 || fade_bottom > 0 || fade_left > 0 || fade_right > 0)

	if use_fade {
		guilib.beginEdgeFade(surface, rect)
	}

	GuiObject_render(object, ctx)

	if use_fade {
		guilib.endEdgeFade(
			surface,
			rect,
			top = fade_top,
			bottom = fade_bottom,
			left = fade_left,
			right = fade_right,
		)
	}


	scrolling_frame_draw_scrollbars(frame, ctx)
}


ScrollingFrame_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^ScrollingFrame)source
	dst := cast(^ScrollingFrame)destination

	dst.canvas_position = src.canvas_position
	dst.target_position = src.canvas_position
	dst.canvas_size = src.canvas_size
	dst.automatic_canvas_size = src.automatic_canvas_size
	dst.virtualized_scrolling = src.virtualized_scrolling

	dst.scrolling_enabled = src.scrolling_enabled
	dst.scroll_speed = src.scroll_speed
	dst.scrolling_direction = src.scrolling_direction

	dst.smooth_scrolling = src.smooth_scrolling
	dst.smoothness = src.smoothness

	dst.scrollbar_thickness = src.scrollbar_thickness
	dst.scrollbar_color = src.scrollbar_color
	dst.scrollbar_transparency = src.scrollbar_transparency
	dst.vertical_bar_inset = src.vertical_bar_inset
	dst.horizontal_bar_inset = src.horizontal_bar_inset
	for image, i in src.scrollbar_images {scrolling_frame_set_bar_image(&dst.scrollbar_images[i], image.path)}
	dst.scrollbar_auto_hide = src.scrollbar_auto_hide
	dst.scrollbar_fade_delay = src.scrollbar_fade_delay
	dst.scrollbar_fade_speed = src.scrollbar_fade_speed
	dst.scrollbar_min_handle = src.scrollbar_min_handle

	dst.scrollbar_alpha = 0
	dst.idle_time = 999

	dst.max_scroll_x = 0
	dst.max_scroll_y = 0

	dst.dragging_vertical = false
	dst.dragging_horizontal = false
	dst.dragging_content = false
	dst.drag_mouse_start = 0
	dst.drag_canvas_start = 0
	dst.content_start_x = 0
	dst.content_start_y = 0
	dst.content_canvas_x = 0
	dst.content_canvas_y = 0
}


scrolling_frame_from_hit :: proc(
	registry: ^Registry,
	x, y: f32,
) -> (
	frame: ^ScrollingFrame,
	local_x, local_y: f32,
) {
	if registry == nil {
		return
	}

	hit := GuiObject_hit_chain_ex(registry, x, y)
	defer delete(hit.chain)

	for gui in hit.chain {
		if gui == nil || !Is_A(&gui.object, "ScrollingFrame") {
			continue
		}

		candidate := cast(^ScrollingFrame)gui

		if candidate.scrolling_enabled && scrolling_frame_contains_point(candidate, hit.x, hit.y) {
			return candidate, hit.x, hit.y
		}
	}

	return
}


ScrollingFrame_Handle_Event :: proc(registry: ^Registry, event: sdl3.Event) {
	if registry == nil {
		return
	}

	#partial switch event.type {
	case .MOUSE_WHEEL:
		frame, _, _ := scrolling_frame_from_hit(registry, event.wheel.mouse_x, event.wheel.mouse_y)

		if frame == nil {
			return
		}

		delta_x := event.wheel.x

		delta_y := event.wheel.y


		modifiers := sdl3.GetModState()

		shift := .LSHIFT in modifiers || .RSHIFT in modifiers

		if shift && abs(delta_x) < 0.001 {
			delta_x = delta_y
			delta_y = 0
		}

		scrolling_frame_set_target(
			frame,
			frame.target_position.X - delta_x * frame.scroll_speed,
			frame.target_position.Y - delta_y * frame.scroll_speed,
		)

	case .MOUSE_BUTTON_DOWN:
		if event.button.button != sdl3.BUTTON_LEFT {
			return
		}

		frame, point_x, point_y := scrolling_frame_from_hit(
			registry,
			event.button.x,
			event.button.y,
		)

		if frame == nil {
			return
		}

		vertical_track, vertical_handle, vertical_visible := scrolling_frame_vertical_bar(frame)

		horizontal_track, horizontal_handle, horizontal_visible := scrolling_frame_horizontal_bar(
			frame,
		)

		if vertical_visible && scrolling_frame_point_in_rect(vertical_handle, point_x, point_y) {
			frame.dragging_vertical = true
			frame.dragging_horizontal = false
			frame.drag_mouse_start = point_y
			frame.drag_canvas_start = frame.canvas_position.Y

			scrolling_frame_dragged = frame
			scrolling_frame_interact(frame)
			return
		}

		if horizontal_visible &&
		   scrolling_frame_point_in_rect(horizontal_handle, point_x, point_y) {
			frame.dragging_horizontal = true
			frame.dragging_vertical = false
			frame.drag_mouse_start = point_x
			frame.drag_canvas_start = frame.canvas_position.X

			scrolling_frame_dragged = frame
			scrolling_frame_interact(frame)
			return
		}


		if vertical_visible && scrolling_frame_point_in_rect(vertical_track, point_x, point_y) {
			if point_y < vertical_handle.y {
				scrolling_frame_set_target(
					frame,
					frame.target_position.X,
					frame.target_position.Y - frame.absolute_size.Y,
				)
			} else if point_y > vertical_handle.y + vertical_handle.height {
				scrolling_frame_set_target(
					frame,
					frame.target_position.X,
					frame.target_position.Y + frame.absolute_size.Y,
				)
			}

			return
		}

		if horizontal_visible &&
		   scrolling_frame_point_in_rect(horizontal_track, point_x, point_y) {
			if point_x < horizontal_handle.x {
				scrolling_frame_set_target(
					frame,
					frame.target_position.X - frame.absolute_size.X,
					frame.target_position.Y,
				)
			} else if point_x > horizontal_handle.x + horizontal_handle.width {
				scrolling_frame_set_target(
					frame,
					frame.target_position.X + frame.absolute_size.X,
					frame.target_position.Y,
				)
			}

			return
		}


		when #config(KINE_ANDROID, false) || ODIN_OS == .JS {
			frame.dragging_content = true
			frame.content_start_x = point_x
			frame.content_start_y = point_y
			frame.content_canvas_x = frame.canvas_position.X
			frame.content_canvas_y = frame.canvas_position.Y
			scrolling_frame_dragged = frame
			scrolling_frame_interact(frame)
		}

	case .MOUSE_MOTION:
		frame := scrolling_frame_dragged

		if frame == nil || !frame.scrolling_enabled {
			return
		}

		point_x, point_y, _ := GuiObject_pointer_point(
			registry,
			&frame.gui_object,
			f32(event.motion.x),
			f32(event.motion.y),
		)

		if frame.dragging_content {


			dx := point_x - frame.content_start_x
			dy := point_y - frame.content_start_y

			target_x := clamp(frame.content_canvas_x - dx, f32(0), frame.max_scroll_x)
			target_y := clamp(frame.content_canvas_y - dy, f32(0), frame.max_scroll_y)

			frame.target_position.X = target_x
			frame.target_position.Y = target_y
			frame.drag_pending = true

			scrolling_frame_interact(frame)
			return
		}

		if frame.dragging_vertical {
			track, handle, visible := scrolling_frame_vertical_bar(frame)

			if !visible {
				return
			}

			travel := max(track.height - handle.height, f32(0))

			if travel <= 0 {
				return
			}

			mouse_delta := point_y - frame.drag_mouse_start

			canvas_delta := mouse_delta / travel * frame.max_scroll_y

			target_y := clamp(frame.drag_canvas_start + canvas_delta, f32(0), frame.max_scroll_y)

			frame.target_position.Y = target_y

			frame.drag_pending = true

			scrolling_frame_interact(frame)
			return
		}

		if frame.dragging_horizontal {
			track, handle, visible := scrolling_frame_horizontal_bar(frame)

			if !visible {
				return
			}

			travel := max(track.width - handle.width, f32(0))

			if travel <= 0 {
				return
			}

			mouse_delta := point_x - frame.drag_mouse_start

			canvas_delta := mouse_delta / travel * frame.max_scroll_x

			target_x := clamp(frame.drag_canvas_start + canvas_delta, f32(0), frame.max_scroll_x)

			frame.target_position.X = target_x
			frame.drag_pending = true

			scrolling_frame_interact(frame)
			return
		}

	case .MOUSE_BUTTON_UP:
		if event.button.button != sdl3.BUTTON_LEFT {
			return
		}

		frame := scrolling_frame_dragged

		if frame == nil {
			return
		}

		frame.dragging_vertical = false
		frame.dragging_horizontal = false
		frame.dragging_content = false

		scrolling_frame_interact(frame)
		scrolling_frame_dragged = nil
	}
}


ScrollingFrame_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	frame := cast(^ScrollingFrame)object
	switch method {
	case "GetScrollVelocity":
		datatypes.Push_Vector2(L, d, frame.scroll_velocity)
		return 1, true
	case "ResetScrollVelocity":
		frame.target_position = frame.canvas_position
		frame.scroll_velocity = {}
		return 0, true
	}
	return 0, false
}

Register_ScrollingFrame :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ScrollingFrame_Class,
		ScrollingFrame_construct,
		ScrollingFrame_destroy,
		get = ScrollingFrame_get,
		set = ScrollingFrame_set,
		namecall = ScrollingFrame_namecall,
		methods = []string{"GetScrollVelocity", "ResetScrollVelocity"},
		clone = ScrollingFrame_clone,
		properties = []string {
			"CanvasPosition",
			"CanvasSize",
			"AutomaticCanvasSize",
			"AbsoluteCanvasSize",
			"AbsoluteWindowSize",
			"VirtualizedScrolling",
			"ScrollingEnabled",
			"ScrollSpeed",
			"SmoothScrollingEnabled",
			"ScrollSmoothness",
			"ScrollBarThickness",
			"ScrollBarImageColor3",
			"ScrollBarImageTransparency",
			"VerticalScrollBarInset",
			"HorizontalScrollBarInset",
			"TopImage",
			"MidImage",
			"BottomImage",
			"ScrollBarAutoHide",
			"ScrollBarFadeDelay",
			"ScrollBarFadeSpeed",
			"ScrollBarMinimumHandleSize",
		},
	)
}
