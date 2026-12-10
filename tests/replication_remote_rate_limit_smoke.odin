package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

Peer :: struct {
	env:       engine_runtime.Environment,
	script_vm: vm.VM,
}

run_script :: proc(p: ^Peer, source, name: string) {
	ok, err := vm.Run(&p.script_vm, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("replication remote rate limit smoke failed")
	}
}

rep :: proc(p: ^Peer) -> ^services.ReplicatorService {
	return cast(^services.ReplicatorService)services.Ensure_Service(&p.env.services, "ReplicatorService")
}

step :: proc(server, client: ^Peer, count: int) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(&server.env, &server.script_vm, 1.0 / 60.0)
		engine_runtime.Environment_Update_Step(&client.env, &client.script_vm, 1.0 / 60.0)
		time.sleep(2 * time.Millisecond)
	}
}

main :: proc() {
	server, client: Peer
	server.script_vm = vm.New()
	client.script_vm = vm.New()
	engine_runtime.Environment_Init(&server.env, &server.script_vm, nil, target.Mode.Server)
	engine_runtime.Environment_Init(&client.env, &client.script_vm, nil, target.Mode.Client)
	run_script(
		&server,
		`
game:GetService("CharacterService").CharacterAutoLoads = false
local storage = game:GetService("ReplicatedStorage")
local function make(class, name, limit)
	local remote = Instance.new(class)
	remote.Name = name
	if limit then remote.RateLimit = limit end
	remote.Parent = storage
	return remote
end
local limited = make("RemoteEvent", "Limited", 5)
local open = make("RemoteEvent", "Open")
local unreliable = make("UnreliableRemoteEvent", "Fast", 5)
local invoke = make("RemoteFunction", "Ask", 2)
assert(open.RateLimit == 0 and limited.RateLimit == 5 and invoke.RateLimit == 2)
assert(limited:Clone().RateLimit == 5 and invoke:Clone().RateLimit == 2 and unreliable:Clone().RateLimit == 5)
assert(not pcall(function() limited.RateLimit = -1 end))
assert(not pcall(function() limited.RateLimit = 0 / 0 end))
assert(not pcall(function() limited.RateLimit = 20000 end))
assert(not pcall(function() limited.RateLimit = "fast" end))
counts = { Limited = 0, Open = 0, Fast = 0, Ask = 0 }
limited.OnServerEvent:Connect(function() counts.Limited += 1 end)
open.OnServerEvent:Connect(function() counts.Open += 1 end)
unreliable.OnServerEvent:Connect(function() counts.Fast += 1 end)
invoke.OnServerInvoke = function(player, value) counts.Ask += 1 return value * 2 end
reports = {}
game:GetService("ReplicatorService").RemoteRateLimited:Connect(function(player, remote)
	assert(player:IsA("Player"))
	reports[remote.Name] = (reports[remote.Name] or 0) + 1
end)
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39491))
`,
		"server_setup",
	)
	run_script(&client, `assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39491))`, "client_connect")
	started := time.tick_now()
	for !(rep(&client).replication_finished && rep(&client).handshake_complete) {
		assert(time.tick_since(started) < 20 * time.Second, "the client never joined")
		step(&server, &client, 1)
	}
	step(&server, &client, 30)
	run_script(
		&client,
		`
local storage = game:GetService("ReplicatedStorage")
assert(storage.Limited.RateLimit == 0)
for i = 1, 20 do
	storage.Limited:FireServer(i)
	storage.Open:FireServer(i)
	storage.Fast:FireServer(i)
end
answers, failures = {}, {}
for i = 1, 4 do
	task.spawn(function()
		local result, err = storage.Ask:InvokeServer(i)
		if result ~= nil then table.insert(answers, result) else table.insert(failures, tostring(err)) end
	end)
end
`,
		"client_burst",
	)
	step(&server, &client, 30)
	run_script(
		&server,
		`
assert(counts.Open == 20, "an unlimited remote was limited: " .. counts.Open)
assert(counts.Limited == 5, "limited remote let through " .. counts.Limited)
assert(counts.Fast == 5, "unreliable remote let through " .. counts.Fast)
assert(counts.Ask == 2, "remote function ran " .. counts.Ask .. " times")
assert(reports.Limited == 1 and reports.Fast == 1 and reports.Ask == 1, "rate limit reports were not throttled")
local stats = game:GetService("ReplicatorService"):GetStats()
assert(stats.remoteCallsLimited == 15 + 15 + 2, "remoteCallsLimited " .. stats.remoteCallsLimited)
`,
		"server_burst",
	)
	run_script(
		&client,
		`
assert(#answers == 2 and #failures == 2, #answers .. " answers, " .. #failures .. " failures")
for _, message in failures do assert(string.find(message, "rate limit", 1, true), message) end
`,
		"client_invoke_results",
	)
	refill_started := time.tick_now()
	for time.tick_since(refill_started) < 1100 * time.Millisecond {step(&server, &client, 1)}
	run_script(
		&client,
		`
local storage = game:GetService("ReplicatedStorage")
for i = 1, 20 do storage.Limited:FireServer(i) end
`,
		"client_second_burst",
	)
	step(&server, &client, 30)
	run_script(
		&server,
		`
assert(counts.Limited >= 10 and counts.Limited <= 12, "after refilling, the limited remote received " .. counts.Limited)
assert(reports.Limited == 2)
game:GetService("ReplicatedStorage").Limited.RateLimit = 0
`,
		"server_refill",
	)
	step(&server, &client, 10)
	run_script(
		&client,
		`for i = 1, 20 do game:GetService("ReplicatedStorage").Limited:FireServer(i) end`,
		"client_after_unlimit",
	)
	step(&server, &client, 30)
	run_script(&server, `assert(counts.Limited >= 30, "removing the limit did not take effect: " .. counts.Limited)`, "server_unlimited")
	assert(rep(&server).malformed_packets == 0 && rep(&client).malformed_packets == 0)
	run_script(&client, `game:GetService("ReplicatorService"):Stop()`, "client_stop")
	run_script(&server, `game:GetService("ReplicatorService"):Stop()`, "server_stop")
	vm.Close(&server.script_vm)
	vm.Close(&client.script_vm)
	engine_runtime.Environment_Destroy(&server.env)
	engine_runtime.Environment_Destroy(&client.env)
	fmt.println("REPLICATION_REMOTE_RATE_LIMIT_SMOKE_PASSED")
}
