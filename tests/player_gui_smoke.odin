package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("PlayerGui smoke failed")
	}
}

run_internal_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("PlayerGui internal setup failed")
	}
}

alpha_at :: proc(surface: ^kineffi.KineSkiaSurface, x, y: i32) -> u8 {
	r, g, b, a: u8
	kineffi.Kine_Skia_Surface_GetPixel(surface, x, y, &r, &g, &b, &a)
	return a
}

main :: proc() {
	script_vm := vm.New()
	view: renderer.RendererObject
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, &view)
	engine_runtime.Environment_Set_Mode(&environment, .Standalone)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	run_internal_script(
		&script_vm,
		`
local starter = game:GetService("StarterGui")
local hud = Instance.new("ScreenGui", starter)
hud.Name = "Hud"
hud.ResetOnSpawn = false
local frame = Instance.new("Frame", hud)
frame.Name = "Panel"
frame.Size = UDim2.fromOffset(25, 25)
frame.Active = true
local script = Instance.new("LocalScript", hud)
script.Name = "HudLocalScript"
local reset = Instance.new("ScreenGui", starter)
reset.Name = "ResetHud"
local skip = Instance.new("ScreenGui", starter)
skip.Name = "Unclonable"
skip.Archivable = false

local replicated = Instance.new("ScreenGui", game:GetService("ReplicatedStorage"))
replicated.Name = "ReplicatedHud"
local replicated_panel = Instance.new("Frame", replicated)
replicated_panel.Name = "Panel"
replicated_panel.Active = true
replicated_panel.Position = UDim2.fromOffset(80, 0)
replicated_panel.Size = UDim2.fromOffset(25, 25)
replicated_panel.BackgroundColor3 = Color3.new(0, 1, 0)

local core_screen = Instance.new("ScreenGui", game:GetService("CoreGui"))
core_screen.Name = "SelectionGui"
core_screen.RenderOnTop = true
local core_panel = Instance.new("Frame", core_screen)
core_panel.Name = "SelectionHandle"
core_panel.Active = true
core_panel.Position = UDim2.fromOffset(0, 25)
core_panel.Size = UDim2.fromOffset(25, 25)
core_panel.BackgroundColor3 = Color3.new(0, 0, 1)

local chrome_screen = Instance.new("ScreenGui", game:GetService("CoreGui"))
chrome_screen.Name = "EditorChrome"
local chrome_panel = Instance.new("Frame", chrome_screen)
chrome_panel.Name = "EditorBackground"
chrome_panel.Active = true
chrome_panel.Position = UDim2.fromOffset(30, 25)
chrome_panel.Size = UDim2.fromOffset(20, 20)
chrome_panel.BackgroundColor3 = Color3.new(0, 0, 1)

local workspace_gui = Instance.new("ScreenGui", workspace)
workspace_gui.Name = "WorkspaceHud"
local workspace_panel = Instance.new("Frame", workspace_gui)
workspace_panel.Name = "Panel"
workspace_panel.Active = true
workspace_panel.Position = UDim2.fromOffset(60, 25)
workspace_panel.Size = UDim2.fromOffset(20, 20)
workspace_panel.BackgroundColor3 = Color3.new(0, 0, 1)

local server_storage_gui = Instance.new("ScreenGui", game:GetService("ServerStorage"))
server_storage_gui.Name = "ServerStorageGui"
local server_storage_panel = Instance.new("Frame", server_storage_gui)
server_storage_panel.Position = UDim2.fromOffset(100, 25)
server_storage_panel.Size = UDim2.fromOffset(20, 20)
server_storage_panel.BackgroundColor3 = Color3.new(1, 0, 0)
`,
		"prepare_starter_gui",
	)

	starter_gui := services.Ensure_Service(&environment.services, "StarterGui")
	starter_hud := classes.Find_First_Child(starter_gui, "Hud")
	local_script :=
		starter_hud != nil ? classes.Find_First_Child(starter_hud, "HudLocalScript") : nil
	assert(local_script != nil && classes.Is_A(local_script, "LocalScript"))
	classes.LocalScript_Set_Source(
		cast(^classes.LocalScript)local_script,
		"local hud = script.Parent; " +
		"hud:SetAttribute('HudRuns', (hud:GetAttribute('HudRuns') or 0) + 1); " +
		"assert(hud.Parent == game:GetService('Players').LocalPlayer.PlayerGui)",
	)

	players := cast(^services.Players)services.Ensure_Service(&environment.services, "Players")
	local_player := services.Players_Add(players, script_vm.L, 1, "Local")
	players.local_player = local_player
	_ = services.Players_Add(players, script_vm.L, 2, "Other")
	run_script(
		&script_vm,
		`
local players = game:GetService("Players")
local player = players.LocalPlayer
gui = player.PlayerGui
local other = players.Other.PlayerGui
assert(gui == player:FindFirstChild("PlayerGui") and gui.Parent == player)
assert(gui.Hud ~= game.StarterGui.Hud and gui.Hud ~= other.Hud)
assert(gui.Hud.Panel ~= game.StarterGui.Hud.Panel and gui:FindFirstChild("Unclonable") == nil)
assert(gui.Hud.ResetOnSpawn == false and gui.ResetHud.ResetOnSpawn)
gui.Hud.Panel.Position = UDim2.fromOffset(40, 0)
other.Hud.Panel.Position = UDim2.fromOffset(100, 0)
assert(game.StarterGui.Hud.Panel.Position.X.Offset == 0)
resetBeforeSpawn = gui.ResetHud
`,
		"verify_independent_clones",
	)
	engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
	run_script(
		&script_vm,
		`assert(gui.Hud:GetAttribute('HudRuns') == 1, "local PlayerGui script did not execute")`,
		"verify_only_local_script",
	)

	surface := kineffi.Kine_Skia_Surface_Create(120, 50)
	assert(surface != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	engine_runtime.Environment_Render_Overlay(
		&environment,
		&script_vm,
		surface,
		120,
		50,
		1.0 / 60.0,
	)
	kineffi.Kine_Skia_Surface_Flush(surface)
	assert(alpha_at(surface, 5, 5) == 0, "template GUI rendered")
	assert(alpha_at(surface, 45, 5) == 255, "local PlayerGui did not render")
	assert(
		alpha_at(surface, 85, 5) == 0,
		"ReplicatedStorage ScreenGui rendered in the overlay pass",
	)
	assert(alpha_at(surface, 105, 5) == 0, "another player's GUI rendered")
	assert(alpha_at(surface, 5, 30) == 255, "CoreGui editor selection UI did not render")
	assert(
		classes.GuiObject_find_topmost(&environment.classes, 5, 30) != nil,
		"CoreGui editor selection UI did not participate in hit testing",
	)
	assert(
		alpha_at(surface, 110, 30) == 0,
		"ServerStorage GUI incorrectly rendered in the overlay pass",
	)
	assert(
		alpha_at(surface, 35, 30) == 0,
		"CoreGui editor chrome incorrectly rendered in the overlay pass",
	)
	assert(
		alpha_at(surface, 65, 30) == 0,
		"Workspace GUI incorrectly rendered in the overlay pass",
	)
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	engine_runtime.Environment_Render_2D(&environment, &script_vm, surface, 120, 50, 1.0 / 60.0)
	kineffi.Kine_Skia_Surface_Flush(surface)
	assert(
		alpha_at(surface, 35, 30) == 255,
		"CoreGui editor chrome did not render in the scene pass",
	)
	assert(alpha_at(surface, 65, 30) == 255, "Workspace GUI did not render in the scene pass")
	assert(alpha_at(surface, 85, 5) == 0, "ReplicatedStorage ScreenGui rendered in the scene pass")
	assert(alpha_at(surface, 110, 30) == 255, "ServerStorage GUI did not render in the scene pass")
	assert(classes.GuiObject_find_topmost(&environment.classes, 45, 5) != nil)
	assert(classes.GuiObject_find_topmost(&environment.classes, 5, 5) == nil)
	assert(
		classes.GuiObject_find_topmost(&environment.classes, 85, 5) == nil,
		"ReplicatedStorage GUI participated in hit testing",
	)

	engine_runtime.Environment_Set_Mode(&environment, .Editor)
	run_script(
		&script_vm,
		`game:GetService("StarterGui").ShowDevelopmentGui = false`,
		"hide_development_gui",
	)
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	engine_runtime.Environment_Render_Overlay(
		&environment,
		&script_vm,
		surface,
		120,
		50,
		1.0 / 60.0,
	)
	kineffi.Kine_Skia_Surface_Flush(surface)
	assert(
		alpha_at(surface, 5, 5) == 0,
		"ShowDevelopmentGui=false did not hide StarterGui in Editor mode",
	)
	assert(
		alpha_at(surface, 85, 5) == 0,
		"ReplicatedStorage ScreenGui rendered in Editor mode with ShowDevelopmentGui=false",
	)
	assert(
		classes.GuiObject_find_topmost(&environment.classes, 5, 5) == nil,
		"hidden development GUI still participated in hit testing",
	)
	assert(
		classes.GuiObject_find_topmost(&environment.classes, 85, 5) == nil,
		"hidden ReplicatedStorage GUI still participated in hit testing",
	)
	assert(alpha_at(surface, 45, 5) == 255, "hiding development GUI also hid PlayerGui")
	assert(
		alpha_at(surface, 5, 30) == 255,
		"ShowDevelopmentGui=false hid CoreGui editor selection UI",
	)
	assert(
		classes.GuiObject_find_topmost(&environment.classes, 5, 30) != nil,
		"CoreGui editor selection UI stopped participating in hit testing",
	)
	assert(
		alpha_at(surface, 35, 30) == 0,
		"CoreGui editor chrome rendered in the overlay pass in Editor mode",
	)

	run_script(
		&script_vm,
		`game:GetService("StarterGui").ShowDevelopmentGui = true`,
		"show_development_gui",
	)
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	engine_runtime.Environment_Render_Overlay(
		&environment,
		&script_vm,
		surface,
		120,
		50,
		1.0 / 60.0,
	)
	kineffi.Kine_Skia_Surface_Flush(surface)
	assert(
		alpha_at(surface, 5, 5) == 255,
		"ShowDevelopmentGui=true did not restore StarterGui in Editor mode",
	)
	assert(alpha_at(surface, 85, 5) == 0, "ReplicatedStorage ScreenGui rendered in Editor mode")
	assert(
		alpha_at(surface, 5, 30) == 255,
		"CoreGui editor selection UI disappeared when development GUI was enabled",
	)

	engine_runtime.Environment_Set_Mode(&environment, .Standalone)
	players.local_player = nil
	run_script(
		&script_vm,
		`game:GetService("StarterGui").ShowDevelopmentGui = false`,
		"disable_development_gui_outside_editor",
	)
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	engine_runtime.Environment_Render_Overlay(
		&environment,
		&script_vm,
		surface,
		120,
		50,
		1.0 / 60.0,
	)
	kineffi.Kine_Skia_Surface_Flush(surface)
	assert(
		alpha_at(surface, 5, 5) == 255,
		"ShowDevelopmentGui affected StarterGui outside Editor mode",
	)
	assert(
		alpha_at(surface, 85, 5) == 0,
		"ReplicatedStorage ScreenGui rendered outside Editor mode",
	)
	assert(
		alpha_at(surface, 5, 30) == 255,
		"CoreGui editor selection UI disappeared outside Editor mode",
	)
	players.local_player = local_player
	run_script(
		&script_vm,
		`game:GetService("StarterGui").ShowDevelopmentGui = true`,
		"restore_development_gui",
	)
	run_script(
		&script_vm,
		`
local clone = game:GetService("ReplicatedStorage").ReplicatedHud:Clone()
clone.Parent = game:GetService("Players").LocalPlayer.PlayerGui
`,
		"clone_replicated_gui",
	)
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	engine_runtime.Environment_Render_Overlay(
		&environment,
		&script_vm,
		surface,
		120,
		50,
		1.0 / 60.0,
	)
	kineffi.Kine_Skia_Surface_Flush(surface)
	assert(
		alpha_at(surface, 85, 5) == 255,
		"ReplicatedStorage GUI cloned into PlayerGui did not render",
	)
	assert(
		classes.GuiObject_find_topmost(&environment.classes, 85, 5) != nil,
		"ReplicatedStorage GUI cloned into PlayerGui did not participate in hit testing",
	)
	run_script(
		&script_vm,
		`game:GetService("Players").LocalPlayer.PlayerGui.ReplicatedHud:Destroy()`,
		"destroy_cloned_replicated_gui",
	)

	for _ in 0 ..< 2 {
		character, ok := classes.Push_New(
			&environment.classes,
			&script_vm,
			"CharacterModel",
			false,
		)
		assert(ok)
		services.Player_Set_Character(
			local_player,
			script_vm.L,
			cast(^classes.CharacterModel)character,
		)
		vm.Pop(script_vm.L)
	}
	run_script(
		&script_vm,
		`
assert(gui == game:GetService("Players").LocalPlayer.PlayerGui)
assert(gui.ResetHud ~= resetBeforeSpawn)
assert(gui.Hud.Panel.Position.X.Offset == 40)

local part = Instance.new("Part")
assert(part.CanTouch)
part.CanTouch = false
assert(not part:Clone().CanTouch)
assert(Instance.new("Script"):IsA("BaseScript"))
assert(Instance.new("LocalScript"):IsA("BaseScript"))
assert(not Instance.new("ModuleScript"):IsA("BaseScript"))
`,
		"verify_respawn_and_building_apis",
	)

	fmt.println("PLAYER_GUI_SMOKE_PASSED")
}
