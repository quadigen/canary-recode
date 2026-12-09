package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

run :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {fmt.eprintln(name, err); delete(err); panic("backpack multiplayer replication failed")}
}

main :: proc() {
	server_vm := vm.New()
	client_vm := vm.New()
	server, client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)
	defer {
		vm.Close(&server_vm)
		vm.Close(&client_vm)
		engine_runtime.Environment_Destroy(&server)
		engine_runtime.Environment_Destroy(&client)
	}

	run(
		&server_vm,
		`
local pack = game:GetService("StarterPack")
local tool = Instance.new("Tool", pack)
tool.Name = "SharedStarterTool"
tool.RequiresHandle = false
local marker = Instance.new("NumberValue", pack)
marker.Name = "ScriptRunMarker"
local backpackScript = Instance.new("LocalScript", pack)
backpackScript.Name = "PackLocalScript"
game:GetService("Players").PlayerAdded:Connect(function(player)
	local gear = Instance.new("Tool", player.StarterGear)
	gear.Name = "PersistentGear"
	gear.RequiresHandle = false
end)
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39774))
`,
		"backpack_server_setup",
	)
	starter := services.Ensure_Service(&server.services, "StarterPack")
	script := classes.Find_First_Child(starter, "PackLocalScript")
	assert(script != nil)
	classes.LocalScript_Set_Source(
		cast(^classes.LocalScript)script,
		`local m = script.Parent:FindFirstChild("ScriptRunMarker"); if m then m.Value += 1 end`,
	)
	_ = services.Ensure_Service(&client.services, "ScriptContext")
	run(
		&client_vm,
		`
assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39774))
`,
		"backpack_client_connect",
	)
	for _ in 0 ..< 230 {
		engine_runtime.Environment_Update_Step(&server, &server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Update_Step(&client, &client_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&server, &server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &client_vm, 1.0 / 60.0)
		time.sleep(time.Millisecond)
	}
	run(
		&server_vm,
		`
local player = assert(game:GetService("Players"):GetPlayers()[1])
assert(player.Backpack:FindFirstChild("SharedStarterTool"), "server starter backpack missing")
assert(player.Backpack:FindFirstChild("PersistentGear"), "server persistent backpack missing")
assert(player.StarterGear:FindFirstChild("PersistentGear"), "server StarterGear missing")
assert(player.Character, "server character missing")
`,
		"backpack_server_verify",
	)

	run(
		&client_vm,
		`
local player = assert(game:GetService("Players").LocalPlayer)
assert(player.Backpack:IsA("Backpack"))
assert(player.StarterGear:IsA("StarterGear"))
local tools = player.Backpack:GetChildren()
print("CLIENT_BACKPACK_COUNT", #tools)
for _, t in tools do print("CLIENT_TOOL", t.Name, t.ClassName) end
assert(player.Backpack:FindFirstChild("SharedStarterTool"), "client starter tool not replicated")
assert(player.Backpack:FindFirstChild("PersistentGear"), "client gear clone not replicated")
assert(player.StarterGear:FindFirstChild("PersistentGear"), "client StarterGear not replicated")
assert(player.Backpack:FindFirstChild("PackLocalScript"), "Backpack LocalScript not replicated")
assert(player.Backpack:FindFirstChild("ScriptRunMarker"), "Backpack non-Tool content not replicated")
print("BACKPACK_NETWORK_MARKER", player.Backpack.ScriptRunMarker.Value)
assert(player.Backpack.ScriptRunMarker.Value == 1, "Backpack LocalScript did not run")
assert(game:GetService("StarterPack").ScriptRunMarker.Value == 0)
`,
		"backpack_client_verify",
	)
	run(
		&server_vm,
		`
local player = game:GetService("Players"):GetPlayers()[1]
local character = assert(player.Character)
local humanoid = assert(character:FindFirstChildOfClass("Humanoid"))
humanoid:EquipTool(player.Backpack.SharedStarterTool)
assert(character:FindFirstChild("SharedStarterTool"))
assert(not player.Backpack:FindFirstChild("SharedStarterTool"))
`,
		"backpack_server_equip",
	)
	for _ in 0 ..< 130 {
		engine_runtime.Environment_Render_Step(&server, &server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &client_vm, 1.0 / 60.0)
		time.sleep(time.Millisecond)
	}
	run(
		&client_vm,
		`
local player = game:GetService("Players").LocalPlayer
assert(player.Character, "client character should exist")
assert(player.Character:FindFirstChild("SharedStarterTool"), "client does not see equipped tool")
assert(player.Backpack:FindFirstChild("SharedStarterTool") == nil, "client backpack still contains equipped tool")
`,
		"backpack_client_equip_verify",
	)
	run(
		&server_vm,
		`
local player = game:GetService("Players"):GetPlayers()[1]
local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
humanoid:UnequipTools()
assert(player.Backpack:FindFirstChild("SharedStarterTool"))
`,
		"backpack_server_unequip",
	)
	for _ in 0 ..< 130 {
		engine_runtime.Environment_Render_Step(&server, &server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &client_vm, 1.0 / 60.0)
		time.sleep(time.Millisecond)
	}
	run(
		&client_vm,
		`
local player = game:GetService("Players").LocalPlayer
assert(player.Backpack:FindFirstChild("SharedStarterTool"), "client lost tool after unequip")
assert(not player.Character:FindFirstChild("SharedStarterTool"), "client still has equipped tool")
`,
		"backpack_client_unequip_verify",
	)
	fmt.println("BACKPACK_REPLICATION_SMOKE_PASSED")
}
