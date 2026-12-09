package main

// Humanoid members beyond health and seating: stored settings, JumpPower,
// MoveDirection, MoveTo with a part, FloorMaterial, state events,
// PlatformStand, BreakJointsOnDeath, the Animator passthrough and Clone.

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(v: ^vm.VM, source, name: string) {
	ok, err := vm.Run(v, source, name)
	if !ok {fmt.eprintln(name); fmt.eprintln(err); panic("humanoid api smoke failed")}
}

step :: proc(e: ^engine_runtime.Environment, v: ^vm.VM, frames: int) {
	for _ in 0 ..< frames {engine_runtime.Environment_Render_Step(e, v, 1.0 / 60.0)}
}

main :: proc() {
	sv := vm.New()
	server: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &sv)
	engine_runtime.Environment_Set_Mode(&server, .Singleplayer)

	run(&sv, `
-- A standalone Humanoid keeps its settings without a character.
local loose = Instance.new("Humanoid")
assert(loose.WalkSpeed == 16 and loose.JumpPower == 50 and loose.HipHeight == 2)
assert(loose.RigType == Enum.HumanoidRigType.R15 and loose.BreakJointsOnDeath)
assert(loose.FloorMaterial == Enum.Material.Air and loose.MoveDirection == Vector3.zero)
loose.WalkSpeed = 30
loose.DisplayName = "Robo"
loose.CameraOffset = Vector3.new(0, 1, 0)
loose.RigType = Enum.HumanoidRigType.R6
local copy = loose:Clone()
assert(copy.WalkSpeed == 30 and copy.DisplayName == "Robo" and copy.RigType == Enum.HumanoidRigType.R6)
assert(copy.CameraOffset == Vector3.new(0, 1, 0))
assert(not pcall(function() loose.MoveDirection = Vector3.one end), "MoveDirection is read-only")
assert(#loose:GetPlayingAnimationTracks() == 0)
assert(loose:FindFirstChildOfClass("Animator") == nil, "querying tracks must not create an Animator")

floor = Instance.new("Part", workspace)
floor.Name = "Spawn"
floor.Size = vector.create(400, 1, 400)
floor.CFrame = CFrame.new(0, 0, 0)
floor.Anchored = true
floor.Material = Enum.Material.Grass
target = Instance.new("Part", workspace)
target.Size = vector.create(2, 1, 2)
target.CFrame = CFrame.new(30, 1, 0)
target.Anchored = true
`, "setup")
	players := cast(^services.Players)services.Ensure_Service(&server.services, "Players")
	players.local_player = services.Players_Add(players, sv.L, 7, "Tester")
	characters := cast(^services.CharacterService)services.Ensure_Service(&server.services, "CharacterService")
	assert(services.CharacterService_Load(characters, players.local_player) != nil)
	step(&server, &sv, 120)

	run(&sv, `
player = game:GetService("Players").LocalPlayer
assert(player and player.Character, "no character")
humanoid = player.Character:FindFirstChildOfClass("Humanoid")
assert(humanoid.RootPart and humanoid.RootPart == player.Character.RootPart)
assert(humanoid.FloorMaterial == Enum.Material.Grass, "FloorMaterial " .. tostring(humanoid.FloorMaterial))
events = {jump = {}, fall = {}, run = 0, finished = nil}
humanoid.Jumping:Connect(function(active) table.insert(events.jump, active) end)
humanoid.FreeFalling:Connect(function(active) table.insert(events.fall, active) end)
humanoid.Running:Connect(function(speed) if speed > 0 then events.run += 1 end end)
humanoid.MoveToFinished:Connect(function(reached) events.finished = reached end)
humanoid.UseJumpPower = true
humanoid.JumpPower = 80
humanoid:Jump()
`, "spawned")
	step(&server, &sv, 90)
	run(&sv, `
assert(events.jump[1] == true and events.jump[2] == false, "Jumping fires true then false")
assert(events.fall[1] == true and events.fall[2] == false, "FreeFalling fires around the fall")
assert(humanoid.FloorMaterial == Enum.Material.Grass, "landed again")
startY = humanoid.RootPart.Position.Y
humanoid:MoveTo(Vector3.new(30, 0, 0), target)
assert(humanoid.WalkToPart == target)
`, "jumped")
	step(&server, &sv, 4)
	run(&sv, `
assert(humanoid.MoveDirection.Magnitude > 0.9 and humanoid.MoveDirection.X > 0.9, "walking east " .. tostring(humanoid.MoveDirection))
target.CFrame = CFrame.new(30, 1, 20)
`, "walking")
	step(&server, &sv, 300)
	run(&sv, `
assert(events.finished == true, "MoveTo must follow the moved part and arrive")
local p = humanoid.RootPart.Position
assert((Vector3.new(p.X, 0, p.Z) - Vector3.new(30, 0, 20)).Magnitude < 2, "arrived at " .. tostring(p))
assert(events.run > 0, "Running fired while walking")
assert(humanoid.MoveDirection == Vector3.zero)

humanoid.PlatformStand = true
humanoid:Move(Vector3.new(1, 0, 0))
`, "arrived")
	step(&server, &sv, 30)
	run(&sv, `
assert(humanoid:GetState() == "PlatformStanding", "state " .. tostring(humanoid:GetState()))
local before = humanoid.RootPart.Position
humanoid.PlatformStand = false
local animator_before = humanoid:FindFirstChildOfClass("Animator")
pcall(function() humanoid:LoadAnimation(Instance.new("Animation")) end)
assert(humanoid:FindFirstChildOfClass("Animator"), "LoadAnimation provides an Animator")
humanoid.BreakJointsOnDeath = false
humanoid.Health = 0
`, "platform")
	step(&server, &sv, 10)
	run(&sv, `assert(humanoid:GetState() == "Dead")`, "dead")

	fmt.println("HUMANOID_API_SMOKE_PASSED")
	engine_runtime.Environment_Destroy(&server)
}
