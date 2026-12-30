package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

// A jointed model that the server moves stays in one piece for players, also when
// updates are late, and its limbs move evenly. A model given to a player is simulated there.

Side :: struct {
	env: engine_runtime.Environment,
	vm:  vm.VM,
}

server, client: Side

run :: proc(side: ^Side, label, source: string) {
	ok, err := vm.RunInternal(&side.vm, source, label)
	if !ok {fmt.eprintln(label, err); panic("joint replication smoke failed")}
}

step :: proc(side: ^Side) {
	engine_runtime.Environment_Update_Step(&side.env, &side.vm, 1.0 / 60.0)
	engine_runtime.Environment_Render_Step(&side.env, &side.vm, 1.0 / 60.0)
}

frames :: proc(count: int, with_server := true) {
	for _ in 0 ..< count {
		if with_server {step(&server)}
		step(&client)
		time.sleep(4 * time.Millisecond)
	}
}

main :: proc() {
	server.vm, client.vm = vm.New(), vm.New()
	engine_runtime.Environment_Init(&server.env, &server.vm, nil, .Server)
	engine_runtime.Environment_Init(&client.env, &client.vm, nil, .Client)
	run(
		&server,
		"server",
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39391))
local function part(model, name, position, anchored)
	local p = Instance.new("Part")
	p.Name, p.Size, p.Position, p.Anchored, p.CanCollide = name, Vector3.new(1, 2, 1), position, anchored, false
	p.Parent = model
	return p
end
local function joint(a, b, at)
	local m = Instance.new("Motor6D")
	m.Name, m.Part0, m.Part1 = b.Name, a, b
	m.C0, m.C1 = a.CFrame:ToObjectSpace(CFrame.new(at)), b.CFrame:ToObjectSpace(CFrame.new(at))
	m.Parent = a
	return m
end
motors = {}
for name, anchored in { Robot = true, Loose = false } do
	local model = Instance.new("Model")
	model.Name = name
	local x = anchored and 0 or 30
	local body = part(model, "Body", Vector3.new(x, 40, 0), anchored)
	-- Imported parts turn around a point far away from them.
	local arm = part(model, "Arm", Vector3.new(x + 8, 40, 0), false)
	local hand = part(model, "Hand", Vector3.new(x + 8, 30, 0), false)
	table.insert(motors, joint(body, arm, Vector3.new(x, 41, 0)))
	table.insert(motors, joint(arm, hand, Vector3.new(x + 8, 39, 0)))
	model.Parent = workspace
end
for _, p in workspace.Loose:GetChildren() do p.Gravity = Vector3.zero end
time = 0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	time += dt
	for _, motor in motors do motor.Transform = CFrame.Angles(0, 0, math.sin(time * 5) * 0.8) end
end)
`,
	)
	run(
		&client,
		"connect",
		`assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39391))`,
	)
	frames(180)
	run(
		&client,
		"watch",
		`
gap, turn, still, seen, last = 0, 0, 0, 0, nil
function reset() gap, turn, still, seen, last = 0, 0, 0, 0, nil end
game:GetService("RunService").Heartbeat:Connect(function()
	for _, name in { "Robot", "Loose" } do
		local model = workspace[name]
		for _, motor in { model.Body.Arm, model.Arm.Hand } do
			local a, b = motor.Part0.CFrame * motor.C0, motor.Part1.CFrame * motor.C1
			gap = math.max(gap, (a.Position - b.Position).Magnitude)
		end
	end
	local angle = select(3, workspace.Robot.Arm.CFrame:ToEulerAnglesXYZ())
	if last then
		seen += 1
		turn = math.max(turn, math.abs(angle - last))
		if math.abs(angle - last) < 0.0001 then still += 1 end
	end
	last = angle
end)
`,
	)
	frames(120)
	run(
		&client,
		"steady",
		`
assert(gap < 0.02, "limbs left their joints by " .. gap)
-- The arm turns 0.067 at most in a frame.
assert(turn > 0.03 and turn < 0.25, "the arm jumped by " .. turn)
assert(still < seen * 0.3, "the arm stood still in " .. still .. " of " .. seen .. " frames")
reset()
`,
	)
	// Nothing arrives for a while.
	frames(30, with_server = false)
	frames(30)
	run(&client, "late", `assert(gap < 0.02, "late updates pulled the limbs " .. gap .. " apart") reset()`)

	// An animation of the player's own shows at once.
	run(
		&server,
		"stop",
		`for _, motor in motors do motor.Transform = CFrame.new() end table.clear(motors)`,
	)
	frames(60)
	run(&client, "own", `workspace.Robot.Body.Arm.Transform = CFrame.Angles(0, 0, 1)`)
	frames(5)
	run(
		&client,
		"own pose",
		`
local angle = select(3, workspace.Robot.Arm.CFrame:ToEulerAnglesXYZ())
assert(math.abs(angle - 1) < 0.01, "the player's own pose doesn't show: " .. angle)
`,
	)

	// The player's machine takes over the loose model and gives it back.
	run(
		&server,
		"give",
		`
local player = game:GetService("Players"):GetPlayers()[1]
assert(player, "no player")
workspace.Loose:SetNetworkOwner(player)
`,
	)
	frames(60)
	run(
		&client,
		"push",
		`
local body = workspace.Loose.Body
assert(body:GetNetworkOwner() == game:GetService("Players").LocalPlayer, "ownership did not arrive")
before = body.Position.X
body.AssemblyLinearVelocity = Vector3.new(20, 0, 0)
reset()
`,
	)
	frames(30)
	run(
		&client,
		"moved",
		`
assert(workspace.Loose.Body.Position.X > before + 3, "the player's machine doesn't simulate its model")
assert(gap < 0.05, "the owned model came apart by " .. gap)
`,
	)
	run(&server, "take", `workspace.Loose:SetNetworkOwner(nil)`)
	frames(60)
	run(&client, "back", `reset()`)
	frames(30, with_server = false)
	frames(30)
	run(&client, "back late", `assert(gap < 0.02, "the returned model came apart by " .. gap)`)
	fmt.println("PASS joint_replication_smoke")
	os.exit(0)
}
