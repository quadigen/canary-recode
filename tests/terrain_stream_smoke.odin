package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

World :: struct {
	v:       vm.VM,
	env:     engine_runtime.Environment,
	terrain: ^services.Terrain,
	physics: ^services.Physics,
	camera:  classes.Camera,
	view:    classes.Renderer_Object,
}

start :: proc() -> ^World {
	world := new(World)
	world.v = vm.New()
	engine_runtime.Environment_Init(&world.env, &world.v)
	world.terrain = cast(^services.Terrain)services.Ensure_Service(&world.env.services, "Terrain")
	world.physics = cast(^services.Physics)services.Ensure_Service(&world.env.services, "Physics")
	world.camera = classes.Camera_Init()
	world.view.ActiveCamera = &world.camera
	return world
}

run :: proc(world: ^World, source, name: string) {
	previous := vm.GetThreadSecurityCapabilities(world.v.L)
	vm.SetThreadSecurityCapabilities(world.v.L, vm.THREAD_SECURITY_ALL)
	defer vm.SetThreadSecurityCapabilities(world.v.L, previous)
	ok, err := vm.Run(&world.v, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("terrain stream smoke failed")
	}
	fmt.println("PASS ", name)
}

settle :: proc(world: ^World) {
	world.terrain.stream.refresh = true
	started := time.tick_now()
	quiet := 0
	for quiet < 20 {
		services.terrain_begin_frame(world.terrain)
		services.terrain_stream_step(world.terrain, &world.view)
		services.terrain_end_frame(world.terrain)
		services.Physics_Synchronize_Terrain(world.physics)
		idle :=
			services.terrain_stream_queued(world.terrain) == 0 &&
			!world.terrain.stream.refresh
		quiet = quiet + 1 if idle else 0
		assert(time.tick_since(started) < 25 * time.Second, "the ground did not settle")
		time.sleep(time.Millisecond)
	}
}

main :: proc() {
	_ = os.make_directory("build")
	world := start()
	run(
		world,
		`
local T = game:GetService("Terrain")
T:StartStreaming({ seed = 77, radius = 300, viewDistance = 6000 })
assert(T.IsStreaming and T:CountCells() == 0)
`,
		"start",
	)
	height, _ := services.Terrain_Stream_Height(world.terrain, 0, 0)
	world.camera.CFrame.y = f64(height) + 5
	settle(world)
	assert(len(world.terrain.chunks) == 0, "a streamed world must hold no voxels")
	patches := len(world.physics.terrain_bodies)
	assert(patches > 8 && patches == len(world.terrain.stream.patches))
	run(
		world,
		`
local T = game:GetService("Terrain")
assert(T:IsStreamReady(Vector3.zero) and not T:IsStreamReady(Vector3.new(50000, 0, 0)))
for x = -90, 90, 45 do
	for z = -90, 90, 45 do
		local top = T:GetStreamHeight(x, z)
		local hit = workspace:Raycast(Vector3.new(x, top + 100, z), Vector3.new(0, -200, 0))
		assert(hit and math.abs(hit.Position.Y - top) < 1.5, x .. "," .. z .. " has no matching collision")
		assert(hit.Material ~= Enum.Material.Air, "the ground lost its material")
	end
end
local top = T:GetStreamHeight(0, 0)
local region = Region3.new(Vector3.new(-8, top - 40, -8), Vector3.new(8, top + 24, 8)):ExpandToGrid(4)
local _, filled = T:ReadVoxels(region, 4)
assert(filled[1][1][1] == 1 and filled[1][#filled[1]][1] == 0, "ReadVoxels must see the ground")
`,
		"collision, material and reads match the height",
	)

	run(
		world,
		`
local T = game:GetService("Terrain")
top = T:GetStreamHeight(0, 0)
hillTop = T:GetStreamHeight(80, 0)
T:FillBall(Vector3.new(0, top, 0), 16, Enum.Material.Air)
T:FillBall(Vector3.new(80, hillTop, 0), 16, Enum.Material.Brick)
assert(T:GetStreamHeight(0, 0) < top - 12 and T:GetStreamHeight(80, 0) > hillTop + 12)
`,
		"dig",
	)
	settle(world)
	assert(len(world.terrain.chunks) == 0 && len(world.terrain.stream.edits) > 0, "digging must change the height map")
	run(
		world,
		`
local T = game:GetService("Terrain")
local function hit(x) return workspace:Raycast(Vector3.new(x, hillTop + 150, 0), Vector3.new(0, -400, 0)) end
assert(math.abs(hit(0).Position.Y - T:GetStreamHeight(0, 0)) < 1.5, "the hole is still blocked")
assert(math.abs(hit(80).Position.Y - T:GetStreamHeight(80, 0)) < 1.5, "the mound has no collision")
assert(hit(80).Material == Enum.Material.Brick, "the mound lost its material")
assert(game:GetService("ExportService"):ExportToFileSync("build/terrain-stream-smoke.kine"))
`,
		"a dug hole is open",
	)

	world.camera.CFrame.x = 9000
	height, _ = services.Terrain_Stream_Height(world.terrain, 9000, 0)
	world.camera.CFrame.y = f64(height) + 5
	settle(world)
	assert(len(world.physics.terrain_bodies) < patches * 2, "old collision must be released")

	loaded := start()
	data, err := serializer.Read_File_Data("build/terrain-stream-smoke.kine")
	assert(serializer.Error_Is_None(err))
	assert(services.Restore_Map(&loaded.env.services, loaded.v.L, data, "terrain-stream-smoke.kine"))
	delete(data)
	height, _ = services.Terrain_Stream_Height(loaded.terrain, 0, 0)
	loaded.camera.CFrame.y = f64(height) + 5
	settle(loaded)
	run(
		loaded,
		`
local T = game:GetService("Terrain")
assert(T.IsStreaming)
local dug, raised = T:GetStreamHeight(0, 0), T:GetStreamHeight(80, 0)
local hit = workspace:Raycast(Vector3.new(80, raised + 50, 0), Vector3.new(0, -100, 0))
assert(hit and hit.Material == Enum.Material.Brick and math.abs(hit.Position.Y - raised) < 1.5, "the saved mound did not come back")
T:StopStreaming()
assert(not T.IsStreaming and T:GetStreamHeight(0, 0) == nil)
T:StartStreaming({ seed = 77, caves = true })
assert(T:CountCells() == 0 and T:GetStreamHeight(0, 0) > dug + 12 and T:GetStreamHeight(80, 0) < raised - 12, "a new world kept old edits")
T:SetVoxel(2, 150, 2, 1, Enum.Material.Brick)
`,
		"an endless world saves with its edits",
	)
	brick, found_brick := services.Terrain_Get_Cell(loaded.terrain, 2, 150, 2)
	assert(found_brick && brick.material == .Brick)

	bytes: [dynamic]u8
	defer delete(bytes)
	services.encode_terrain_stream(&bytes, loaded.terrain)
	reader := services.Replication_Reader {
		data  = bytes[1:],
		valid = true,
	}
	config, active, ok := services.decode_terrain_stream(&reader)
	assert(ok && active && reader.offset == len(reader.data))
	assert(config.gen.seed == 77 && !config.gen.caves && config.gen.biomes)

	run(
		loaded,
		`
local T = game:GetService("Terrain")
T:Clear()
assert(not T.IsStreaming)
T:SetVoxel(2, 150, 2, 1, Enum.Material.Brick)
`,
		"voxels still work without streaming",
	)
	snapshot: services.Terrain
	snapshot.chunks = make(map[services.Terrain_Chunk_Key]^services.Terrain_Chunk)
	services.terrain_snapshot_neighborhood(loaded.terrain, &snapshot, {0, 9, 0})
	services.terrain_set_cell(loaded.terrain, 2, 150, 2, 0, 0, .Air)
	before, still_there := services.terrain_get_cell(&snapshot, 2, 150, 2)
	assert(still_there && before.material == .Brick, "edits must not leak into a mesh snapshot")
	services.terrain_release_snapshot(&snapshot)
	fmt.println("TERRAIN_STREAM_SMOKE_PASSED")
}
