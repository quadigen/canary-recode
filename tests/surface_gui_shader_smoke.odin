package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

surface_gui_shader_render :: proc(gui: ^classes.SurfaceGui, ctx: ^classes.Class_Step_Context) {
	size := classes.SurfaceGui_Texture_Size {
		width  = 64,
		height = 64,
		scale  = 1,
	}
	assert(classes.SurfaceGui_Render_Surface(gui, ctx, size, 64, 64))
}

surface_gui_shader_pixel :: proc(surface: ^kineffi.KineSkiaSurface, x, y: i32) -> [4]u8 {
	pixel: [4]u8
	kineffi.Kine_Skia_Surface_GetPixel(surface, x, y, &pixel[0], &pixel[1], &pixel[2], &pixel[3])
	return pixel
}

run :: proc(script_vm: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(script_vm, source, "surface_gui_shader_smoke")
	if !ok {
		fmt.eprintln(err)
		panic("SurfaceGui UIShader script failed")
	}
}

main :: proc() {
	script_vm := vm.New()
	renderer_object: renderer.RendererObject
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, &renderer_object)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	canvas := kineffi.Kine_Skia_Surface_Create(64, 64)
	assert(canvas != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(canvas)
	renderer_object.SkiaSurface = canvas

	run(
		&script_vm,
		`
local part = Instance.new("Part", workspace)
part.Size = Vector3.new(2, 2, 0.2)

surface = Instance.new("SurfaceGui", part)
surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
surface.CanvasSize = Vector2.new(64, 64)

panel = Instance.new("Frame", surface)
panel.Position = UDim2.fromOffset(16, 16)
panel.Size = UDim2.fromOffset(32, 32)
panel.BackgroundColor3 = Color3.new(1, 0, 0)

shader = Instance.new("UIShader", surface)
shader.Source = [[
    uniform float2 size;
    half4 main(float2 p) {
        return half4(0.0, 0.0, 1.0, 1.0);
    }
]]
`,
	)

	descriptor := classes.Find_Class(&environment.classes, "SurfaceGui")
	assert(descriptor != nil && len(descriptor.instances) == 1)
	surface := cast(^classes.SurfaceGui)descriptor.instances[0]
	assert(surface != nil)

	classes.Update_GUI_Layout(&environment.classes, 64, 64)
	ctx := classes.Class_Step_Context {
		L               = script_vm.L,
		delta_time      = 1.0 / 60.0,
		renderer        = &renderer_object,
		viewport_width  = 64,
		viewport_height = 64,
	}
	surface_gui_shader_render(surface, &ctx)

	background := surface_gui_shader_pixel(surface.surface, 8, 8)
	assert(
		background[2] > 220 && background[0] < 35,
		fmt.tprintf("SurfaceGui UIShader background did not render blue: %v", background),
	)
	content := surface_gui_shader_pixel(surface.surface, 32, 32)
	assert(
		content[0] > 220 && content[1] < 35,
		fmt.tprintf(
			"SurfaceGui child content did not render over the shader background: %v",
			content,
		),
	)

	run(
		&script_vm,
		`
shader.Source = [[
    uniform shader content;
    half4 main(float2 p) {
        half4 c = content.eval(p);
        return half4(0.0, 1.0, 0.0, c.a);
    }
]]
`,
	)
	surface_gui_shader_render(surface, &ctx)
	filtered := surface_gui_shader_pixel(surface.surface, 32, 32)
	assert(
		filtered[1] > 220 && filtered[0] < 35,
		fmt.tprintf("SurfaceGui UIShader content input did not filter the child: %v", filtered),
	)

	run(
		&script_vm,
		`
shader.Source = [[
    uniform shader backdrop;
    uniform float4 tint;
    half4 main(float2 p) {
        half4 behind = backdrop.eval(p);
        return half4(tint.rgb * behind.r, 1.0);
    }
]]
shader:SetUniform("tint", {0.0, 1.0, 0.0, 1.0})
`,
	)
	surface_gui_shader_render(surface, &ctx)
	backdrop := surface_gui_shader_pixel(surface.surface, 32, 32)
	assert(
		backdrop[1] > 220 && backdrop[0] < 35,
		fmt.tprintf("SurfaceGui UIShader backdrop input did not sample the canvas: %v", backdrop),
	)

	surface.render_dirty = false
	run(&script_vm, `shader:SetUniform("tint", {0.0, 0.0, 1.0, 1.0})`)
	assert(surface.render_dirty, "changing a UIShader uniform did not dirty its SurfaceGui")
	surface_gui_shader_render(surface, &ctx)
	updated := surface_gui_shader_pixel(surface.surface, 32, 32)
	assert(
		updated[2] > 220 && updated[0] < 35,
		fmt.tprintf("SurfaceGui UIShader uniform update was not rendered: %v", updated),
	)

	fmt.println("SURFACE_GUI_SHADER_SMOKE_PASSED")
}
