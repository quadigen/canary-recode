package main

// Movement and physics at different frame rates.
//
// The same scenes run at 30 to 240 frames per second, once with even frames and
// once with uneven ones. What a player sees must move evenly at every rate, and
// loose parts must end up in the same place.

import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:math"
import "core:os"

RATES := [?]int{30, 60, 75, 90, 120, 144, 165, 240}

failures := 0

expect :: proc(condition: bool, format: string, args: ..any) {
	if condition {return}
	failures += 1
	fmt.eprintf("FAILED: ")
	fmt.eprintfln(format, ..args)
}

run_script :: proc(script_vm: ^vm.VM, source: string) {
	ok, err := vm.Run(script_vm, source, "frame_rate_smoke")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("frame rate smoke script failed")
	}
}

World :: struct {
	script_vm: vm.VM,
	env:       engine_runtime.Environment,
	renderer:  renderer.RendererObject,
	camera:    ^classes.Camera,
	player:    ^services.Player,
	seed:      u32,
}

world_make :: proc(visible: bool) -> ^World {
	w := new(World)
	w.script_vm = vm.New()
	engine_runtime.Environment_Init(&w.env, &w.script_vm, visible ? &w.renderer : nil)
	engine_runtime.Environment_Set_Mode(&w.env, .Singleplayer)
	w.renderer.HasViewportRect = true
	w.renderer.ViewportRect = {0, 0, 800, 600}
	workspace := cast(^services.Workspace)services.Ensure_Service(&w.env.services, "Workspace")
	_ = services.Ensure_Service(&w.env.services, "Physics")
	w.camera = workspace.current_camera
	w.renderer.ActiveCamera = rawptr(w.camera)
	w.seed = 1
	run_script(
		&w.script_vm,
		`
local floor = Instance.new("Part", workspace)
floor.Name = "Spawn"
floor.Anchored = true
floor.Size = Vector3.new(2000, 2, 2000)
floor.CFrame = CFrame.new(0, -1, 0)
`,
	)
	return w
}

world_add_player :: proc(w: ^World) {
	players := cast(^services.Players)services.Ensure_Service(&w.env.services, "Players")
	players.local_player = services.Players_Add(players, w.script_vm.L, 1, "SinglePlayer")
	w.player = players.local_player
	services.CharacterService_Load_Local_Player(&w.env.services)
	assert(w.player.character != nil)
}

world_destroy :: proc(w: ^World) {
	vm.Close(&w.script_vm)
	engine_runtime.Environment_Destroy(&w.env)
	free(w)
}

// One displayed frame: update, then place the camera the way rendering does.
world_frame :: proc(w: ^World, dt: f32) {
	engine_runtime.Environment_Update_Step(&w.env, &w.script_vm, dt)
	ctx := classes.Class_Step_Context {
		L          = w.script_vm.L,
		renderer   = &w.renderer,
		delta_time = dt,
	}
	classes.Camera_Step(&w.camera.object, &ctx)
}

// Frame lengths for a rate. Uneven frames vary by up to a quarter either way.
frame_time :: proc(w: ^World, rate: int, uneven: bool) -> f32 {
	dt := 1.0 / f32(rate)
	if !uneven {return dt}
	w.seed = w.seed * 1664525 + 1013904223
	return dt * (0.75 + 0.5 * f32(w.seed >> 16) / 65535)
}

shown :: proc(w: ^World, name: string) -> datatypes.Vector3 {
	workspace := services.Ensure_Service(&w.env.services, "Workspace")
	part := cast(^classes.Part)classes.Find_First_Child(workspace, name)
	assert(part != nil, name)
	return datatypes.CFrame_Position(part.cframe)
}

root_shown :: proc(w: ^World) -> datatypes.Vector3 {
	return datatypes.CFrame_Position(classes.CharacterModel_Root(w.player.character).cframe)
}

Evenness :: struct {
	count, still: int,
	sum, squares: f64,
}

evenness_add :: proc(e: ^Evenness, distance: f64, dt: f32) {
	speed := distance / f64(dt)
	e.count += 1
	if abs(distance) < 1e-9 {e.still += 1}
	e.sum += speed
	e.squares += speed * speed
}

evenness_result :: proc(e: Evenness) -> (mean, spread: f64) {
	mean = e.sum / f64(e.count)
	spread = math.sqrt(max(e.squares / f64(e.count) - mean * mean, 0))
	return
}

walk :: proc(rate: int, uneven: bool, motor_steps := 120) {
	w := world_make(true)
	defer world_destroy(w)
	world_add_player(w)
	run_script(
		&w.script_vm,
		`
_G.seen, _G.uneven = nil, 0
game:GetService("RunService").RenderStepped:Connect(function(dt)
	local x = game:GetService("Players").LocalPlayer.Character.RootPart.Position.X
	if _G.seen and _G.watch then _G.uneven = math.max(_G.uneven, math.abs((x - _G.seen) / dt - 16)) end
	_G.seen = x
end)
`,
	)
	run_script(
		&w.script_vm,
		fmt.tprintf(
			`game.Players.LocalPlayer.Character:FindFirstChildOfClass("CharacterMotor").StepsPerSecond = %d`,
			motor_steps,
		),
	)
	for _ in 0 ..< rate {world_frame(w, frame_time(w, rate, uneven))}
	run_script(
		&w.script_vm,
		`assert(game:GetService("CharacterService"):SetMoveDirection(Vector3.new(1, 0, 0)))`,
	)
	for _ in 0 ..< rate {world_frame(w, frame_time(w, rate, uneven))}
	run_script(&w.script_vm, `_G.watch = true`)
	character, camera: Evenness
	last := root_shown(w).x
	last_camera := w.camera.CFrame.x
	for _ in 0 ..< rate * 3 {
		dt := frame_time(w, rate, uneven)
		world_frame(w, dt)
		x := root_shown(w).x
		evenness_add(&character, x - last, dt)
		evenness_add(&camera, w.camera.CFrame.x - last_camera, dt)
		last, last_camera = x, w.camera.CFrame.x
	}
	speed, spread := evenness_result(character)
	_, camera_spread := evenness_result(camera)
	fmt.printfln(
		"walk     %3d fps%s %3d motor steps  speed %6.2f  spread %6.3f  camera spread %6.3f  frames without movement %d of %d",
		rate,
		uneven ? " uneven" : "       ",
		motor_steps,
		speed,
		spread,
		camera_spread,
		character.still,
		character.count,
	)
	expect(abs(speed - 16) < 0.2, "walk %d: speed %v", rate, speed)
	expect(character.still == 0, "walk %d: %d frames without movement", rate, character.still)
	expect(spread < 0.05, "walk %d: character spread %v", rate, spread)
	expect(camera_spread < 0.05, "walk %d: camera spread %v", rate, camera_spread)
	run_script(
		&w.script_vm,
		`if _G.uneven > 0.2 then print("RenderStepped scripts see uneven movement: " .. _G.uneven) _G.bad = true end`,
	)
	ok, err := vm.Run(&w.script_vm, `assert(not _G.bad, "uneven in RenderStepped")`, "check")
	if !ok {expect(false, "walk %d: %s", rate, err); delete(err)}
}

// A script that turns the character every frame must not slow it down.
turning :: proc(rate: int) -> f64 {
	w := world_make(true)
	defer world_destroy(w)
	world_add_player(w)
	run_script(
		&w.script_vm,
		`
local angle = 0
game:GetService("RunService").RenderStepped:Connect(function(dt)
	local root = game:GetService("Players").LocalPlayer.Character.RootPart
	angle += dt
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, angle, 0)
end)
assert(game:GetService("CharacterService"):SetMoveDirection(Vector3.new(1, 0, 0)))
`,
	)
	for _ in 0 ..< rate {world_frame(w, 1.0 / f32(rate))}
	start := root_shown(w).x
	for _ in 0 ..< rate * 2 {world_frame(w, 1.0 / f32(rate))}
	return (root_shown(w).x - start) / 2
}

// The character rides a platform that a script moves every frame.
riding :: proc(rate: int, uneven: bool) {
	w := world_make(true)
	defer world_destroy(w)
	world_add_player(w)
	run_script(
		&w.script_vm,
		`
local platform = Instance.new("Part", workspace)
platform.Name = "Platform"
platform.Anchored = true
platform.Size = Vector3.new(30, 1, 30)
platform.CFrame = CFrame.new(0, 0.5, 0)
local player = game:GetService("Players").LocalPlayer
player:Teleport(CFrame.new(0, 5, 0))
_G.speed = 0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	platform.CFrame += Vector3.new(_G.speed * dt, 0, 0)
end)
`,
	)
	for _ in 0 ..< rate * 2 {world_frame(w, frame_time(w, rate, uneven))}
	run_script(&w.script_vm, `_G.speed = 20`)
	for _ in 0 ..< rate {world_frame(w, frame_time(w, rate, uneven))}
	low, high := math.F64_MAX, -math.F64_MAX
	for _ in 0 ..< rate * 2 {
		world_frame(w, frame_time(w, rate, uneven))
		offset := root_shown(w).x - shown(w, "Platform").x
		low, high = min(low, offset), max(high, offset)
	}
	fmt.printfln(
		"riding   %3d fps%s  character slides %.4f studs on a platform moving at 20 studs/s",
		rate,
		uneven ? " uneven" : "       ",
		high - low,
	)
	expect(high - low < 0.02, "riding %d: slides %v studs", rate, high - low)
}

PHYSICS_PARTS := [?]string{"Ball", "Crate1", "Crate2", "Crate3", "Roller", "Swing", "Fast", "Floater"}

// Loose parts that bounce, roll, topple and swing for four seconds. With a
// screen, scripts also query the world while the shown poses are in place.
physics :: proc(
	rate: int,
	uneven: bool,
	visible := false,
) -> (
	result: [len(PHYSICS_PARTS)]datatypes.Vector3,
) {
	w := world_make(visible)
	defer world_destroy(w)
	run_script(
		&w.script_vm,
		`
local function part(name, size, frame, shape)
	local p = Instance.new("Part", workspace)
	p.Name, p.Size, p.CFrame, p.Anchored = name, size, frame, false
	if shape then p.Shape = shape end
	return p
end
local ramp = part("Ramp", Vector3.new(20, 1, 10), CFrame.new(0, 5, 0) * CFrame.Angles(0, 0, math.rad(-20)))
ramp.Anchored = true
part("Roller", Vector3.new(2, 2, 2), CFrame.new(-6, 12, 0), Enum.PartType.Ball)
local ball = part("Ball", Vector3.new(2, 2, 2), CFrame.new(0, 20, 30), Enum.PartType.Ball)
ball.CustomPhysicalProperties = PhysicalProperties.new(1, 0.3, 0.8)
for i = 1, 3 do part("Crate" .. i, Vector3.new(2, 2, 2), CFrame.new(40 + i * 0.6, i * 2.2, 0)) end
local fast = part("Fast", Vector3.new(1, 1, 1), CFrame.new(-40, 3, 40))
local post = part("Post", Vector3.new(1, 1, 1), CFrame.new(0, 20, -40))
post.Anchored = true
local swing = part("Swing", Vector3.new(1, 1, 1), CFrame.new(8, 20, -40))
local a, b = Instance.new("Attachment", post), Instance.new("Attachment", swing)
local spring = Instance.new("SpringConstraint", post)
spring.Attachment0, spring.Attachment1 = a, b
spring.FreeLength, spring.Stiffness, spring.Damping = 6, 200, 1
local pool = part("Pool", Vector3.new(60, 20, 60), CFrame.new(300, 10, 0))
pool.Anchored, pool.Material = true, Enum.Material.Water
local terrain = game:GetService("Terrain")
terrain.WaterWaveSize, terrain.WaterWaveSpeed = 1, 20
part("Floater", Vector3.new(3, 2, 3), CFrame.new(300, 22, 0))
workspace:Raycast(Vector3.new(0, 50, 0), Vector3.new(0, -1, 0)) -- Creates the bodies.
ball.AssemblyLinearVelocity = Vector3.new(12, 0, 3)
fast.AssemblyLinearVelocity = Vector3.new(80, 20, 0)
game:GetService("RunService").RenderStepped:Connect(function()
	workspace:Raycast(Vector3.new(0, 50, 30), Vector3.new(0, -100, 0))
	workspace:GetPartBoundsInRadius(Vector3.new(40, 2, 0), 10)
end)
`,
	)
	// Stop on the same amount of simulated time at every rate.
	remaining := f64(4)
	for remaining > 1e-6 {
		dt := min(frame_time(w, rate, uneven), f32(remaining))
		world_frame(w, dt)
		remaining -= f64(dt)
	}
	services.Simulation_Restore(&w.env.services)
	for name, i in PHYSICS_PARTS {result[i] = shown(w, name)}
	return
}

// A loose part must cross the screen evenly, and scripts that place parts while
// shown poses are in place must get what they asked for.
loose :: proc(rate: int) {
	w := world_make(true)
	defer world_destroy(w)
	run_script(
		&w.script_vm,
		`
local function part(name, z)
	local p = Instance.new("Part", workspace)
	p.Name, p.Anchored, p.Gravity, p.CFrame = name, false, Vector3.zero, CFrame.new(0, 20, z)
	return p
end
local drifter, jumper, grabbed, nudged = part("Drifter", 0), part("Jumper", 20), part("Grabbed", 40), part("Nudged", 60)
workspace:Raycast(Vector3.new(0, 50, 0), Vector3.new(0, -1, 0)) -- Creates the bodies.
for _, p in {drifter, jumper, grabbed, nudged} do p.AssemblyLinearVelocity = Vector3.new(30, 0, 0) end
local RunService = game:GetService("RunService")
_G.phase = 0
RunService.RenderStepped:Connect(function(dt)
	if _G.phase == 1 then
		_G.phase = 2
		jumper.CFrame = CFrame.new(500, 20, 20)
		jumper.AssemblyLinearVelocity = Vector3.zero
		grabbed.Anchored = true
		_G.grab = grabbed.Position + Vector3.new(0, 0.25, 0)
		grabbed.CFrame = CFrame.new(_G.grab)
		assert(jumper.Position == Vector3.new(500, 20, 20), "a script must read back what it wrote")
	end
	if _G.phase == 2 then nudged.CFrame += Vector3.new(0, 0, 6 * dt) end
end)
_G.clock = workspace.DistributedGameTime
RunService.Heartbeat:Connect(function(dt)
	local now = workspace.DistributedGameTime
	_G.clockError = math.max(_G.clockError or 0, math.abs(now - _G.clock - dt))
	_G.clock = now
end)
`,
	)
	for _ in 0 ..< rate / 2 {world_frame(w, frame_time(w, rate, true))}
	drifter: Evenness
	last := shown(w, "Drifter").x
	// Drag slows the part a little, so compare with the speed so far.
	worst, speed := f64(0), f64(0)
	for _ in 0 ..< rate {
		dt := frame_time(w, rate, true)
		world_frame(w, dt)
		x := shown(w, "Drifter").x
		current := (x - last) / f64(dt)
		if speed != 0 {worst = max(worst, abs(current - speed))}
		speed, last = current, x
		evenness_add(&drifter, current * f64(dt), dt)
	}
	run_script(&w.script_vm, `_G.phase = 1`)
	before := shown(w, "Nudged")
	for _ in 0 ..< rate {world_frame(w, 1.0 / f32(rate))}
	after := shown(w, "Nudged")
	jumper := shown(w, "Jumper")
	fmt.printfln(
		"loose    %3d fps uneven  largest speed change between frames %.4f of %.1f, nudged part keeps %.2f of %.2f studs",
		rate,
		worst,
		speed,
		after.x - before.x,
		speed,
	)
	expect(worst < 0.1, "loose %d: speed changes by %v between frames", rate, worst)
	expect(drifter.still == 0, "loose %d: %d frames without movement", rate, drifter.still)
	expect(
		distance(jumper, {500, 20, 20}) < 0.01,
		"loose %d: teleported part ended up at %v",
		rate,
		jumper,
	)
	expect(
		after.x - before.x > speed * 0.9 && after.z - before.z > 5.5,
		"loose %d: a nudged part must keep moving, went %v",
		rate,
		datatypes.Vec3_Subtract(after, before),
	)
	ok, err := vm.Run(
		&w.script_vm,
		`
assert((workspace.Grabbed.Position - _G.grab).Magnitude < 1e-4, "an anchored part must stay where a script put it")
assert(_G.clockError < 1e-4, "game time must follow the frames, off by " .. _G.clockError)
`,
		"check",
	)
	if !ok {expect(false, "loose %d: %s", rate, err); delete(err)}
}

// Cloth fixed to the character must stay on it.
cape :: proc(rate: int) {
	w := world_make(true)
	defer world_destroy(w)
	world_add_player(w)
	run_script(
		&w.script_vm,
		`
local root = game.Players.LocalPlayer.Character.RootPart
local left, right = Instance.new("Attachment", root), Instance.new("Attachment", root)
left.Position, right.Position = Vector3.new(-1, 1, 1), Vector3.new(1, 1, 1)
local cloth = Instance.new("Cloth", workspace)
cloth.Name = "Cape"
cloth.Attachment0, cloth.Attachment1 = left, right
assert(game:GetService("CharacterService"):SetMoveDirection(Vector3.new(1, 0, 0)))
`,
	)
	for _ in 0 ..< rate {world_frame(w, 1.0 / f32(rate))}
	workspace := services.Ensure_Service(&w.env.services, "Workspace")
	cloth := cast(^classes.Cloth)classes.Find_First_Child(workspace, "Cape")
	low, high := math.F64_MAX, -math.F64_MAX
	for _ in 0 ..< rate {
		world_frame(w, 1.0 / f32(rate))
		offset := f64(cloth.particles[0].position.x) + cloth.simulation_origin.x - root_shown(w).x
		low, high = min(low, offset), max(high, offset)
	}
	fmt.printfln("cape     %3d fps         slides %.4f studs on a walking character", rate, high - low)
	expect(high - low < 0.01, "cape %d: slides %v studs", rate, high - low)
}

distance :: proc(a, b: datatypes.Vector3) -> f64 {
	return datatypes.Vec3_Magnitude(datatypes.Vec3_Subtract(a, b))
}

main :: proc() {
	for rate in RATES {walk(rate, false)}
	for rate in ([?]int{60, 144, 240}) {walk(rate, true)}
	for steps in ([?]int{15, 100, 480}) {walk(144, true, steps)}
	for rate in ([?]int{45, 144}) {loose(rate)}
	for rate in ([?]int{60, 144, 240}) {cape(rate)}
	for rate in ([?]int{30, 60, 144, 240}) {riding(rate, false)}
	riding(144, true)
	for rate in ([?]int{30, 60, 144, 240}) {
		speed := turning(rate)
		fmt.printfln("turning  %3d fps         speed %6.2f while a script turns the character", rate, speed)
		expect(abs(speed - 16) < 0.3, "turning %d: speed %v", rate, speed)
	}
	reference := physics(60, false)
	for rate in RATES {
		result := physics(rate, false)
		worst, worst_index := f64(0), 0
		for position, i in result {
			d := distance(position, reference[i])
			if d > worst {worst, worst_index = d, i}
		}
		fmt.printfln(
			"physics  %3d fps         furthest from the 60 fps result: %8.4f studs (%s)",
			rate,
			worst,
			PHYSICS_PARTS[worst_index],
		)
		expect(worst < 1e-4, "physics %d: %s ends %v studs away", rate, PHYSICS_PARTS[worst_index], worst)
	}
	for rate in ([?]int{45, 144}) {
		result := physics(rate, true)
		worst := f64(0)
		for position, i in result {worst = max(worst, distance(position, reference[i]))}
		fmt.printfln("physics  %3d fps uneven  furthest from the 60 fps result: %8.4f studs", rate, worst)
		expect(worst < 1e-4, "physics %d uneven: ends %v studs away", rate, worst)
	}
	{
		result := physics(144, true, visible = true)
		worst := f64(0)
		for position, i in result {worst = max(worst, distance(position, reference[i]))}
		fmt.printfln("physics  144 fps uneven, on screen with queries: %8.4f studs", worst)
		expect(worst < 1e-4, "physics on screen: ends %v studs away", worst)
	}
	if failures > 0 {
		fmt.eprintfln("%d checks failed", failures)
		os.exit(1)
	}
	fmt.println("FRAME_RATE_SMOKE_PASSED")
}
