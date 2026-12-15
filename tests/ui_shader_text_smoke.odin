package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

run_script :: proc(script_vm: ^vm.VM, source: string, label: string) {
	ok, err := vm.Run(script_vm, source, label)
	if !ok {
		fmt.eprintln(err)
		panic("script failed")
	}
}

count_pixels :: proc(surface: ^kineffi.KineSkiaSurface, x0, y0, x1, y1: i32, pred: string) -> int {
	count := 0
	for y in y0 ..< y1 {
		for x in x0 ..< x1 {
			r, g, b, a: u8
			kineffi.Kine_Skia_Surface_GetPixel(surface, x, y, &r, &g, &b, &a)
			matched := false
			switch pred {
			case "red":
				matched = r > 150 && g < 120 && b < 120 && a > 120
			case "green":
				matched = g > 150 && r < 120 && b < 120 && a > 120
			case "blue":
				matched = b > 150 && r < 120 && g < 120 && a > 120
			case "any":
				matched = a > 120 && (r > 80 || g > 80 || b > 80)
			case "dark":
				matched = a > 120 && r < 60 && g < 60 && b < 60
			}
			if matched {count += 1}
		}
	}
	return count
}

paint :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM, surface: ^kineffi.KineSkiaSurface) {
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	engine_runtime.Environment_Render_2D(environment, script_vm, surface, 320, 240, 1.0 / 60.0)
	engine_runtime.Environment_Render_Overlay(environment, script_vm, surface, 320, 240, 1.0 / 60.0)
	kineffi.Kine_Skia_Surface_Flush(surface)
}

expect_count :: proc(
	tag: string,
	surface: ^kineffi.KineSkiaSurface,
	x0, y0, x1, y1: i32,
	pred: string,
	at_least: int,
	at_most: int,
) {
	count := count_pixels(surface, x0, y0, x1, y1, pred)
	assert(
		count >= at_least && count <= at_most,
		fmt.tprintf("%s: %s pixels %d outside [%d, %d]", tag, pred, count, at_least, at_most),
	)
}

main :: proc() {
	script_vm := vm.New()
	renderer_object: renderer.RendererObject
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, &renderer_object)
	defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&environment)}

	surface := kineffi.Kine_Skia_Surface_Create(320, 240)
	assert(surface != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	renderer_object.Cache2D = true

	run_script(
		&script_vm,
		`
local screen = Instance.new("ScreenGui", game.StarterGui)
screen.Size = Vector2.new(320, 240)

labelA = Instance.new("TextLabel", screen)
labelA.Position = UDim2.fromOffset(10, 10)
labelA.Size = UDim2.fromOffset(180, 40)
labelA.BackgroundColor3 = Color3.new(0, 0, 0)
labelA.Text = "Hello"
labelA.TextSize = 28
labelA.TextColor3 = Color3.new(1, 0, 0)

frameB = Instance.new("Frame", screen)
frameB.Position = UDim2.fromOffset(10, 60)
frameB.Size = UDim2.fromOffset(180, 40)
frameB.BackgroundColor3 = Color3.new(0, 0, 0)
labelB = Instance.new("TextLabel", frameB)
labelB.Size = UDim2.fromOffset(180, 40)
labelB.BackgroundTransparency = 1
labelB.Text = "World"
labelB.TextSize = 28
labelB.TextColor3 = Color3.new(1, 0, 0)

buttonC = Instance.new("TextButton", screen)
buttonC.Position = UDim2.fromOffset(10, 110)
buttonC.Size = UDim2.fromOffset(180, 40)
buttonC.BackgroundColor3 = Color3.new(0, 0, 0)
buttonC.AutoButtonColor = false
buttonC.Text = "Press"
buttonC.TextSize = 28
buttonC.TextColor3 = Color3.new(1, 0, 0)

boxD = Instance.new("TextBox", screen)
boxD.Position = UDim2.fromOffset(10, 160)
boxD.Size = UDim2.fromOffset(180, 40)
boxD.BackgroundColor3 = Color3.new(0, 0, 0)
boxD.Text = "Typed"
boxD.TextSize = 28
boxD.TextColor3 = Color3.new(1, 0, 0)

frameF = Instance.new("Frame", screen)
frameF.Position = UDim2.fromOffset(10, 204)
frameF.Size = UDim2.fromOffset(60, 30)
frameF.BackgroundColor3 = Color3.new(0, 0, 0)
labelF = Instance.new("TextLabel", frameF)
labelF.Position = UDim2.fromOffset(50, 0)
labelF.Size = UDim2.fromOffset(180, 30)
labelF.BackgroundTransparency = 1
labelF.Text = "Overflow"
labelF.TextSize = 24
labelF.TextColor3 = Color3.new(1, 0, 0)

shaderA = Instance.new("UIShader", labelA)
shaderB = Instance.new("UIShader", frameB)
shaderC = Instance.new("UIShader", buttonC)
shaderD = Instance.new("UIShader", boxD)
shaderF = Instance.new("UIShader", frameF)
`,
		"ui_shader_text_setup",
	)

	recolor := `
    uniform shader content;
    half4 main(float2 p) {
        half4 c = content.eval(p);
        return half4(0.0, c.r, 0.0, c.a);
    }
`

	paint(&environment, &script_vm, surface)
	expect_count("baseline A", surface, 10, 10, 190, 50, "red", 100, 100000)
	expect_count("baseline B", surface, 10, 60, 190, 100, "red", 100, 100000)
	expect_count("baseline C", surface, 10, 110, 190, 150, "red", 100, 100000)
	expect_count("baseline D", surface, 10, 160, 190, 200, "red", 100, 100000)
	baseline_a_red := count_pixels(surface, 10, 10, 190, 50, "red")

	run_script(&script_vm, fmt.tprintf("shaderA.Source = [[%s]]", recolor), "ui_shader_text_label")
	for _ in 0 ..< 2 {
		paint(&environment, &script_vm, surface)
		expect_count("shader on TextLabel", surface, 10, 10, 190, 50, "green", 100, 100000)
		expect_count("shader on TextLabel red gone", surface, 10, 10, 190, 50, "red", 0, 10)
	}

	run_script(&script_vm, fmt.tprintf("shaderA.Source = \"\"\nshaderB.Source = [[%s]]", recolor), "ui_shader_text_frame_child")
	paint(&environment, &script_vm, surface)
	expect_count("shader on Frame over child text", surface, 10, 60, 190, 100, "green", 100, 100000)
	expect_count("label A restored", surface, 10, 10, 190, 50, "red", 100, 100000)

	run_script(&script_vm, fmt.tprintf("shaderB.Source = \"\"\nshaderC.Source = [[%s]]", recolor), "ui_shader_text_button")
	paint(&environment, &script_vm, surface)
	expect_count("shader on TextButton", surface, 10, 110, 190, 150, "green", 100, 100000)

	run_script(&script_vm, fmt.tprintf("shaderC.Source = \"\"\nshaderD.Source = [[%s]]", recolor), "ui_shader_text_box")
	paint(&environment, &script_vm, surface)
	expect_count("shader on TextBox", surface, 10, 160, 190, 200, "green", 100, 100000)

	run_script(
		&script_vm,
		`
shaderD.Source = ""
shaderA.Source = [[
    uniform shader content;
    half4 main(float2 p) {
        half4 sum = half4(0.0);
        for (int i = -2; i <= 2; i++) {
            sum += content.eval(p + float2(float(i) * 4.0, 0.0));
        }
        return sum * 0.2;
    }
]]
shaderA.SampleRadius = 8
`,
		"ui_shader_text_blur",
	)
	paint(&environment, &script_vm, surface)
	blurred_a_red := count_pixels(surface, 10, 10, 190, 50, "red")
	assert(
		blurred_a_red > 0 && blurred_a_red < baseline_a_red * 3 / 5,
		fmt.tprintf("blur did not soften text: red=%d baseline=%d", blurred_a_red, baseline_a_red),
	)

	run_script(
		&script_vm,
		`
shaderA.Source = [[
    uniform shader content;
    uniform float2 size;
    half4 main(float2 p) {
        half4 c = content.eval(p);
        float edge = min(min(p.x, p.y), min(size.x - p.x, size.y - p.y));
        if (edge < 3.0) { return half4(0.0, 0.0, 1.0, 1.0); }
        return c;
    }
]]
shaderA.SampleRadius = 6
`,
		"ui_shader_text_border",
	)
	paint(&environment, &script_vm, surface)
	expect_count("border inside rect", surface, 10, 10, 190, 50, "blue", 500, 100000)
	expect_count("border spill left of rect", surface, 4, 10, 10, 50, "blue", 100, 1000)
	expect_count("border spill above rect", surface, 10, 4, 190, 10, "blue", 100, 2000)

	run_script(
		&script_vm,
		`
labelA.TextXAlignment = Enum.TextXAlignment.Left
labelA.TextYAlignment = Enum.TextYAlignment.Top
labelA.TextPadding = 0
labelA.BackgroundTransparency = 1
shaderA.Source = [[
    uniform shader content;
    half4 main(float2 p) {
        half4 c = content.eval(p);
        float halo = 0.0;
        halo = max(halo, content.eval(p + float2(16.0, 0.0)).a);
        halo = max(halo, content.eval(p - float2(16.0, 0.0)).a);
        halo = max(halo, content.eval(p + float2(0.0, 16.0)).a);
        halo = max(halo, content.eval(p - float2(0.0, 16.0)).a);
        if (c.a < 0.05 && halo > 0.05 && c.r < 0.05) { return half4(0.0, 0.0, 1.0, 1.0); }
        return c;
    }
]]
shaderA.SampleRadius = 16
`,
		"ui_shader_text_glow",
	)
	paint(&environment, &script_vm, surface)
	expect_count("glow inside rect", surface, 10, 10, 190, 50, "blue", 100, 100000)
	expect_count("glow spill above rect", surface, 10, 0, 110, 10, "blue", 10, 100000)

	run_script(
		&script_vm,
		`
shaderA.Source = [[
    uniform shader content;
    uniform float2 size;
    half4 main(float2 p) {
        half4 c = content.eval(p);
        float edge = min(min(p.x, p.y), min(size.x - p.x, size.y - p.y));
        if (edge < 3.0) { return half4(0.0, 0.0, 1.0, 1.0); }
        return c;
    }
]]
shaderA.SampleRadius = 6
shaderA.ResolutionScale = 2
`,
		"ui_shader_text_supersampled_border",
	)
	paint(&environment, &script_vm, surface)
	expect_count("supersampled border spill", surface, 4, 10, 10, 50, "blue", 100, 1000)
	run_script(&script_vm, `shaderA.ResolutionScale = 1`, "ui_shader_text_supersample_reset")

	run_script(
		&script_vm,
		`
shaderA.Source = ""
shaderF.Source = [[
    uniform shader content;
    half4 main(float2 p) {
        half4 c = content.eval(p);
        return half4(0.0, c.r, 0.0, c.a);
    }
]]
shaderF.FullContentSampling = true
`,
		"ui_shader_text_overflow",
	)
	paint(&environment, &script_vm, surface)
	expect_count("overflow text outside frame", surface, 90, 204, 240, 234, "green", 150, 100000)
	expect_count("overflow frame background kept", surface, 10, 204, 70, 234, "dark", 500, 100000)

	run_script(
		&script_vm,
		`
local part = Instance.new("Part", workspace)
part.Size = Vector3.new(2, 2, 0.2)
surf = Instance.new("SurfaceGui", part)
surf.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
surf.CanvasSize = Vector2.new(160, 80)
sframe = Instance.new("Frame", surf)
sframe.Position = UDim2.fromOffset(8, 8)
sframe.Size = UDim2.fromOffset(144, 64)
sframe.BackgroundColor3 = Color3.new(0, 0, 0)
slabel = Instance.new("TextLabel", sframe)
slabel.Size = UDim2.fromOffset(144, 64)
slabel.BackgroundTransparency = 1
slabel.Text = "Surf"
slabel.TextSize = 28
slabel.TextColor3 = Color3.new(1, 0, 0)
sshader = Instance.new("UIShader", sframe)
sshader.Source = [[
    uniform shader content;
    half4 main(float2 p) {
        half4 c = content.eval(p);
        return half4(0.0, c.r, 0.0, c.a);
    }
]]
`,
		"ui_shader_surface_text_setup",
	)
	descriptor := classes.Find_Class(&environment.classes, "SurfaceGui")
	assert(descriptor != nil && len(descriptor.instances) == 1)
	sgui := cast(^classes.SurfaceGui)descriptor.instances[0]
	size := classes.SurfaceGui_Texture_Size{width = 160, height = 80, scale = 1}
	ctx := classes.Class_Step_Context {
		L               = script_vm.L,
		delta_time      = 1.0 / 60.0,
		renderer        = &renderer_object,
		viewport_width  = 160,
		viewport_height = 80,
	}
	assert(classes.SurfaceGui_Render_Surface(sgui, &ctx, size, 160, 80))
	expect_count("surface frame shader over text", sgui.surface, 8, 8, 152, 72, "green", 100, 100000)

	run_script(
		&script_vm,
		`
sshader.Source = ""
slabelShader = Instance.new("UIShader", slabel)
slabelShader.Source = [[
    uniform shader content;
    half4 main(float2 p) {
        half4 c = content.eval(p);
        return half4(0.0, 0.0, c.r, c.a);
    }
]]
`,
		"ui_shader_surface_label",
	)
	assert(classes.SurfaceGui_Render_Surface(sgui, &ctx, size, 160, 80))
	expect_count("surface label shader over text", sgui.surface, 8, 8, 152, 72, "blue", 100, 100000)

	fmt.println("UI_SHADER_TEXT_SMOKE_PASSED")
}
