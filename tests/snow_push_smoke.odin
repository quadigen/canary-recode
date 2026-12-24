package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

WIDTH :: 320
HEIGHT :: 200
STEP :: f32(1.0 / 60.0)

World :: struct {
	env:        engine_runtime.Environment,
	state:      vm.VM,
	render:     renderer.RendererObject,
	motor:      ^classes.CharacterMotor,
	controller: ^classes.CharacterController,
	movement:   ^classes.MovementController,
	root:       ^classes.Part,
}

run :: proc(world: ^World, source: string) {
	ok, err := vm.Run(&world.state, source, "snow_push_smoke")
	assert(ok, err)
}

advance :: proc(world: ^World, frames: int) {
	physics := cast(^services.Physics)services.Ensure_Service(&world.env.services, "Physics")
	for _ in 0 ..< frames {
		services.CharacterMotor_Advance(world.motor, world.controller, physics, world.state.L, STEP)
		engine_runtime.Environment_Render_Step(&world.env, &world.state, STEP)
		services.Prepare_3D(&world.env.services, &world.render)
		classes.Step(&world.env.classes, world.state.L, STEP, phase = .Render_3D)
		services.Render_3D(&world.env.services, world.state.L, &world.render, STEP)
		k.Kine_Filament_RenderFrame(world.render.Filament, STEP)
	}
}

draw :: proc(world: ^World, name: string) -> []u8 {
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	ready := 0
	for _ in 0 ..< 200 {
		advance(world, 1)
		for &value in pixels {value = 0}
		_ = k.Kine_Filament_ReadPixels(world.render.Filament, raw_data(pixels))
		time.sleep(3 * time.Millisecond)
		if pixels[(HEIGHT / 2 * WIDTH + WIDTH / 2) * 4 + 3] != 0 {ready += 1}
		if ready >= 8 {break}
	}
	assert(ready >= 8, "Timed out waiting for the frame readback")
	directory := os.get_env("KINE_EFFECT_CAPTURE", context.temp_allocator)
	if directory != "" {
		out := strings.builder_make()
		defer strings.builder_destroy(&out)
		fmt.sbprintf(&out, "P6\n%d %d\n255\n", WIDTH, HEIGHT)
		for i in 0 ..< WIDTH * HEIGHT {strings.write_bytes(&out, pixels[i * 4:][:3])}
		assert(os.write_entire_file(fmt.tprintf("%s/engine-%s.ppm", directory, name), out.buf[:]) == nil)
	}
	return pixels
}

difference :: proc(a, b: []u8, left, top, right, bottom: int) -> f64 {
	sum := 0
	for y in top ..< bottom {
		for x in left ..< right {
			for c in 0 ..< 3 {
				i := (y * WIDTH + x) * 4 + c
				sum += abs(int(a[i]) - int(b[i]))
			}
		}
	}
	return f64(sum) / f64((right - left) * (bottom - top) * 3)
}

main :: proc() {
	world := new(World)
	ctx := k.Kine_Filament_Create(WIDTH, HEIGHT)
	assert(ctx != nil, "Could not create an offscreen Filament renderer")
	defer k.Kine_Filament_Destroy(ctx)
	world.render = {
		Filament = ctx,
	}
	world.state = vm.New()
	engine_runtime.Environment_Init(&world.env, &world.state, &world.render)
	defer {vm.Close(&world.state); engine_runtime.Environment_Destroy(&world.env)}
	run(
		world,
		`
lighting = game:GetService("Lighting")
for _, effect in lighting:GetChildren() do
    if effect:IsA("LightingEffect") then effect.Enabled = false end
end
lighting.Clouds.Enabled = false
lighting.GlobalShadows = false
lighting.DynamicResolution = false
lighting.ClockTime = 14
function part(name, size, position, color)
    local p = Instance.new("Part")
    p.Name = name; p.Anchored = true; p.Size = size; p.Position = position; p.Color = color
    return p
end
part("Floor", Vector3.new(200, 1, 200), Vector3.new(0, 0, 0), Color3.new(0.4, 0.2, 0.1)).Parent = workspace
model = Instance.new("CharacterModel")
model.Name = "Walker"
root = part("HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.new(-6, 1.5, 0), Color3.new(0.8, 0.1, 0.1))
root.Anchored = false
root.Parent = model
model.Parent = workspace
weather = Instance.new("WeatherEffect")
assert(math.abs(weather.SnowDepth - 0.8) < 0.001)
weather.SnowDepth = 9; assert(weather.SnowDepth == 4)
assert(weather.SnowDistance == 48)
weather.SnowDistance = 1; assert(weather.SnowDistance == 16)
weather.SnowDistance = 9999; assert(weather.SnowDistance == 256)
assert(weather:Clone().SnowDistance == 256)
weather.SnowDistance = 48
weather.Wetness = 0; weather.Puddles = 0; weather.Rain = 0; weather.Snow = 0.25
assert(weather:Clone().SnowDepth == 4)
weather.Parent = lighting
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 11, 11), Vector3.new(0, 0, 0))
`,
	)
	model_object := classes.Find_First_Child(
		services.Ensure_Service(&world.env.services, "Workspace"),
		"Walker",
	)
	model := cast(^classes.CharacterModel)model_object
	classes.CharacterController_Build(&world.env.classes, world.state.L, model)
	world.root = classes.CharacterModel_Root(model)
	world.controller = classes.CharacterController_From_Model(model)
	world.motor = cast(^classes.CharacterMotor)classes.Find_Child(model_object, "CharacterMotor")
	world.movement = cast(^classes.MovementController)classes.CharacterController_Find(
		world.controller,
		"MovementController",
	)
	assert(world.controller != nil && world.motor != nil && world.movement != nil)

	advance(world, 20)
	before := draw(world, "snow-before")
	defer delete(before)
	start := world.root.cframe.x
	world.movement.input_direction = {1, 0, 0}
	advance(world, 45)
	world.movement.input_direction = {}
	after := draw(world, "snow-after")
	defer delete(after)
	travelled := world.root.cframe.x - start
	trail := difference(before, after, 115, 84, 185, 112)
	beside := difference(before, after, 60, 150, 260, 190)
	fmt.printfln("SNOW travelled=%.2f trail=%.2f beside=%.2f", travelled, trail, beside)
	assert(travelled > 6, "the character must walk through the snow")
	assert(trail > beside * 3 && trail > 4, "walking must leave a trail in the snow")

	run(
		world,
		`
part("Roof", Vector3.new(60, 1, 60), Vector3.new(0, 8, 0), Color3.new(0.1, 0.4, 0.1)).Parent = workspace
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 20, 11), Vector3.new(0, 8.5, 0))
weather.Enabled = false
`,
	)
	advance(world, 5)
	run(world, `weather.Enabled = true`)
	roof := draw(world, "snow-roof")
	defer delete(roof)
	world.movement.input_direction = {-1, 0, 0}
	advance(world, 45)
	world.movement.input_direction = {}
	below := draw(world, "snow-roof-after")
	defer delete(below)
	disturbed := difference(roof, below, 60, 70, 260, 130)
	fmt.printfln("SNOW_ROOF disturbed=%.2f", disturbed)
	assert(disturbed < trail * 0.35, "walking indoors must not push the snow on the roof")

	run(
		world,
		`
workspace.Roof:Destroy()
weather.Enabled = false
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 13, 6), Vector3.new(0, 0, 0))
workspace.Walker:PivotTo(CFrame.new(40, 1.5, 40))
crate = part("Crate", Vector3.new(3, 2, 3), Vector3.new(-9, 1.5, -2), Color3.new(0.1, 0.1, 0.8)); crate.Parent = workspace
lid = part("Lid", Vector3.new(3, 0.5, 3), Vector3.new(-9, 3.5, -2), Color3.new(0.1, 0.1, 0.8)); lid.Parent = workspace
ghost = part("Ghost", Vector3.new(3, 2, 3), Vector3.new(-9, 1.5, 4), Color3.new(0.1, 0.8, 0.1))
ghost.Transparency = 1; ghost.CanCollide = false; ghost.Parent = workspace
ball = part("Ball", Vector3.new(3, 3, 3), Vector3.new(0, 14, 2), Color3.new(0.8, 0.8, 0.1))
ball.Shape = Enum.PartType.Ball; ball.CanCollide = true; ball.Anchored = true; ball.Parent = workspace
`,
	)
	advance(world, 5)
	run(world, `weather.Enabled = true`)
	still := draw(world, "snow-parts")
	defer delete(still)
	below_ball := 0
	for y in 5 ..< 40 {
		for x in 115 ..< 215 {
			i := (y * WIDTH + x) * 4
			if abs(int(still[i]) - int(still[(150 * WIDTH + 280) * 4])) > 12 {below_ball += 1}
		}
	}
	fmt.println("SNOW_BALL streaks:", below_ball)
	assert(below_ball < 100, "snow must not hang from a round part to the ground")
	for _ in 0 ..< 60 {
		run(
			world,
			`
for _, moved in {crate, lid, ghost} do moved.CFrame = moved.CFrame + Vector3.new(0.3, 0, 0) end
`,
		)
		advance(world, 1)
	}
	run(world, `ball.Anchored = false`)
	advance(world, 90)
	run(world, `ball.Anchored = true; ball.Position = Vector3.new(0, 40, -40)`)
	advance(world, 90)
	moved := draw(world, "snow-parts-moved")
	defer delete(moved)
	lane := difference(still, moved, 120, 60, 180, 80)
	ghosted := difference(still, moved, 60, 165, 110, 195)
	dent := difference(still, moved, 145, 115, 175, 140)
	fmt.printfln("SNOW_PARTS lane=%.2f ghosted=%.2f dent=%.2f", lane, ghosted, dent)
	assert(lane > 4, "a moving part must leave a trail, even with another part riding above it")
	assert(ghosted < 1, "an invisible part must not push snow")
	assert(dent > 2, "a falling ball must dent the snow")
	crate_part := cast(^classes.Part)classes.Find_First_Child(
		services.Ensure_Service(&world.env.services, "Workspace"),
		"Crate",
	)
	assert(!crate_part.snow_moving, "a part at rest must collect snow again")
	fmt.println("SNOW_PUSH_SMOKE_PASSED")
}
