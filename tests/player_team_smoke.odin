package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run_script :: proc(script_vm: ^vm.VM, source: string) {
	ok, err := vm.Run(script_vm, source, "player_team_smoke")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("player team smoke failed")
	}
}

main :: proc() {
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm)
	engine_runtime.Environment_Set_Mode(&env, .Singleplayer)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&env)
	}

	players := cast(^services.Players)services.Ensure_Service(&env.services, "Players")
	players.local_player = services.Players_Add(players, script_vm.L, 42, "TeamTester")
	_ = services.Ensure_Service(&env.services, "CharacterService")

	run_script(
		&script_vm,
		`
local player = game:GetService("Players").LocalPlayer
local teams = game:GetService("Teams")

local diagnostics = game:GetService("LuauService"):TypeCheck([=[
local players: Players = game:GetService("Players")
local typedPlayer: Player = players:GetPlayers()[1]
local typedTeam: Team? = typedPlayer.Team
typedPlayer.Team = typedTeam
local typedColor: Color3 = typedPlayer.TeamColor
local typedNeutral: boolean = typedPlayer.Neutral
typedPlayer:LoadCharacterAsync()
]=])
assert(type(diagnostics) == "table", "Player API type definitions were not loaded")
for _, diagnostic in ipairs(diagnostics) do
    assert(diagnostic.Kind == "Lint warning", diagnostic.Message)
end

local invalid = game:GetService("LuauService"):TypeCheck([=[
local player: Player = game:GetService("Players"):GetPlayers()[1]
player.Team = "not a Team"
]=])
local foundTypeError = false
for _, diagnostic in ipairs(invalid) do
    if diagnostic.Kind == "Type error" then foundTypeError = true end
end
assert(foundTypeError, "Player.Team accepted an invalid string value")

assert(player.Team == nil and player.Neutral == true)

local specTeam = Instance.new("Team")
specTeam.Name = "SpecTeam"
specTeam.TeamColor = Color3.new(0.25, 0.5, 0.75)
specTeam.Parent = teams

player.Team = specTeam
assert(player.Team == specTeam, "Player.Team did not preserve the assigned Team")
assert(player.Neutral == false, "assigning Team did not clear Neutral")
local color = player.TeamColor
assert(math.abs(color.R - 0.25) < 0.0001 and math.abs(color.G - 0.5) < 0.0001 and math.abs(color.B - 0.75) < 0.0001)

player.Neutral = true
assert(player.Team == nil and player.Neutral, "setting Neutral did not clear Team")
player.TeamColor = specTeam.TeamColor
assert(player.Team == specTeam and not player.Neutral, "TeamColor did not resolve to a matching Team")

local added, removing = 0, 0
player.CharacterAdded:Connect(function() added += 1 end)
player.CharacterRemoving:Connect(function() removing += 1 end)
player:LoadCharacterAsync()
local firstCharacter = assert(player.Character, "LoadCharacterAsync did not load a character")
assert(firstCharacter.Parent == workspace and added == 1)
player:LoadCharacterAsync()
local secondCharacter = assert(player.Character, "LoadCharacterAsync did not reload a character")
assert(secondCharacter ~= firstCharacter, "LoadCharacterAsync reused the old character")
assert(added == 2 and removing == 1, "character lifecycle signals were not fired during reload")

specTeam:Destroy()
assert(player.Team == nil and player.Neutral, "destroying the assigned Team left a stale Player.Team reference")
`,
	)

	run_script(
		&script_vm,
		`
local players = game:GetService("Players")
local leaving = players.LocalPlayer
leaving:LoadCharacterAsync()
local character = assert(leaving.Character)
order = {}
leaving.CharacterRemoving:Connect(function(model)
    assert(model == character)
    table.insert(order, "CharacterRemoving")
end)
players.PlayerRemoving:Connect(function(player)
    assert(player == leaving and player.Name == "TeamTester" and player.Parent == players)
    assert(player.Character == character and character.Parent == workspace, "the character was destroyed before PlayerRemoving")
    table.insert(order, "PlayerRemoving")
end)
local ok, message = pcall(function() leaving.CharacterAdded.Bogus = 1 end)
assert(not ok and string.find(message, 'property "Bogus" cannot be assigned', 1, true), message)
`,
	)
	services.Players_Remove(players, script_vm.L, players.local_player)
	run_script(
		&script_vm,
		`
assert(table.concat(order, ",") == "PlayerRemoving,CharacterRemoving", table.concat(order, ","))
assert(#game:GetService("Players"):GetPlayers() == 0)
`,
	)

	fmt.println("PLAYER_TEAM_SMOKE_PASSED")
}
