package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:strings"
import "core:time"

// A client that moves its character faster than the server's WalkSpeed allows is
// held back when CheckCharacterSpeed is on. Honest movement never is.

PORT :: "39271"

server, client: engine_runtime.Environment
server_vm, client_vm: vm.VM

run :: proc(state: ^vm.VM, source: string) {
	ok, err := vm.Run(state, source, "character_speed")
	if !ok {
		fmt.eprintln(err)
		panic("character speed check failed")
	}
}

// Real time, because the check compares distance with the clock.
play :: proc(seconds: f64) {
	started := time.tick_now()
	previous := started
	for time.duration_seconds(time.tick_since(started)) < seconds {
		now := time.tick_now()
		dt := min(f32(time.duration_seconds(time.tick_diff(previous, now))), 0.05)
		previous = now
		engine_runtime.Environment_Render_Step(&client, &client_vm, dt)
		engine_runtime.Environment_Render_Step(&server, &server_vm, dt)
		time.sleep(12 * time.Millisecond)
	}
}

replicator :: proc() -> ^services.ReplicatorService {
	return cast(^services.ReplicatorService)services.Ensure_Service(
		&server.services,
		"ReplicatorService",
	)
}

// Walks for a while and reports what the server saw.
walk :: proc(label: string, seconds: f64, check: string) {
	run(&server_vm, `Start = Root.Position`)
	run(&client_vm, `Start = Root.Position`)
	rejected := replicator().owned_states_rejected
	run(&client_vm, `game:GetService("CharacterService"):SetMoveDirection(Vector3.new(1, 0, 0))`)
	play(seconds)
	run(&client_vm, `game:GetService("CharacterService"):SetMoveDirection(Vector3.zero)`)
	play(0.35)
	run(
		&server_vm,
		strings.concatenate(
			{
				fmt.tprintf("Rejected = %d\n", replicator().owned_states_rejected - rejected),
				`Moved = (Root.Position - Start) * Vector3.new(1, 0, 1)
Moved = Moved.Magnitude
print(string.format("`,
				label,
				`: %.1f studs, %d uploads refused", Moved, Rejected))
`,
				check,
			},
			context.temp_allocator,
		),
	)
}

main :: proc() {
	server_vm, client_vm = vm.New(), vm.New()
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)
	run(
		&server_vm,
		`
Replicator = game:GetService("ReplicatorService")
assert(Replicator.CheckCharacterSpeed == false and Replicator.CharacterSpeedTolerance == 1.25)
assert(not pcall(function() Replicator.CharacterSpeedTolerance = 0.5 end))
assert(Replicator:StartServer("127.0.0.1", ` +
		PORT +
		`))
local floor = Instance.new("Part", workspace)
floor.Name = "Spawn"
floor.Size = Vector3.new(4000, 1, 400)
floor.Anchored = true
`,
	)
	run(
		&client_vm,
		`assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", ` + PORT + `))`,
	)
	play(2)
	run(&server_vm, `Root = game.Players:GetPlayers()[1].Character.RootPart`)
	run(
		&client_vm,
		`Root = game.Players.LocalPlayer.Character.RootPart
Controller = Root.Parent:FindFirstChildOfClass("CharacterController")
assert(not pcall(function() game:GetService("ReplicatorService").CheckCharacterSpeed = true end))`,
	)

	run(&client_vm, `Controller.WalkSpeed = 100`)
	walk("cheating, check off", 1.5, `assert(Moved > 100, "off by default, so nothing changes: " .. Moved)`)

	run(&server_vm, `Replicator.CheckCharacterSpeed = true`)
	walk("cheating, check on", 2, `assert(Moved < 80 and Rejected > 10, "a speed cheat got through: " .. Moved)`)
	run(
		&client_vm,
		`local gap = (Root.Position - Start).Magnitude
assert(gap < 85, "the cheating client must be moved back: " .. gap)
Controller.WalkSpeed = 16`,
	)
	play(1.2)

	walk("walking", 2, `assert(Moved > 25 and Rejected == 0, "honest walking was refused: " .. Moved .. " " .. Rejected)`)
	run(&client_vm, `game.Players.LocalPlayer:ApplyImpulse(Vector3.new(400, 0, 0))`)
	walk("walking after a push", 0.5, `assert(Rejected == 0, "a push was refused")`)

	run(&server_vm, `Root.Parent:FindFirstChildOfClass("CharacterController").WalkSpeed = 60`)
	play(0.3)
	walk("sprinting", 1.5, `assert(Moved > 70 and Rejected == 0, "a sprint set by the server was refused: " .. Moved .. " " .. Rejected)`)
	run(&client_vm, `game:GetService("CharacterService"):SetMoveDirection(Vector3.new(-1, 0, 0))`)
	play(0.5)
	run(&server_vm, `Root.Parent:FindFirstChildOfClass("CharacterController").WalkSpeed = 16`)
	walk("slowing down", 1.5, `assert(Rejected == 0, "slowing down was refused " .. Rejected)`)

	run(&server_vm, `Root.Parent:PivotTo(CFrame.new(-60, 4, 30))`)
	play(0.6)
	run(
		&server_vm,
		`assert((Root.Position - Vector3.new(-60, 4, 30)).Magnitude < 6, "a server teleport must hold: " .. tostring(Root.Position))`,
	)
	walk("walking after a teleport", 1, `assert(Moved > 10 and Rejected == 0, "refused after a teleport " .. Rejected)`)

	// A fast platform carries its rider, and the rider can jump off it.
	run(
		&server_vm,
		`
Deck = Instance.new("Part")
Deck.Name = "Deck"; Deck.Size = Vector3.new(60, 2, 60); Deck.CFrame = CFrame.new(-900, 60, 0)
Deck.Gravity = Vector3.zero; Deck.Anchored = false; Deck.Parent = workspace
Deck:SetNetworkOwner(nil)
Root.Parent:PivotTo(CFrame.new(-900, 64, 0))
`,
	)
	play(1.5)
	run(&server_vm, `Deck.AssemblyLinearVelocity = Vector3.new(70, 0, 0)`)
	play(1)
	run(&server_vm, `assert((Root.Position - Deck.Position).Magnitude < 12, "the rider fell behind")`)
	walk("walking on a moving platform", 0.8, `assert(Moved > 60 and Rejected == 0, "riding was refused " .. Rejected)`)
	run(&client_vm, `game:GetService("CharacterService"):Jump(); game.Players.LocalPlayer:ApplyImpulse(Vector3.new(0, 700, 0))`)
	walk("jumping off", 0.8, `assert(Rejected == 0, "jumping off was refused " .. Rejected)`)
	fmt.println("CHARACTER_SPEED_CHECK_SMOKE_PASSED")
}
