package main

import sdl3 "../src/engine/platform"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

PORT :: 39331
STEP_DT :: f32(1.0 / 60.0)

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic(name)
	}
}

step_both :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	count: int,
) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Render_Step(server, server_vm, STEP_DT)
		engine_runtime.Environment_Render_Step(client, client_vm, STEP_DT)
		// Packets cross a real socket, so give them real time to arrive.
		time.sleep(4 * time.Millisecond)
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

main :: proc() {
	server_vm := vm.New()
	client_vm := vm.New()
	server: engine_runtime.Environment
	client: engine_runtime.Environment
	server_view: renderer.RendererObject
	client_view: renderer.RendererObject
	engine_runtime.Environment_Init(&server, &server_vm, &server_view, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, &client_view, .Client)
	defer {
		vm.Close(&server_vm)
		vm.Close(&client_vm)
		engine_runtime.Environment_Destroy(&server)
		engine_runtime.Environment_Destroy(&client)
	}

	server_view.HasViewportRect = true
	server_view.ViewportRect = {0, 0, 800, 600}
	client_view.HasViewportRect = true
	client_view.ViewportRect = {0, 0, 800, 600}

	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
game:GetService("Physics").Gravity = 0
local floor = Instance.new("Part")
floor.Name = "Floor"
floor.Anchored = true
floor.Size = Vector3.new(400, 1, 400)
floor.CFrame = CFrame.new(0, -0.5, 0)
floor.Parent = game:GetService("Workspace")
local target = Instance.new("Part")
target.Name = "ClickTarget"
target.Anchored = true
target.Size = Vector3.new(8, 8, 8)
target.CFrame = CFrame.new(0, 4, -20)
target.Parent = game:GetService("Workspace")
local detector = Instance.new("ClickDetector", target)
detector.CursorIcon = "rbxassetid://999"
serverClicks = 0
serverRightClicks = 0
serverEnters = 0
serverLeaves = 0
serverClickUserId = 0
detector.MouseClick:Connect(function(player)
	serverClicks += 1
	serverClickUserId = player.UserId
end)
detector.RightMouseClick:Connect(function() serverRightClicks += 1 end)
detector.MouseHoverEnter:Connect(function() serverEnters += 1 end)
detector.MouseHoverLeave:Connect(function() serverLeaves += 1 end)
assert(r:StartServer("127.0.0.1", 39331))
`,
		"clickdetector_replication_server_setup",
	)

	run_script(
		&client_vm,
		`
local r = game:GetService("ReplicatorService")
assert(r:ConnectClient("127.0.0.1", 39331))
`,
		"clickdetector_replication_client_setup",
	)

	step_both(&server, &server_vm, &client, &client_vm, 240)

	run_script(
		&client_vm,
		`
local player = game:GetService("Players").LocalPlayer
assert(player ~= nil, "client must have a local player")
if player.Character == nil then
	game:GetService("CharacterService"):LoadCharacter(player)
end
character = assert(player.Character, "client character must load")
hrp = assert(character:FindFirstChild("HumanoidRootPart"), "character must have a HumanoidRootPart")
local target = game:GetService("Workspace"):FindFirstChild("ClickTarget")
assert(target ~= nil, "ClickTarget must replicate to the client")
local detector = target:FindFirstChildOfClass("ClickDetector")
assert(detector ~= nil, "ClickDetector must replicate to the client")
assert(detector.CursorIcon == "rbxassetid://999", "CursorIcon must replicate from the server")
assert(detector.MaxActivationDistance == 32, "MaxActivationDistance must replicate from the server")
clientClicks = 0
clientEnters = 0
detector.MouseClick:Connect(function(p)
	clientClicks += 1
	assert(p == player, "local MouseClick must pass the local player")
end)
detector.MouseHoverEnter:Connect(function(p)
	clientEnters += 1
	assert(p == player, "local hover must pass the local player")
end)
workspace.CurrentCamera.CFrame = CFrame.new(0, 5, 0)
workspace.CurrentCamera.FieldOfView = 60
character:PivotTo(CFrame.new(0, 25, 0))
hrp.Position = Vector3.new(0, 25, 0)
clientUserId = player.UserId
`,
		"clickdetector_replication_client_verify",
	)

	motion(&client, &client_vm, 400, 300)
	step_both(&server, &server_vm, &client, &client_vm, 30)

	run_script(
		&client_vm,
		`
assert(clientEnters == 1, "client hover enter must fire, got " .. tostring(clientEnters))
`,
		"clickdetector_replication_client_hover",
	)
	run_script(
		&server_vm,
		`
assert(serverEnters == 1, "server hover enter must replicate, got " .. tostring(serverEnters))
assert(serverClicks == 0, "server must not see a click before the client presses")
`,
		"clickdetector_replication_server_hover",
	)

	press(&client, &client_vm, sdl3.BUTTON_LEFT, 400, 300, true)
	press(&client, &client_vm, sdl3.BUTTON_LEFT, 400, 300, false)
	step_both(&server, &server_vm, &client, &client_vm, 30)

	run_script(
		&client_vm,
		`assert(clientClicks == 1, "client MouseClick must fire locally")`,
		"clickdetector_replication_client_click",
	)
	{
		vm.GetGlobal(client_vm.L, "clientUserId")
		client_user_id := vm.ArgNumber(client_vm.L, -1)
		vm.Pop(client_vm.L)
		vm.PushNumber(server_vm.L, client_user_id)
		vm.SetGlobalFromStack(&server_vm, "clientUserIdEcho")
	}
	run_script(
		&server_vm,
		`
assert(serverClicks == 1, "server MouseClick must replicate from the client, got " .. tostring(serverClicks))
assert(serverClickUserId == clientUserIdEcho, "server click must name the clicking player")
`,
		"clickdetector_replication_server_click",
	)

	fmt.println("CLICK_DETECTOR_REPLICATION_SMOKE_PASSED")
}
