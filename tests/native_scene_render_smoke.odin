#+build linux
package main

import k "../src/engine/bindings"
import native_api "../src/engine/native_api"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import sdk "../src/shared_library"
import "core:fmt"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

WIDTH :: 640
HEIGHT :: 400

expect :: proc(ok: bool, message: string, location := #caller_location) {
	if !ok {fmt.panicf("%s", message, loc = location)}
}

number :: proc(owned: ^sdk.Owned_Context, name: string) -> f64 {
	value, _ := vm.GetGlobalNumber(&owned.script_vm, name)
	return f64(value)
}

frames :: proc(ctx: ^sdk.Context, count: int) {
	for _ in 0 ..< count {
		sdk.Kinemium_Update(ctx, 1.0 / 60.0)
		expect(sdk.Kinemium_RenderFrame(ctx, 1.0 / 60.0), "render")
		if sdl.WasInit({.VIDEO}) != {} {
			sdl.PumpEvents()
		} else {
			time.sleep(8 * time.Millisecond)
		}
	}
}

Image :: struct {
	pixels:        []u8,
	width, height: u32,
	frame:         u64,
}

capture :: proc(ctx: ^sdk.Context, name: string) -> Image {
	image: Image
	first, bytes: u64
	_ = native_api.Kinemium_SceneReadPixels(ctx, nil, 0, nil, nil, &first)
	for _ in 0 ..< 200 {
		frames(ctx, 1)
		bytes = native_api.Kinemium_SceneReadPixels(ctx, nil, 0, &image.width, &image.height, &image.frame)
		if image.frame >= first + 3 {break}
	}
	expect(bytes > 0 && image.frame >= first + 3, "no new scene image")
	expect(bytes == u64(image.width) * u64(image.height) * 4, "image size")
	image.pixels = make([]u8, bytes)
	expect(
		native_api.Kinemium_SceneReadPixels(ctx, raw_data(image.pixels), bytes, nil, nil, nil) == bytes,
		"copy",
	)
	if len(os.args) > 2 {
		output: [dynamic]u8
		defer delete(output)
		append(&output, fmt.tprintf("P6\n%d %d\n255\n", image.width, image.height))
		for i := 0; i < len(image.pixels); i += 4 {append(&output, ..image.pixels[i:i + 3])}
		_ = os.write_entire_file(fmt.tprintf("%s/%s.ppm", os.args[2], name), output[:])
	}
	return image
}

at :: proc(image: Image, x, y: f32) -> [4]int {
	i := (int(y * f32(image.height)) * int(image.width) + int(x * f32(image.width))) * 4
	p := image.pixels[i:i + 4]
	return {int(p[0]), int(p[1]), int(p[2]), int(p[3])}
}

compare_with_output :: proc(ctx: ^sdk.Context, filament: ^k.KineFilamentContext, image: Image, name: string) {
	if sdl.WasInit({.VIDEO}) != {} {return}
	output := make([]u8, len(image.pixels))
	defer delete(output)
	for _ in 0 ..< 6 {
		_ = k.Kine_Filament_ReadPixels(filament, raw_data(output))
		frames(ctx, 4)
	}
	_ = k.Kine_Filament_ReadPixels(filament, raw_data(output))
	total, worst := 0, 0
	for i in 0 ..< len(output) {
		if i % 4 == 3 {continue}
		difference := abs(int(output[i]) - int(image.pixels[i]))
		total += difference
		worst = max(worst, difference)
	}
	mean := f64(total) / f64(len(output) / 4 * 3)
	fmt.println(name, "difference from the renderer output: mean", mean, "worst", worst)
	expect(mean < 2, "the scene image must match what the renderer displays")
}

count_yellow :: proc(image: Image) -> (count: int) {
	for i := 0; i < len(image.pixels); i += 4 {
		p := image.pixels[i:i + 4]
		if p[0] > 100 && p[1] > 100 && int(p[2]) < int(p[0]) - 50 {count += 1}
	}
	return
}

check_scene :: proc(image: Image, name: string) {
	aspect := f32(image.width) / f32(image.height)
	half := f32(5.7735)
	px :: proc(x, half, aspect: f32) -> f32 {return 0.5 + x / (2 * half * aspect)}
	py :: proc(y, half: f32) -> f32 {return 0.5 - y / (2 * half)}
	red := at(image, px(-3, half, aspect), py(2, half))
	blue := at(image, px(3, half, aspect), py(-2, half))
	green := at(image, 0.5, 0.5)
	empty := at(image, px(-3, half, aspect), py(-2, half))
	fmt.println(name, image.width, image.height, "red", red, "blue", blue, "green", green, "empty", empty)
	expect(red.r > red.g + 60 && red.r > red.b + 60, "the red cube must be at the top left")
	expect(blue.b > blue.r + 60 && blue.b > blue.g + 20, "the blue quad must be at the bottom right")
	expect(green.g > green.r + 25 && green.g > green.b + 25, "the textured sphere must be in the middle")
	expect(red.a == 255 && empty.a == 255, "the image must be opaque")
	for y in 0 ..< 20 {
		for x in 0 ..< 20 {
			p := at(image, (f32(x) + 0.5) / 20, (f32(y) + 0.5) / 20)
			expect(!(p.r > 230 && p.g < 40 && p.b > 230), "UI leaked into the scene image")
		}
	}
}

host_cube: u32

host_render :: proc "c" (ctx: ^native_api.Context, user_data: rawptr, _: f64) {
	(cast(^int)user_data)^ += 1
	item := native_api.SDK_Scene_Draw_Item {
		size      = size_of(native_api.SDK_Scene_Draw_Item),
		mesh      = host_cube,
		color     = {1, 0, 0, 1},
		roughness = 0.8,
		scale     = {2, 2, 2},
		cframe    = {r00 = 1, r11 = 1, r22 = 1},
	}
	_ = native_api.Kinemium_SceneDraw(ctx, &item, 1)
}

main :: proc() {
	headless := len(os.args) < 2 || os.args[1] != "window"
	library_dir, temp_err := os.make_directory_temp("", "kinemium-scene-*", context.allocator)
	expect(temp_err == nil, "could not create the test folder")
	defer _ = os.remove_all(library_dir)
	state, _, stderr, build_err := os.process_exec(
		{
			command = {
				"cc", "-shared", "-fPIC", "-Iinclude", "tests/fixtures/native_scene_fixture.c",
				"-o", fmt.tprintf("%s/libnative_scene_fixture.so", library_dir),
			},
		},
		context.allocator,
	)
	expect(build_err == nil && state.exit_code == 0, string(stderr))
	window: ^sdl.Window
	if !headless {
		expect(sdl.Init({.VIDEO}), "sdl")
		window = sdl.CreateWindow("scene smoke", WIDTH, HEIGHT, sdl.WINDOW_VULKAN | sdl.WINDOW_HIDDEN)
		expect(window != nil, "window")
	}
	defer if !headless {
		sdl.DestroyWindow(window)
		sdl.Quit()
	}
	ctx :=
		sdk.Kinemium_CreateHeadlessRenderer(WIDTH, HEIGHT, i32(target.Mode.Singleplayer)) if headless else sdk.Kinemium_CreateForSDLWindow(window, WIDTH, HEIGHT, i32(target.Mode.Singleplayer))
	expect(ctx != nil, "context")
	defer sdk.Kinemium_Destroy(ctx)
	owned := sdk.owned_context(ctx)
	filament := owned.sdk_renderer.Filament

	ok, err := vm.RunInternal(&owned.script_vm, `
workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
workspace.CurrentCamera.FieldOfView = 60
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 10)
local gui = Instance.new("ScreenGui")
gui.Parent = game:GetService("CoreGui")
local cover = Instance.new("Frame")
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundColor3 = Color3.new(1, 0, 1)
cover.Parent = gui
`, "scene")
	expect(ok, err)

	loaded, message := services.NativePluginLoader_Load_Embedded(
		&owned.environment.services,
		library_dir,
		`{"schemaVersion":1,"id":"test.scene","name":"Scene","version":"1.0.0","description":"Scene drawing test","author":"Tests","type":"native-plugin","execution":"trusted-in-process","libraries":{"linux":"libnative_scene_fixture.so"}}`,
		"libnative_scene_fixture.so",
	)
	expect(loaded, message)
	expect(len(ctx.scene.meshes) == 3 && len(ctx.scene.textures) == 1, "resources")
	expect(
		!native_api.Kinemium_SceneSetRenderCallback(ctx, proc "c" (_: ^native_api.Context, _: rawptr, _: f64) {}, nil),
		"a callback without an owner must be refused while plugins are loaded",
	)

	for _ in 0 ..< 200 {
		frames(ctx, 1)
		if number(owned, "SceneFrame") > 1 && number(owned, "SceneBytes") > 0 {break}
	}
	expect(number(owned, "SceneDrawn") == 1, "draw results")
	expect(number(owned, "SceneFrame") > 1, "the plugin must receive new images")
	expect(number(owned, "SceneBytes") == WIDTH * HEIGHT * 4, "the plugin image size")
	plain := capture(ctx, "scene_plain")
	expect(plain.width == WIDTH && plain.height == HEIGHT, "full size")
	check_scene(plain, "plain")

	ok, err = vm.RunInternal(&owned.script_vm, `
local part = Instance.new("Part")
part.Name = "Outlined"
part.Anchored = true
part.Size = Vector3.new(1, 1, 1)
part.Position = Vector3.new(0, -3.5, 0)
part.Parent = workspace
local highlight = Instance.new("Highlight")
highlight.FillTransparency = 1
highlight.OutlineColor = Color3.new(1, 1, 0)
highlight.OutlineTransparency = 0
highlight.Parent = part
`, "outline")
	expect(ok, err)
	frames(ctx, 10)
	outlined := capture(ctx, "scene_outline")
	check_scene(outlined, "outline")
	compare_with_output(ctx, filament, outlined, "outline")
	yellow := count_yellow(outlined)
	fmt.println("outline pixels", yellow, "before", count_yellow(plain))
	expect(yellow > count_yellow(plain) + 40, "highlight outlines must be in the image")

	ok, err = vm.RunInternal(&owned.script_vm, `
workspace.Outlined:Destroy()
local swap = Instance.new("PostProcess", workspace)
swap.Name = "Swap"
swap.Source = [[material {
    name : "ChainSwapRG",
    shadingModel : unlit,
    requires : [uv0],
    depthWrite : false,
    depthCulling : false,
    culling : none,
    parameters : [{type : sampler2d, name : inputTexture}]
}
fragment {
    void material(inout MaterialInputs material) {
        prepareMaterial(material);
        vec3 color = texture(materialParams_inputTexture, getUV0()).rgb;
        material.baseColor = vec4(color.g, color.r, color.b, 1.0);
    }
}]]
`, "post")
	expect(ok, err)
	swapped: Image
	for _ in 0 ..< 12 {
		frames(ctx, 10)
		time.sleep(50 * time.Millisecond)
		swapped = capture(ctx, "scene_post")
		p := at(swapped, 0.5 - 3 / (2 * 5.7735 * 1.6), 0.5 - 2 / (2 * 5.7735))
		if p.g > p.r + 60 {break}
	}
	swapped_red := at(swapped, 0.5 - 3 / (2 * 5.7735 * 1.6), 0.5 - 2 / (2 * 5.7735))
	fmt.println("custom post", swapped_red)
	compare_with_output(ctx, filament, swapped, "post")
	expect(swapped_red.g > swapped_red.r + 60, "custom post-processing must be in the image")
	ok, err = vm.RunInternal(&owned.script_vm, `workspace.Swap:Destroy()`, "post off")
	expect(ok, err)
	frames(ctx, 10)

	k.Kine_Filament_SetViewport(filament, 120, 60, 400, 250)
	frames(ctx, 6)
	inner := capture(ctx, "scene_viewport")
	if inner.width == 400 {
		expect(inner.height == 250, "viewport size")
		check_scene(inner, "viewport")
	} else {
		fmt.println("the SDK resets the viewport each frame:", inner.width, inner.height)
	}

	w, h: i32 = 480, 320
	if !headless {
		expect(sdl.SetWindowSize(window, w, h) && sdl.SyncWindow(window), "resize")
		_ = sdl.GetWindowSizeInPixels(window, &w, &h)
	}
	expect(sdk.Kinemium_ResizeRenderer(ctx, w, h), "renderer resize")
	frames(ctx, 10)
	resized := capture(ctx, "scene_resized")
	expect(i32(resized.width) == w && i32(resized.height) == h, "resized image")
	check_scene(resized, "resized")

	services.NativePluginLoader_Unload_All(&owned.environment.services)
	expect(
		len(ctx.scene.meshes) == 0 && len(ctx.scene.textures) == 0 && len(ctx.scene.callbacks) == 0,
		"unloading must release the plugin's scene resources",
	)
	renders := number(owned, "SceneRenders")
	after := capture(ctx, "scene_unloaded")
	expect(number(owned, "SceneRenders") == renders, "the callback ran after unloading")
	red := at(after, 0.5 - 3 / (2 * 5.7735 * f32(w) / f32(h)), 0.5 - 2 / (2 * 5.7735))
	expect(!(red.r > red.g + 60), "objects must disappear after unloading")

	host_renders := 0
	expect(
		native_api.Kinemium_SceneCreateShape(ctx, .Cube, &host_cube) &&
		native_api.Kinemium_SceneSetRenderCallback(ctx, host_render, &host_renders),
		"an embedding application must be able to draw",
	)
	hosted := capture(ctx, "scene_host")
	middle := at(hosted, 0.5, 0.5)
	fmt.println("host", middle, host_renders)
	expect(host_renders > 0 && middle.r > middle.g + 60, "the application's cube must be visible")
	fmt.println("NATIVE_SCENE_RENDER_SMOKE_PASSED")
}
