package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import platform "../src/engine/platform"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

v: vm.VM
e: runtime.Environment
s: ^renderer.Skia_Surface

run :: proc(name, script: string) {
	ok, err := vm.Run(&v, script, name)
	if !ok {fmt.eprintln(name, err); panic("PostProcess2D smoke failed")}
}

draw :: proc(dt: f32 = 0) {
	kineffi.Kine_Skia_Surface_Clear(s, 0, 0, 0, 255)
	runtime.Environment_Render_2D(&e, &v, s, 320, 240, dt)
	kineffi.Kine_Skia_Surface_Flush(s)
}

pixel :: proc(x, y: i32) -> [3]int {
	p: [4]u8
	kineffi.Kine_Skia_Surface_GetPixel(s, x, y, &p[0], &p[1], &p[2], &p[3])
	return {int(p[0]), int(p[1]), int(p[2])}
}

expect :: proc(x, y: i32, wanted: [3]int, message: string, location := #caller_location) {
	got := pixel(x, y)
	for i in 0 ..< 3 {
		if abs(got[i] - wanted[i]) > 3 {
			fmt.eprintln(location, message, "got", got, "wanted", wanted)
			run("errors", `for _, item in workspace:GetDescendants() do if item:IsA("PostProcess2D") then print(item.Name, item.Compiled, item.LastError) end end`)
			panic(message)
		}
	}
}

main :: proc() {
	v = vm.New()
	r: renderer.RendererObject
	runtime.Environment_Init(&e, &v, &r)
	s = kineffi.Kine_Skia_Surface_Create(320, 240)
	assert(s != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(s)

	run("scene", `
workspace.Dimension = Enum.Dimension.D2
world = Instance.new("World2D", workspace)
part = Instance.new("Part2D", world)
part.Anchored = true
part.Position = UDim2.fromOffset(40, 40)
part.Size = UDim2.fromOffset(80, 80)
part.BackgroundColor3 = Color3.new(1, 0, 0)
part.BackgroundTransparency = 0
function effect(source, priority, parent)
	local item = Instance.new("PostProcess2D")
	item.Source = source
	item.Priority = priority or 0
	item.Parent = parent or workspace
	return item
end
`)
	draw()
	center := pixel(80, 80)
	fmt.println("part", center, "background", pixel(200, 200))
	assert(center[0] > 200 && center[1] < 30, "the scene is not red")

	run("swap", `
swap = effect([[
uniform shader inputTexture;
half4 main(float2 p) { half4 c = inputTexture.eval(p); return half4(c.g, c.b, c.r, c.a); }
]])
assert(swap.Enabled and swap.Priority == 0 and swap.ClassName == "PostProcess2D")
`)
	draw()
	expect(80, 80, {center[1], center[2], center[0]}, "the shader was not applied")
	expect(200, 200, {0, 0, 0}, "the empty background changed")
	run("status", `local set = swap.SetUniform
assert(type(set) == "function" and swap.Compiled and swap.LastError == "", swap.LastError)`)

	run("chain", `
bright = effect([[
uniform shader inputTexture; uniform shader sceneTexture; uniform shader pass0Texture; uniform float amount;
half4 main(float2 p) {
	return half4(sceneTexture.eval(p).r * half(amount), pass0Texture.eval(p).b, inputTexture.eval(p).b, 1);
}
]], 5)
bright:SetUniform("amount", 0.5)
`)
	draw()
	expect(80, 80, {center[0] / 2, center[0], center[0]}, "passes are not chained")
	expect(200, 200, {0, 0, 0}, "the chain changed the background")
	run("order", `bright.Priority = -1`)
	draw()
	run("order error", `assert(string.find(bright.LastError, "pass0Texture"), bright.LastError)`)
	run("order back", `bright.Priority = 5`)
	draw()
	run("order fixed", `assert(bright.LastError == "", bright.LastError) bright:Destroy() swap.Enabled = false`)
	draw()
	expect(80, 80, center, "a disabled effect was drawn")

	run("coordinates", `
places = effect([[
uniform float2 resolution; uniform float2 texelSize; uniform float time; uniform float deltaTime;
half4 main(float2 p) {
	if (resolution != float2(320, 240) || abs(texelSize.x * 320 - 1) > 0.001) return half4(1, 0, 1, 1);
	return half4(half2(p / resolution), half(time > 0.2 && deltaTime > 0.05 ? 1 : 0), 1);
}
]])`)
	draw(0.1)
	draw(0.15)
	expect(160, 60, {128, 64, 255}, "wrong coordinates or time")
	expect(319, 239, {255, 255, 255}, "the shader doesn't cover the view")

	run("texture", `
places:Destroy()
local image = game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(2, 1) })
local pixels = buffer.create(8)
buffer.writeu32(pixels, 0, 0xFF0000FF)
buffer.writeu32(pixels, 4, 0xFFFF0000)
image:WritePixelsBuffer(Vector2.zero, Vector2.new(2, 1), pixels)
textured = effect([[
uniform shader stripes; uniform float4 tint; uniform float2 shift; uniform float3 color;
half4 main(float2 p) { return stripes.eval(float2(floor(p.x) + 0.5 + shift.x, 0.5)) * half4(tint) * half4(half3(color), 1); }
]])
picture = image
`)
	draw()
	run("missing texture", `assert(string.find(textured.LastError, "stripes"), textured.LastError)
textured:SetTexture("stripes", picture)
picture:Destroy()
textured:SetUniform("tint", { 1, 1, 1, 1 })
textured:SetUniform("shift", Vector2.new(0, 0))
textured:SetUniform("color", Color3.new(1, 1, 1))`)
	draw()
	expect(10, 100, {255, 0, 0}, "the texture is wrong")
	expect(11, 100, {0, 0, 255}, "the texture doesn't repeat")
	run("copy", `assert(textured.LastError == "", textured.LastError)
local copy = textured:Clone() textured:Destroy() textured = copy
copy:SetUniform("shift", Vector2.new(1, 0)) copy.Parent = workspace
assert(copy:GetUniform("tint")[4] == 1 and copy:GetUniforms().color[1] == 1)`)
	draw()
	expect(10, 100, {0, 0, 255}, "the copy lost its texture or uniforms")

	run("errors", `
textured:Destroy()
broken = effect("not a shader", 0)
kept = effect("uniform shader inputTexture; half4 main(float2 p) { return inputTexture.eval(p).bgra; }", 1)
filter = effect("uniform colorFilter tint; half4 main(float2 p) { return tint.eval(half4(1)); }", 2)
unknown = effect("half4 main(float2 p) { return half4(0); }", 3)
unknown.Enabled = false
kept:SetUniform("nothing", 1)
assert(not pcall(function() kept:SetUniform("time", 1) end))
assert(not pcall(function() kept:SetTexture("pass3Texture", 1) end))
assert(not pcall(function() kept:SetTexture("noise", workspace) end))
assert(not pcall(function() kept.Compiled = true end))
assert(not pcall(function() kept.Priority = 0.5 end))
`)
	draw()
	expect(80, 80, {center[2], center[1], center[0]}, "a broken effect stopped a working one")
	run("error text", `
assert(not broken.Compiled and broken.LastError ~= "")
assert(not filter.Compiled and string.find(filter.LastError, "shader inputs"), filter.LastError)
assert(kept.Compiled and string.find(kept.LastError, "nothing"), kept.LastError)
broken.Source = "half4 main(float2 p) { return half4(0, 1, 0, 1); }"
broken.Priority = 9
filter:Destroy()
`)
	draw()
	expect(200, 200, {0, 255, 0}, "a fixed shader was not used")
	run("error gone", `assert(broken.Compiled and broken.LastError == "") broken:Destroy() kept:Destroy() unknown:Destroy()`)

	run("where", `
local paint = "half4 main(float2 p) { return half4(0, 1, 0, 1); }"
outside = effect(paint, 0, game:GetService("ReplicatedStorage"))
active = Instance.new("Camera2D", workspace)
active.Position = UDim2.fromOffset(160, 120)
other = Instance.new("Camera2D", workspace)
game:GetService("Workspace2D").CurrentCamera = active
moved = effect(paint, 0, other)
`)
	draw()
	expect(80, 80, center, "an effect outside the view was used")
	run("camera", `
active.Zoom = 2
moved.Source = [[
uniform float2 cameraPosition; uniform float cameraZoom; uniform float cameraRotation;
half4 main(float2 p) { return half4(cameraPosition == float2(160, 120) ? 1 : 0, cameraZoom == 2 ? 1 : 0, cameraRotation == 0 ? 1 : 0, 1); }
]]
moved.Parent = active`)
	draw()
	expect(80, 80, {255, 255, 255}, "the camera's effect is missing")

	run("built in", `
moved:Destroy() active.Zoom = 1
grade = Instance.new("ColorCorrectionEffect", active)
grade.TintColor = Color3.new(0.5, 1, 1)
swap.Enabled = true`)
	draw()
	expect(80, 80, {0, 0, center[0] / 2}, "the effect doesn't run after the built-in ones")
	run("built in off", `grade:Destroy()`)

	platform.UI_Scale = 2
	run("density", `
swap.Enabled = false
dense = effect([[
uniform shader inputTexture; uniform float2 resolution;
half4 main(float2 p) { return resolution == float2(160, 120) ? inputTexture.eval(resolution - p) : half4(1, 0, 1, 1); }
]])
active.Position = UDim2.fromOffset(80, 60)`)
	draw()
	expect(160, 80, center, "scaled views are not covered")
	expect(300, 220, {0, 0, 0}, "scaled views are not flipped")
	platform.UI_Scale = 1

	run("save", `swap.Enabled = true swap.Priority = 7 dense:Destroy()`)
	vm.GetGlobal(v.L, "swap")
	object := classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	data, save_error := serializer.Serialize(&e.classes, v.L, object)
	assert(serializer.Error_Is_None(save_error))
	loaded, load_error := serializer.Deserialize_From_Data(&e.classes, v.L, nil, data)
	assert(serializer.Error_Is_None(load_error))
	classes.Push_Object(v.L, loaded)
	vm.SetGlobal(v.L, "loaded")
	run("loaded", `assert(loaded.ClassName == "PostProcess2D" and loaded.Priority == 7 and loaded.Source == swap.Source)`)

	run("eight", `
swap:Destroy()
for index = 1, 10 do
	effect("uniform shader inputTexture; half4 main(float2 p) { return inputTexture.eval(p) + half4(0, 0.1, 0, 0); }", index)
end
active.Position = UDim2.fromOffset(160, 120)`)
	started := time.tick_now()
	for _ in 0 ..< 10 {draw()}
	fmt.println("eight passes take", time.tick_since(started) / 10, "on the CPU")
	got := pixel(80, 80)
	assert(abs(got[1] - (center[1] + 204)) < 9, "not exactly eight passes ran")
	runtime.Environment_Destroy(&e)
	fmt.println("post_process2d_smoke ok")
}
