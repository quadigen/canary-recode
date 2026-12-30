package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

CLIENTS :: 34

Client :: struct {
	script_vm:   vm.VM,
	environment: engine_runtime.Environment,
}

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("max players smoke failed")
	}
}

step :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	clients: []^Client,
	times: int,
) {
	for _ in 0 ..< times {
		// Packets cross a real socket, so give them real time to arrive.
		time.sleep(4 * time.Millisecond)
		engine_runtime.Environment_Render_Step(server, server_vm, 1.0 / 60.0)
		for client in clients {
			if client == nil {continue}
			engine_runtime.Environment_Render_Step(
				&client.environment,
				&client.script_vm,
				1.0 / 60.0,
			)
		}
	}
}

main :: proc() {
	server_vm := vm.New()
	server: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
assert(r:StartServer("127.0.0.1", 39231))
-- Raised while the server is already listening.
local ok, problem = pcall(function() r.MaxPlayers = 33 end)
if not ok then print("MaxPlayers cannot be set: " .. tostring(problem)) end
function count() return #game:GetService("Players"):GetPlayers() end
`,
		"max_players_server",
	)

	clients: [CLIENTS]^Client
	for &client in clients {
		client = new(Client)
		client.script_vm = vm.New()
		engine_runtime.Environment_Init(&client.environment, &client.script_vm, nil, .Client)
		run_script(
			&client.script_vm,
			`assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39231))`,
			"max_players_connect",
		)
		step(&server, &server_vm, clients[:], 6)
	}
	step(&server, &server_vm, clients[:], 60)

	run_script(
		&server_vm,
		`
print("players joined, of 34 clients with MaxPlayers 33: " .. count())
assert(count() == 33, "expected 33 of the 34 clients, got " .. count())
local r = game:GetService("ReplicatorService")
assert(r.MaxPlayers == 33)
for _, bad in {0, -1, 1.5, 1001, 0/0, "many"} do
    assert(not pcall(function() r.MaxPlayers = bad end), "accepted " .. tostring(bad))
end
assert(r.MaxPlayers == 33)
r.MaxPlayers = 5
assert(count() == 33, "lowering the limit must not disconnect anyone")
`,
		"max_players_check",
	)
	run_script(
		&clients[0].script_vm,
		`assert(not pcall(function() game:GetService("ReplicatorService").MaxPlayers = 10 end))`,
		"max_players_client",
	)
	fmt.println("REPLICATION_MAX_PLAYERS_SMOKE_PASSED")
}
