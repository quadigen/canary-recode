package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

SIZE :: 128

draw :: proc(env: ^engine_runtime.Environment, state: ^vm.VM, render: ^renderer.RendererObject) {
	classes.Step(&env.classes, state.L, 1.0 / 60, phase = .Render_3D)
	services.Render_3D(&env.services, state.L, render, 1.0 / 60)
	k.Kine_Filament_RenderFrame(render.Filament, 1.0 / 60)
	time.sleep(16 * time.Millisecond)
}

run :: proc(state: ^vm.VM, source: string) {
	ok, err := vm.Run(state, source, "projected_decal")
	if !ok {
		fmt.eprintln(err)
		panic("projected decal smoke failed")
	}
}

pixel_at :: proc(
	env: ^engine_runtime.Environment,
	state: ^vm.VM,
	render: ^renderer.RendererObject,
	x, y: int,
) -> [4]u8 {
	pixels := make([]u8, SIZE * SIZE * 4)
	result: [4]u8
	found := false
	for _ in 0 ..< 60 {
		draw(env, state, render)
		for &p in pixels {p = 0}
		_ = k.Kine_Filament_ReadPixels(render.Filament, raw_data(pixels))
		i := (y * SIZE + x) * 4
		if pixels[i + 3] != 0 {
			result = {pixels[i], pixels[i + 1], pixels[i + 2], pixels[i + 3]}
			found = true
			break
		}
	}
	delete(pixels)
	assert(found, "offscreen readback returned no pixels")
	return result
}

main :: proc() {
	ctx := k.Kine_Filament_Create(SIZE, SIZE)
	assert(ctx != nil, "Could not create an offscreen Filament renderer")
	defer k.Kine_Filament_Destroy(ctx)
	render := renderer.RendererObject {
		Filament = ctx,
	}
	state := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &state, &render)
	defer {vm.Close(&state); engine_runtime.Environment_Destroy(&env)}
	run(
		&state,
		`
workspace.SimulatePhysics = false
floor = Instance.new("Part", workspace)
floor.Anchored = true
floor.Size = vector.create(40, 1, 40)
floor.CFrame = CFrame.new(0, 0, 0)
floor.Color = Color3.fromRGB(128, 128, 128)
decal = Instance.new("ProjectedDecal", workspace)
decal.CFrame = CFrame.lookAt(vector.create(0, 3, 0), vector.create(0, 0, 0), vector.create(0, 0, -1))
decal.Size = vector.create(6, 6, 8)
assert(decal.MaxAngle == 80 and decal.Enabled, "defaults")
assert(not pcall(function() decal.Size = vector.create(0, 1, 1) end), "size must be positive")
`,
	)
	vm.GetGlobal(state.L, "decal")
	decal := cast(^classes.ProjectedDecal)classes.Object_From_Argument(state.L, -1)
	vm.Pop(state.L)
	texel: [4]u8 = {255, 0, 0, 255}
	decal.native_texture = k.Kine_Filament_CreateTexFromPixels(ctx, 1, 1, 4, &texel[0])
	assert(decal.native_texture != nil)
	decal.texture_dirty = false

	run(
		&state,
		`
local camera = workspace.CurrentCamera
camera.FieldOfView = 60
camera.CFrame = CFrame.lookAt(vector.create(0, 20, 0.01), vector.create(0, 0, 0), vector.create(0, 0, -1))
`,
	)
	draw(&env, &state, &render)
	floor_triangles := decal.triangle_count
	assert(floor_triangles > 0, "decal projects onto the floor's top face")
	assert(decal.native_decal >= 0)

	center := pixel_at(&env, &state, &render, SIZE / 2, SIZE / 2)
	edge := pixel_at(&env, &state, &render, 4, 4)
	fmt.println("PROJECTED DECAL center", center, "edge", edge)
	assert(int(center[0]) > int(center[1]) + 60, "decal tints the floor under it red")
	assert(int(edge[0]) < int(edge[1]) + 30, "floor outside the decal keeps its color")

	k.Kine_Filament_DestroyTex(ctx, decal.native_texture)
	rows: [8]u8 = {255, 0, 0, 255, 0, 0, 255, 255}
	decal.native_texture = k.Kine_Filament_CreateTexFromPixels(ctx, 1, 2, 4, &rows[0])
	decal.geometry_dirty = true
	upper := pixel_at(&env, &state, &render, SIZE / 2, SIZE / 2 - 10)
	lower := pixel_at(&env, &state, &render, SIZE / 2, SIZE / 2 + 10)
	fmt.println("PROJECTED DECAL upper", upper, "lower", lower)
	assert(int(upper[0]) > int(upper[2]) + 60, "the top of the image follows the decal's UpVector")
	assert(int(lower[2]) > int(lower[0]) + 60, "the bottom of the image is below it")

	run(
		&state,
		`
ball = Instance.new("Part", workspace)
ball.Anchored = true
ball.Shape = Enum.PartType.Ball
ball.Size = vector.create(2, 2, 2)
ball.CFrame = CFrame.new(1, 1.5, 1)
`,
	)
	for _ in 0 ..< 20 {draw(&env, &state, &render)}
	with_ball := decal.triangle_count
	assert(with_ball > floor_triangles, "a ball inside the box receives the decal")

	run(&state, "ball.CFrame = CFrame.new(50, 1.5, 50)")
	draw(&env, &state, &render)
	assert(decal.triangle_count == floor_triangles, "moving the ball out removes its geometry")

	run(&state, "ball.CFrame = CFrame.new(-1, 1.5, -1)")
	for _ in 0 ..< 20 {draw(&env, &state, &render)}
	assert(decal.triangle_count == with_ball, "the periodic rescan picks the ball up again")

	run(&state, "ball:Destroy()")
	for _ in 0 ..< 20 {draw(&env, &state, &render)}
	assert(decal.triangle_count == floor_triangles, "destroying a target rebuilds without it")

	run(
		&state,
		`
local wall = Instance.new("Part", workspace)
wall.Anchored = true
wall.Size = vector.create(0.2, 6, 6)
wall.CFrame = CFrame.new(2, 2, 0) * CFrame.Angles(0, 0, 0)
`,
	)
	for _ in 0 ..< 20 {draw(&env, &state, &render)}
	wall_triangles := decal.triangle_count
	run(&state, "decal.MaxAngle = 0")
	draw(&env, &state, &render)
	assert(decal.triangle_count <= wall_triangles, "a tighter angle never adds geometry")

	run(&state, "decal.Position = vector.create(500, 3, 500)")
	draw(&env, &state, &render)
	assert(decal.triangle_count == 0 && decal.native_decal < 0, "nothing under the decal")

	run(
		&state,
		`
decal.Position = vector.create(0, 3, 0)
local copy = decal:Clone()
assert(copy.Size == decal.Size and copy.CFrame == decal.CFrame, "clone copies the box")
decal.Enabled = false
`,
	)
	draw(&env, &state, &render)
	assert(decal.native_decal < 0, "disabled decal is removed")
	fmt.println("PROJECTED_DECAL_RENDER_SMOKE_PASSED")
}
