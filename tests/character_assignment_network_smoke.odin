package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"

Side :: struct {
	env:   engine_runtime.Environment,
	state: vm.VM,
}

run :: proc(side: ^Side, source, name: string) {
	ok, err := vm.RunInternal(&side.state, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("character assignment failed")
	}
}

open :: proc(side: ^Side, mode: target.Mode) {
	side.state = vm.New()
	engine_runtime.Environment_Init(&side.env, &side.state, nil, mode)
	engine_runtime.Environment_Set_Mode(&side.env, mode)
	_ = services.Ensure_Service(&side.env.services, "ScriptContext")
	_ = services.Ensure_Service(&side.env.services, "Physics")
}

close :: proc(side: ^Side) {
	vm.Close(&side.state)
	engine_runtime.Environment_Destroy(&side.env)
}

step :: proc(sides: []^Side, frames: int) {
	for _ in 0 ..< frames {
		for side in sides {
			engine_runtime.Environment_Update_Step(&side.env, &side.state, 1.0 / 60.0)
		}
	}
}

main :: proc() {
	server, first, second: Side
	open(&server, .Server)
	open(&first, .Client)
	open(&second, .Client)
	sides := []^Side{&server, &first, &second}

	run(
		&server,
		`
players = game:GetService("Players")
local floor = Instance.new("Part", workspace)
floor.Name = "Spawn"; floor.Anchored = true
floor.Size = Vector3.new(500, 2, 500); floor.CFrame = CFrame.new(0, -1, 0)
function rig(name)
    local model = Instance.new("Model"); model.Name = name
    local root = Instance.new("Part", model)
    root.Name = "HumanoidRootPart"; root.Size = Vector3.new(3, 5, 3); root.CanCollide = false
    local arm = Instance.new("Part", model)
    arm.Name = "Arm"; arm.CanCollide = false
    local motor = Instance.new("Motor6D", root)
    motor.Name = "Shoulder"; motor.Part0 = root; motor.Part1 = arm; motor.C0 = CFrame.new(3, 0, 0)
    model:PivotTo(CFrame.new(20, 4, 0))
    return model
end
local marker = Instance.new("Script", game:GetService("StarterPlayer").StarterCharacterScripts)
marker.Name = "Marker"
stored = rig("Stored"); stored.Parent = game:GetService("ReplicatedStorage")
placed = rig("Placed"); placed.Parent = workspace
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39617))
`,
		"start server",
	)
	for client in sides[1:] {
		run(
			client,
			`
players = game:GetService("Players")
removed, characters = 0, {}
players.PlayerRemoving:Connect(function() removed += 1 end)
assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39617))
`,
			"start client",
		)
		step(sides, 150)
	}
	step(sides, 60)

	run(
		&first,
		`
me = players.LocalPlayer
original = me.Character
assert(original and #players:GetPlayers() == 2, "both players must have characters")
me.CharacterAdded:Connect(function(character) table.insert(characters, character) end)
local ok, message = pcall(function() me.Character = workspace.Placed end)
assert(not ok and string.find(message, "only be set by the server"), message)
assert(me.Character == original, "a client must not change its character")
`,
		"client refusal",
	)

	run(
		&server,
		`
player = players:GetPlayers()[1]
other = players:GetPlayers()[2]
old = player.Character
added, removing = nil, nil
player.CharacterAdded:Connect(function(character) added = character end)
player.CharacterRemoving:Connect(function(character) removing = character end)
local function refuse(value, text)
    local ok, message = pcall(function() player.Character = value end)
    assert(not ok and string.find(message, text, 1, true), tostring(message))
end
refuse(stored, "clone a stored model")
refuse(Instance.new("Model"), "HumanoidRootPart")
refuse(workspace.Spawn, "must be a Model")
refuse(other.Character, "another player")
assert(player.Character == old)

fresh = stored:Clone(); fresh.Name = "Fresh"
player.Character = fresh
assert(player.Character == fresh and fresh.Parent == workspace and fresh.ClassName == "CharacterModel")
assert(added == fresh and removing == old and players:GetPlayerFromCharacter(fresh) == player)
assert(fresh:FindFirstChild("Humanoid") and fresh:FindFirstChild("Marker"), "the character needs its controller and scripts")
assert(old.Parent == workspace and old.ClassName == "Model", "the old character must stay as a plain model")
assert(fresh.RootPart == fresh.HumanoidRootPart and fresh.OwnerUserId == player.UserId, "a handle made before the change must act as a character")
old.PrimaryPart = old.HumanoidRootPart
assert(old.PrimaryPart == old.HumanoidRootPart, "a released character must take a PrimaryPart")
fresh.HumanoidRootPart.Shoulder.Transform = CFrame.new(0, 2, 0)
old:Destroy()
`,
		"assign a new model",
	)
	step(sides, 90)

	run(
		&first,
		`
assert(me.Character and me.Character.Name == "Fresh", "the new character did not reach its player")
assert(#characters == 1 and characters[1] == me.Character and removed == 0, "one CharacterAdded, no PlayerRemoving")
assert(workspace.CurrentCamera.CameraSubject == me.Character, "the camera must follow the new character")
local root, arm = me.Character.HumanoidRootPart, me.Character.Arm
assert((arm.Position - root.CFrame * Vector3.new(3, 2, 0)).Magnitude < 0.05, "the client must pose the replicated motor: " .. tostring(root.CFrame:ToObjectSpace(arm.CFrame)))
start = root.Position
game:GetService("CharacterService"):SetMoveDirection(Vector3.new(1, 0, 0))
`,
		"client got the new character",
	)
	run(
		&second,
		`
assert(removed == 0, "changing a character must not remove the player for others")
local owner = players:GetPlayerByUserId(1)
assert(owner and owner.Character and owner.Character.Name == "Fresh", "other players must see the change")
`,
		"observer got the new character",
	)
	step(sides, 30)
	run(
		&server,
		`
sword = Instance.new("Part")
sword.Name = "Sword"; sword.CanCollide = false
sword.CFrame = fresh.Arm.CFrame * CFrame.new(0, -1, -2)
local grip = Instance.new("WeldConstraint", sword)
grip.Part0 = fresh.Arm; grip.Part1 = sword
sword.Parent = fresh
`,
		"weld a tool on the move",
	)
	step(sides, 30)
	for client in sides[1:] {
		run(
			client,
			`
local character = players:GetPlayerByUserId(1).Character
local offset = character.Arm.CFrame:ToObjectSpace(character.Sword.CFrame)
assert((offset.Position - Vector3.new(0, -1, -2)).Magnitude < 0.01, "a tool welded on the move must keep its offset: " .. tostring(offset))
`,
			"clients hold the tool",
		)
	}
	run(
		&first,
		`
local root = me.Character.HumanoidRootPart
assert(root.Position.X - start.X > 5, "the player must control the new character: " .. tostring(root.Position - start))
game:GetService("CharacterService"):SetMoveDirection(Vector3.new(0, 0, 0))
`,
		"client moves",
	)
	run(
		&server,
		`
assert(fresh.HumanoidRootPart.Position.X > 25, "the server must see the player move: " .. tostring(fresh.HumanoidRootPart.Position))
player.Character = placed
assert(player.Character == placed and fresh.ClassName == "Model" and placed.ClassName == "CharacterModel")
`,
		"assign a replicated model",
	)
	step(sides, 60)
	for client in sides[1:] {
		run(
			client,
			`
local owner = players:GetPlayerByUserId(1)
assert(owner.Character and owner.Character == workspace.Placed, "a model already in the world must become the character")
assert(workspace.Fresh.ClassName == "Model" and removed == 0)
`,
			"clients got the replicated model",
		)
	}

	run(&server, `player.Character = nil; assert(player.Character == nil and placed.ClassName == "Model")`, "clear")
	step(sides, 30)
	run(&first, `assert(me.Character == nil and workspace.Placed)`, "client cleared")
	run(&server, `assert(player:LoadCharacter())`, "respawn")
	step(sides, 60)
	run(&first, `assert(me.Character and me.Character.Name == me.Name)`, "client respawned")
	run(
		&second,
		`assert(removed == 0 and players:GetPlayerByUserId(1).Character)
game:GetService("ReplicatorService"):Stop()`,
		"observer kept the player",
	)
	step(sides, 60)
	run(&first, `assert(removed == 1 and #players:GetPlayers() == 1, "a player who leaves must be removed")`, "leave")
	for side in sides {close(side)}
	fmt.println("CHARACTER_ASSIGNMENT_NETWORK_SMOKE_PASSED")
}
