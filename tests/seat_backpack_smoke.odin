package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(script_vm: ^vm.VM, source, name: string) {
    ok, err := vm.Run(script_vm, source, name)
    if !ok {
        fmt.eprintln(name, err)
        delete(err)
        panic("seat/backpack test failed")
    }
}

main :: proc() {
    script_vm := vm.New()
    environment: engine_runtime.Environment
    engine_runtime.Environment_Init(&environment, &script_vm)
    engine_runtime.Environment_Set_Mode(&environment, .Singleplayer)
    defer {
        vm.Close(&script_vm)
        engine_runtime.Environment_Destroy(&environment)
    }
    players := cast(^services.Players)services.Ensure_Service(&environment.services, "Players")
    players.local_player = services.Players_Add(players, script_vm.L, 1, "SeatUser")
    assert(players.local_player != nil)

    run(&script_vm, `
local player = game:GetService("Players").LocalPlayer
local starter = game:GetService("StarterPack")
local defaultTool = Instance.new("Tool", starter)
defaultTool.Name = "DefaultHammer"
defaultTool.RequiresHandle = false
local permanent = Instance.new("Tool", player.StarterGear)
permanent.Name = "PermanentLantern"
permanent.RequiresHandle = false
assert(player.Backpack and player.Backpack:IsA("Backpack"))
assert(player.StarterGear:IsA("StarterGear"))
assert(player:FindFirstChildOfClass("Backpack") == player.Backpack)
assert(not player.Backpack:FindFirstChild("DefaultHammer"))
local character = assert(game:GetService("CharacterService"):LoadCharacter(player))
local humanoid = assert(character:FindFirstChildOfClass("Humanoid"))
assert(player.Backpack:FindFirstChild("DefaultHammer"))
assert(player.Backpack:FindFirstChild("PermanentLantern"))
assert(#player.Backpack:GetChildren() == 2)
local tool = player.Backpack.DefaultHammer
local events = {}
tool.Equipped:Connect(function() table.insert(events, "equipped") end)
tool.Unequipped:Connect(function() table.insert(events, "unequipped") end)
tool.Activated:Connect(function() table.insert(events, "activated") end)
tool.Deactivated:Connect(function() table.insert(events, "deactivated") end)
humanoid:EquipTool(tool)
assert(tool.Parent == character)
assert(events[1] == "equipped")
tool:Activate()
tool:Deactivate()
assert(events[2] == "activated" and events[3] == "deactivated")
tool:Activate()
humanoid:UnequipTools()
assert(tool.Parent == player.Backpack)
assert(events[4] == "activated" and events[5] == "deactivated" and events[6] == "unequipped")
local second = player.Backpack.PermanentLantern
humanoid:EquipTool(tool)
humanoid:EquipTool(second)
assert(tool.Parent == player.Backpack)
assert(second.Parent == character)
assert(not tool.ManualActivationOnly)
tool.ManualActivationOnly = true
assert(tool.ManualActivationOnly)
local needsHandle = Instance.new("Tool", player.Backpack)
local activations, deactivations, equips = 0, 0, 0
needsHandle.Activated:Connect(function() activations += 1 end)
needsHandle.Deactivated:Connect(function() deactivations += 1 end)
needsHandle.Equipped:Connect(function() equips += 1 end)
humanoid:EquipTool(needsHandle)
assert(equips == 0)
needsHandle:Activate()
assert(activations == 0)
local handle = Instance.new("Part", needsHandle)
handle.Name = "Handle"
humanoid:UnequipTools()
humanoid:EquipTool(needsHandle)
assert(equips == 1)
needsHandle:Activate()
assert(activations == 1)
needsHandle.Enabled = false
assert(deactivations == 0)
needsHandle:Activate()
needsHandle:Deactivate()
assert(activations == 1 and deactivations == 0)
needsHandle.Enabled = true
needsHandle:Activate()
assert(activations == 2)
needsHandle.RequiresHandle = false
handle:Destroy()
needsHandle:Deactivate()
assert(deactivations == 1)
needsHandle:Destroy()
local seat = Instance.new("Seat", workspace)
seat.Position = Vector3.new(0, 3, 0)
assert(seat:IsA("Part"))
local sitting = {}
humanoid.Seated:Connect(function(active, part)
    sitting[#sitting + 1] = {active, part}
end)
local states = {}
humanoid.StateChanged:Connect(function(old, new)
    states[#states + 1] = new
end)
assert(not humanoid.Sit and humanoid.SeatPart == nil and seat.Occupant == nil)
seat:Sit(humanoid)
assert(humanoid.Sit == true and humanoid.SeatPart == seat and seat.Occupant == humanoid)
assert(humanoid:GetState() == "Seated")
assert(sitting[1][1] == true and sitting[1][2] == seat)
assert(states[#states] == "Seated")
humanoid.Sit = false
assert(not humanoid.Sit and humanoid.SeatPart == nil and seat.Occupant == nil)
assert(sitting[#sitting][1] == false and sitting[#sitting][2] == nil)
assert(humanoid:GetState() == "Idle")
seat.Disabled = true
seat:Sit(humanoid)
assert(seat.Occupant == nil)
seat.Disabled = false
local vehicle = Instance.new("VehicleSeat", workspace)
assert(vehicle:IsA("Seat") and vehicle:IsA("BasePart"))
assert(vehicle.MaxSpeed == 25)
assert(vehicle.HeadsUpDisplay)
assert(vehicle.Occupant == nil)
vehicle:Destroy()
player.StarterGear.PermanentLantern:Destroy()
assert(game:GetService("CharacterService"):UnloadCharacter(player))
local replacement = assert(game:GetService("CharacterService"):LoadCharacter(player))
assert(replacement ~= character)
assert(player.Backpack:FindFirstChild("DefaultHammer"))
assert(not player.Backpack:FindFirstChild("PermanentLantern"))
assert(player.Backpack:FindFirstChild("DefaultHammer") ~= tool)
assert(#player.Backpack:GetChildren() == 1)
assert(player.StarterGear:FindFirstChild("PermanentLantern") == nil)
print("SEAT_BACKPACK_LUAU_PASSED")
`, "seat_backpack_roundtrip")
    fmt.println("SEAT_BACKPACK_SMOKE_PASSED")
}
