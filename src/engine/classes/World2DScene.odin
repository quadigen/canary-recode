package classes

import kineffi "../bindings"
import guilib "../gui"
import "core:math"

World2D_Trait :: enum u16 {
	Known,
	World,
	Screen,
	Gui,
	Root,
	Trigger,
	Sprite,
	Rigid_Body,
	Constraint,
	Part,
	Character,
	Camera,
}
World2D_Traits :: bit_set[World2D_Trait;u16]

world2d_class_traits :: proc(object: ^Object) -> World2D_Traits {
	traits := World2D_Traits{.Known}
	if Is_A_Class(object, &World2D_Class) {traits += {.World}}
	if Is_A_Class(object, &ScreenGui_Class) ||
	   Is_A_Class(object, &SurfaceGui_Class) {traits += {.Screen}}
	if Is_A_Class(object, &GuiObject_Class) {traits += {.Gui}}
	if Is_A_Class(object, &WorldObject2D_Class) {traits += {.Root}}
	if Is_A_Class(object, &Trigger2D_Class) {traits += {.Trigger}}
	if Is_A_Class(object, &Sprite2D_Class) {traits += {.Sprite, .Root}}
	if Is_A_Class(object, &RigidBody2D_Class) {traits += {.Rigid_Body}}
	if Is_A_Class(object, &Constraint2D_Class) {traits += {.Constraint}}
	if Is_A_Class(object, &Part2D_Class) {traits += {.Part}}
	if Is_A_Class(object, &CharacterController2D_Class) {traits += {.Character}}
	if Is_A_Class(object, &Camera2D_Class) {traits += {.Camera}}
	return traits
}

World2D_Object_Traits :: #force_inline proc(object: ^Object) -> World2D_Traits {
	if object == nil || object.class == nil {return {}}
	if .Known not_in object.class.world2d {object.class.world2d = world2d_class_traits(object)}
	return object.class.world2d
}

cameras_2d: [dynamic]^Camera2D

Camera2D_Reachable :: proc(camera: ^Camera2D, first, second: ^Object) -> bool {
	for p := &camera.object; p != nil; p = p.parent {
		if p == first || p == second {return true}
		if p.destroyed {return false}
		traits := World2D_Object_Traits(p)
		if .Screen in traits || (.World in traits && !(cast(^World2D)p).enabled) {return false}
	}
	return false
}

World2D_View_Bounds :: proc(camera: ^Camera2D, ctx: ^Class_Step_Context) -> (rect: guilib.Rect, ok: bool) {
	width, height := f32(ctx.viewport_width), f32(ctx.viewport_height)
	if camera == nil {return {width = width, height = height}, true}
	if !(camera.zoom > 0) {return}
	radians := camera.view_rotation * (math.PI / 180)
	c, s := abs(math.cos(radians)), abs(math.sin(radians))
	rect.width = (width * c + height * s) / camera.zoom
	rect.height = (width * s + height * c) / camera.zoom
	rect.x = camera.view_center[0] - rect.width * 0.5
	rect.y = camera.view_center[1] - rect.height * 0.5
	return rect, true
}

world2d_outside_view :: proc(ctx: ^Class_Step_Context, x, y, width, height, rotation: f32) -> bool {
	margin := f32(2)
	if rotation != 0 {margin += math.sqrt(width * width + height * height) * 0.5}
	view := ctx.world2d_view
	return(
		x + width + margin < view.x ||
		x - margin > view.x + view.width ||
		y + height + margin < view.y ||
		y - margin > view.y + view.height \
	)
}

world2d_draw_leaf :: proc(child: ^Object, ctx: ^Class_Step_Context) -> bool {
	traits := World2D_Object_Traits(child)
	if traits & {.Sprite, .Part} == {} || child.class.gui_render != nil {return false}
	gui := cast(^GuiObject)child
	x, y, width, height := GuiObject_get_absolute_transform(child, ctx)
	sprite: ^Sprite2D
	if .Sprite in traits {
		sprite = cast(^Sprite2D)child
		if sprite.animated_source ||
		   sprite.editable_image != nil ||
		   sprite.aseprite_playback != nil {return false}
	}
	if ctx.world2d_cull && world2d_outside_view(ctx, x, y, width, height, f32(gui.rotation)) {
		gui.absolute_position = {x, y}
		gui.absolute_size = {width, height}
		return true
	}
	if sprite == nil || sprite.scale_type != .Stretch || gui.bg_transparency < 1 {return false}
	if len(ctx.world2d_lights) > 0 && sprite.maps != {} {return false}
	gui.absolute_position = {x, y}
	gui.absolute_size = {width, height}
	ImageLabel_Refresh_Icon_Pack(&sprite.label)
	if sprite.stored_image == nil {return true}
	source_x, source_y := f32(sprite.image_rect_offset.X), f32(sprite.image_rect_offset.Y)
	source_width, source_height := f32(sprite.image_rect_size.X), f32(sprite.image_rect_size.Y)
	if sprite.frame_grid.X > 1 || sprite.frame_grid.Y > 1 {
		source_x, source_y, source_width, source_height = sprite2d_frame_rect(sprite)
	}
	r, g, b := guilib.colorToU8(sprite.image_color3)
	alpha := guilib.alphaToU8(sprite.image_transparency)
	surface := ctx.renderer.SkiaSurface
	when ODIN_OS == .JS {
		rotated := GuiObject_push_rotation(gui, ctx)
		defer if rotated {GuiObject_pop_rotation(ctx)}
		kineffi.Kine_Skia_Surface_DrawImageScaledEx(
			surface,
			sprite.stored_image,
			source_x,
			source_y,
			source_width,
			source_height,
			x,
			y,
			width,
			height,
			0,
			0,
			i32(sprite.scale_type),
			i32(sprite.resample_mode),
			r,
			g,
			b,
			255 if r != 255 || g != 255 || b != 255 else 0,
			alpha,
			3,
			1,
			0,
			0,
		)
	} else {
		kineffi.Kine_Skia_Surface_DrawSprite(
			surface,
			sprite.stored_image,
			source_x,
			source_y,
			source_width,
			source_height,
			x,
			y,
			width,
			height,
			f32(gui.rotation),
			i32(sprite.resample_mode),
			r,
			g,
			b,
			alpha,
		)
	}
	return true
}
