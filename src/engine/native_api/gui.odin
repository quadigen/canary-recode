package native_api

import kineffi "../bindings"
import classes "../classes"
import odin_runtime "base:runtime"
import "core:mem"
import "core:strings"

GUI_RENDER_DYNAMIC :: u32(1)
GUI_MAX_POINTS :: 4096
GUI_MAX_PIXEL_DIMENSION :: 8192
GUI_MAX_PIXEL_BYTES :: u64(64 * 1024 * 1024)
GUI_MAX_SAVE_DEPTH :: 32

Kinemium_Gui_Canvas :: struct {
	owner:      ^Context,
	surface:    ^kineffi.KineSkiaSurface,
	x, y:       f32,
	width:      f32,
	height:     f32,
	save_depth: int,
	active:     bool,
}

gui_canvas_validate :: proc(handle: rawptr) -> ^Kinemium_Gui_Canvas {
	canvas := cast(^Kinemium_Gui_Canvas)handle
	if canvas == nil ||
	   !canvas.active ||
	   canvas.owner == nil ||
	   !canvas.owner.active ||
	   canvas.surface == nil {
		return nil
	}
	return canvas
}

native_class_gui_render :: proc(object: ^classes.Object, step: ^classes.Class_Step_Context) {
	context = odin_runtime.default_context()
	if object == nil ||
	   step == nil ||
	   step.renderer == nil ||
	   step.renderer.SkiaSurface == nil {return}
	registration: ^Native_Class_Registration
	for class := object.class; class != nil; class = class.parent {
		candidate := find_native_class(class)
		if candidate != nil && candidate.owner != nil && candidate.description.on_render != nil {
			registration = candidate
			break
		}
	}
	if registration == nil {return}
	rect, visible := classes.GuiObject_get_rect(object, step)
	if !visible || rect.width <= 0 || rect.height <= 0 {return}

	canvas := Kinemium_Gui_Canvas {
		owner   = registration.owner,
		surface = step.renderer.SkiaSurface,
		x       = rect.x,
		y       = rect.y,
		width   = rect.width,
		height  = rect.height,
		active  = true,
	}
	kineffi.Kine_Skia_Surface_Save(canvas.surface)
	kineffi.Kine_Skia_Surface_ClipRect(canvas.surface, rect.x, rect.y, rect.width, rect.height)
	instance := register_handle(registration.owner, object)
	flags := registration.description.on_render(
		registration.owner,
		instance,
		native_class_data(registration, object),
		rawptr(&canvas),
	)
	for canvas.save_depth > 0 {
		kineffi.Kine_Skia_Surface_Restore(canvas.surface)
		canvas.save_depth -= 1
	}
	canvas.active = false
	kineffi.Kine_Skia_Surface_Restore(canvas.surface)
	if (flags & GUI_RENDER_DYNAMIC) != 0 {step.gui_dynamic = true}
}

@(export)
Kinemium_GuiGetSize :: proc "c" (handle: rawptr, width, height: ^f32) -> bool {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || width == nil || height == nil {return false}
	width^, height^ = canvas.width, canvas.height
	return true
}

@(export)
Kinemium_GuiInvalidate :: proc "c" (ctx: ^Context, instance: u64) -> bool {
	context = odin_runtime.default_context()
	object := resolve_handle(ctx, instance)
	if object == nil ||
	   object.destroyed ||
	   !classes.Is_A_Class(object, &classes.GuiObject_Class) {return false}
	classes.Gui_Render_Invalidate(object)
	return true
}

@(export)
Kinemium_GuiDrawRect :: proc "c" (
	handle: rawptr,
	x, y, width, height: f32,
	r, g, b, a: u8,
	stroke_width: f32,
) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || width <= 0 || height <= 0 {return}
	kineffi.Kine_Skia_Surface_DrawRect(
		canvas.surface,
		canvas.x + x,
		canvas.y + y,
		width,
		height,
		r,
		g,
		b,
		a,
		max(stroke_width, 0),
	)
}

@(export)
Kinemium_GuiDrawRoundRect :: proc "c" (
	handle: rawptr,
	x, y, width, height, radius: f32,
	r, g, b, a: u8,
	stroke_width: f32,
) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || width <= 0 || height <= 0 {return}
	kineffi.Kine_Skia_Surface_DrawRoundRect(
		canvas.surface,
		canvas.x + x,
		canvas.y + y,
		width,
		height,
		max(radius, 0),
		max(radius, 0),
		r,
		g,
		b,
		a,
		max(stroke_width, 0),
	)
}

@(export)
Kinemium_GuiDrawCircle :: proc "c" (
	handle: rawptr,
	cx, cy, radius: f32,
	r, g, b, a: u8,
	stroke_width: f32,
) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || radius <= 0 {return}
	kineffi.Kine_Skia_Surface_DrawCircle(
		canvas.surface,
		canvas.x + cx,
		canvas.y + cy,
		radius,
		r,
		g,
		b,
		a,
		max(stroke_width, 0),
	)
}

@(export)
Kinemium_GuiDrawLine :: proc "c" (
	handle: rawptr,
	x0, y0, x1, y1, stroke_width: f32,
	r, g, b, a: u8,
) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || stroke_width <= 0 {return}
	kineffi.Kine_Skia_Surface_DrawLine(
		canvas.surface,
		canvas.x + x0,
		canvas.y + y0,
		canvas.x + x1,
		canvas.y + y1,
		stroke_width,
		r,
		g,
		b,
		a,
	)
}

@(export)
Kinemium_GuiDrawArc :: proc "c" (
	handle: rawptr,
	x, y, width, height, start_angle, sweep_angle: f32,
	use_center: bool,
	r, g, b, a: u8,
	stroke_width: f32,
) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || width <= 0 || height <= 0 {return}
	kineffi.Kine_Skia_Surface_DrawArc(
		canvas.surface,
		canvas.x + x,
		canvas.y + y,
		width,
		height,
		start_angle,
		sweep_angle,
		1 if use_center else 0,
		r,
		g,
		b,
		a,
		max(stroke_width, 0),
	)
}

@(export)
Kinemium_GuiDrawPolygon :: proc "c" (
	handle: rawptr,
	points: [^]f32,
	point_count: u32,
	closed: bool,
	r, g, b, a: u8,
	stroke_width: f32,
) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || points == nil || point_count < 2 || point_count > GUI_MAX_POINTS {return}
	translated := make([]f32, int(point_count) * 2, context.temp_allocator)
	values := mem.slice_ptr(points, int(point_count) * 2)
	for i in 0 ..< int(point_count) {
		translated[i * 2] = canvas.x + values[i * 2]
		translated[i * 2 + 1] = canvas.y + values[i * 2 + 1]
	}
	kineffi.Kine_Skia_Surface_DrawPolygon(
		canvas.surface,
		raw_data(translated),
		i32(point_count),
		1 if closed else 0,
		r,
		g,
		b,
		a,
		max(stroke_width, 0),
	)
}

@(export)
Kinemium_GuiDrawText :: proc "c" (
	handle: rawptr,
	text_value: cstring,
	x, baseline_y, font_size: f32,
	r, g, b, a: u8,
) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || text_value == nil || font_size <= 0 {return}
	value := string(text_value)
	if len(value) == 0 || len(value) > 65536 {return}
	cstring_value := strings.clone_to_cstring(value, context.temp_allocator)
	kineffi.Kine_Skia_Surface_DrawText(
		canvas.surface,
		cstring_value,
		canvas.x + x,
		canvas.y + baseline_y,
		font_size,
		nil,
		r,
		g,
		b,
		a,
	)
}

@(export)
Kinemium_GuiDrawPixels :: proc "c" (
	handle: rawptr,
	pixels: rawptr,
	data_size: u64,
	pixel_width, pixel_height: i32,
	row_bytes: u32,
	x, y, width, height: f32,
	alpha: u8,
) -> bool {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil ||
	   pixels == nil ||
	   pixel_width <= 0 ||
	   pixel_height <= 0 ||
	   pixel_width > GUI_MAX_PIXEL_DIMENSION ||
	   pixel_height > GUI_MAX_PIXEL_DIMENSION ||
	   width <= 0 ||
	   height <= 0 {return false}
	minimum_row := u64(pixel_width) * 4
	required := u64(row_bytes) * u64(pixel_height)
	if u64(row_bytes) < minimum_row ||
	   required > data_size ||
	   data_size > GUI_MAX_PIXEL_BYTES {return false}
	kineffi.Kine_Skia_Surface_DrawPixels(
		canvas.surface,
		pixels,
		pixel_width,
		pixel_height,
		row_bytes,
		canvas.x + x,
		canvas.y + y,
		width,
		height,
		0,
		alpha,
	)
	return true
}

@(export)
Kinemium_GuiSave :: proc "c" (handle: rawptr) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || canvas.save_depth >= GUI_MAX_SAVE_DEPTH {return}
	kineffi.Kine_Skia_Surface_Save(canvas.surface)
	canvas.save_depth += 1
}

@(export)
Kinemium_GuiRestore :: proc "c" (handle: rawptr) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || canvas.save_depth <= 0 {return}
	kineffi.Kine_Skia_Surface_Restore(canvas.surface)
	canvas.save_depth -= 1
}

@(export)
Kinemium_GuiTranslate :: proc "c" (handle: rawptr, x, y: f32) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas != nil {kineffi.Kine_Skia_Surface_Translate(canvas.surface, x, y)}
}

@(export)
Kinemium_GuiRotate :: proc "c" (handle: rawptr, degrees: f32) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil {return}
	kineffi.Kine_Skia_Surface_Translate(canvas.surface, canvas.x, canvas.y)
	kineffi.Kine_Skia_Surface_Rotate(canvas.surface, degrees)
	kineffi.Kine_Skia_Surface_Translate(canvas.surface, -canvas.x, -canvas.y)
}

@(export)
Kinemium_GuiScale :: proc "c" (handle: rawptr, x, y: f32) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil {return}
	kineffi.Kine_Skia_Surface_Translate(canvas.surface, canvas.x, canvas.y)
	kineffi.Kine_Skia_Surface_Scale(canvas.surface, x, y)
	kineffi.Kine_Skia_Surface_Translate(canvas.surface, -canvas.x, -canvas.y)
}

@(export)
Kinemium_GuiClipRect :: proc "c" (handle: rawptr, x, y, width, height: f32) {
	context = odin_runtime.default_context()
	canvas := gui_canvas_validate(handle)
	if canvas == nil || width <= 0 || height <= 0 {return}
	kineffi.Kine_Skia_Surface_ClipRect(canvas.surface, canvas.x + x, canvas.y + y, width, height)
}
