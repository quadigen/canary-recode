package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("replicator loopback failed")
	}
}

step_network :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM) {
	descriptor := services.Find_Service(&environment.services, "ReplicatorService")
	services.Replication_Step(
		cast(^services.ReplicatorService)descriptor.object,
		script_vm.L,
		1.0 / 60.0,
	)
	time.sleep(2 * time.Millisecond)
}

main :: proc() {
	server_vm := vm.New()
	client_vm := vm.New()
	server: engine_runtime.Environment
	client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)

	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
assert(r:RegisterSchema("Part", { "CanQuery" }))
assert(r:StartServer("127.0.0.1", 39183))
game:GetService("Physics").Gravity = 0
local emulator = r:CreateNetworkEmulator({ latency = 0.5, loss = 1 })
assert(emulator:Send("later", true, 10))
assert(#emulator:Drain(10.49) == 0)
assert(emulator:Drain(10.5)[1] == "later")
assert(emulator:Send("lost", false, 10) == false)
-- A floor, so the client's character has something to stand on. Spatial
-- relevancy is measured from that character, and without a floor it free-falls
-- out of the scene: by the time the test narrows the sphere the focus is a
-- thousand studs below every part under test and nothing is in range. The old
-- spawn-everything behaviour hid this because relevancy never gated a spawn.
local floor = Instance.new("Part")
floor.Name = "Floor"
floor.Anchored = true
floor.Size = Vector3.new(4000, 1, 4000)
floor.CFrame = CFrame.new(0, -0.5, 0)
floor.Parent = game:GetService("Workspace")
local part = Instance.new("Part")
part.Name = "ReplicatedPart"
part.Gravity = Vector3.new(40, -20, 10)
part.CFrame = CFrame.new(4, 5, 6)
part.Size = Vector3.new(2, 3, 4)
part.Color = Color3.new(0.25, 0.5, 0.75)
part.Transparency = 0.4
part.CanQuery = false
part.Shape = Enum.PartType.Cylinder
part.Parent = game:GetService("Workspace")
local hidden = Instance.new("Part")
hidden.Name = "ManualPart"
hidden.ReplicationMode = Enum.ReplicationMode.Manual
hidden.Parent = game:GetService("Workspace")
local sparks = Instance.new("ParticleEmitter2D")
sparks.Name = "Sparks"
sparks.TextureContent = Content.fromUri("builtin://icons/ParticleEmitter2D.svg")
sparks.Lifetime = NumberRange.new(3, 4)
sparks.Parent = game:GetService("ReplicatedStorage")
local curve = Instance.new("Path2D")
curve.Name = "Curve"
curve:SetControlPoints({Path2DControlPoint.new(UDim2.fromScale(0, 1), UDim2.new(), UDim2.fromOffset(60, 0)), Path2DControlPoint.new(UDim2.fromScale(1, 0))})
curve.Parent = game:GetService("ReplicatedStorage")
local score = Instance.new("NumberValue")
score.Name = "Score"
score.Value = 17
score.Parent = game:GetService("ReplicatedStorage")
local bootstrap = Instance.new("Folder")
bootstrap.Name = "Bootstrap"
bootstrap.Parent = game:GetService("ReplicatedFirst")
local ready = Instance.new("BoolValue")
ready.Name = "Ready"
ready.Value = true
ready.Parent = bootstrap
local secret = Instance.new("Folder")
secret.Name = "ServerSecret"
secret.Parent = game:GetService("ServerStorage")
local grouped = Instance.new("Part")
grouped.Name = "GroupedPart"
grouped.ReplicationGroup = "Team"
grouped.Parent = game:GetService("Workspace")
local owned = Instance.new("Part")
owned.Name = "OwnedPart"
owned.ReplicationMode = Enum.ReplicationMode.OwnerOnly
owned.Parent = game:GetService("Workspace")
local distant = Instance.new("Part")
distant.Name = "DistantPart"
distant.CFrame = CFrame.new(2000, 0, 0)
distant.Parent = game:GetService("Workspace")
r:SetClientEventAllowed("client-test", true)
r.EventReceived:Connect(function(name, data, sender)
    if name == "client-test" then
        assert(sender and sender:IsA("Player"))
        received = data
    end
end)
r:OnEvent("structured", function(data, sender)
    assert(sender and sender:IsA("Player"))
    structured = data
end)
`,
		"replicator_server_setup",
	)

	run_script(
		&client_vm,
		`
local r = game:GetService("ReplicatorService")
assert(r:RegisterSchema("Part", { "CanQuery" }))
assert(r:ConnectClient("127.0.0.1", 39183))
workspace.FinishedReplicating:Connect(function()
    gravityAtReady = game:GetService("Physics").Gravity
end)
r.EventReceived:Connect(function(name, data)
    if name == "server-test" then received = data end
    if name == "targeted" then targeted = data end
end)
`,
		"replicator_client_setup",
	)

	for _ in 0 ..< 180 {
		engine_runtime.Environment_Render_Step(&server, &server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &client_vm, 1.0 / 60.0)
		// Real time matters here: packets cross a real socket, and the server drops a
		// client that sends more than 480 packets per second.
		time.sleep(4 * time.Millisecond)
	}

	run_script(
		&client_vm,
		`
local r = game:GetService("ReplicatorService")
assert(r.Connected, "client packets " .. tostring(r:GetStats().packetsReceived) .. " malformed " .. tostring(r:GetStats().malformedPackets) .. " player " .. tostring(game:GetService("Players").LocalPlayer))
assert(game:GetService("Players").LocalPlayer)
assert(gravityAtReady == 0 and game:GetService("Physics").Gravity == 0, "server gravity must arrive before the scene is ready")
local part = game:GetService("Workspace"):FindFirstChild("ReplicatedPart")
assert(part and part.ClassName == "Part")
assert(part.Gravity == Vector3.new(40, -20, 10), "part gravity must replicate before ready")
assert(game:GetService("Workspace"):FindFirstChild("ManualPart") == nil)
assert(game:GetService("Workspace"):FindFirstChild("GroupedPart") == nil)
assert(game:GetService("Workspace"):FindFirstChild("OwnedPart") == nil)
-- DistantPart sits 2000 studs out, well outside the default 1024 stud sphere, so
-- spatial relevancy means it is never spawned at all. It used to be spawned and
-- then left frozen at its first position, which is the stale-instance behaviour
-- relevancy exists to prevent.
assert(game:GetService("Workspace"):FindFirstChild("DistantPart") == nil, "a part 2000 studs out must not replicate through a 1024 stud sphere")
assert(game:GetService("ReplicatedStorage"):FindFirstChild("Score").Value == 17)
local sparks = game:GetService("ReplicatedStorage"):FindFirstChild("Sparks")
assert(sparks and sparks.TextureContent.Uri == "builtin://icons/ParticleEmitter2D.svg", "2D particle textures must replicate")
assert(sparks.Lifetime == NumberRange.new(3, 4), "2D particle ranges must replicate")
local curve = game:GetService("ReplicatedStorage"):FindFirstChild("Curve")
assert(curve and #curve:GetControlPoints() == 2 and curve:GetControlPoint(1).RightTangent == UDim2.fromOffset(60, 0), "2D path points must replicate")
local bootstrap = game:GetService("ReplicatedFirst"):FindFirstChild("Bootstrap")
assert(bootstrap and bootstrap:FindFirstChild("Ready").Value == true)
assert(game:GetService("ServerStorage"):FindFirstChild("ServerSecret") == nil)
assert(part.CFrame.Position == Vector3.new(4, 5, 6))
assert(part.Size == Vector3.new(2, 3, 4))
assert(part.CanQuery == false)
assert(part.Shape == Enum.PartType.Cylinder, "Shape enum should replicate")
assert(math.abs(part.Transparency - 0.4) < 1e-4)
for _, name in ipairs({ "Workspace", "ReplicatedStorage", "StarterPlayer" }) do
    local service = game:GetService(name)
    local copies = 0
    for _, child in game:GetChildren() do
        if child.Name == name then copies += 1 end
    end
    assert(copies == 1, "client has " .. tostring(copies) .. " copies of " .. name)
    assert(service.Parent == game, name .. " should hang off the DataModel")
end
assert(game:GetService("ReplicatorService"):GetStats().malformedPackets == 0, "no snapshot should be malformed")
assert(r:SendEvent("client-test", "hello"))
assert(r:SendEvent("structured", { count = 4, point = Vector3.new(1, 2, 3), tint = Color3.new(0.1, 0.2, 0.3), frame = CFrame.new(2, 3, 4), list = { 10, 20 }, nested = { ok = true } }))
`,
		"replicator_client_verify",
	)
	run_script(
		&server_vm,
		`game:GetService("Physics").Gravity = 85; workspace.ReplicatedPart.Gravity = Vector3.new(0, 40, 0)`,
		"server_changes_gravity",
	)
	for _ in 0 ..< 8 {
		step_network(&server, &server_vm)
		step_network(&client, &client_vm)
	}
	run_script(
		&client_vm,
		`
assert(workspace.ReplicatedPart.Gravity == Vector3.new(0, 40, 0), "part gravity changes must replicate")
assert(game:GetService("Physics").Gravity == 85,
    "a running client must receive gravity changes")
`,
		"client_applies_gravity",
	)
	for dimension, index in ([]string{"D2", "D3"}) {
		run_script(
			&server_vm,
			fmt.tprintf(
				"workspace.Dimension = Enum.Dimension.%s game:GetService('ReplicatedStorage').Curve:InsertControlPoint(1, Path2DControlPoint.new(UDim2.new()))",
				dimension,
			),
			"server_changes_dimension",
		)
		for _ in 0 ..< 60 {
			step_network(&server, &server_vm)
			step_network(&client, &client_vm)
		}
		run_script(
			&client_vm,
			fmt.tprintf(
				"assert(workspace.Dimension == Enum.Dimension.%s, 'a client must draw the dimension of the server') assert(#game:GetService('ReplicatedStorage').Curve:GetControlPoints() == %d, 'a client must receive new path points')",
				dimension,
				index + 3,
			),
			"client_applies_dimension",
		)
	}
	run_script(
		&server_vm,
		`
local stats = game:GetService("ReplicatorService"):GetStats()
assert(stats.bytesReceived > 0)
assert(stats.unchangedStatesSkipped > 0)
`,
		"replicator_delta_stats",
	)

	run_script(
		&server_vm,
		`
game:GetService("Workspace"):FindFirstChild("ReplicatedPart").CFrame = CFrame.new(6, 5, 6)
`,
		"replicator_server_interpolation",
	)


	// The update crosses a real socket, so the frame it lands on varies. Some frame
	// must show the part on its way, because a jump would go from 4 straight to 6.
	run_script(&client_vm, `blendFrames = 0`, "replicator_client_interpolation_prepare")
	for _ in 0 ..< 40 {
		step_network(&server, &server_vm)
		step_network(&client, &client_vm)
		run_script(
			&client_vm,
			`
local x = game:GetService("Workspace"):FindFirstChild("ReplicatedPart").CFrame.Position.X
if x > 4 and x < 6 then blendFrames += 1 end
`,
			"replicator_client_interpolation_sample",
		)
	}
	run_script(
		&client_vm,
		`assert(blendFrames > 0, "expected buffered interpolation, the part jumped to its new place")`,
		"replicator_client_interpolation",
	)
	run_script(
		&client_vm,
		`
local x = game:GetService("Workspace"):FindFirstChild("ReplicatedPart").CFrame.Position.X
-- Interpolation blends toward the target and stops correcting within its
-- jitter deadband, so compare with a small tolerance instead of exactly.
assert(math.abs(x - 6) < 0.1, "expected converged interpolation, got " .. tostring(x))
`,
		"replicator_client_interpolation_complete",
	)
	run_script(
		&server_vm,
		`
game:GetService("Workspace"):FindFirstChild("ReplicatedPart").CFrame = CFrame.new(4, 5, 6)
`,
		"replicator_server_interpolation_reset",
	)

	for _ in 0 ..< 20 {
		engine_runtime.Environment_Render_Step(&server, &server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &client_vm, 1.0 / 60.0)
		// Real time matters here: packets cross a real socket, and the server drops a
		// client that sends more than 480 packets per second.
		time.sleep(4 * time.Millisecond)
	}

	run_script(
		&server_vm,
		`
assert(received == "hello")
assert(structured.count == 4 and structured.point == Vector3.new(1, 2, 3))
assert(structured.tint == Color3.new(0.1, 0.2, 0.3))
assert(structured.frame == CFrame.new(2, 3, 4))
assert(structured.list[1] == 10 and structured.list[2] == 20)
assert(structured.nested.ok)
local players = game:GetService("Players"):GetPlayers()
assert(#players == 1 and players[1].UserId > 0)
assert(game:GetService("ReplicatorService"):SendEventTo(players[1], "targeted", { value = 42 }))
assert(game:GetService("ReplicatorService"):ReplicateTo(game:GetService("Workspace"):FindFirstChild("ManualPart"), players[1]))
assert(game:GetService("ReplicatorService"):AddPlayerToGroup(players[1], "Team"))
assert(game:GetService("ReplicatorService"):IsPlayerInGroup(players[1], "Team"))
local owned = game:GetService("Workspace"):FindFirstChild("OwnedPart")
assert(owned and owned.NetworkId > 0, "owned part unavailable")
assert(game:GetService("ReplicatorService"):AssignOwnership(owned, players[1]))
owned.Anchored = false
local r = game:GetService("ReplicatorService")
r.RelevancyDistance = 100
assert(r.RelevancyDistance == 100)
game:GetService("Workspace"):FindFirstChild("DistantPart").CFrame = CFrame.new(2100, 0, 0)
assert(game:GetService("ReplicatorService"):SendEvent("server-test", "world"))
local workspace = game:GetService("Workspace")
local folder = Instance.new("Folder")
folder.Name = "NetworkFolder"
folder.Parent = workspace
local part = workspace:FindFirstChild("ReplicatedPart")
part.Name = "MovedPart"
part.CFrame = CFrame.new(8, 9, 10)
part.Parent = folder
game:GetService("ReplicatedStorage"):FindFirstChild("Score").Value = 23
`,
		"replicator_server_event",
	)

	for _ in 0 ..< 60 {
		step_network(&server, &server_vm)
		step_network(&client, &client_vm)
	}

	run_script(
		&client_vm,
		`
assert(received == "world")
assert(targeted and targeted.value == 42)
local folder = game:GetService("Workspace"):FindFirstChild("NetworkFolder")
assert(folder)
local part = folder:FindFirstChild("MovedPart")
assert(part and math.abs(part.CFrame.Position.X - 8) < 0.1 and math.abs(part.CFrame.Position.Y - 9) < 0.1 and math.abs(part.CFrame.Position.Z - 10) < 0.1, "MovedPart position should replicate")
assert(game:GetService("ReplicatedStorage"):FindFirstChild("Score").Value == 23)
assert(game:GetService("Workspace"):FindFirstChild("ManualPart"))
assert(game:GetService("Workspace"):FindFirstChild("GroupedPart"))
assert(game:GetService("Workspace"):FindFirstChild("OwnedPart"))
-- The server shrank the sphere to 100 studs and moved DistantPart to 2100, so it
-- is still out of range and must stay absent rather than lingering as a frozen
-- instance at its last replicated position.
assert(game:GetService("Workspace"):FindFirstChild("DistantPart") == nil, "a part 2100 studs out must not replicate through a 100 stud sphere")
assert(game:GetService("Players").LocalPlayer.UserId > 0)
`,
		"replicator_client_event",
	)

	run_script(
		&server_vm,
		`
game:GetService("ReplicatorService").RelevancyDistance = 5000
`,
		"replicator_server_relevancy_restore",
	)
	for _ in 0 ..< 15 {
		step_network(&server, &server_vm)
		step_network(&client, &client_vm)
	}
	run_script(
		&client_vm,
		`
assert(game:GetService("Workspace"):FindFirstChild("DistantPart").CFrame.Position.X == 2100)
`,
		"replicator_client_relevancy_restore",
	)

	run_script(
		&client_vm,
		`
game:GetService("Workspace"):FindFirstChild("OwnedPart").CFrame = CFrame.new(2, 0, 0)
`,
		"replicator_client_owned_motion",
	)

	for _ in 0 ..< 30 {
		step_network(&client, &client_vm)
		step_network(&server, &server_vm)
	}

	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
assert(r:GetStats().ownedStatesAccepted > 0)
assert(math.abs(game:GetService("Workspace"):FindFirstChild("OwnedPart").CFrame.Position.X - 2) < 0.1)
`,
		"replicator_server_owned_motion",
	)

	run_script(
		&client_vm,
		`
game:GetService("Workspace"):FindFirstChild("OwnedPart").CFrame = CFrame.new(10000, 0, 0)
`,
		"replicator_client_invalid_motion",
	)

	for _ in 0 ..< 35 {
		step_network(&client, &client_vm)
		step_network(&server, &server_vm)
	}

	run_script(
		&server_vm,
		`
assert(game:GetService("ReplicatorService"):GetStats().ownedStatesRejected > 0)
assert(math.abs(game:GetService("Workspace"):FindFirstChild("OwnedPart").CFrame.Position.X - 2) < 0.1)
`,
		"replicator_server_reject_motion",
	)

	run_script(
		&server_vm,
		`
local r = game:GetService("ReplicatorService")
local player = game:GetService("Players"):GetPlayers()[1]
local workspace = game:GetService("Workspace")
assert(r:StopReplicatingTo(workspace:FindFirstChild("ManualPart"), player))
assert(r:RemovePlayerFromGroup(player, "Team"))
assert(r:AssignOwnership(workspace:FindFirstChild("OwnedPart"), nil))
assert(r:Unregister(workspace:FindFirstChild("NetworkFolder"):FindFirstChild("MovedPart")))
`,
		"replicator_server_visibility",
	)

	for _ in 0 ..< 40 {
		engine_runtime.Environment_Render_Step(&server, &server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &client_vm, 1.0 / 60.0)
		// Real time matters here: packets cross a real socket, and the server drops a
		// client that sends more than 480 packets per second.
		time.sleep(4 * time.Millisecond)
	}

	run_script(
		&client_vm,
		`
assert(game:GetService("Workspace"):FindFirstChild("ManualPart") == nil)
assert(game:GetService("Workspace"):FindFirstChild("GroupedPart") == nil)
assert(game:GetService("Workspace"):FindFirstChild("OwnedPart") == nil)
assert(game:GetService("Workspace"):FindFirstChild("NetworkFolder"):FindFirstChild("MovedPart") == nil)
game:GetService("ReplicatorService"):Stop()
assert(game:GetService("Workspace"):FindFirstChild("NetworkFolder") == nil)
assert(game:GetService("ReplicatedStorage"):FindFirstChild("Score") == nil)
assert(game:GetService("Players").LocalPlayer == nil)
assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39183))
`,
		"replicator_client_visibility",
	)

	for _ in 0 ..< 100 {
		step_network(&server, &server_vm)
		step_network(&client, &client_vm)
	}

	run_script(
		&client_vm,
		`
assert(game:GetService("ReplicatorService").Connected)
assert(game:GetService("ReplicatedStorage"):FindFirstChild("Score").Value == 23)
local count = 0
for _, child in game:GetService("Workspace"):GetChildren() do
    if child.Name == "NetworkFolder" then count += 1 end
end
assert(count == 1)
game:GetService("ReplicatorService"):Stop()
`,
		"replicator_client_reconnect",
	)
	run_script(&server_vm, `game:GetService("ReplicatorService"):Stop()`, "replicator_server_stop")
	vm.Close(&server_vm)
	vm.Close(&client_vm)
	engine_runtime.Environment_Destroy(&server)
	engine_runtime.Environment_Destroy(&client)
	fmt.println("REPLICATOR_LOOPBACK_SMOKE_PASSED")
}
