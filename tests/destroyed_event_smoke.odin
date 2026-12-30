package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

// A destroyed object frees its events and their handlers. A script that still holds such an event
// can go on using it: nothing fires, and it never reaches the event of a newer object.

env: engine_runtime.Environment
v: vm.VM

run :: proc(code: string) {
	ok, err := vm.RunInternal(&v, code, "destroyed_event_smoke")
	if !ok {fmt.eprintln(err); delete(err); panic("destroyed event smoke failed")}
}

frame :: proc(count := 3) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&env, &v, 1.0 / 60.0)
	}
}

main :: proc() {
	v = vm.New()
	engine_runtime.Environment_Init(&env, &v, nil, .Server)
	defer {
		vm.Close(&v)
		engine_runtime.Environment_Destroy(&env)
	}

	run(
		`
EVENTS = {
	BindableEvent = { "Event" },
	Part = { "Touched", "TouchEnded", "CollisionBegan", "CollisionEnded", "OwnershipChanged" },
	MeshPart = { "Touched", "TouchEnded", "CollisionBegan", "CollisionEnded", "OwnershipChanged" },
	SpawnLocation = { "Touched", "TouchEnded", "CollisionBegan", "CollisionEnded", "OwnershipChanged" },
	Seat = { "Touched", "TouchEnded" },
	IntValue = { "Changed" },
	StringValue = { "Changed" },
	Humanoid = { "Died", "HealthChanged" },
	TextButton = { "Activated", "MouseEnter" },
	RemoteEvent = { "OnServerEvent" },
	Tool = { "Equipped" },
	Folder = { "ChildAdded", "Destroying", "AncestryChanged" },
}
kept = {}
for class, names in EVENTS do
	local object = Instance.new(class)
	for _, name in names do
		local event = object[name]
		table.insert(kept, { class .. "." .. name, event:Connect(function() end), event })
		assert(kept[#kept][2].Connected)
	end
	object:Destroy()
end
`,
	)
	frame()
	run(
		`
for _, entry in kept do assert(not entry[2].Connected, entry[1] .. " kept its handler after Destroy") end

-- The held events are dead, and stay so when newer objects get events of their own.
reached, woken = {}, {}
for _, entry in kept do
	local connection = entry[3]:Connect(function() reached[entry[1]] = true end)
	assert(connection.Connected == false, entry[1])
	connection:Disconnect()
	entry[3]:Once(function() reached[entry[1]] = true end)
	task.spawn(function() entry[3]:Wait() woken[entry[1]] = true end)
	entry[2]:Disconnect()
end
newer = {}
for index = 1, 100 do
	local event = Instance.new("BindableEvent")
	event.Event:Connect(function() newer[index] = true end)
	local value = Instance.new("IntValue")
	value.Changed:Connect(function() newer[-index] = true end)
	event:Fire()
	value.Value = 5
end
for index = 1, 100 do assert(newer[index] and newer[-index], "a new object's event must work") end
assert(next(reached) == nil and next(woken) == nil, "an old event reached a newer object")

-- Destroying an event while it fires.
local event = Instance.new("BindableEvent")
order = {}
event.Event:Connect(function(value) table.insert(order, value) event:Destroy() end)
event.Event:Connect(function(value) table.insert(order, value + 1) end)
task.spawn(function() table.insert(order, event.Event:Wait() + 2) end)
event:Fire(1)
table.sort(order)
assert(table.concat(order, ",") == "1,2,3", table.concat(order, ","))

-- An Actor holds the event of an object that is destroyed.
local actor = Instance.new("Actor", workspace)
actor.Name = "Holder"
Instance.new("BindableEvent", workspace).Name = "Shared"
local code = Instance.new("Script")
code.Source = [[
	local actor = script.Parent
	local held = workspace.Shared.Event
	held:Connect(function() actor:SetAttribute("Fired", (actor:GetAttribute("Fired") or 0) + 1) end)
	actor:SetAttribute("Ready", true)
	actor:GetAttributeChangedSignal("Go"):Wait()
	local connection = held:Connect(function() actor:SetAttribute("Late", true) end)
	actor:SetAttribute("Connected", connection.Connected)
	held:Wait()
	actor:SetAttribute("Late", true)
]]
code.Parent = actor
`,
	)
	frame()
	run(
		`
assert(workspace.Holder:GetAttribute("Ready"))
workspace.Shared:Fire()
workspace.Shared:Destroy()
`,
	)
	frame()
	run(`workspace.Holder:SetAttribute("Go", true)`)
	frame()
	run(
		`
for _ = 1, 50 do
	local event = Instance.new("BindableEvent")
	event.Event:Connect(function() end)
	event:Fire()
end
local holder = workspace.Holder
assert(holder:GetAttribute("Fired") == 1 and holder:GetAttribute("Late") == nil)
assert(holder:GetAttribute("Connected") == false)
holder:Destroy()
kept = nil

function round()
	for _ = 1, 2000 do
		local event = Instance.new("BindableEvent")
		event.Event:Connect(function() end)
		local connection = event.Event:Connect(function() end)
		connection:Disconnect()
		event:Destroy()
		local part = Instance.new("MeshPart")
		part.Touched:Connect(function() end)
		part:Destroy()
	end
end
function collect() for _ = 1, 3 do collectgarbage("collect") end return gcinfo() end
`,
	)
	registry := &env.signals
	for index in 0 ..< 8 {
		run(`round()`)
		frame()
		run(`before, after = after, collect()`)
		pooled := len(registry.free_signals)
		if index == 1 {run(`base = after`)}
		if index == 7 {
			run(`assert(after - base < 1500, "destroyed events keep memory: " .. (after - base) .. " KB")`)
			// Each round makes 4000 signals, and at most two rounds wait for the collector.
			assert(pooled <= 12000, "destroyed signals must be used again")
		}
	}
	fmt.println("PASSED: destroyed objects free their events")
}
