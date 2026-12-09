package main

import native_api "../src/engine/native_api"
import target "../src/engine/target"
import shared_library "../src/shared_library"
import "core:fmt"

native_gui_render_calls: u32
native_gui_canvas_width, native_gui_canvas_height: f32
native_gui_pixels_ok: bool

native_gui_render :: proc "c" (
	ctx: ^native_api.Context,
	instance: u64,
	data: rawptr,
	canvas: rawptr,
) -> u32 {
	_ = ctx
	_ = instance
	_ = data
	width, height: f32
	if !native_api.Kinemium_GuiGetSize(canvas, &width, &height) {return 0}
	native_gui_render_calls += 1
	native_gui_canvas_width = width
	native_gui_canvas_height = height

	// Exercise all drawing entry points against a live engine-owned canvas.
	native_api.Kinemium_GuiDrawRect(canvas, 2, 2, 16, 16, 255, 0, 0, 255, 0)
	native_api.Kinemium_GuiDrawRoundRect(canvas, 22, 2, 16, 16, 4, 0, 255, 0, 255, 0)
	native_api.Kinemium_GuiDrawCircle(canvas, 50, 10, 7, 0, 0, 255, 255, 0)
	native_api.Kinemium_GuiDrawLine(canvas, 60, 2, 74, 16, 2, 255, 255, 0, 255)
	native_api.Kinemium_GuiDrawArc(canvas, 78, 2, 16, 16, 0, 180, false, 255, 0, 255, 255, 1)
	polygon := [6]f32{98, 2, 114, 2, 106, 18}
	native_api.Kinemium_GuiDrawPolygon(canvas, &polygon[0], 3, true, 0, 255, 255, 255, 0)
	native_api.Kinemium_GuiDrawText(canvas, "Native GUI", 4, 58, 12, 255, 255, 255, 255)

	pixels := [16]u8{255, 255, 255, 255, 255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255}
	native_gui_pixels_ok = native_api.Kinemium_GuiDrawPixels(
		canvas,
		rawptr(&pixels[0]),
		u64(size_of(pixels)),
		2,
		2,
		8,
		4,
		32,
		12,
		12,
		255,
	)

	native_api.Kinemium_GuiSave(canvas)
	native_api.Kinemium_GuiTranslate(canvas, 0, 0)
	native_api.Kinemium_GuiRotate(canvas, 0)
	native_api.Kinemium_GuiScale(canvas, 1, 1)
	native_api.Kinemium_GuiClipRect(canvas, 0, 0, width, height)
	native_api.Kinemium_GuiRestore(canvas)
	return native_api.GUI_RENDER_DYNAMIC
}

main :: proc() {
	native_gui_render_calls = 0
	native_gui_canvas_width = 0
	native_gui_canvas_height = 0
	native_gui_pixels_ok = false

	ctx := shared_library.Kinemium_CreateHeadlessRenderer(160, 120, i32(target.Mode.Singleplayer))
	assert(ctx != nil, "headless renderer creation failed")
	defer shared_library.Kinemium_Destroy(ctx)

	base_desc := native_api.Class_Description {
		size      = u32(size_of(native_api.Class_Description)),
		flags     = u32(native_api.Class_Flags.Creatable),
		name      = cstring("NativeGuiRenderBase"),
		base      = cstring("GuiObject"),
		on_render = native_gui_render,
	}
	assert(
		native_api.Kinemium_RegisterClass(ctx, &base_desc),
		"native GUI base registration failed",
	)

	// The concrete GUI class inherits through a second native class. This
	// exercises base construction, inherited property dispatch and destruction.
	desc := native_api.Class_Description {
		size  = u32(size_of(native_api.Class_Description)),
		flags = u32(native_api.Class_Flags.Creatable),
		name  = cstring("NativeGuiRenderProbe"),
		base  = cstring("NativeGuiRenderBase"),
	}
	assert(native_api.Kinemium_RegisterClass(ctx, &desc), "native GUI class registration failed")

	source := cstring(
		`
screen = Instance.new("ScreenGui")
probe = Instance.new("NativeGuiRenderProbe", screen)
probe.Position = UDim2.fromOffset(10, 12)
probe.Size = UDim2.fromOffset(120, 80)
probe.Visible = true
assert(probe.Position.X.Offset == 10 and probe.Position.Y.Offset == 12)
assert(probe.Size.X.Offset == 120 and probe.Size.Y.Offset == 80)
assert(probe:IsA("GuiObject"))
`,
	)
	assert(
		native_api.Kinemium_RunLuau(ctx, source),
		"native GUI creation or inherited properties failed",
	)

	handle: u64
	assert(native_api.Kinemium_GetGlobalInstance(ctx, cstring("probe"), &handle) && handle != 0)
	assert(native_api.Kinemium_GuiInvalidate(ctx, handle), "GUI invalidation failed")
	assert(shared_library.Kinemium_RenderFrame(ctx, 1.0 / 60.0), "headless frame render failed")

	assert(native_gui_render_calls > 0, "native on_render callback was never invoked")
	assert(
		native_gui_canvas_width == 120 && native_gui_canvas_height == 80,
		"native GUI canvas dimensions did not match inherited Size",
	)
	assert(native_gui_pixels_ok, "native GUI pixel drawing API rejected a valid RGBA image")

	// Query then copy the actual headless RGBA framebuffer through the public C API.
	required_bytes: u64
	row_bytes: u32
	assert(shared_library.Kinemium_CopyHeadlessPixels(ctx, nil, 0, &required_bytes, &row_bytes))
	assert(required_bytes > 0 && row_bytes >= 160 * 4)
	pixels := make([]u8, int(required_bytes))
	defer delete(pixels)
	assert(
		shared_library.Kinemium_CopyHeadlessPixels(
			ctx,
			rawptr(raw_data(pixels)),
			required_bytes,
			&required_bytes,
			&row_bytes,
		),
		"headless pixel copy failed",
	)

	// The red rectangle starts at the GUI's absolute position plus its local offset.
	pixel_offset := 17 * int(row_bytes) + 15 * 4
	assert(
		pixels[pixel_offset] > 240 &&
		pixels[pixel_offset + 1] < 16 &&
		pixels[pixel_offset + 2] < 16 &&
		pixels[pixel_offset + 3] == 255,
		"headless framebuffer did not contain the native GUI's red rectangle",
	)

	// A resize must replace the CPU surface and retain a working render path.
	assert(shared_library.Kinemium_ResizeRenderer(ctx, 200, 150), "headless resize failed")
	assert(
		shared_library.Kinemium_RenderFrame(ctx, 1.0 / 60.0),
		"resized headless frame render failed",
	)
	assert(shared_library.Kinemium_CopyHeadlessPixels(ctx, nil, 0, &required_bytes, &row_bytes))
	assert(row_bytes >= 200 * 4 && required_bytes >= u64(row_bytes) * 150)

	fmt.println("NATIVE_SDK_GUI_RENDER_SMOKE_PASSED")
}
