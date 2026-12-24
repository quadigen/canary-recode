package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

Side :: struct {
	v:   vm.VM,
	env: engine_runtime.Environment,
}

run :: proc(side: ^Side, source: string) {
	ok, err := vm.Run(&side.v, source, "replication_scatter_model_smoke")
	assert(ok, err)
}

forest :: proc(side: ^Side) -> ^classes.ScatterModel {
	for object in classes.Find_Class(&side.env.classes, "ScatterModel").instances {
		if !object.destroyed {return cast(^classes.ScatterModel)object}
	}
	return nil
}

wait_for :: proc(server, client: ^Side, label: string, done: proc(server, client: ^Side) -> bool) {
	started := time.tick_now()
	for !done(server, client) {
		engine_runtime.Environment_Render_Step(&server.env, &server.v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client.env, &client.v, 1.0 / 60.0)
		if time.tick_since(started) > 15 * time.Second {
			model := forest(client)
			if model != nil {
				fmt.println(
					len(model.manual_cells),
					model.seed,
					model.render_distance,
					len(model.children),
					model.object.name,
				)
			}
			panic(label)
		}
		time.sleep(time.Millisecond)
	}
	fmt.println("PASS ", label)
}

main :: proc() {
	server, client := new(Side), new(Side)
	for side, index in ([2]^Side{server, client}) {
		side.v = vm.New()
		engine_runtime.Environment_Init(
			&side.env,
			&side.v,
			nil,
			target.Mode.Server if index == 0 else target.Mode.Client,
		)
	}
	run(
		server,
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39487))
local forest = Instance.new("ScatterModel")
forest.Name = "Forest"
forest.Seed = 42
forest.RenderDistance = 3333
local tree = Instance.new("Part")
tree.Name = "Tree"
tree.Anchored = true
tree.Size = Vector3.new(2, 10, 2)
tree.Parent = forest
local list = {}
for i = 1, 5000 do list[i] = CFrame.new((i % 100) * 12, 0, (i // 100) * 12) end
forest:AddInstances(list)
for i = 1, 4000 do list[i] = CFrame.new(-100 - (i % 60), i / 50, -100) end
for i = 4001, 5000 do list[i] = nil end
_G.ids = forest:AddInstances(list)
forest.Parent = workspace
`,
	)
	run(client, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39487))`)
	wait_for(server, client, "a client receives every placement", proc(server, client: ^Side) -> bool {
		model := forest(client)
		return(
			model != nil &&
			len(model.manual_cells) == 9000 &&
			model.seed == 42 &&
			model.render_distance == 3333 &&
			len(model.children) == 1 \
		)
	})
	run(server, `assert(workspace.Forest:RemoveInstances(Vector3.new(120, 0, 120), 13) == 5)`)
	wait_for(server, client, "a removal reaches the client", proc(server, client: ^Side) -> bool {
		return len(forest(client).manual_cells) == 8995
	})
	assert(
		classes.ScatterModel_Encode(forest(server)) == classes.ScatterModel_Encode(forest(client)),
	)
	run(server, `workspace.Forest:AddInstance(CFrame.new(5, 0, 5), 3)`)
	wait_for(server, client, "an addition reaches the client", proc(server, client: ^Side) -> bool {
		return len(forest(client).manual_cells) == 8996
	})
	run(
		server,
		`assert(workspace.Forest:SetInstance(_G.ids[1], CFrame.new(900, 5, 900)))
local terrain = game:GetService("Terrain")
terrain:StartStreaming({seed = 77, radius = 64, viewDistance = 0, caves = false})
local forest = workspace.Forest
forest.Density = 60
forest.Clumping = 0
forest.MaxSlope = 90
forest.Surfaces = ""
forest.OnTerrain = true
for x = 0, 6000, 250 do
	if terrain:GetStreamHeight(x, 0) > 60 then _G.at = Vector3.new(x, terrain:GetStreamHeight(x, 0), 0) break end
end
_G.count = 0
for _, id in forest:FindInstances(_G.at, 40) do
	if id > 1e12 then assert(forest:RemoveInstance(id)) _G.count += 1 end
end
assert(_G.count > 10)`,
	)
	wait_for(server, client, "chopped terrain copies and a moved copy reach the client", proc(server, client: ^Side) -> bool {
		a, b := forest(server), forest(client)
		return(
			b.on_terrain &&
			len(b.removed) == len(a.removed) &&
			len(b.removed) > 10 &&
			classes.ScatterModel_Encode(a) == classes.ScatterModel_Encode(b) \
		)
	})
	fmt.println("REPLICATION_SCATTER_MODEL_PASSED")
}
