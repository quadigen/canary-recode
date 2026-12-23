package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

Session :: struct {
	server, client:       engine_runtime.Environment,
	server_vm, client_vm: vm.VM,
}

run :: proc(state: ^vm.VM, source, name: string) {
	ok, err := vm.Run(state, source, name)
	if !ok {
		fmt.eprintln(name, err)
		delete(err)
		panic("character ride network smoke failed")
	}
}

step :: proc(s: ^Session, frames: int) {
	for _ in 0 ..< frames {
		engine_runtime.Environment_Render_Step(&s.server, &s.server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&s.client, &s.client_vm, 1.0 / 60.0)
	}
}

ride :: proc(client_owned: bool, port: string) {
	s := new(Session)
	s.server_vm, s.client_vm = vm.New(), vm.New()
	engine_runtime.Environment_Init(&s.server, &s.server_vm, nil, .Server)
	engine_runtime.Environment_Init(&s.client, &s.client_vm, nil, .Client)
	run(
		&s.server_vm,
		fmt.tprintf(
			`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", %s))
workspace.FallHeightEnabled = false
Deck = Instance.new("Part")
Deck.Name = "Spawn"; Deck.Size = Vector3.new(80, 2, 80); Deck.CFrame = CFrame.new(0, 100, 0)
Deck.Gravity = Vector3.zero; Deck.Anchored = false; Deck.Parent = workspace
`,
			port,
		),
		"server_setup",
	)
	if !client_owned {
		run(&s.server_vm, `Deck:SetNetworkOwner(nil)`, "server_owner")
	}
	run(
		&s.client_vm,
		fmt.tprintf(
			`assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", %s))`,
			port,
		),
		"client_connect",
	)
	step(s, 200)
	mark := `
Root = game.Players:GetPlayers()[1].Character.RootPart
Deck = workspace.Spawn
Start = Deck.CFrame:ToObjectSpace(Root.CFrame)
Worst = 0
`
	run(&s.client_vm, mark, "client_mark")
	run(&s.server_vm, mark, "server_mark")
	run(
		client_owned ? &s.client_vm : &s.server_vm,
		`Deck.AssemblyLinearVelocity = Vector3.new(60, 0, 0); Deck.AssemblyAngularVelocity = Vector3.new(0, 0.6, 0.1)`,
		"launch",
	)
	watch := `
local now = Deck.CFrame:ToObjectSpace(Root.CFrame)
Worst = math.max(Worst, (now.Position - Start.Position).Magnitude)
`
	for _ in 0 ..< 150 {
		step(s, 1)
		run(&s.client_vm, watch, "client_watch")
		run(&s.server_vm, watch, "server_watch")
	}
	verify := `
local now = Deck.CFrame:ToObjectSpace(Root.CFrame)
assert(Deck.Position.X > 100, "the platform must have moved: " .. tostring(Deck.Position))
assert(Worst < 0.6, "the rider must stay in place on every machine, worst " .. tostring(Worst))
assert(now.LookVector:Dot(Start.LookVector) > 0.998, "the rider must turn with the platform: " .. tostring(now))
assert(Root.CFrame.UpVector:Dot(Deck.CFrame.UpVector) > 0.998, "the rider must tilt with the platform")
assert(Deck.CFrame.UpVector.Y < 0.99, "the platform must have tilted")
`
	run(&s.client_vm, verify, "client_verify")
	run(&s.server_vm, verify, "server_verify")
	time.sleep(100 * time.Millisecond)
	run(
		&s.client_vm,
		`game.Players.LocalPlayer.Character:PivotTo(CFrame.new(Deck.Position + Vector3.new(0, 28, 0)))`,
		"client_leave",
	)
	step(s, 14)
	run(
		&s.server_vm,
		`assert((Root.Position - Deck.Position).Magnitude > 10, "the server must let a rider leave: " .. tostring(Root.Position))`,
		"server_left",
	)
	run(&s.server_vm, `game:GetService("ReplicatorService"):Stop()`, "server_stop")
	vm.Close(&s.client_vm)
	vm.Close(&s.server_vm)
	engine_runtime.Environment_Destroy(&s.client)
	engine_runtime.Environment_Destroy(&s.server)
	free(s)
}

main :: proc() {
	ride(false, "39261")
	ride(true, "39262")
	fmt.println("CHARACTER_RIDE_NETWORK_SMOKE_PASSED")
}
