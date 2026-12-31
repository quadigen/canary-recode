package main

import assetstore "../src/engine/assetstore"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

FOLDER :: "build/terrain-heightmap-smoke"

Side :: struct {
	v:       vm.VM,
	env:     engine_runtime.Environment,
	terrain: ^services.Terrain,
}

start :: proc(role: target.Mode) -> ^Side {
	side := new(Side)
	side.v = vm.New()
	engine_runtime.Environment_Init(&side.env, &side.v, nil, role)
	side.terrain = cast(^services.Terrain)services.Ensure_Service(&side.env.services, "Terrain")
	return side
}

stop :: proc(side: ^Side) {
	vm.Close(&side.v)
	engine_runtime.Environment_Destroy(&side.env)
	free(side)
}

run :: proc(side: ^Side, source, name: string) {
	previous := vm.GetThreadSecurityCapabilities(side.v.L)
	vm.SetThreadSecurityCapabilities(side.v.L, vm.THREAD_SECURITY_ALL)
	defer vm.SetThreadSecurityCapabilities(side.v.L, previous)
	ok, err := vm.Run(&side.v, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("terrain height map smoke failed")
	}
	fmt.println("PASS ", name)
}

write_ramp :: proc() {
	SIZE :: 64
	bytes: [SIZE * SIZE * 2]u8
	for z in 0 ..< SIZE {
		for x in 0 ..< SIZE {
			value := u16(x * 65535 / (SIZE - 1))
			at := (z * SIZE + x) * 2
			bytes[at], bytes[at + 1] = u8(value), u8(value >> 8)
		}
	}
	assert(os.write_entire_file(FOLDER + "/ramp.r16", bytes[:]) == nil)
	assert(os.write_entire_file(FOLDER + "/broken.png", bytes[:100]) == nil)
}

main :: proc() {
	_ = os.make_directory("build")
	_ = os.make_directory(FOLDER)
	write_ramp()

	first := start(.Client)
	run(
		first,
		`
local T = game:GetService("Terrain")
local folder = "build/terrain-heightmap-smoke/"
T:StartStreaming({ heightMap = folder .. "ramp.r16", heightMapSize = Vector3.new(1024, 400, 1024),
	heightMapPosition = Vector3.new(0, 20, 0), heightMapDetail = 0, surface = "desert", radius = 256, viewDistance = 2000 })
assert(T.IsStreaming and T.DetailedMaterials)
local last = -1
for x = -400, 400, 100 do
	local expected = 20 + (x / 1024 + 0.5) * 400
	local height = T:GetStreamHeight(x, 0)
	assert(math.abs(height - expected) < 6, x .. ": " .. height .. " expected " .. expected)
	assert(height > last) last = height
end
`,
		"a raw 16-bit file sets the ground height",
	)
	run(
		first,
		`
local T = game:GetService("Terrain")
local folder = "build/terrain-heightmap-smoke/"
local function fails(text, callback)
	local ok, err = pcall(callback)
	assert(not ok and string.find(tostring(err), text, 1, true), text .. " / " .. tostring(err))
end
fails("could not be read", function() T:StartStreaming({ heightMap = folder .. "missing.png" }) end)
assert(not pcall(function() T:StartStreaming({ heightMap = folder .. "broken.png" }) end))
fails("surface must be", function() T:StartStreaming({ heightMap = folder .. "ramp.r16", surface = "moon" }) end)
fails("solid material", function() T:StartStreaming({ heightMap = folder .. "ramp.r16", layers = { { material = Enum.Material.Water } } }) end)
fails("fit inside the world", function() T:StartStreaming({ heightMap = folder .. "ramp.r16", heightMapSize = Vector3.new(1024, 0, 1024) }) end)
assert(not pcall(function() T:GenerateHeightmap({ style = "moon" }) end))
assert(T.IsStreaming, "a failed call must leave the current terrain alone")
`,
		"wrong input is refused",
	)
	run(
		first,
		`
local T = game:GetService("Terrain")
for _, style in { "mountain", "mesa", "dunes", "hills" } do
	local a = T:GenerateHeightmap({ style = style, seed = 5, resolution = 128 })
	assert(a == T:GenerateHeightmap({ style = style, seed = 5, resolution = 128 }), style .. " changed between runs")
	assert(a ~= T:GenerateHeightmap({ style = style, seed = 6, resolution = 128 }), style .. " ignores the seed")
end
local map = T:GenerateHeightmap(function(x, z) return x < 0.5 and 0.25 or 0.75 end)
T:StartStreaming({ heightMap = map, heightMapSize = Vector3.new(2048, 400, 2048), heightMapDetail = 0,
	layers = { { material = Enum.Material.Snow } }, radius = 256, viewDistance = 2000 })
assert(math.abs(T:GetStreamHeight(-400, 0) - 100) < 3 and math.abs(T:GetStreamHeight(400, 0) - 300) < 3, T:GetStreamHeight(-400, 0) .. " " .. T:GetStreamHeight(400, 0))
T:SetVoxel(3, 160, 3, 1, Enum.Material.Brick)
assert(game:GetService("ExportService"):ExportToFileSync("build/terrain-heightmap-smoke/world.kine"))
`,
		"generated maps repeat, and functions set heights",
	)

	bytes: [dynamic]u8
	services.encode_terrain_stream(&bytes, first.terrain)
	assert(len(bytes) > 0 && len(bytes) < 4096, "only settings may be sent, not heights")
	delete(bytes)
	stop(first)
	assetstore.Clear()

	second := start(.Client)
	data, err := serializer.Read_File_Data(FOLDER + "/world.kine")
	assert(serializer.Error_Is_None(err))
	assert(services.Restore_Map(&second.env.services, second.v.L, data, "world.kine"))
	delete(data)
	run(
		second,
		`
local T = game:GetService("Terrain")
assert(T.IsStreaming and T.DetailedMaterials, "the world did not come back")
assert(math.abs(T:GetStreamHeight(-400, 0) - 100) < 3 and math.abs(T:GetStreamHeight(400, 0) - 300) < 3, T:GetStreamHeight(-400, 0) .. " " .. T:GetStreamHeight(400, 0))
`,
		"a saved world comes back from the file alone",
	)
	started := time.tick_now()
	for {
		engine_runtime.Environment_Render_Step(&second.env, &second.v, 1.0 / 60.0)
		services.Terrain_Process_Background(second.terrain)
		edit, found := services.Terrain_Get_Cell(second.terrain, 3, 160, 3)
		ground, solid := services.Terrain_Get_Cell(second.terrain, -30, 23, 3)
		if found && edit.material == .Brick && solid && ground.material == .Snow {break}
		assert(time.tick_since(started) < 25 * time.Second, "edits or painted ground are missing")
		time.sleep(time.Millisecond)
	}
	fmt.println("PASS  edits and painted ground load")

	server, client := start(.Server), start(.Client)
	run(
		server,
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39487))
local T = game:GetService("Terrain")
T:StartStreaming({ heightMap = "build/terrain-heightmap-smoke/ramp.r16", heightMapSize = Vector3.new(1024, 400, 1024), heightMapDetail = 0, radius = 256, viewDistance = 2000 })
`,
		"a server starts a height map world",
	)
	run(client, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39487))`, "a client joins")
	started = time.tick_now()
	for client.terrain.stream == nil || client.terrain.stream.config.gen.height_map.source == nil {
		engine_runtime.Environment_Render_Step(&server.env, &server.v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client.env, &client.v, 1.0 / 60.0)
		assert(time.tick_since(started) < 25 * time.Second, "the client never got the height map")
		time.sleep(time.Millisecond)
	}
	run(
		client,
		`assert(math.abs(game:GetService("Terrain"):GetStreamHeight(200, 0) - (200 / 1024 + 0.5) * 400) < 6)`,
		"the client stands on the same ground",
	)
	fmt.println("terrain height map smoke passed")
}
