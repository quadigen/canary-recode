package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:math"
import "core:time"

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.Run(v, source, "terrain_stream_smoke")
	assert(ok, err)
}

settle :: proc(terrain: ^services.Terrain, view: ^classes.Renderer_Object) -> int {
	started := time.tick_now()
	steps := 0
	terrain.stream.refresh = true
	for {
		services.terrain_begin_frame(terrain)
		services.terrain_stream_step(terrain, view)
		services.terrain_end_frame(terrain)
		steps += 1
		if services.terrain_stream_queued(terrain) == 0 && !terrain.stream.refresh {return steps}
		assert(time.tick_since(started) < 60 * time.Second, "terrain streaming did not settle")
		time.sleep(time.Millisecond)
	}
}

ground_y :: proc(terrain: ^services.Terrain, x, z: int) -> f32 {
	for y := 200; y > -60; y -= 1 {
		below := services.terrain_occupancy(terrain, x, y, z)
		above := services.terrain_occupancy(terrain, x, y + 1, z)
		if below >= 0.5 && above < 0.5 {
			return (f32(y) + (below - 0.5) / (below - above)) * terrain.voxel_size
		}
	}
	return -math.INF_F32
}

main :: proc() {
	v := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &v)
	defer {vm.Close(&v); engine_runtime.Environment_Destroy(&environment)}
	terrain := cast(^services.Terrain)services.Ensure_Service(&environment.services, "Terrain")
	physics := cast(^services.Physics)services.Ensure_Service(&environment.services, "Physics")
	camera := classes.Camera_Init()
	view := classes.Renderer_Object {
		ActiveCamera = &camera,
	}

	run(
		&v,
		`
local terrain = game:GetService("Terrain")
assert(not terrain.IsStreaming)
assert(terrain:GetStreamHeight(0, 0) == nil)
assert(not pcall(function() terrain.ViewDistance = 100 end))
terrain:StartStreaming({seed = 77, radius = 300, viewDistance = 6000, caves = false, overhangs = false})
assert(terrain.IsStreaming and terrain.StreamingRadius == 300 and terrain.ViewDistance == 6000)
assert(type(terrain:GetStreamHeight(0, 0)) == "number")
assert(not terrain:IsStreamReady(Vector3.zero))
assert(not pcall(function() terrain.ViewDistance = 0/0 end))
`,
	)

	settle(terrain, &view)
	loaded := len(terrain.stream.columns)
	assert(loaded > 60 && len(terrain.stream.regions) > 4)
	for sample in ([?][2]int{{3, 5}, {-20, 11}, {30, -28}, {-45, -45}}) {
		expected, _ := services.Terrain_Stream_Height(
			terrain,
			f32(sample.x) * terrain.voxel_size,
			f32(sample.y) * terrain.voxel_size,
		)
		found := ground_y(terrain, sample.x, sample.y)
		assert(
			abs(expected - found) < terrain.voxel_size * 0.5,
			fmt.tprintf("surface mismatch %v expected %f found %f", sample, expected, found),
		)
	}

	run(
		&v,
		`
local terrain = game:GetService("Terrain")
terrain:SetVoxel(2, 150, 2, 1, Enum.Material.Brick)
terrain:SetVoxel(4000, 100, 4000, 1, Enum.Material.Wood)
terrain:FillBall(Vector3.new(20000, 0, 20000), 12, Enum.Material.Air)
`,
	)
	far_edit := terrain.stream.edits[{4000 / 16, 4000 / 16}]
	assert(len(far_edit) == 1, "an edit outside the loaded area must be remembered")

	y, _ := services.Terrain_Stream_Height(terrain, 0, 0)
	camera.CFrame.y = f64(y) + 5
	terrain.stream.refresh = true
	settle(terrain, &view)
	started := time.tick_now()
	for physics.terrain_version != terrain.geometry_version || physics.terrain_job != nil {
		services.Physics_Synchronize_Terrain(physics)
		assert(time.tick_since(started) < 20 * time.Second, "streamed collision did not settle")
		time.sleep(time.Millisecond)
	}
	bodies := len(physics.terrain_bodies)
	assert(bodies > 4, "terrain near the focus needs collision")
	for key in physics.terrain_bodies {
		assert(services.terrain_stream_chunk_distance(terrain, key) <= 256)
	}

	cells := 0
	for trip in 1 ..= 4 {
		camera.CFrame.x = f64(trip) * 4000
		camera.CFrame.z = f64(trip) * 4000
		steps := settle(terrain, &view)
		services.Physics_Synchronize_Terrain(physics)
		assert(
			len(terrain.stream.columns) < loaded * 2,
			fmt.tprintf("columns leaked: %d", len(terrain.stream.columns)),
		)
		assert(len(terrain.lod_keys) == len(terrain.chunks))
		cells = services.Terrain_Cell_Count(terrain)
		fmt.printfln(
			"trip %d steps=%d columns=%d chunks=%d cells=%d",
			trip,
			steps,
			len(terrain.stream.columns),
			len(terrain.chunks),
			cells,
		)
	}
	wood, found_wood := services.Terrain_Get_Cell(terrain, 4000, 100, 4000)
	assert(found_wood && wood.material == .Wood, "a remote edit must appear once its area loads")
	_, stale := services.Terrain_Get_Cell(terrain, 2, 150, 2)
	assert(!stale, "distant voxels must be released")

	camera.CFrame.x, camera.CFrame.z = 0, 0
	settle(terrain, &view)
	brick, found_brick := services.Terrain_Get_Cell(terrain, 2, 150, 2)
	assert(found_brick && brick.material == .Brick, "an edit must survive its area unloading")

	bytes: [dynamic]u8
	defer delete(bytes)
	services.encode_terrain_stream(&bytes, terrain)
	reader := services.Replication_Reader {
		data  = bytes[1:],
		valid = true,
	}
	config, active, ok := services.decode_terrain_stream(&reader)
	assert(ok && active && reader.offset == len(reader.data))
	assert(config.gen.seed == 77 && !config.gen.caves && config.gen.biomes)
	assert(config.radius == 300 && config.view_distance == 6000)

	shared := services.terrain_get_or_create_chunk(terrain, {0, 9, 0})
	assert(shared.data != nil)
	snapshot: services.Terrain
	snapshot.chunks = make(map[services.Terrain_Chunk_Key]^services.Terrain_Chunk)
	services.terrain_snapshot_neighborhood(terrain, &snapshot, {0, 9, 0})
	services.terrain_set_cell(terrain, 2, 150, 2, 0, 0, .Air)
	before, still_there := services.terrain_get_cell(&snapshot, 2, 150, 2)
	assert(still_there && before.material == .Brick, "edits must not leak into a mesh snapshot")
	services.terrain_release_snapshot(&snapshot)

	run(
		&v,
		`
local terrain = game:GetService("Terrain")
terrain:StopStreaming()
assert(not terrain.IsStreaming and terrain:CountCells() > 0)
terrain:StartStreaming({detail = "lowpoly"})
terrain:Clear()
assert(not terrain.IsStreaming and terrain:CountCells() == 0)
terrain:StartStreaming()
`,
	)
	fmt.printfln("TERRAIN_STREAM_SMOKE_PASSED bodies=%d", bodies)
}
