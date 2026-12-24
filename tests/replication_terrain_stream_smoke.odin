package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

Side :: struct {
	v:       vm.VM,
	env:     engine_runtime.Environment,
	terrain: ^services.Terrain,
}

run :: proc(side: ^Side, source: string) {
	ok, err := vm.Run(&side.v, source, "replication_terrain_stream_smoke")
	assert(ok, err)
}

start :: proc(side: ^Side, role: target.Mode) {
	side.v = vm.New()
	engine_runtime.Environment_Init(&side.env, &side.v, nil, role)
	side.terrain = cast(^services.Terrain)services.Ensure_Service(&side.env.services, "Terrain")
}

wait_for :: proc(server, client: ^Side, label: string, done: proc(server, client: ^Side) -> bool) {
	started := time.tick_now()
	for !done(server, client) {
		engine_runtime.Environment_Render_Step(&server.env, &server.v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client.env, &client.v, 1.0 / 60.0)
		services.Terrain_Process_Background(server.terrain)
		services.Terrain_Process_Background(client.terrain)
		assert(time.tick_since(started) < 25 * time.Second, label)
		time.sleep(time.Millisecond)
	}
	fmt.println("PASS ", label)
}

cell_is :: proc(side: ^Side, x, y, z: int, material: string) -> bool {
	cell, found := services.Terrain_Get_Cell(side.terrain, x, y, z)
	return found && cell.occupancy > 0.9 && fmt.tprint(cell.material) == material
}

main :: proc() {
	server, client := new(Side), new(Side)
	start(server, .Server)
	start(client, .Client)
	run(
		server,
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39483))
local terrain = game:GetService("Terrain")
terrain:StartStreaming({seed = 991, radius = 256, viewDistance = 3000, caves = false})
terrain:SetVoxel(3, 160, 3, 1, Enum.Material.Brick)
terrain:SetVoxel(30000, 160, 3, 1, Enum.Material.Wood)
`,
	)
	run(client, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39483))`)

	wait_for(server, client, "a client receives the streamed world", proc(server, client: ^Side) -> bool {
		return client.terrain.stream != nil && cell_is(client, 3, 160, 3, "Brick")
	})
	assert(client.terrain.stream.config.gen.seed == 991)
	assert(client.terrain.stream.config.view_distance == 3000)
	assert(len(client.terrain.stream.edits) == 2, "only edits may be sent")
	wait_for(server, client, "both sides finish generating", proc(server, client: ^Side) -> bool {
		return(
			services.terrain_stream_queued(server.terrain) == 0 &&
			services.terrain_stream_queued(client.terrain) == 0 \
		)
	})
	compared := 0
	for x := -40; x <= 40; x += 7 {
		for z := -40; z <= 40; z += 7 {
			for y in -10 ..= 60 {
				a, found_a := services.Terrain_Get_Cell(server.terrain, x, y, z)
				b, found_b := services.Terrain_Get_Cell(client.terrain, x, y, z)
				assert(found_a == found_b && a == b, "generated terrain must match on both sides")
				if found_a {compared += 1}
			}
		}
	}
	assert(compared > 100)

	run(server, `game:GetService("Terrain"):SetVoxel(5, 160, 5, 1, Enum.Material.Slate)`)
	wait_for(server, client, "a live edit reaches the client", proc(server, client: ^Side) -> bool {
		return cell_is(client, 5, 160, 5, "Slate")
	})
	assert(client.terrain.stream != nil && cell_is(client, 3, 160, 3, "Brick"))

	run(server, `game:GetService("Terrain"):Clear()`)
	wait_for(server, client, "clearing ends streaming on the client", proc(server, client: ^Side) -> bool {
		return client.terrain.stream == nil && services.Terrain_Cell_Count(client.terrain) == 0
	})
	fmt.printfln("REPLICATION_TERRAIN_STREAM_PASSED compared=%d", compared)
}
