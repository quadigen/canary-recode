package main

import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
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

run_script_internal :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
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

motion :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM, x, y: f32) {
	event: sdl3.Event
	event.type = .MOUSE_MOTION
	event.motion.x = x
	event.motion.y = y
	engine_runtime.Environment_SetEvent(environment, script_vm, event)
}

press :: proc(
	environment: ^engine_runtime.Environment,
	script_vm: ^vm.VM,
	button: u8,
	x, y: f32,
	down: bool,
) {
	event: sdl3.Event
	event.type = .MOUSE_BUTTON_DOWN if down else .MOUSE_BUTTON_UP
	event.button.button = button
	event.button.x = x
	event.button.y = y
	engine_runtime.Environment_SetEvent(environment, script_vm, event)
}

luau_global_object :: proc(script_vm: ^vm.VM, name: string) -> ^classes.Object {
	vm.GetGlobal(script_vm.L, name)
	object := cast(^classes.Object)vm.UserdataValue(script_vm.L, -1)
	vm.Pop(script_vm.L)
	return object
}

assert_no_error :: proc(err: ^serializer.Error, what: string) {
	if serializer.Error_Is_None(err^) {return}
	message := serializer.Error_String(err^)
	serializer.Error_Delete(err)
	detail := fmt.tprintf("%s: %s", what, message)
	delete(message)
	panic(detail)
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
	players.local_player = services.Players_Add(players, script_vm.L, 1, "Clicker")
	assert(players.local_player != nil)

	run_script(
		&script_vm,
		`
local workspace = game:GetService("Workspace")
-- Otherwise the camera follows the character away from the part under the mouse.
workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 20)
workspace.CurrentCamera.FieldOfView = 60

player = game:GetService("Players").LocalPlayer
assert(player ~= nil, "no local player")

local function counter()
	return {click = 0, alias = 0, right = 0, enter = 0, leave = 0, lastPlayer = nil}
end

local function watch(det, c)
	det.MouseClick:Connect(function(p) c.click += 1; c.lastPlayer = p end)
	det.mouseClick:Connect(function(p) c.alias += 1 end)
	det.RightMouseClick:Connect(function(p) c.right += 1; c.lastPlayer = p end)
	det.MouseHoverEnter:Connect(function(p) c.enter += 1; c.lastPlayer = p end)
	det.MouseHoverLeave:Connect(function(p) c.leave += 1; c.lastPlayer = p end)
	return c
end
makeCounter = counter
watchDetector = watch

targetPart = Instance.new("Part", workspace)
targetPart.Name = "Target"
targetPart.Size = Vector3.new(8, 8, 8)
targetPart.CFrame = CFrame.new(0, 0, 0)
targetPart.Anchored = true
targetPart.CanCollide = true
targetPart.CanQuery = true

mainDetector = Instance.new("ClickDetector", targetPart)
mainCounts = watchDetector(mainDetector, makeCounter())

assert(mainDetector.ClassName == "ClickDetector", "wrong ClassName")
assert(mainDetector:IsA("ClickDetector"), "detector must be a ClickDetector")
assert(mainDetector:IsA("Instance"), "detector must inherit from Instance")
assert(mainDetector.MaxActivationDistance == 32, "default MaxActivationDistance must be 32")
assert(mainDetector.CursorIcon == "", "default CursorIcon must be empty")
assert(tostring(mainDetector.CursorIconContent.Uri) == "", "default CursorIconContent must be empty")

mainDetector.CursorIcon = "builtin://icons/Folder.svg"
assert(mainDetector.CursorIcon == "builtin://icons/Folder.svg", "CursorIcon round trip failed")
assert(mainDetector.CursorIconContent.Uri == "builtin://icons/Folder.svg", "CursorIconContent must mirror CursorIcon")

mainDetector.CursorIconContent = Content.fromUri("builtin://icons/Part.svg")
assert(mainDetector.CursorIconContent.Uri == "builtin://icons/Part.svg", "CursorIconContent round trip failed")
assert(mainDetector.CursorIcon == "builtin://icons/Part.svg", "CursorIcon must mirror CursorIconContent")

mainDetector.CursorIcon = "builtin://icons/Folder.svg"
mainDetector.MaxActivationDistance = 48
assert(mainDetector.MaxActivationDistance == 48, "MaxActivationDistance round trip failed")
mainDetector.MaxActivationDistance = 32

local clone = mainDetector:Clone()
assert(clone:IsA("ClickDetector"), "clone must be a ClickDetector")
assert(clone.CursorIcon == "builtin://icons/Folder.svg", "clone must copy CursorIcon")
assert(clone.MaxActivationDistance == 32, "clone must copy MaxActivationDistance")
clone:Destroy()

character = assert(game:GetService("CharacterService"):LoadCharacter(player))
hrp = assert(character:FindFirstChild("HumanoidRootPart"))
placeCharacter = function(x, y, z)
	character:PivotTo(CFrame.new(x, y, z))
	hrp.Anchored = true
	hrp.Position = Vector3.new(x, y, z)
end
placeCharacter(0, 20, 100)
`,
		"clickdetector_setup",
	)

	motion(&environment, &script_vm, 400, 300)
	step(&environment, &script_vm, 2)

	run_script(
		&script_vm,
		`
local c = mainCounts
assert(c.enter == 0 and c.leave == 0, "out-of-range character must not hover")
assert(c.click == 0 and c.right == 0, "out-of-range character must not click")
`,
		"clickdetector_out_of_range",
	)
	assert(classes.ClickDetector_Hovered(&environment.classes) == nil)

	run_script(&script_vm, `placeCharacter(0, 20, 10)`, "clickdetector_move_in_range")
	step(&environment, &script_vm)

	run_script(
		&script_vm,
		`
local c = mainCounts
assert(c.enter == 1, "hover enter must fire once when the character comes in range")
assert(c.lastPlayer == player, "hover enter must pass the local player")
assert(c.leave == 0, "no leave before the first enter")
`,
		"clickdetector_hover_enter",
	)
	{
		detector_object := luau_global_object(&script_vm, "mainDetector")
		assert(detector_object != nil)
		detector := cast(^classes.ClickDetector)detector_object
		assert(classes.ClickDetector_Hovered(&environment.classes) == detector)
		assert(classes.ClickDetector_Is_Hovered(detector))
		assert(detector.cursor_icon == "builtin://icons/Folder.svg")
		assert(classes.ClickDetector_Cursor_Image(detector) != nil, "hover icon image must load")
	}

	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(mainCounts.enter == 1, "hover enter must not fire again while hovering")`,
		"clickdetector_hover_stable",
	)

	press(&environment, &script_vm, sdl3.BUTTON_LEFT, 400, 300, true)
	press(&environment, &script_vm, sdl3.BUTTON_LEFT, 400, 300, false)
	press(&environment, &script_vm, sdl3.BUTTON_RIGHT, 400, 300, true)
	press(&environment, &script_vm, sdl3.BUTTON_RIGHT, 400, 300, false)

	run_script(
		&script_vm,
		`
local c = mainCounts
assert(c.click == 1, "left press must fire MouseClick exactly once")
assert(c.alias == 1, "left press must fire the deprecated mouseClick alias")
assert(c.right == 1, "right press must fire RightMouseClick exactly once")
assert(c.lastPlayer == player, "click events must pass the clicking player")
assert(c.enter == 1 and c.leave == 0, "clicks must not disturb hover state")
`,
		"clickdetector_clicks",
	)

	run_script(&script_vm, `mainDetector.CursorIcon = ""`, "clickdetector_clear_icon")
	step(&environment, &script_vm)
	{
		detector_object := luau_global_object(&script_vm, "mainDetector")
		detector := cast(^classes.ClickDetector)detector_object
		assert(detector != nil && classes.ClickDetector_Is_Hovered(detector))
		assert(detector.cursor_icon == "")
		assert(
			classes.ClickDetector_Cursor_Image(detector) == nil,
			"blank CursorIcon must use the default icon",
		)
	}
	run_script(
		&script_vm,
		`mainDetector.CursorIcon = "builtin://icons/Folder.svg"`,
		"clickdetector_restore_icon",
	)
	step(&environment, &script_vm)
	{
		detector_object := luau_global_object(&script_vm, "mainDetector")
		detector := cast(^classes.ClickDetector)detector_object
		assert(detector != nil && classes.ClickDetector_Cursor_Image(detector) != nil)
	}
	run_script(
		&script_vm,
		`assert(mainCounts.enter == 1 and mainCounts.leave == 0, "changing CursorIcon must not refire hover")`,
		"clickdetector_icon_change_stable",
	)

	motion(&environment, &script_vm, 0, 0)
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(mainCounts.leave == 1, "moving off must fire MouseHoverLeave once")`,
		"clickdetector_hover_leave",
	)
	assert(classes.ClickDetector_Hovered(&environment.classes) == nil)

	press(&environment, &script_vm, sdl3.BUTTON_LEFT, 0, 0, true)
	press(&environment, &script_vm, sdl3.BUTTON_LEFT, 0, 0, false)
	run_script(
		&script_vm,
		`assert(mainCounts.click == 1, "clicking empty space must not fire MouseClick")`,
		"clickdetector_click_miss",
	)

	motion(&environment, &script_vm, 400, 300)
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(mainCounts.enter == 2, "hover must re-enter after a leave")`,
		"clickdetector_reenter",
	)

	run_script(&script_vm, `mainDetector.MaxActivationDistance = 5`, "clickdetector_shrink_range")
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(mainCounts.leave == 2, "shrinking MaxActivationDistance must end hover")`,
		"clickdetector_shrink_leave",
	)
	press(&environment, &script_vm, sdl3.BUTTON_LEFT, 400, 300, true)
	run_script(
		&script_vm,
		`assert(mainCounts.click == 1, "out-of-range press must not fire")`,
		"clickdetector_shrink_click",
	)

	run_script(
		&script_vm,
		`mainDetector.MaxActivationDistance = 32`,
		"clickdetector_restore_range",
	)
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(mainCounts.enter == 3, "restoring range must re-enter hover")`,
		"clickdetector_restore_enter",
	)

	run_script(&script_vm, `placeCharacter(0, 20, 100)`, "clickdetector_move_far")
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(mainCounts.leave == 3, "moving the character out of range must fire leave")`,
		"clickdetector_move_far_leave",
	)
	press(&environment, &script_vm, sdl3.BUTTON_LEFT, 400, 300, true)
	run_script(
		&script_vm,
		`assert(mainCounts.click == 1, "far character press must not fire")`,
		"clickdetector_far_click",
	)

	run_script(&script_vm, `placeCharacter(0, 20, 10)`, "clickdetector_move_back")
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(mainCounts.enter == 4, "returning in range must re-enter hover")`,
		"clickdetector_move_back_enter",
	)

	run_script(
		&script_vm,
		`
modelRoot = Instance.new("Model", workspace)
modelPart = Instance.new("Part", modelRoot)
modelPart.Name = "ModelPart"
modelPart.Size = Vector3.new(8, 8, 8)
modelPart.CFrame = CFrame.new(12, 0, 0)
modelPart.Anchored = true
modelPart.CanQuery = true

modelDetectorCounts = watchDetector(Instance.new("ClickDetector", modelRoot), makeCounter())
partDetectorCounts = watchDetector(Instance.new("ClickDetector", modelPart), makeCounter())
`,
		"clickdetector_model_setup",
	)

	motion(&environment, &script_vm, 799, 300)
	step(&environment, &script_vm, 2)
	run_script(
		&script_vm,
		`
assert(partDetectorCounts.enter == 1, "the part detector must win over the model detector")
assert(modelDetectorCounts.enter == 0, "the model detector must not fire while a deeper detector exists")
assert(mainCounts.leave == 4, "leaving the main part must fire its leave")
`,
		"clickdetector_priority",
	)

	press(&environment, &script_vm, sdl3.BUTTON_LEFT, 799, 300, true)
	run_script(
		&script_vm,
		`
assert(partDetectorCounts.click == 1, "the part detector must receive the click")
assert(modelDetectorCounts.click == 0, "the model detector must not receive the click")
`,
		"clickdetector_priority_click",
	)

	run_script(
		&script_vm,
		`
modelPart:FindFirstChildOfClass("ClickDetector"):Destroy()
`,
		"clickdetector_destroy_part_detector",
	)
	step(&environment, &script_vm, 2)
	run_script(
		&script_vm,
		`
assert(modelDetectorCounts.enter == 1, "the model detector must take over once the part detector is gone")
`,
		"clickdetector_model_takeover",
	)

	press(&environment, &script_vm, sdl3.BUTTON_LEFT, 799, 300, true)
	run_script(
		&script_vm,
		`assert(modelDetectorCounts.click == 1, "the model detector must receive clicks without a part detector")`,
		"clickdetector_model_click",
	)

	run_script(
		&script_vm,
		`
folderRoot = Instance.new("Folder", workspace)
folderPart = Instance.new("Part", folderRoot)
folderPart.Name = "FolderPart"
folderPart.Size = Vector3.new(8, 8, 8)
folderPart.CFrame = CFrame.new(-12, 0, 0)
folderPart.Anchored = true
folderPart.CanQuery = true
folderDetectorCounts = watchDetector(Instance.new("ClickDetector", folderRoot), makeCounter())
`,
		"clickdetector_folder_setup",
	)

	motion(&environment, &script_vm, 1, 300)
	step(&environment, &script_vm, 2)
	run_script(
		&script_vm,
		`
assert(folderDetectorCounts.enter == 1, "a Folder detector must hover for parts inside the folder")
assert(modelDetectorCounts.leave == 1, "leaving the model part must fire the model leave")
`,
		"clickdetector_folder_hover",
	)

	run_script(
		&script_vm,
		`
workspacePart = Instance.new("Part", workspace)
workspacePart.Name = "WorkspacePart"
workspacePart.Size = Vector3.new(8, 8, 8)
workspacePart.CFrame = CFrame.new(0, -9, 0)
workspacePart.Anchored = true
workspacePart.CanQuery = true
workspaceDetectorCounts = watchDetector(Instance.new("ClickDetector", workspace), makeCounter())
workspaceDetectorCounts.detector = workspace:FindFirstChildOfClass("ClickDetector")
workspaceDetectorCounts.detector.MaxActivationDistance = 128
`,
		"clickdetector_workspace_setup",
	)

	motion(&environment, &script_vm, 400, 599)
	step(&environment, &script_vm, 2)
	run_script(
		&script_vm,
		`
assert(workspaceDetectorCounts.enter == 0, "a ClickDetector parented to Workspace must be inert")
assert(folderDetectorCounts.leave == 1, "moving off the folder part must fire its leave")
`,
		"clickdetector_workspace_inert",
	)

	run_script(
		&script_vm,
		`
assert(game:GetService("CharacterService"):UnloadCharacter(player), "unloading the character must succeed")
`,
		"clickdetector_unload_character",
	)
	motion(&environment, &script_vm, 400, 300)
	step(&environment, &script_vm, 2)
	run_script(
		&script_vm,
		`
assert(mainCounts.enter == 4 and mainCounts.leave == 4, "hover counts must be stable without a character")
`,
		"clickdetector_no_character_hover",
	)
	press(&environment, &script_vm, sdl3.BUTTON_LEFT, 400, 300, true)
	run_script(
		&script_vm,
		`assert(mainCounts.click == 1, "clicks without a character must not fire")`,
		"clickdetector_no_character_click",
	)

	run_script(
		&script_vm,
		`
character = assert(game:GetService("CharacterService"):LoadCharacter(player))
hrp = assert(character:FindFirstChild("HumanoidRootPart"))
placeCharacter = function(x, y, z)
	character:PivotTo(CFrame.new(x, y, z))
	hrp.Anchored = true
	hrp.Position = Vector3.new(x, y, z)
end
placeCharacter(0, 20, 10)
`,
		"clickdetector_reload_character",
	)
	step(&environment, &script_vm)
	run_script(
		&script_vm,
		`assert(mainCounts.enter == 5, "reloading the character in range must re-enter hover")`,
		"clickdetector_reload_enter",
	)

	run_script(
		&script_vm,
		`
saveRoot = Instance.new("Folder")
saveRoot.Name = "SaveRoot"
local savePart = Instance.new("Part", saveRoot)
savePart.Anchored = true
local saveDetector = Instance.new("ClickDetector", savePart)
saveDetector.CursorIcon = "rbxassetid://12345"
saveDetector.MaxActivationDistance = 12.5
`,
		"clickdetector_save_setup",
	)
	{
		root := luau_global_object(&script_vm, "saveRoot")
		assert(root != nil)
		data, serialize_err := serializer.Serialize(&environment.classes, script_vm.L, root)
		assert_no_error(&serialize_err, "serialize click detector")
		assert(data != nil && len(data) > 0)
		defer delete(data)

		parent, parent_ok := classes.Push_New(&environment.classes, &script_vm, "Folder", true)
		assert(parent_ok && parent != nil)
		vm.Pop(script_vm.L)
		loaded, load_err := serializer.Deserialize(&environment.classes, script_vm.L, parent, data)
		assert_no_error(&load_err, "deserialize click detector")
		assert(loaded != nil)
		vm.PushRegistryReference(script_vm.L, loaded.lua_ref)
		vm.SetGlobalFromStack(&script_vm, "LoadedClickRoot")
	}

	run_script(
		&script_vm,
		`
local loaded_part = LoadedClickRoot:FindFirstChildOfClass("Part")
assert(loaded_part ~= nil, "loaded part missing")
local loaded_detector = loaded_part:FindFirstChildOfClass("ClickDetector")
assert(loaded_detector ~= nil, "loaded ClickDetector missing")
assert(loaded_detector.CursorIcon == "rbxassetid://12345", "saved CursorIcon must round trip")
assert(loaded_detector.CursorIconContent.Uri == "rbxassetid://12345", "saved CursorIconContent must round trip")
assert(loaded_detector.MaxActivationDistance == 12.5, "saved MaxActivationDistance must round trip")
LoadedClickRoot:Destroy()
`,
		"clickdetector_serializer_round_trip",
	)

	run_script_internal(
		&script_vm,
		`
local reflection = game:GetService("ReflectionService")
local class = reflection:GetClass("ClickDetector")
assert(class ~= nil, "ReflectionService must know ClickDetector")
assert(class.Name == "ClickDetector", "wrong reflected name")
assert(class.Superclass == "Instance", "wrong reflected superclass")
assert(class.Permits.New ~= nil, "ClickDetector must offer a New permit")

local property_names = {}
for _, property in reflection:GetPropertiesOfClass("ClickDetector") do
	property_names[property.Name] = true
end
for _, name in ipairs({"CursorIcon", "CursorIconContent", "MaxActivationDistance"}) do
	assert(property_names[name], "ClickDetector must reflect the property " .. name)
end

local event_names = {}
for _, event in reflection:GetEventsOfClass("ClickDetector") do
	event_names[event.Name] = true
end
for _, name in ipairs({
	"MouseClick", "mouseClick", "RightMouseClick", "MouseHoverEnter", "MouseHoverLeave",
}) do
	assert(event_names[name], "ClickDetector must reflect the event " .. name)
end
`,
		"clickdetector_reflection",
	)

	run_script(
		&script_vm,
		`
local beforeLeave = mainCounts.leave
mainDetector:Destroy()
leavesBeforeDestroy = beforeLeave
`,
		"clickdetector_destroy_hovered",
	)
	step(&environment, &script_vm, 3)
	{
		detector_object := luau_global_object(&script_vm, "mainDetector")
		assert(detector_object == nil || detector_object.destroyed)
		assert(classes.ClickDetector_Hovered(&environment.classes) == nil)
	}
	run_script(
		&script_vm,
		`assert(mainCounts.leave == leavesBeforeDestroy, "destroying a hovered detector must not fire leave")`,
		"clickdetector_destroy_no_leave",
	)

	run_script(
		&script_vm,
		`
targetPart:Destroy()
modelRoot:Destroy()
folderRoot:Destroy()
workspacePart:Destroy()
saveRoot:Destroy()
`,
		"clickdetector_cleanup",
	)
	classes.Flush_Pending_Destroy(&environment.classes)

	fmt.println("CLICK_DETECTOR_SMOKE_PASSED")
}
