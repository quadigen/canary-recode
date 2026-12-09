package main

// SharedTable semantics and SharedTableRegistry sharing data between Actors,
// written from the parallel phase.

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(v: ^vm.VM, name, code: string) {
	ok, err := vm.RunInternal(v, code, name)
	if !ok {fmt.eprintln(name); fmt.eprintln(err); delete(err); panic("shared table smoke failed")}
}

steps :: proc(e: ^engine_runtime.Environment, v: ^vm.VM, n: int) {
	for _ in 0 ..< n {
		engine_runtime.Environment_Update_Step(e, v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(e, v, 1.0 / 60.0)
	}
}

main :: proc() {
	v := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &v, nil, .Server)

	run(&v, "api", `
local st = SharedTable.new({1, 2, 3, name = "a", nested = {x = 1}, at = vector.create(1, 2, 3)})
assert(typeof(st) == "SharedTable")
assert(st[2] == 2 and st.name == "a" and st.nested.x == 1 and st.at == vector.create(1, 2, 3))
assert(typeof(st.nested) == "SharedTable" and st.nested == st.nested, "nested reads return the same table")
assert(#st == 3 and SharedTable.size(st) == 6)
st.name = nil
assert(st.name == nil and SharedTable.size(st) == 5)
local seen = {}
for k, value in st do seen[k] = value end
assert(seen[1] == 1 and seen[3] == 3 and seen.nested == st.nested)
assert(SharedTable.increment(st, "hits", 5) == 0 and SharedTable.increment(st, "hits", 2) == 5 and st.hits == 7)
SharedTable.update(st, "hits", function(old) return old * 10 end)
assert(st.hits == 70)
assert(not pcall(function() st.bad = Instance.new("Folder") end), "Instances are not shareable")
assert(not pcall(function() st[true] = 1 end), "keys must be strings or numbers")
assert(not pcall(function() st.nested.loop = st end), "cycles are rejected")

local frozen = SharedTable.cloneAndFreeze(st, true)
assert(SharedTable.isFrozen(frozen) and frozen.hits == 70)
assert(not pcall(function() frozen.hits = 1 end))
assert(not pcall(SharedTable.clear, frozen))
local shallow = SharedTable.clone(st)
assert(shallow.nested == st.nested, "a shallow clone shares nested tables")
local deep = SharedTable.clone(st, true)
assert(deep.nested ~= st.nested and deep.nested.x == 1)
SharedTable.clear(shallow)
assert(SharedTable.size(shallow) == 0 and SharedTable.size(st) == 6)

local registry = game:GetService("SharedTableRegistry")
local counters = registry:GetSharedTable("Counters")
assert(registry:GetSharedTable("Counters") == counters)
counters.total = 0
registry:SetSharedTable("Config", SharedTable.new({workers = 4}))

for i = 1, 4 do
	local actor = Instance.new("Actor", workspace)
	actor.Name = "Worker" .. i
	local s = Instance.new("Script", actor)
	s.Source = [[
		local registry = game:GetService("SharedTableRegistry")
		local actor = script:GetActor()
		actor:BindToMessageParallel("work", function(n)
			local counters = registry:GetSharedTable("Counters")
			local config = registry:GetSharedTable("Config")
			assert(config.workers == 4)
			for _ = 1, n do SharedTable.increment(counters, "total", 1) end
			counters[actor.Name] = n
		end)
		actor:SetAttribute("Ready", true)
	]]
end
`)
	steps(&env, &v, 6)
	run(&v, "send", `
for i = 1, 4 do
	local actor = workspace["Worker" .. i]
	assert(actor:GetAttribute("Ready"), "worker " .. i .. " did not start")
	actor:SendMessage("work", 250)
end
`)
	steps(&env, &v, 6)
	run(&v, "check", `
local registry = game:GetService("SharedTableRegistry")
local counters = registry:GetSharedTable("Counters")
assert(counters.total == 1000, "parallel increments lost updates: " .. tostring(counters.total))
for i = 1, 4 do assert(counters["Worker" .. i] == 250) end
registry:SetSharedTable("Counters", nil)
assert(registry:GetSharedTable("Counters").total == nil, "SetSharedTable(nil) removes the table")
assert(counters.total == 1000, "existing references stay valid")
`)
	fmt.println("SHARED_TABLE_SMOKE_PASSED")
	engine_runtime.Environment_Destroy(&env)
}
