package main

import assetstore "../src/engine/assetstore"
import k "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

// MeshPart.TextureId must show on the part, look the same as a texture that the
// model brings along, and follow the file and the property when they change.

WIDTH :: 320
HEIGHT :: 240
ROOT :: "build/mesh-part-texture-smoke"

env: engine_runtime.Environment
script_vm: vm.VM
render: renderer.RendererObject

run :: proc(source: string) {
	ok, err := vm.RunInternal(&script_vm, source, "mesh_part_texture_render_smoke")
	assert(ok, err)
}

tga :: proc(color: [3]u8) -> []u8 {
	pixels := make([]u8, 18 + 8 * 8 * 3)
	pixels[2], pixels[12], pixels[14], pixels[16], pixels[17] = 2, 8, 8, 24, 32
	for i := 18; i < len(pixels); i += 3 {
		pixels[i], pixels[i + 1], pixels[i + 2] = color[2], color[1], color[0]
	}
	return pixels
}

write_tga :: proc(name: string, color: [3]u8) {
	bytes := tga(color)
	defer delete(bytes)
	assert(os.write_entire_file(fmt.tprintf("%s/%s", ROOT, name), bytes) == nil)
}

write_text :: proc(name, contents: string) {
	assert(
		os.write_entire_file(fmt.tprintf("%s/%s", ROOT, name), transmute([]u8)contents) == nil,
	)
}

frames :: proc(count: int) {
	for _ in 0 ..< count {
		classes.Step(&env.classes, script_vm.L, 1.0 / 60, phase = .Render_3D)
		services.Render_3D(&env.services, script_vm.L, &render, 1.0 / 60)
		k.Kine_Filament_SetSun(render.Filament, 0.4, 0.6, 1, 100000)
		k.Kine_Filament_RenderFrame(render.Filament, 1.0 / 60)
		time.sleep(10 * time.Millisecond)
	}
}

// The picture comes back a few frames late and waits until it is read, so read
// it after every frame and keep the last one.
capture :: proc(what: string, count := 12) -> (result: [4]u8) {
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	defer delete(pixels)
	middle := (HEIGHT / 2 * WIDTH + WIDTH / 2) * 4
	for frame := 0; frame < count || result[3] == 0; frame += 1 {
		assert(frame < count + 120, "timed out waiting for the picture")
		frames(1)
		pixels[middle + 3] = 0
		k.Kine_Filament_ReadPixels(render.Filament, raw_data(pixels))
		if pixels[middle + 3] != 0 {
			result = {pixels[middle], pixels[middle + 1], pixels[middle + 2], 255}
		}
	}
	fmt.println(what, result)
	return
}

dominant :: proc(p: [4]u8, channel: int) -> bool {
	others := 0
	for i in 0 ..< 3 {
		if i != channel {others = max(others, int(p[i]))}
	}
	return int(p[channel]) > others + 30
}

close_to :: proc(a, b: [4]u8, tolerance: int) -> bool {
	for i in 0 ..< 3 {
		if abs(int(a[i]) - int(b[i])) > tolerance {return false}
	}
	return true
}

part_named :: proc(name: string) -> ^classes.MeshPart {
	workspace := services.Ensure_Service(&env.services, "Workspace")
	return cast(^classes.MeshPart)classes.Find_First_Child(workspace, name)
}

QUAD :: `v -1 -1 0
v 1 -1 0
v 1 1 0
v -1 1 0
v -1 -1 -1
v 1 -1 -1
v 1 1 -1
v -1 1 -1
vt 0 0
vt 1 0
vt 1 1
vt 0 1
vn 0 0 1
f 1/1/1 2/2/1 3/3/1
f 1/1/1 3/3/1 4/4/1
f 5/1/1 6/2/1 7/3/1
f 5/1/1 7/3/1 8/4/1
`

main :: proc() {
	_ = os.remove_all(ROOT)
	_ = os.make_directory_all(ROOT)
	defer os.remove_all(ROOT)
	write_tga("red.tga", {255, 0, 0})
	write_tga("live.tga", {255, 0, 0})
	write_tga("clay.tga", {150, 90, 50})
	write_text("plain.obj", QUAD)
	write_text("own.obj", "mtllib own.mtl\nusemtl clay\n" + QUAD)
	write_text("own.mtl", "newmtl clay\nKd 1 1 1\nmap_Kd clay.tga\n")

	ctx := k.Kine_Filament_Create(WIDTH, HEIGHT)
	assert(ctx != nil, "Could not create an offscreen Filament renderer")
	defer k.Kine_Filament_Destroy(ctx)
	render = renderer.RendererObject {
		Filament = ctx,
	}
	script_vm = vm.New()
	engine_runtime.Environment_Init(&env, &script_vm, &render)
	defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&env)}

	run(
		`
root = "` +
		ROOT +
		`/"
mesh = Instance.new("MeshPart", workspace)
mesh.Name = "Subject"
mesh.MeshId = "src/engine/assets/shapes/Block.glb"
mesh.Size = Vector3.new(4, 4, 4)
mesh.Anchored = true
workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 9)
for _, effect in game:GetService("Lighting"):GetChildren() do
    if effect:IsA("LightingEffect") then effect.Enabled = false end
end
`,
	)
	plain := capture("plain")
	assert(!dominant(plain, 0), "a part without a texture is not red")

	run(`mesh.TextureId = root .. "red.tga"`)
	assert(dominant(capture("TextureId"), 0), "TextureId did not draw")
	run(`mesh.Transparency = 0.5`)
	assert(dominant(capture("half transparent"), 0), "TextureId did not draw on a faded part")
	run(`mesh.Transparency = 0; mesh.Material = Enum.Material.Wood`)
	assert(dominant(capture("wood"), 0), "TextureId did not replace the material's texture")
	run(`mesh.Material = Enum.Material.SmoothPlastic; mesh.TextureId = ""`)
	assert(close_to(capture("cleared"), plain, 6), "clearing TextureId did not restore the part")
	assert(classes.Shared_Texture_Count() == 0, "a cleared texture stayed in memory")

	// The alias, and a file that is painted over while the scene is open.
	run(`mesh.TextureID = root .. "live.tga"`)
	assert(dominant(capture("live"), 0), "TextureID did not draw")
	time.sleep(20 * time.Millisecond)
	write_tga("live.tga", {0, 255, 0})
	assert(dominant(capture("live, repainted", 150), 1), "a changed texture file did not reload")

	// A client can get the property before the asset table.
	blue := tga({0, 0, 255})
	id := assetstore.Content_Id(blue)
	defer delete(id)
	late := fmt.aprintf(`mesh.TextureId = "kineasset://%s"`, id)
	defer delete(late)
	run(late)
	assert(close_to(capture("not arrived"), plain, 6), "a missing texture must leave the part plain")
	assert(assetstore.Register_As(id, blue, "blue.tga", .Texture))
	assert(dominant(capture("arrived"), 2), "a texture that arrived late did not draw")

	// Parts with the same image share it, and a clone shows it too.
	run(
		`
mesh.TextureId = root .. "red.tga"
other = mesh:Clone()
other.Name = "Other"
other.Position = Vector3.new(0, 20, 0)
other.Parent = workspace
`,
	)
	frames(3)
	subject, other := part_named("Subject"), part_named("Other")
	assert(subject.native_texture != nil && subject.native_texture == other.native_texture)
	assert(classes.Shared_Texture_Count() == 1, "two parts loaded the same image twice")
	run(`other:Destroy()`)
	assert(dominant(capture("after the clone is gone"), 0), "the shared texture was freed too early")

	// A SurfaceAppearance replaces the texture.
	run(
		`
appearance = Instance.new("SurfaceAppearance", mesh)
appearance.ColorMap = root .. "live.tga"
`,
	)
	appearance := capture("SurfaceAppearance", 200)
	assert(dominant(appearance, 1), "SurfaceAppearance did not win over TextureId")
	run(`appearance:Destroy()`)
	assert(dominant(capture("SurfaceAppearance removed"), 0), "TextureId did not come back")

	// The same image, once from the model file and once from TextureId.
	run(`mesh.MeshId = root .. "own.obj"; mesh.TextureId = ""; mesh.Size = Vector3.new(4, 4, 1)`)
	own := capture("model's own texture")
	run(`mesh.MeshId = root .. "plain.obj"; mesh.TextureId = root .. "clay.tga"`)
	assert(
		close_to(capture("same image in TextureId"), own, 10),
		"TextureId has other colors than the same texture in a model file",
	)
	run(`mesh.MeshId = root .. "own.obj"; mesh.TextureId = root .. "red.tga"`)
	assert(dominant(capture("both"), 0), "TextureId did not replace the model's own texture")

	// ViewportFrame draws parts by itself.
	run(
		`
preview = Instance.new("ViewportFrame", Instance.new("ScreenGui", game:GetService("CoreGui")))
copy = mesh:Clone()
copy.Parent = preview
`,
	)
	for object in classes.Find_Class(&env.classes, "ViewportFrame").instances {
		frame := cast(^classes.ViewportFrame)object
		hash: u64
		clear(&frame.items)
		classes.viewport_frame_collect(frame, object, object, ctx, &hash)
		copy := cast(^classes.MeshPart)classes.Find_First_Child(object, "Subject")
		assert(copy.native_texture != nil && len(frame.items) == 1)
		assert(frame.items[0].tex == copy.native_texture, "ViewportFrame did not use TextureId")
	}

	run(`preview.Parent:Destroy(); mesh:Destroy()`)
	frames(2)
	assert(classes.Shared_Texture_Count() == 0, "a destroyed part kept its texture")
	fmt.println("MESH_PART_TEXTURE_RENDER_SMOKE_PASSED")
}
