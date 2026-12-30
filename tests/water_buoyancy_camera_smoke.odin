package main

import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(v, source, "water_buoyancy_camera_smoke")
	assert(ok, err)
}
step :: proc(env: ^engine_runtime.Environment, v: ^vm.VM, frames: int) {
	for _ in 0 ..< frames {engine_runtime.Environment_Render_Step(env, v, 1.0 / 60.0)}
}

main :: proc() {
	v := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &v)
	defer {vm.Close(&v); engine_runtime.Environment_Destroy(&env)}
	run(
		&v,
		`
workspace.FallHeightEnabled = false
pool = Instance.new("Part",workspace)
pool.Name = "Pool"; pool.Anchored = true
pool.Material = Enum.Material.Water
pool.Size = Vector3.new(80,20,80); pool.CFrame = CFrame.new(0,-6,0)
floating = Instance.new("Part",workspace)
floating.Anchored = false
floating.Size = Vector3.new(2,2,2); floating.CFrame = CFrame.new(0,-1,0)
wood = Instance.new("Part",workspace); wood.Material = Enum.Material.Wood
wood.Anchored = false
wood.Size = Vector3.new(2,2,2); wood.CFrame = CFrame.new(-5,-1,0)
metal = Instance.new("Part",workspace); metal.Material = Enum.Material.Metal
metal.Anchored = false
metal.Size = Vector3.new(2,2,2); metal.CFrame = CFrame.new(5,-1,0)
customFloat = Instance.new("Part",workspace); customFloat.Material = Enum.Material.Metal
customFloat.Anchored = false
customFloat.Size = Vector3.new(2,2,2); customFloat.CFrame = CFrame.new(8,-1,0)
dry = Instance.new("Part",workspace)
dry.Anchored = false
dry.Size = Vector3.new(2,2,2); dry.CFrame = CFrame.new(100,20,0)
fixed = Instance.new("Part",workspace); fixed.Anchored = true; fixed.CFrame = CFrame.new(10,-1,0)
splashing = Instance.new("Part",workspace)
splashing.Anchored = false
splashing.Size = Vector3.new(2,2,2); splashing.CFrame = CFrame.new(15,12,0)
`,
	)
	physics := cast(^services.Physics)services.Ensure_Service(&env.services, "Physics")
	workspace := services.Ensure_Service(&env.services, "Workspace")
	services.Physics_Synchronize(physics, workspace)
	run(&v, "customFloat.CustomPhysicalProperties = PhysicalProperties.new(0.25, 0.3, 0.5, 1, 1)")
	services.Physics_Synchronize(physics, workspace)
	run(&v, "splashing.Velocity = Vector3.new(0,-25,0)")
	run(
		&v,
		`assert(customFloat.Mass < floating.Mass, "custom density was not applied to body mass")`,
	)
	water := services.Water_Context_Create(physics)
	wet, _ := services.Water_Submersion(&water, {0, -1, 0}, 1)
	assert(wet > 0.99, "submerged object not recognized")
	outside, _ := services.Water_Submersion(&water, {100, -1, 0}, 1)
	below, _ := services.Water_Submersion(&water, {0, -30, 0}, 1)
	assert(outside == 0 && below == 0, "water force escaped its volume")
	services.Water_Context_Destroy(&water)
	step(&env, &v, 20)
	assert(
		services.Water_Splash_Count(physics) > 0,
		"fast-moving body entering water did not create a splash event",
	)
	event, has_event := services.Water_Splash_Last(physics)
	assert(
		has_event && event.strength > 0 && abs(event.x - 15) < 1 && abs(event.z) < 1,
		"water splash event did not preserve the impact location/strength",
	)
	// Floating bodies keep bobbing and can splash again, so check every event's age.
	for _ in 0 ..< 220 {
		step(&env, &v, 1)
		now := services.Water_Time(env.services.data_model)
		for splash in physics.water_splashes[:physics.water_splash_count] {
			assert(
				now - splash.time < services.WATER_SPLASH_LIFETIME + 1.0 / 60.0,
				"expired water splash events were not removed after their lifetime",
			)
			assert(
				now - event.time < services.WATER_SPLASH_LIFETIME + 1.0 / 60.0 || splash != event,
				"the first splash outlived its lifetime",
			)
		}
	}
	run(
		&v,
		`
assert(floating.Position.Y > 1 and floating.Position.Y < 6, "body did not rise and float: "..tostring(floating.Position.Y))
assert(wood.Position.Y > floating.Position.Y, "wood did not float higher than plastic")
assert(customFloat.Position.Y > floating.Position.Y, "low-density custom metal did not float higher than plastic")
assert(metal.Position.Y < -16, "metal did not sink through the water")
assert(dry.Position.Y < 0,"dry body did not fall normally")
assert(fixed.CFrame.Position.Y == -1,"anchored body moved")
assert(pool.CFrame.Position.Y == -6,"water volume moved")
`,
	)
	step(&env, &v, 240)
	run(
		&v,
		`assert(floating.Position.Y > 1 and floating.Position.Y < 6,"buoyancy became unstable")`,
	)
	assert(
		services.Water_Splash_Count(physics) == 0,
		"splash events must be gone once the water has settled",
	)

	for i in 0 ..< 20 {
		x, z, t := f32(i) * 1.7, f32(i) * (-0.9), f32(i) * 0.2
		displacement := datatypes.Water_Wave_Displacement(x, z, t, 1, 1, 1, 1, 6)
		h := datatypes.Water_Wave_Height(
			x + f32(displacement.x),
			z + f32(displacement.z),
			t,
			1,
			1,
			1,
			1,
			6,
		)
		assert(abs(f64(h) - displacement.y) < 0.0001, "wave sampler missed displaced crest")
		_, velocity := datatypes.Water_Wave_Sample(x, z, t, 1, 1, 1, 1, 6)
		derivative :=
			(datatypes.Water_Wave_Height(x, z, t + 0.001, 1, 1, 1, 1, 6) -
				datatypes.Water_Wave_Height(x, z, t - 0.001, 1, 1, 1, 1, 6)) /
			0.002
		assert(abs(velocity - derivative) < 0.002, "wave velocity did not match moving surface")
	}
	assert(
		abs(
			datatypes.Water_Wave_Height(3, 4, 0, 1, 1, 1, 1, 6) -
			datatypes.Water_Wave_Height(3, 4, 2, 1, 1, 1, 1, 6),
		) >
		0.01,
	)


	run(
		&v,
		`
pool:Destroy(); floating:Destroy(); wood:Destroy(); metal:Destroy(); customFloat:Destroy(); dry:Destroy(); fixed:Destroy(); splashing:Destroy()
local terrain = game:GetService("Terrain")
terrain:FillBlock(CFrame.new(0,6,8),Vector3.new(24,24,4),Enum.Material.Rock)
`,
	)
	camera := classes.Camera_Init()
	camera.viewport_width = 800; camera.viewport_height = 600
	resolved := services.camera_resolve_obstruction(
		env.services.data_model,
		&camera,
		{0, 6, 0},
		{0, 6, 16},
	)
	fmt.println("Terrain camera resolved:", resolved)
	assert(resolved.z > 0 && resolved.z < 7, "camera clipped through terrain")
	free := services.camera_resolve_obstruction(
		env.services.data_model,
		&camera,
		{50, 6, 0},
		{50, 6, 16},
	)
	assert(abs(free.z - 16) < 0.0001, "camera shortened an unobstructed orbit")

	run(
		&v,
		`
local terrain = game:GetService("Terrain")
terrain:Clear()
for x=-3,3 do for z=-3,3 do for y=-3,1 do terrain:SetWaterCell(x,y,z) end end end
floating = Instance.new("Part",workspace)
floating.Anchored = false
floating.Size = Vector3.new(2,2,2); floating.CFrame = CFrame.new(2,-2,2)
`,
	)
	water = services.Water_Context_Create(physics)
	assert(
		services.Water_Point_Is_Wet(&water, {2, -2, 2}) &&
		!services.Water_Point_Is_Wet(&water, {2, 20, 2}),
		"terrain water camera boundary was incorrect",
	)
	services.Water_Context_Destroy(&water)
	step(&env, &v, 240)
	run(
		&v,
		`assert(floating.Position.Y > 3 and floating.Position.Y < 8,"terrain water did not float body: "..tostring(floating.Position.Y))`,
	)


	run(
		&v,
		`
game:GetService("Terrain"):Clear(); floating:Destroy()
pool = Instance.new("Part",workspace); pool.Anchored = true; pool.Material = Enum.Material.Water
pool.Size = Vector3.new(80,20,80); pool.CFrame = CFrame.new(0,-6,0)
character = Instance.new("CharacterModel",workspace)
local root = Instance.new("Part",character); root.Name = "HumanoidRootPart"
root.Size = Vector3.new(2,5,2); root.CFrame = CFrame.new(0,-2,0); root.Anchored = true
`,
	)
	vm.GetGlobal(v.L, "character")
	character := cast(^classes.CharacterModel)classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	classes.CharacterController_Build(&env.classes, v.L, character)
	cc := classes.CharacterController_From_Model(character)
	services.Physics_Synchronize(physics, workspace)
	spawn_splash_count := services.Water_Splash_Count(physics)
	for _ in 0 ..< 240 {
		services.CharacterController_Tick(cc, physics, v.L, 1.0 / 60.0)
		step(&env, &v, 1)
	}
	root := classes.CharacterModel_Root(character)
	fmt.println("Floating character height:", root.cframe.y)
	assert(root.cframe.y > 1 && root.cframe.y < 6, "character did not rise and float")
	assert(
		services.Water_Splash_Count(physics) <= spawn_splash_count,
		"character spawned underwater and incorrectly generated an entry splash",
	)

	run(
		&v,
		`
 splashCharacter = Instance.new("CharacterModel", workspace)
local splashRoot = Instance.new("Part", splashCharacter)
splashRoot.Name = "HumanoidRootPart"
splashRoot.Size = Vector3.new(2, 5, 2)
splashRoot.CFrame = CFrame.new(12, 12, 0)
splashRoot.Anchored = true
`,
	)
	vm.GetGlobal(v.L, "splashCharacter")
	splash_character := cast(^classes.CharacterModel)classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	classes.CharacterController_Build(&env.classes, v.L, splash_character)
	splash_cc := classes.CharacterController_From_Model(splash_character)
	services.Physics_Synchronize(physics, workspace)
	before_character_impact := services.Water_Splash_Count(physics)
	for _ in 0 ..< 60 {
		services.CharacterController_Tick(splash_cc, physics, v.L, 1.0 / 60.0)
		step(&env, &v, 1)
	}
	assert(
		services.Water_Splash_Count(physics) > before_character_impact,
		"falling character entering water did not create a splash event",
	)
	character_splash, has_character_splash := services.Water_Splash_Last(physics)
	assert(
		has_character_splash && abs(character_splash.x - 12) < 1 && abs(character_splash.z) < 1,
		"character splash event did not preserve the impact position",
	)

	run(
		&v,
		`
local water = Instance.new("Water", workspace)
water.Strength = 0
local aero = game:GetService("Aerodynamics")
assert(aero.WaterDensity == 1)
assert(not pcall(function() aero.WaterDensity = 0 / 0 end))
aero.WaterDensity = 1.25
assert(aero.WaterDensity == 1.25)
aero:ResetToDefaults()
assert(aero.WaterDensity == 1 and not aero.Enabled)

local hull = Instance.new("Part", workspace)
hull.Name = "SealedHull"
hull.Anchored = false
hull.Material = Enum.Material.Metal
hull.Size = Vector3.new(4, 0.5, 4)
hull.CFrame = CFrame.new(14, -10, 0) * CFrame.Angles(0, math.pi / 4, 0)
local cabin = Instance.new("WaterCompartment", hull)
cabin.Name = "Cabin"
cabin.Size = Vector3.new(4, 4, 4)
cabin.CFrame = CFrame.new(0, 2.25, 0)
assert(cabin.Sealed and not pcall(function() cabin.Size = Vector3.new(0, 1, 1) end))

local flooded = hull:Clone()
assert(flooded.Cabin.CFrame == cabin.CFrame and flooded.Cabin.Size == cabin.Size)
flooded.Name = "FloodedHull"
flooded.CFrame = CFrame.new(24, -10, 0)
flooded.Cabin.Sealed = false
flooded.Parent = workspace

local neutral = hull:Clone()
neutral.Name = "NeutralHull"
neutral.CFrame = CFrame.new(-14, -10, 0)
local height = neutral.Mass / 16 - 0.5
neutral.Cabin.Size = Vector3.new(4, height, 4)
neutral.Cabin.CFrame = CFrame.new(0, (height + 0.5) / 2, 0)
neutral.Parent = workspace

local meshHull = hull:Clone()
meshHull.Name = "MeshHull"
meshHull.CFrame = CFrame.new(-24, -10, 0)
meshHull.Cabin.MeshId = "tests/fixtures/water_compartment_l.ply"
assert(meshHull.Cabin.MeshIndex == 0)
assert(not pcall(function() meshHull.Cabin.MeshIndex = -1 end))
local copy = meshHull.Cabin:Clone()
assert(copy.MeshId == meshHull.Cabin.MeshId)
copy:Destroy()
meshHull.Parent = workspace

rotatedMeshHull = meshHull:Clone()
rotatedMeshHull.Name = "RotatedMeshHull"
rotatedMeshHull.Anchored = true
rotatedMeshHull.CFrame = CFrame.new(33, -8, 0) * CFrame.Angles(0.6, 0.3, 0.4)
rotatedMeshHull.Cabin.CFrame = CFrame.new()
rotatedMeshHull.Parent = workspace
`,
	)
	water = services.Water_Context_Create(physics)
	dry_cabin, _ := services.Water_Submersion(&water, {14, -7.75, 0}, 1)
	open_cabin, _ := services.Water_Submersion(&water, {24, -7.75, 0}, 1)
	at_edge, _ := services.Water_Submersion(&water, {14, -5.75, 0}, 1)
	next_to_hull, _ := services.Water_Submersion(&water, {17, -7.75, 0}, 1)
	assert(dry_cabin == 0 && open_cabin > 0.99 && next_to_hull > 0.99)
	assert(abs(at_edge - 0.5) < 0.001, "water outside the compartment was removed")
	assert(!services.Water_Point_Is_Wet(&water, {-25, -7.75, 1}), "closed mesh interior got wet")
	assert(
		services.Water_Point_Is_Wet(&water, {-23, -7.75, 1}),
		"concave notch was treated as sealed",
	)
	mesh_edge, _ := services.Water_Submersion(&water, {-25, -5.75, 1}, 1)
	assert(abs(mesh_edge - 0.5) < 0.001, "mesh sealed water above its roof")
	assert(
		!services.Water_Point_Is_Wet(&water, {-23, 4.01, 1}) &&
		!services.Water_Point_Is_Wet(&water, {-23, -16.01, 1}),
		"water camera check escaped the pool",
	)
	vm.GetGlobal(v.L, "rotatedMeshHull")
	rotated := cast(^classes.Part)classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	assert(rotated != nil)
	rotated_interior := datatypes.CFrame_Mul_Vector3(rotated.cframe, {-1, 0.5, 1})
	rotated_notch := datatypes.CFrame_Mul_Vector3(rotated.cframe, {1, 0.5, 1})
	assert(
		!services.Water_Point_Is_Wet(&water, rotated_interior) &&
		services.Water_Point_Is_Wet(&water, rotated_notch),
		"mesh exclusion did not follow the rotated hull",
	)
	services.Water_Context_Destroy(&water)
	step(&env, &v, 60)
	run(
		&v,
		`
assert(workspace.SealedHull.Position.Y > -8, "sealed hull did not rise")
assert(workspace.FloodedHull.Position.Y < -15, "flooded hull did not sink")
assert(math.abs(workspace.NeutralHull.Position.Y + 10) < 0.05, "neutral hull changed depth")
assert(workspace.MeshHull.Position.Y < -11, "mesh hull displaced its bounding box instead of its interior")
`,
	)
	run(&v, `workspace.NeutralHull.Cabin.Sealed = false`)
	water = services.Water_Context_Create(physics)
	reopened, _ := services.Water_Submersion(&water, {-14, -8, 0}, 1)
	assert(reopened > 0.99, "opened cabin still excluded water")
	services.Water_Context_Destroy(&water)
	step(&env, &v, 45)
	run(&v, `assert(workspace.NeutralHull.Position.Y < -15, "opened hull retained buoyancy")`)
	fmt.println("WATER_BUOYANCY_CAMERA_SMOKE_PASSED")
}
