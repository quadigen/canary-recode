package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:encoding/base64"
import "core:fmt"
import "core:os"

IMAGES := [?][2]string {
	{"gray", "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAE0lEQVR42mM4ceLEf3yYYWQoAAAp2tXBIzzdcAAAAABJRU5ErkJggg=="},
	{"left", "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAFUlEQVR42mNQbbj1HxnfQsMMI0MBAP7ctiFKZwEZAAAAAElFTkSuQmCC"},
	{"up", "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAE0lEQVR42mNouHXrPz7MMDIUAABqj8zB4qSNHQAAAABJRU5ErkJggg=="},
	{"ramp", "iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAUElEQVR42u3MgRRAIQxA0SlMIYUUUkghhSmkMIUppJBCCim8ztf4ZxfgioigqpRSqLXSWqP3zhgDM2POibsTEay12HtzzuHey0cyyCCDvwQPjKN9nw82E7gAAAAASUVORK5CYII="},
	{"depth", "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAFElEQVR42mNgYGD4j4zRAcPIUAAABlmfYVWOFQ0AAAAASUVORK5CYII="},
	{"frames", "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAECAYAAACzzX7wAAAAE0lEQVR42mP4z8DwHxljgbRWAABhBD/ByQG6vgAAAABJRU5ErkJggg=="},
	{"studs", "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"},
}

v: vm.VM
e: runtime.Environment
s: ^renderer.Skia_Surface

run :: proc(name, script: string) {
	ok, err := vm.Run(&v, script, name)
	if !ok {fmt.eprintln(name, err); panic("2D lighting smoke failed")}
}

draw :: proc() {
	kineffi.Kine_Skia_Surface_Clear(s, 0, 0, 0, 0)
	runtime.Environment_Render_2D(&e, &v, s, 320, 240, 0)
	kineffi.Kine_Skia_Surface_Flush(s)
}

pixel :: proc(x, y: i32) -> [4]int {
	p: [4]u8
	kineffi.Kine_Skia_Surface_GetPixel(s, x, y, &p[0], &p[1], &p[2], &p[3])
	return {int(p[0]), int(p[1]), int(p[2]), int(p[3])}
}

near :: proc(a, b: [4]int, slack := 3) -> bool {
	for i in 0 ..< 4 {if abs(a[i] - b[i]) > slack {return false}}
	return true
}

save :: proc(name: string) {
	folder := os.get_env("KINE_2D_SHOTS", context.temp_allocator)
	if folder == "" {return}
	pixels := make([]u8, 320 * 240 * 3, context.temp_allocator)
	for y in 0 ..< 240 {for x in 0 ..< 320 {
			p := pixel(i32(x), i32(y))
			for c in 0 ..< 3 {pixels[(y * 320 + x) * 3 + c] = u8(p[c] * p[3] / 255)}
		}}
	header := "P6\n320 240\n255\n"
	data := make([]u8, len(header) + len(pixels), context.temp_allocator)
	copy(data, header)
	copy(data[len(header):], pixels)
	_ = os.write_entire_file(fmt.tprintf("%s/%s.ppm", folder, name), data)
}

main :: proc() {
	v = vm.New()
	r: renderer.RendererObject
	runtime.Environment_Init(&e, &v, &r)
	s = kineffi.Kine_Skia_Surface_Create(320, 240)
	assert(s != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(s)
	for entry in IMAGES {
		data, _ := base64.decode(entry[1])
		uri := classes.ImageLabel_Register_Runtime_Image(fmt.tprintf("%s%s", classes.RUNTIME_IMAGE_PREFIX, entry[0]), string(data))
		run("image", fmt.tprintf("_G.%s = %q", entry[0], uri))
	}

	run("scene", `
workspace.Dimension = Enum.Dimension.D2
world = Instance.new("World2D", workspace)
function sprite(x, y, w, h, image)
    local s = Instance.new("Sprite2D", world)
    s.Position = UDim2.fromOffset(x, y)
    s.Size = UDim2.fromOffset(w, h)
    s.Image = image
    s.ResampleMode = Enum.ResampleMode.Nearest
    return s
end
mapped = sprite(20, 20, 80, 80, _G.gray)
mapped.NormalMap = _G.left
plain = sprite(200, 20, 80, 80, _G.gray)
assert(mapped.NormalMap == _G.left and mapped.HeightMap == "" and mapped.NormalStrength == 1)
`)
	draw()
	assert(near(pixel(30, 60), {200, 200, 200, 255}), "maps change nothing without a light")

	run("light", `
light = Instance.new("PointLight2D", world)
light.Position = UDim2.fromOffset(60, 60)
light.Range = 150
light.Height = 30
world.Ambient = Color3.new(0, 0, 0)
`)
	draw()
	facing_away := pixel(35, 60)
	fmt.println("outward", facing_away, "middle", pixel(58, 60), "plain", pixel(240, 60))
	assert(near(pixel(240, 60), {200, 200, 200, 255}), "sprites without maps stay unlit")
	assert(facing_away[0] < 60)
	run("far", `light.Position = UDim2.fromOffset(-20, 60)`)
	draw()
	left, right := pixel(50, 60), pixel(70, 60)
	fmt.println("light on the left", left, right)
	assert(left[0] > right[0] + 50, "the side that faces the light is brighter")
	assert(left[3] == 255 && right[3] == 255)

	run("turned", `mapped.Rotation = 180`)
	draw()
	left, right = pixel(50, 60), pixel(70, 60)
	fmt.println("turned", left, right)
	assert(right[0] < 40, "normals turn with the sprite")
	assert(left[0] > right[0] + 50)

	run("up", `mapped.Rotation = 0; mapped.NormalMap = _G.up; light.Position = UDim2.fromOffset(60, -20)`)
	draw()
	above := pixel(60, 60)
	run("below", `light.Position = UDim2.fromOffset(60, 140)`)
	draw()
	below := pixel(60, 60)
	fmt.println("green up", above, below)
	assert(above[0] > below[0] + 50, "green points up")

	run("height", `
mapped.NormalMap = ""
mapped.HeightMap = _G.ramp
mapped.HeightScale = 80
light.Position = UDim2.fromOffset(-20, 60)
`)
	draw()
	uphill := pixel(60, 60)
	run("height other side", `light.Position = UDim2.fromOffset(140, 60)`)
	draw()
	downhill := pixel(60, 60)
	fmt.println("height", uphill, downhill)
	assert(uphill[0] > downhill[0] + 40, "a slope catches light from its lower side")

	run("depth", `
mapped.HeightMap = ""
mapped.DepthMap = _G.depth
mapped.DepthScale = 60
light.Position = UDim2.fromOffset(60, 60)
light.Height = 40
`)
	draw()
	fmt.println("depth", pixel(50, 60), pixel(70, 60))
	assert(pixel(50, 60)[0] > 100 && pixel(70, 60)[0] < 10, "a light behind the near half misses it")

	run("sheet", `
mapped.DepthMap = ""
mapped.Image = _G.frames
mapped.FrameGrid = Vector2.new(2, 1)
mapped.Frame = 1
mapped.NormalMap = _G.up
mapped.NormalStrength = 0
mapped.ImageTransparency = 0.5
light.Color = Color3.new(1, 1, 0)
light.Brightness = 4
`)
	draw()
	fmt.println("sheet", pixel(22, 60), pixel(60, 60))
	assert(near(pixel(60, 60), {0, 255, 0, 128}, 4), "frames and transparency still apply")
	assert(near(pixel(22, 60), {0, 255, 0, 128}, 4), "frames do not bleed")

	run("scale", `
mapped.ImageTransparency = 0
mapped.FrameGrid = Vector2.new(1, 1)
mapped.Frame = 0
mapped.ScaleType = Enum.ScaleType.Fit
`)
	draw()
	assert(pixel(60, 25)[3] == 0 && pixel(60, 60)[3] == 255, "Fit keeps its shape")
	run("tile", `mapped.ScaleType = Enum.ScaleType.Tile; mapped.TileSize = UDim2.fromOffset(20, 20)`)
	draw()
	assert(pixel(25, 25)[0] > 200 && pixel(35, 25)[1] > 200 && pixel(45, 25)[0] > 200, "Tile repeats")
	run("crop", `mapped.ScaleType = Enum.ScaleType.Crop`)
	draw()
	assert(pixel(25, 25)[0] > 200 && pixel(95, 25)[1] > 200, "Crop fills the sprite")

	run("clone", `
local copy = mapped:Clone()
assert(copy.NormalMap == _G.up and copy.NormalStrength == 0 and copy.DepthScale == 60)
copy:Destroy()
light.Enabled = false
mapped.ScaleType = Enum.ScaleType.Stretch
mapped.Image = _G.gray
`)
	draw()
	assert(near(pixel(60, 60), {200, 200, 200, 255}), "a disabled light changes nothing")

	run("effects", `
camera = Instance.new("Camera2D", world)
camera.Position = UDim2.fromOffset(160, 120)
grade = Instance.new("ColorCorrectionEffect", camera)
grade.TintColor = Color3.new(1, 0.5, 0)
`)
	draw()
	fmt.println("tint", pixel(60, 60), pixel(150, 200))
	assert(near(pixel(60, 60), {200, 100, 0, 255}))
	assert(pixel(150, 200)[3] == 0, "empty areas stay empty")

	run("gui", `
gui = Instance.new("ScreenGui")
label = Instance.new("Frame", gui)
label.Size = UDim2.fromOffset(20, 20)
label.Position = UDim2.fromOffset(140, 200)
label.BackgroundColor3 = Color3.new(1, 1, 1)
`)
	draw()
	fmt.println("gui", pixel(150, 210))
	assert(near(pixel(150, 210), {255, 255, 255, 255}), "effects leave the interface alone")

	run("saturation", `gui:Destroy(); grade.TintColor = Color3.new(1, 1, 1); grade.Saturation = -1; mapped.Image = _G.frames`)
	draw()
	gray := pixel(30, 60)
	assert(abs(gray[0] - gray[1]) < 3 && abs(gray[0] - 54) < 4, "Saturation -1 is grayscale")
	run("contrast", `grade.Saturation = 0; grade.Contrast = -1`)
	draw()
	assert(near(pixel(30, 60), {128, 128, 128, 255}), "Contrast -1 is flat gray")

	run("blur", `
grade:Destroy()
mapped.Image = _G.gray
blur = Instance.new("BlurEffect", camera)
blur.Size = 12
`)
	draw()
	edge, inside := pixel(100, 60), pixel(60, 60)
	fmt.println("blur", edge, inside)
	assert(edge[3] > 90 && edge[3] < 165 && inside[3] > 250)
	run("blur at the border", `mapped.Position = UDim2.fromOffset(-10, -10); mapped.Size = UDim2.fromOffset(340, 260); plain.Visible = false`)
	draw()
	assert(near(pixel(0, 0), {200, 200, 200, 255}), "blur does not darken the border")

	run("bloom", `
blur:Destroy()
mapped.Position = UDim2.fromOffset(120, 80)
mapped.Size = UDim2.fromOffset(80, 80)
mapped.Image = _G.frames
bloom = Instance.new("BloomEffect", camera)
bloom.Intensity = 1
bloom.Size = 30
`)
	draw()
	glow := pixel(112, 120)
	fmt.println("bloom", glow)
	assert(glow[0] > 200 && glow[1] < 100 && glow[3] > 25, "bright colors glow outward")
	save("bloom")
	run("dim", `mapped.Image = _G.gray`)
	draw()
	assert(pixel(112, 120)[3] == 0, "dim colors stay below the threshold")

	run("vignette", `
bloom.Enabled = false
mapped.Position = UDim2.fromOffset(-10, -10)
mapped.Size = UDim2.fromOffset(340, 260)
vignette = Instance.new("VignetteEffect", camera)
`)
	draw()
	fmt.println("vignette", pixel(160, 120), pixel(1, 1))
	assert(near(pixel(160, 120), {200, 200, 200, 255}) && pixel(1, 1)[0] < 120)

	run("lighting service", `
vignette:Destroy()
Instance.new("ColorCorrectionEffect", game:GetService("Lighting")).Brightness = -1
`)
	draw()
	assert(near(pixel(160, 120), {200, 200, 200, 255}), "3D effects do not reach the 2D world")

	run("showcase", `
mapped:Destroy(); plain:Destroy(); light:Destroy()
local wall = sprite(0, 0, 320, 240, _G.gray)
wall.ScaleType = Enum.ScaleType.Tile
wall.TileSize = UDim2.fromOffset(64, 64)
wall.NormalMap = _G.studs
wall.ResampleMode = Enum.ResampleMode.Default
wall.ImageColor3 = Color3.fromRGB(150, 160, 190)
world.Ambient = Color3.new(0.12, 0.12, 0.2)
for _, info in { { 80, 80, Color3.new(1, 0.6, 0.2) }, { 240, 160, Color3.new(0.2, 0.6, 1) } } do
    local lamp = Instance.new("PointLight2D", world)
    lamp.Position = UDim2.fromOffset(info[1], info[2])
    lamp.Color = info[3]
    lamp.Brightness = 1.6
    lamp.Range = 170
    lamp.Height = 40
end
Instance.new("VignetteEffect", camera)
`)
	draw()
	save("lights")
	fmt.println("WORLD2D_LIGHTING_SMOKE_PASSED")
}
