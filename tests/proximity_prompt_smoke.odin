package main

import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "vendor:sdl3"

STEP_DT :: f32(1.0 / 60.0)
VIEWPORT_WIDTH :: i32(800)
VIEWPORT_HEIGHT :: i32(600)

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic(name)
	}
}

step :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM, count := 1) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(environment, script_vm, STEP_DT)
	}
}

key :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM, down: bool) {
	event: sdl3.Event
	event.type = .KEY_DOWN if down else .KEY_UP
	event.key.scancode = .E
	engine_runtime.Environment_SetEvent(environment, script_vm, event)
}

luau_global_object :: proc(script_vm: ^vm.VM, name: string) -> ^classes.Object {
	vm.GetGlobal(script_vm.L, name)
	object := cast(^classes.Object)vm.UserdataValue(script_vm.L, -1)
	vm.Pop(script_vm.L)
	return object
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	view: renderer.RendererObject
	engine_runtime.Environment_Init(&environment, &script_vm, &view)
	engine_runtime.Environment_Set_Mode(&environment, .Singleplayer)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	view.HasViewportRect = true
	view.ViewportRect = {0, 0, VIEWPORT_WIDTH, VIEWPORT_HEIGHT}

	players := cast(^services.Players)services.Ensure_Service(&environment.services, "Players")
	assert(players != nil)
	players.local_player = services.Players_Add(players, script_vm.L, 1, "Prompter")
	assert(players.local_player != nil)

	run_script(
		&script_vm,
		`
local workspace = game:GetService("Workspace")
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 20)
workspace.CurrentCamera.FieldOfView = 60

player = game:GetService("Players").LocalPlayer
assert(player ~= nil, "no local player")

local function counter()
	return {shown = 0, hidden = 0, triggered = 0, began = 0, ended = 0, lastPlayer = nil}
end
makeCounter = counter

promptPart = Instance.new("Part", workspace)
promptPart.Name = "PromptPart"
promptPart.Size = Vector3.new(8, 8, 8)
promptPart.CFrame = CFrame.new(0, 0, 0)
promptPart.Anchored = true
promptPart.CanCollide = true
promptPart.CanQuery = true

prompt = Instance.new("ProximityPrompt", promptPart)
counts = makeCounter()
prompt.PromptShown:Connect(function(p) counts.shown += 1; counts.lastPlayer = p end)
prompt.PromptHidden:Connect(function(p) counts.hidden += 1; counts.lastPlayer = p end)
prompt.Triggered:Connect(function(p) counts.triggered += 1; counts.lastPlayer = p end)
prompt.PromptButtonHoldBegan:Connect(function(p) counts.began += 1; counts.lastPlayer = p end)
prompt.PromptButtonHoldEnded:Connect(function(p) counts.ended += 1; counts.lastPlayer = p end)

assert(prompt.ClassName == "ProximityPrompt", "wrong ClassName")
assert(prompt:IsA("ProximityPrompt"), "prompt must be a ProximityPrompt")
assert(prompt:IsA("Instance"), "prompt must inherit from Instance")
assert(prompt.ActionText == "Interact", "default ActionText must be Interact")
assert(prompt.ObjectText == "", "default ObjectText must be empty")
assert(prompt.KeyCode == Enum.KeyCode.E, "default KeyCode must be E")
assert(prompt.MaxActivationDistance == 10, "default MaxActivationDistance must be 10")
assert(prompt.HoldDuration == 0, "default HoldDuration must be 0")
assert(prompt.Enabled == true, "default Enabled must be true")

prompt.ActionText = "Open"
prompt.ObjectText = "Door"
assert(prompt.ActionText == "Open", "ActionText round trip failed")
assert(prompt.ObjectText == "Door", "ObjectText round trip failed")
prompt.HoldDuration = 0.25
assert(prompt.HoldDuration == 0.25, "HoldDuration round trip failed")
prompt.HoldDuration = 0
prompt.MaxActivationDistance = 512

character = assert(game:GetService("CharacterService"):LoadCharacter(player))
hrp = assert(character:FindFirstChild("HumanoidRootPart"))
placeCharacter = function(x, y, z)
	character:PivotTo(CFrame.new(x, y, z))
	hrp.Anchored = true
	hrp.Position = Vector3.new(x, y, z)
end
placeCharacter(0, 20, 2000)
`,
		"proximityprompt_setup",
	)

	step(&environment, &script_vm, 2)
	run_script(
		&script_vm,
		`
local c = counts
assert(c.shown == 0 and c.hidden == 0, "out-of-range character must not show the prompt")
assert(prompt:FindFirstChild("PromptUI") == nil, "prompt ui must not exist before first show")
`,
		"proximityprompt_out_of_range",
	)

	run_script(&script_vm, `placeCharacter(0, 6, 5)`, "proximityprompt_move_in_range")
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`
local c = counts
assert(c.shown == 1, "prompt must show once when the character comes in range")
assert(c.hidden == 0, "no hidden before the first shown")
assert(c.lastPlayer == player, "shown must pass the local player")
local ui = prompt:FindFirstChild("PromptUI")
assert(ui ~= nil, "default ui container must be created on show")
assert(ui.ClassName == "BillboardGui", "default ui container must be a BillboardGui")
assert(ui.Enabled == true, "default ui must be enabled while shown")
local container = ui:FindFirstChild("Container")
assert(container ~= nil, "default ui must contain the Container frame")
assert(container:FindFirstChild("ActionLabel").Text == "Open", "action label must show ActionText")
assert(container:FindFirstChild("ObjectLabel").Text == "Door", "object label must show ObjectText")
assert(container:FindFirstChild("KeyLabel").Text == "E", "key label must show the key name")
assert(container:FindFirstChild("ActionLabel").BackgroundTransparency == 1, "action label background must be transparent")
assert(container:FindFirstChild("KeyLabel").BackgroundTransparency == 1, "key label background must be transparent")
`,
		"proximityprompt_shown",
	)
	{
		prompt_object := luau_global_object(&script_vm, "prompt")
		assert(prompt_object != nil)
		prompt := cast(^classes.ProximityPrompt)prompt_object
		assert(prompt.shown, "prompt must be marked shown in range")
		assert(prompt.enabled)
	}

	step(&environment, &script_vm, 2)
	run_script(
		&script_vm,
		`assert(counts.shown == 1 and counts.hidden == 0, "shown must not refire while in range")`,
		"proximityprompt_shown_stable",
	)

	key(&environment, &script_vm, true)
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`
assert(counts.triggered == 1, "key press must fire Triggered exactly once")
assert(counts.lastPlayer == player, "Triggered must pass the local player")
`,
		"proximityprompt_triggered",
	)
	step(&environment, &script_vm, 2)
	run_script(
		&script_vm,
		`assert(counts.triggered == 1, "holding the key must not refire Triggered")`,
		"proximityprompt_triggered_no_refire",
	)
	key(&environment, &script_vm, false)
	step(&environment, &script_vm)

	run_script(&script_vm, `prompt.HoldDuration = 0.5`, "proximityprompt_set_hold")
	key(&environment, &script_vm, true)
	step(&environment, &script_vm, 10)
	run_script(
		&script_vm,
		`
assert(counts.began == 1, "hold must begin once began=" .. counts.began)
assert(counts.triggered == 1, "hold must not trigger before HoldDuration trig=" .. counts.triggered)
assert(counts.ended == 0, "hold must not end while the key is held ended=" .. counts.ended .. " began=" .. counts.began .. " trig=" .. counts.triggered .. " shown=" .. counts.shown .. " hidden=" .. counts.hidden)
`,
		"proximityprompt_hold_in_progress",
	)
	key(&environment, &script_vm, false)
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`
assert(counts.ended == 1, "releasing during hold must fire PromptButtonHoldEnded")
assert(counts.triggered == 1, "releasing during hold must not trigger")
`,
		"proximityprompt_hold_cancelled",
	)

	key(&environment, &script_vm, true)
	step(&environment, &script_vm, 40)
	run_script(
		&script_vm,
		`
assert(counts.began == 2, "second hold must begin began=" .. counts.began)
assert(counts.triggered == 2, "completed hold must fire Triggered trig=" .. counts.triggered .. " progress=" .. tostring(prompt.HoldProgress) .. " began=" .. counts.began .. " ended=" .. counts.ended .. " shown=" .. counts.shown .. " hidden=" .. counts.hidden)
assert(counts.ended == 1, "completed hold must not fire PromptButtonHoldEnded")
`,
		"proximityprompt_hold_completed",
	)
	key(&environment, &script_vm, false)
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`
assert(counts.ended == 1, "releasing after completion must not fire PromptButtonHoldEnded")
`,
		"proximityprompt_hold_released_after_complete",
	)
	run_script(&script_vm, `prompt.HoldDuration = 0`, "proximityprompt_clear_hold")

	run_script(&script_vm, `prompt.Enabled = false`, "proximityprompt_disable")
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`
assert(counts.hidden == 1, "disabling a shown prompt must hide it")
assert(counts.shown == 1, "disabling must not refire shown")
local ui = prompt:FindFirstChild("PromptUI")
assert(ui.Enabled == false, "ui must be disabled while hidden")
`,
		"proximityprompt_disabled_hidden",
	)

	run_script(&script_vm, `prompt.Enabled = true`, "proximityprompt_enable")
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(counts.shown == 2, "re-enabling in range must show again")`,
		"proximityprompt_reenabled_shown",
	)

	run_script(&script_vm, `placeCharacter(0, 20, 2000)`, "proximityprompt_move_far")
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`
assert(counts.hidden == 2, "moving out of range must hide the prompt")
assert(counts.lastPlayer == player, "hidden must pass the local player")
`,
		"proximityprompt_hidden_far",
	)

	run_script(&script_vm, `placeCharacter(0, 6, 5)`, "proximityprompt_move_back")
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(counts.shown == 3, "returning in range must show again")`,
		"proximityprompt_back_shown",
	)

	run_script(
		&script_vm,
		`
local clone = prompt:Clone()
assert(clone:IsA("ProximityPrompt"), "clone must be a ProximityPrompt")
assert(clone.ActionText == "Open", "clone must copy ActionText")
assert(clone.ObjectText == "Door", "clone must copy ObjectText")
assert(clone.KeyCode == Enum.KeyCode.E, "clone must copy KeyCode")
assert(clone.MaxActivationDistance == 512, "clone must copy MaxActivationDistance")
clone:Destroy()
`,
		"proximityprompt_clone",
	)

	run_script(&script_vm, `prompt:Destroy()`, "proximityprompt_destroy")
	step(&environment, &script_vm, 2)
	{
		descriptor := services.Find_Service(&environment.services, "UserInputService")
		assert(descriptor != nil && descriptor.object != nil)
		service := cast(^services.UserInputService)descriptor.object
		assert(service.proximity_current == nil, "destroyed prompt must clear the current prompt")
	}
	run_script(
		&script_vm,
		`
assert(counts.shown == 3, "destroying must not refire shown")
assert(counts.hidden == 2, "destroying must not fire hidden")
`,
		"proximityprompt_destroyed_stable",
	)

	fmt.println("proximity prompt smoke ok")
}
